import "dotenv/config";
import { readFileSync } from "node:fs";
import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { WebSocketServer } from "ws";
import { createGoogleTokenVerifier, parseAllowedEmails, resolveAuth, type AuthConfig } from "./auth";
import { createCoach } from "./coach";
import { createRepository } from "./db";
import { createHintGenerator } from "./hints";
import { createModel, DEFAULT_MODEL_ID, listModels } from "./llm/catalog";
import type { LanguageModel } from "./llm/language-model";
import { encodeAudioFrame, parseClientMessage, type ServerMessage } from "./protocol";
import { Session } from "./session";
import { startSpeech } from "./speech";
import { createSummarizer } from "./summarizer";
import { defaultVoiceId, listVoices, resolveVoice } from "./tts/catalog";
import { createTutor } from "./tutor";

const PORT = Number(process.env.PORT ?? 8787);
const PRONUNCIATION = process.env.PRONUNCIATION !== "off";
const APP_TOKEN = process.env.APP_TOKEN || undefined;
const GOOGLE_WEB_CLIENT_ID = process.env.GOOGLE_WEB_CLIENT_ID || undefined;
const ALLOWED_EMAILS = parseAllowedEmails(process.env.ALLOWED_EMAILS);
const AUTH_CONFIG: AuthConfig = {
  appToken: APP_TOKEN,
  googleWebClientId: GOOGLE_WEB_CLIENT_ID,
  allowedEmails: ALLOWED_EMAILS,
  verifyGoogleToken: GOOGLE_WEB_CLIENT_ID ? createGoogleTokenVerifier(GOOGLE_WEB_CLIENT_ID) : undefined,
};
const VERSION: string = JSON.parse(readFileSync(new URL("../package.json", import.meta.url), "utf8")).version;
const REQUIRED = ["ANTHROPIC_API_KEY", "AZURE_SPEECH_KEY", "AZURE_SPEECH_REGION"] as const;
const missing = () => REQUIRED.filter((name) => !process.env[name]);

const agentsFor = (model: LanguageModel) => ({
  tutor: createTutor(model),
  coach: createCoach(model),
  summarizer: createSummarizer(model),
  hints: createHintGenerator(model),
});

const initialVoiceId = () => defaultVoiceId();

const { repo, close: closeRepo, persistent } = createRepository();

const sendJson = (response: ServerResponse, body: unknown, status = 200) => {
  response.writeHead(status, { "content-type": "application/json" });
  response.end(JSON.stringify(body));
};

const http = createServer((request, response) => {
  void handleHttp(request, response);
});

async function handleHttp(request: IncomingMessage, response: ServerResponse): Promise<void> {
  const url = new URL(request.url ?? "/", `http://127.0.0.1:${PORT}`);
  const pathname = url.pathname;

  if (pathname === "/health") {
    sendJson(response, { ok: missing().length === 0, missing: missing(), version: VERSION, db: persistent ? "postgres" : "memory" });
    return;
  }

  let learnerId = "default";
  if (pathname === "/models" || pathname === "/home" || pathname === "/units" || pathname.startsWith("/sessions/")) {
    const auth = await resolveAuth(request, AUTH_CONFIG);
    if (!auth.ok) {
      sendJson(response, { error: auth.error }, auth.status);
      return;
    }
    learnerId = auth.learnerId;
  }

  try {
    if (pathname === "/models") {
      sendJson(response, {
        model: DEFAULT_MODEL_ID,
        models: listModels(),
        voice: initialVoiceId(),
        voices: listVoices(),
      });
      return;
    }

    if (pathname === "/home") {
      const home = await repo.getHome(learnerId);
      sendJson(response, home);
      return;
    }

    if (pathname === "/units") {
      const units = await repo.listUnits(learnerId);
      sendJson(response, { units });
      return;
    }

    if (pathname.startsWith("/sessions/")) {
      const sessionId = decodeURIComponent(pathname.slice("/sessions/".length));
      if (!sessionId) {
        sendJson(response, { error: "not_found" }, 404);
        return;
      }
      const detail = await repo.getSession(sessionId, learnerId);
      if (!detail) {
        sendJson(response, { error: "not_found" }, 404);
        return;
      }
      sendJson(response, detail);
      return;
    }

    response.writeHead(404).end();
  } catch (error) {
    console.error(`[http] ${pathname}:`, error);
    sendJson(response, { error: "internal_error" }, 500);
  }
}

const socketLearners = new WeakMap<IncomingMessage, string>();

const sockets = new WebSocketServer({
  server: http,
  path: "/session",
  verifyClient: ({ req }: { req: IncomingMessage }, done) => {
    void resolveAuth(req, AUTH_CONFIG).then((auth) => {
      if (!auth.ok) {
        done(false, auth.status, auth.error);
        return;
      }
      socketLearners.set(req, auth.learnerId);
      done(true);
    });
  },
});

sockets.on("connection", (socket, request) => {
  const learnerId = socketLearners.get(request) ?? "default";
  const send = (msg: ServerMessage) => {
    if (msg.type === "latency") console.log(`[turn ${msg.turnId}] first text after ${msg.firstTextMs} ms`);
    if (socket.readyState === socket.OPEN) socket.send(JSON.stringify(msg));
  };
  const sendAudio = (turnId: number, pcm: Buffer) => {
    if (socket.readyState === socket.OPEN) socket.send(encodeAudioFrame(turnId, pcm));
  };

  const defaultModel = createModel(DEFAULT_MODEL_ID);
  if (missing().length > 0 || !defaultModel) {
    send({ type: "error", message: `Missing in backend/.env: ${missing().join(", ")}` });
    socket.close();
    return;
  }

  let modelId = DEFAULT_MODEL_ID;
  let voiceId = initialVoiceId();
  const initialTts = resolveVoice(voiceId) ?? null;
  const session = new Session({
    send,
    sendAudio,
    ...agentsFor(defaultModel),
    repo,
    learnerId,
    tts: initialTts,
  });
  const switchModel = (requested: string) => {
    const model = createModel(requested);
    if (model) {
      modelId = requested;
      session.useAgents(agentsFor(model));
      console.log(`[session] model switched to ${modelId}`);
    } else {
      send({ type: "error", message: `Model ${requested} is not available. Is its API key in backend/.env?` });
    }
    send({ type: "model", model: modelId });
  };
  const switchVoice = (requested: string) => {
    const tts = resolveVoice(requested);
    if (tts !== undefined) {
      voiceId = requested;
      session.useVoice(tts);
      console.log(`[session] voice switched to ${voiceId}`);
    } else {
      send({ type: "error", message: `Voice ${requested} is not available. Is its API key in backend/.env?` });
    }
    send({ type: "voice", voice: voiceId });
  };

  const speech = startSpeech({
    key: process.env.AZURE_SPEECH_KEY!,
    region: process.env.AZURE_SPEECH_REGION!,
    pronunciation: PRONUNCIATION,
    onPartial: (text) => session.handlePartial(text),
    onFinal: (segment) => session.handleFinal(segment),
    onError: (message) => send({ type: "error", message }),
  });

  socket.on("message", (data, isBinary) => {
    if (isBinary) {
      speech.write(data as Buffer);
      return;
    }
    const msg = parseClientMessage(data.toString());
    if (msg?.type === "set_model") switchModel(msg.model);
    else if (msg?.type === "set_voice") switchVoice(msg.voice);
    else if (msg) session.handleClient(msg);
  });
  socket.on("close", () => {
    session.close();
    speech.close();
  });
  send({ type: "ready", model: modelId, models: listModels(), voice: voiceId, voices: listVoices() });
});

async function start(): Promise<void> {
  await repo.ensureSeeded();
  http.listen(PORT, "127.0.0.1", () => {
    const models = listModels().map((option) => `${option.id}${option.available ? "" : " (no key)"}`);
    const voices = listVoices().map((option) => `${option.id}${option.available ? "" : " (no key)"}`);
    console.log(
      `talkbuddy backend ${VERSION} on http://127.0.0.1:${PORT} (db: ${persistent ? "postgres" : "memory"}; models: ${models.join(", ")}; voices: ${voices.join(", ")})`,
    );
    if (!APP_TOKEN && !GOOGLE_WEB_CLIENT_ID) {
      console.warn("Neither APP_TOKEN nor GOOGLE_WEB_CLIENT_ID is set: anyone who can reach this port can use it");
    }
    if (missing().length > 0) console.warn(`Missing in backend/.env: ${missing().join(", ")}`);
  });
}

process.on("SIGTERM", () => {
  void closeRepo().finally(() => process.exit(0));
});

void start();
