import { describe, expect, it, vi } from "vitest";
import { encodeAudioFrame } from "../protocol";
import { createAzureSynthesizer } from "./azure";
import { defaultVoiceId, listVoices, resolveVoice } from "./catalog";
import { createDeepgramSynthesizer } from "./deepgram";
import { SentenceBuffer } from "./sentence-buffer";

const byteStream = (chunks: Uint8Array[]) =>
  new ReadableStream<Uint8Array>({
    start(controller) {
      for (const chunk of chunks) controller.enqueue(chunk);
      controller.close();
    },
  });

describe("SentenceBuffer", () => {
  it("releases complete sentences as deltas arrive and flushes the remainder", () => {
    const buffer = new SentenceBuffer();
    expect(buffer.add("Nice! What did")).toEqual(["Nice!"]);
    expect(buffer.add(" you eat? Sounds")).toEqual(["What did you eat?"]);
    expect(buffer.add(" tasty")).toEqual([]);
    expect(buffer.flush()).toBe("Sounds tasty");
    expect(buffer.flush()).toBeNull();
  });
});

describe("voice catalog", () => {
  it("marks voices available based on env keys and defaults to Thalia with fallback", () => {
    const options = listVoices({ AZURE_SPEECH_KEY: "k", AZURE_SPEECH_REGION: "eastus" });
    expect(options.map((v) => [v.id, v.available])).toEqual([
      ["deepgram-thalia", false],
      ["deepgram-apollo", false],
      ["azure-ava", true],
      ["azure-andrew", true],
      ["device", true],
    ]);
    expect(defaultVoiceId({ DEEPGRAM_API_KEY: "dg", AZURE_SPEECH_KEY: "k", AZURE_SPEECH_REGION: "eastus" })).toBe("deepgram-thalia");
    expect(defaultVoiceId({ AZURE_SPEECH_KEY: "k", AZURE_SPEECH_REGION: "eastus" })).toBe("azure-ava");
    expect(defaultVoiceId({})).toBe("device");
  });

  it("resolves server synthesizers, null for device, and undefined when unavailable", () => {
    expect(resolveVoice("device", {})).toBeNull();
    expect(resolveVoice("unknown-voice", { DEEPGRAM_API_KEY: "dg" })).toBeUndefined();
    expect(resolveVoice("deepgram-thalia", {})).toBeUndefined();
    expect(resolveVoice("deepgram-thalia", { DEEPGRAM_API_KEY: "dg" })).toBeTruthy();
    expect(resolveVoice("azure-ava", { AZURE_SPEECH_KEY: "k" })).toBeUndefined();
    expect(resolveVoice("azure-ava", { AZURE_SPEECH_KEY: "k", AZURE_SPEECH_REGION: "eastus" })).toBeTruthy();
  });
});

describe("Azure TTS adapter", () => {
  it("sends XML-escaped SSML and emits sample-aligned PCM16 chunks", async () => {
    const fetchImpl = vi.fn(async () =>
      new Response(byteStream([new Uint8Array([1, 2, 3]), new Uint8Array([4, 5, 6])])),
    );
    const tts = createAzureSynthesizer("az-key", "eastus", "en-US-AvaMultilingualNeural", fetchImpl as unknown as typeof fetch);
    const received: Buffer[] = [];

    await tts.synthesize({
      text: `Cats & dogs < "cool"`,
      onAudio: (chunk) => received.push(chunk),
      signal: new AbortController().signal,
    });

    expect(received.map((b) => [...b])).toEqual([
      [1, 2],
      [3, 4, 5, 6],
    ]);
    const [url, init] = fetchImpl.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe("https://eastus.tts.speech.microsoft.com/cognitiveservices/v1");
    expect(init.headers).toMatchObject({
      "Ocp-Apim-Subscription-Key": "az-key",
      "X-Microsoft-OutputFormat": "raw-24khz-16bit-mono-pcm",
    });
    expect(init.body).toContain("Cats &amp; dogs &lt; &quot;cool&quot;");
  });

  it("throws on non-OK HTTP responses", async () => {
    const fetchImpl = vi.fn(async () => new Response("rate limited", { status: 429 }));
    const tts = createAzureSynthesizer("az-key", "eastus", "en-US-AvaMultilingualNeural", fetchImpl as unknown as typeof fetch);

    await expect(
      tts.synthesize({ text: "Hi", onAudio: () => {}, signal: new AbortController().signal }),
    ).rejects.toThrow("Azure TTS 429");
  });
});

describe("Deepgram TTS adapter", () => {
  it("requests linear16 24 kHz PCM with Token auth and streams audio", async () => {
    const fetchImpl = vi.fn(async () => new Response(byteStream([new Uint8Array([10, 20, 30, 40])])));
    const tts = createDeepgramSynthesizer("dg-key", "aura-2-thalia-en", fetchImpl as unknown as typeof fetch);
    const received: Buffer[] = [];

    await tts.synthesize({
      text: "How was your weekend?",
      onAudio: (chunk) => received.push(chunk),
      signal: new AbortController().signal,
    });

    expect(received.map((b) => [...b])).toEqual([[10, 20, 30, 40]]);
    const [url, init] = fetchImpl.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe("https://api.deepgram.com/v1/speak?model=aura-2-thalia-en&encoding=linear16&sample_rate=24000&container=none");
    expect(init.headers).toMatchObject({ Authorization: "Token dg-key" });
    expect(JSON.parse(init.body as string)).toEqual({ text: "How was your weekend?" });
  });
});

describe("audio framing", () => {
  it("prefixes PCM chunks with a 4-byte big-endian turnId", () => {
    const frame = encodeAudioFrame(42, Buffer.from([0xaa, 0xbb]));
    expect(frame.readUInt32BE(0)).toBe(42);
    expect([...frame.subarray(4)]).toEqual([0xaa, 0xbb]);
  });
});
