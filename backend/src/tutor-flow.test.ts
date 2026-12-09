import { describe, expect, it, vi } from "vitest";
import { InMemoryTutorRepository } from "./db/memory-repository";
import type { TutorPromptContext } from "./prompts";
import type { Card, ServerMessage } from "./protocol";
import { Session, type Coach, type Tutor } from "./session";
import { ControlTagStripper } from "./tutor-control";

const flush = () => new Promise<void>((resolve) => setTimeout(resolve, 10));

const fineCard = (): Card => ({
  was_fine: true,
  severity: "none",
  pattern_category: null,
  pattern_label: null,
  natural_version: "I'm practicing my English today.",
  structure_notes: [],
  pronunciation: null,
});

const majorCard = (category = "present-continuous-ing"): Card => ({
  was_fine: false,
  severity: "major",
  pattern_category: category,
  pattern_label: "Use am/is/are + -ing",
  natural_version: "I am practicing my English.",
  structure_notes: [{ issue: "I am practice", fix: "I am practicing", why: "Use -ing after am/is/are." }],
  pronunciation: null,
});

describe("ControlTagStripper", () => {
  it("strips split [PASS] and [RETRY] prefixes without leaking them to spoken text", () => {
    const pass = new ControlTagStripper(true);
    expect(pass.push("[PA")).toBe("");
    expect(pass.push("SS] Great")).toBe("Great");
    expect(pass.push(" job!")).toBe(" job!");
    expect(pass.result).toBe("pass");

    const retry = new ControlTagStripper(true);
    expect(retry.push(" [RETRY]  Try again.")).toBe("Try again.");
    expect(retry.result).toBe("retry");

    const plain = new ControlTagStripper(true);
    expect(plain.push("Hello there!")).toBe("Hello there!");
    expect(plain.result).toBeNull();
  });
});

describe("Structured adaptive Tutor Session", () => {
  it("opens speaking first, escalates to B1 stretch after 2 clean first-try drills, and transitions to conversation", async () => {
    const sent: ServerMessage[] = [];
    const seenContexts: Array<TutorPromptContext | undefined> = [];
    const replies = [
      "Welcome! Today we practice Right Now vs Routines. Drill one: tell me what you're working on.",
      "[PASS] Nice work! Now drill two: contrast your routine with tonight.",
      "[PASS] Awesome! Now for drill three, try adding 'while' or 'even though'.",
      "[PASS] You nailed all three drills! Let's chat — what project are you building this week?",
    ];
    let replyIdx = 0;

    const tutor: Tutor = {
      reply: async (_history, onText, _signal, ctx) => {
        seenContexts.push(ctx);
        const text = replies[replyIdx++] ?? "Sounds great!";
        onText(text);
        return { text, refused: false };
      },
    };
    const coach: Coach = { card: vi.fn(async () => fineCard()) };
    const repo = new InMemoryTutorRepository();

    const session = new Session({ send: (m) => sent.push(m), tutor, coach, repo });
    await session.startStructuredSession();

    expect(session.currentPhase).toBe("drill");
    expect(session.currentDifficulty).toBe("base");
    expect(session.transcript).toHaveLength(1);
    expect(session.transcript[0]?.role).toBe("assistant");

    // Drill 1 clean first-try pass
    session.handleClient({ type: "tts_done", turnId: 1 });
    session.handleFinal({ text: "I am building an app right now.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();

    expect(session.currentPhase).toBe("drill");
    expect(session.currentDifficulty).toBe("base");
    // Spoken reply must not leak the [PASS] control tag
    const deltaText = sent
      .filter((m): m is Extract<ServerMessage, { type: "reply_delta" }> => m.type === "reply_delta" && m.turnId === 2)
      .map((m) => m.text)
      .join("");
    expect(deltaText).not.toContain("[PASS]");

    // Drill 2 clean first-try pass -> escalates to B1 stretch for Drill 3!
    session.handleClient({ type: "tts_done", turnId: 2 });
    session.handleFinal({ text: "I usually read at night, but tonight I am coding.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();

    expect(session.currentPhase).toBe("drill");
    expect(session.currentDifficulty).toBe("stretched");
    const phaseUpdates = sent.filter((m): m is Extract<ServerMessage, { type: "phase_update" }> => m.type === "phase_update");
    expect(phaseUpdates.at(-1)?.state.stretchConnectors?.length).toBeGreaterThan(0);

    // Drill 3 pass -> transitions to conversation while keeping B1 stretch
    session.handleClient({ type: "tts_done", turnId: 3 });
    session.handleFinal({ text: "Even though I usually relax, I am practicing English tonight.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();

    expect(seenContexts.at(-1)?.difficulty).toBe("stretched");
    expect(session.currentPhase).toBe("conversation");
    expect(session.currentDifficulty).toBe("stretched");
  });

  it("caps drill retries at 2 attempts and supports skip_to_chat", async () => {
    const sent: ServerMessage[] = [];
    let call = 0;
    const tutor: Tutor = {
      reply: async (_history, onText) => {
        call += 1;
        const text = call === 1 ? "Welcome! Drill one." : "[RETRY] Almost! Try using am plus -ing.";
        onText(text);
        return { text, refused: false };
      },
    };
    const coach: Coach = { card: vi.fn(async () => majorCard()) };
    const repo = new InMemoryTutorRepository();

    const session = new Session({ send: (m) => sent.push(m), tutor, coach, repo });
    await session.startStructuredSession();

    // First retry stays on drill 1 with retry status
    session.handleClient({ type: "tts_done", turnId: 1 });
    session.handleFinal({ text: "I am work now.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();

    let phases = sent.filter((m): m is Extract<ServerMessage, { type: "phase_update" }> => m.type === "phase_update");
    expect(phases.at(-1)?.state.drillIndex).toBe(1);
    expect(phases.at(-1)?.state.drillStatus).toBe("retry");

    // Second retry advances to drill 2 so the learner is never stuck
    session.handleClient({ type: "tts_done", turnId: 2 });
    session.handleFinal({ text: "I work right now.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();

    phases = sent.filter((m): m is Extract<ServerMessage, { type: "phase_update" }> => m.type === "phase_update");
    expect(phases.at(-1)?.state.drillIndex).toBe(2);

    // Learner can jump directly to conversation
    session.handleClient({ type: "skip_to_chat" });
    expect(session.currentPhase).toBe("conversation");
  });

  it("triggers spoken micro-drill on major conversation error, escalates on fluent turns, and persists recap on end_session", async () => {
    const sent: ServerMessage[] = [];
    const cards: Card[] = [fineCard(), fineCard(), majorCard(), fineCard()];
    let cardIdx = 0;
    let tutorCalls = 0;

    const tutor: Tutor = {
      reply: async (_history, onText, _signal, ctx) => {
        tutorCalls += 1;
        const text =
          ctx?.phase === "micro_drill"
            ? "[PASS] Spot on! Now tell me more about your project."
            : "Tell me more about what you are doing.";
        onText(text);
        return { text, refused: false };
      },
    };
    const coach: Coach = { card: vi.fn(async () => cards[cardIdx++] ?? fineCard()) };
    const repo = new InMemoryTutorRepository();

    const session = new Session({ send: (m) => sent.push(m), tutor, coach, repo });
    await session.startStructuredSession();
    session.handleClient({ type: "skip_to_chat" });

    // Two consecutive natural turns in conversation -> escalates to B1 stretch
    for (let i = 0; i < 2; i++) {
      session.handleClient({ type: "tts_done", turnId: i + 1 });
      session.handleFinal({ text: "I'm enjoying the new voice feature.", lowWords: [] });
      session.handleClient({ type: "send_now" });
      await flush();
    }
    expect(session.currentDifficulty).toBe("stretched");

    // Major structure error queues a spoken micro-drill
    session.handleClient({ type: "tts_done", turnId: 3 });
    session.handleFinal({ text: "I am practice pronunciation.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();

    // Next turn triggers the micro-drill pause
    session.handleClient({ type: "tts_done", turnId: 4 });
    session.handleFinal({ text: "Yes, every evening.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();
    expect(session.currentPhase).toBe("micro_drill");

    // Passing the micro-drill returns cleanly to conversation
    session.handleClient({ type: "tts_done", turnId: 5 });
    session.handleFinal({ text: "I am practicing pronunciation.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();
    expect(session.currentPhase).toBe("conversation");
    expect(tutorCalls).toBeGreaterThanOrEqual(5);

    // End session persists recap, updates streak & next task, and sends session_recap
    const recap = await session.finishSession();
    expect(recap).not.toBeNull();
    expect(recap?.reachedStretch).toBe(true);
    expect(recap?.nextTask).not.toBeNull();
    expect(sent.some((m) => m.type === "session_recap")).toBe(true);

    const home = await repo.getHome();
    expect(home.learner.streakDays).toBe(1);
    expect(home.lastSession?.id).toBe(recap?.sessionId);
    expect(home.activeTask).not.toBeNull();
  });
});
