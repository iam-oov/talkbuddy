import { describe, expect, it, vi } from "vitest";
import { InMemoryTutorRepository } from "./db/memory-repository";
import { createHintGenerator, normalizeHints, type HintGenerator, type HintInput } from "./hints";
import type { LanguageModel } from "./llm/language-model";
import { parseClientMessage, type Card, type ServerMessage, type TurnHintItem } from "./protocol";
import { Session, type Coach, type Tutor } from "./session";
import { createSummarizer, fallbackSummary } from "./summarizer";

const flush = () => new Promise<void>((resolve) => setTimeout(resolve, 15));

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

describe("normalizeHints and createHintGenerator", () => {
  it("enforces 1 full + 1 starter with ellipsis in base difficulty", () => {
    const normalized = normalizeHints(
      [
        { kind: "starter", text: "Right now I'm working on..." },
        { kind: "full", text: ' "I am building a new app right now." ' },
        { kind: "full", text: "Extra full sentence." },
        { kind: "starter", text: "Extra starter" },
      ],
      "base",
    );

    expect(normalized).toEqual([
      { kind: "full", text: "I am building a new app right now." },
      { kind: "starter", text: "Right now I'm working on…" },
    ]);
  });

  it("enforces a single starter ending in ellipsis and drops full sentences in stretched difficulty", () => {
    const normalized = normalizeHints(
      [
        { kind: "full", text: "While I usually relax, tonight I am studying." },
        { kind: "starter", text: "While I usually..., tonight I'm" },
        { kind: "starter", text: "Even though I normally..." },
      ],
      "stretched",
    );

    expect(normalized).toEqual([{ kind: "starter", text: "While I usually…, tonight I'm…" }]);

    // Never leaks a full completed sentence when stretched has no starter
    expect(normalizeHints([{ kind: "full", text: "Complete sentence only." }], "stretched")).toEqual([]);
  });

  it("calls LanguageModel.json with unit context and normalizes output", async () => {
    const repo = new InMemoryTutorRepository();
    const home = await repo.getHome();
    const jsonSpy = vi.fn(async () => ({
      hints: [
        { kind: "full", text: "I am practicing speaking right now." },
        { kind: "starter", text: "While I usually cook, tonight I'm..." },
      ],
    }));
    const model: LanguageModel = {
      stream: vi.fn(),
      json: jsonSpy as LanguageModel["json"],
    };

    const generator = createHintGenerator(model);
    const baseHints = await generator.hints({
      tutorLine: "Tell me what you are doing right now.",
      phase: "drill",
      difficulty: "base",
      unit: home.recommendedUnit,
      drillPrompt: home.recommendedUnit.drillSeeds[0],
    });
    expect(baseHints).toEqual([
      { kind: "full", text: "I am practicing speaking right now." },
      { kind: "starter", text: "While I usually cook, tonight I'm…" },
    ]);

    const stretchedHints = await generator.hints({
      tutorLine: "Compare your usual routine with tonight.",
      phase: "conversation",
      difficulty: "stretched",
      unit: home.recommendedUnit,
    });
    expect(stretchedHints).toEqual([{ kind: "starter", text: "While I usually cook, tonight I'm…" }]);
    expect(jsonSpy).toHaveBeenCalledTimes(2);
  });

  it("parses hint_used client messages", () => {
    expect(parseClientMessage('{"type":"hint_used","turnId":3}')).toEqual({ type: "hint_used", turnId: 3 });
    expect(parseClientMessage('{"type":"hint_used"}')).toBeNull();
  });
});

describe("Session turn_hints pre-generation and escalation gating", () => {
  it("pre-generates turn_hints for Drill 1, subsequent drills, and conversation, but skips micro_drill", async () => {
    const sent: ServerMessage[] = [];
    const hintCalls: HintInput[] = [];
    const replies = [
      "Welcome! Let's start Drill 1: tell me what you're working on right now.",
      "[PASS] Nice! Drill 2: contrast your routine with tonight.",
      "[PASS] Great! Now let's chat freely — what are you building this week?",
      "Quick pause — try saying that sentence with the -ing form.",
      "[PASS] Spot on! What else are you working on?",
    ];
    let replyIdx = 0;

    const tutor: Tutor = {
      reply: async (_history, onText) => {
        const text = replies[replyIdx++] ?? "Tell me more!";
        onText(text);
        return { text, refused: false };
      },
    };
    const cards: Card[] = [fineCard(), majorCard(), fineCard(), fineCard()];
    let cardIdx = 0;
    const coach: Coach = { card: vi.fn(async () => cards[cardIdx++] ?? fineCard()) };
    const hints: HintGenerator = {
      hints: vi.fn(async (input): Promise<TurnHintItem[]> => {
        hintCalls.push(input);
        return input.difficulty === "stretched"
          ? [{ kind: "starter", text: "While I usually…, tonight I'm…" }]
          : [
              { kind: "full", text: "I am working on a small app right now." },
              { kind: "starter", text: "Right now I'm working on…" },
            ];
      }),
    };
    const repo = new InMemoryTutorRepository();

    const session = new Session({ send: (m) => sent.push(m), tutor, coach, hints, repo });
    await session.startStructuredSession();
    await flush();

    // Opening lesson turn must pre-generate Drill 1 hints
    expect(hintCalls).toHaveLength(1);
    expect(hintCalls[0]?.phase).toBe("drill");
    expect(hintCalls[0]?.drillPrompt).toBe((await repo.getHome()).recommendedUnit.drillSeeds[0]);
    expect(sent.filter((m) => m.type === "turn_hints")).toEqual([
      {
        type: "turn_hints",
        turnId: 1,
        difficulty: "base",
        hints: [
          { kind: "full", text: "I am working on a small app right now." },
          { kind: "starter", text: "Right now I'm working on…" },
        ],
      },
    ]);

    // Drill 1 -> Drill 2 generates hints for Drill 2
    session.handleClient({ type: "tts_done", turnId: 1 });
    session.handleFinal({ text: "I am building an app right now.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();

    expect(hintCalls).toHaveLength(2);
    expect(hintCalls[1]?.phase).toBe("drill");
    expect(hintCalls[1]?.drillPrompt).toBe((await repo.getHome()).recommendedUnit.drillSeeds[1]);

    // Skip to chat and speak with a major error to queue micro_drill
    session.handleClient({ type: "skip_to_chat" });
    session.handleClient({ type: "tts_done", turnId: 2 });
    session.handleFinal({ text: "I am practice pronunciation.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();

    // Turn 3 is still conversation (micro_drill is queued for next tutor reply)
    expect(hintCalls).toHaveLength(3);
    expect(hintCalls[2]?.phase).toBe("conversation");

    // Turn 4 enters micro_drill -> MUST NOT generate hints
    session.handleClient({ type: "tts_done", turnId: 3 });
    session.handleFinal({ text: "Yes, every evening.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();

    expect(session.currentPhase).toBe("micro_drill");
    expect(hintCalls).toHaveLength(3);
    expect(sent.filter((m) => m.type === "turn_hints" && m.turnId === 4)).toHaveLength(0);

    // Turn 5 passes micro_drill back to conversation -> generates conversation hints again
    session.handleClient({ type: "tts_done", turnId: 4 });
    session.handleFinal({ text: "I am practicing pronunciation.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();

    expect(session.currentPhase).toBe("conversation");
    expect(hintCalls).toHaveLength(4);
    expect(hintCalls[3]?.phase).toBe("conversation");
  });

  it("holds B1 stretch escalation on hint-assisted drill turns while still advancing drills normally", async () => {
    const sent: ServerMessage[] = [];
    let call = 0;
    const tutor: Tutor = {
      reply: async (_history, onText) => {
        call += 1;
        const text = call === 1 ? "Welcome! Drill 1." : "[PASS] Nice job! Next prompt.";
        onText(text);
        return { text, refused: false };
      },
    };
    const coach: Coach = { card: vi.fn(async () => fineCard()) };
    const repo = new InMemoryTutorRepository();

    const session = new Session({ send: (m) => sent.push(m), tutor, coach, repo });
    await session.startStructuredSession();

    // Drill 1 assisted with hint -> passes and advances, does NOT count toward B1 stretch
    session.handleClient({ type: "tts_done", turnId: 1 });
    session.handleClient({ type: "hint_used", turnId: 1 });
    session.handleFinal({ text: "I am building an app right now.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();
    expect(session.currentPhase).toBe("drill");
    expect(session.currentDifficulty).toBe("base");

    // Drill 2 unassisted (only 1 unassisted clean drill so far) -> stays base
    session.handleClient({ type: "tts_done", turnId: 2 });
    session.handleFinal({ text: "I usually read at night, but tonight I am coding.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();
    expect(session.currentPhase).toBe("drill");
    expect(session.currentDifficulty).toBe("base");

    // Drill 3 unassisted (2nd unassisted clean drill) -> escalates to stretched!
    session.handleClient({ type: "tts_done", turnId: 3 });
    session.handleFinal({ text: "I am finishing my project this week.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();
    expect(session.currentPhase).toBe("conversation");
    expect(session.currentDifficulty).toBe("stretched");
  });

  it("holds B1 stretch escalation on hint-assisted conversation turns while unassisted turns still escalate", async () => {
    const sent: ServerMessage[] = [];
    const tutor: Tutor = {
      reply: async (_history, onText) => {
        const text = "Tell me more about your week.";
        onText(text);
        return { text, refused: false };
      },
    };
    const coach: Coach = { card: vi.fn(async () => fineCard()) };
    const repo = new InMemoryTutorRepository();

    const session = new Session({ send: (m) => sent.push(m), tutor, coach, repo });
    await session.startStructuredSession();
    session.handleClient({ type: "skip_to_chat" });

    // Turn 1 assisted with hint -> naturalTurns increments, but does NOT escalate
    session.handleClient({ type: "tts_done", turnId: 1 });
    session.handleClient({ type: "hint_used", turnId: 1 });
    session.handleFinal({ text: "I am practicing English this evening.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();
    expect(session.currentDifficulty).toBe("base");

    // Turn 2 assisted with hint -> still base
    session.handleClient({ type: "tts_done", turnId: 2 });
    session.handleClient({ type: "hint_used", turnId: 2 });
    session.handleFinal({ text: "I am working on a mobile project.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();
    expect(session.currentDifficulty).toBe("base");

    // Two unassisted natural turns -> escalates to stretched
    session.handleClient({ type: "tts_done", turnId: 3 });
    session.handleFinal({ text: "I usually walk my dog in the morning.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();
    expect(session.currentDifficulty).toBe("base");

    session.handleClient({ type: "tts_done", turnId: 4 });
    session.handleFinal({ text: "Today I am testing my voice tutor app.", lowWords: [] });
    session.handleClient({ type: "send_now" });
    await flush();
    expect(session.currentDifficulty).toBe("stretched");

    // Recap counts naturalTurns for all 4 fine turns and passes hintsUsed = 2 (<= 4/2)
    const recap = await session.finishSession();
    expect(recap?.naturalTurns).toBe(4);
    expect(recap?.turnsCount).toBe(4);
  });

  it("ignores hint generator errors without breaking the call", async () => {
    const sent: ServerMessage[] = [];
    const errorSpy = vi.spyOn(console, "error").mockImplementation(() => {});
    const tutor: Tutor = {
      reply: async (_history, onText) => {
        onText("Welcome! Tell me what you are doing right now.");
        return { text: "Welcome! Tell me what you are doing right now.", refused: false };
      },
    };
    const coach: Coach = { card: vi.fn(async () => fineCard()) };
    const hints: HintGenerator = {
      hints: vi.fn(async () => {
        throw new Error("transient llm timeout");
      }),
    };
    const repo = new InMemoryTutorRepository();

    const session = new Session({ send: (m) => sent.push(m), tutor, coach, hints, repo });
    await session.startStructuredSession();
    await flush();

    expect(sent.some((m) => m.type === "error")).toBe(false);
    expect(sent.some((m) => m.type === "turn_hints")).toBe(false);
    expect(errorSpy).toHaveBeenCalled();
    errorSpy.mockRestore();
  });
});

describe("Summarizer mastery accounting with hintsUsed", () => {
  it("forces mastered_unit false in fallbackSummary when hintsUsed > turnsCount / 2", async () => {
    const repo = new InMemoryTutorRepository();
    const unit = (await repo.getHome()).recommendedUnit;
    const baseInput = {
      unit,
      transcript: [],
      cards: [fineCard(), fineCard(), fineCard(), fineCard()],
      drillsCompleted: 3,
      naturalTurns: 4,
      turnsCount: 4,
      reachedStretch: false,
      priorWeakPatterns: [],
    };

    // Sparing hint use (2 <= 4 / 2) still allows mastery
    expect(fallbackSummary({ ...baseInput, hintsUsed: 2 }).mastered_unit).toBe(true);
    // Heavy hint reliance (3 > 4 / 2) blocks mastery
    expect(fallbackSummary({ ...baseInput, hintsUsed: 3 }).mastered_unit).toBe(false);
  });

  it("passes hintsUsed to the LLM and deterministically overrides mastered_unit when hintsUsed > turnsCount / 2", async () => {
    const repo = new InMemoryTutorRepository();
    const unit = (await repo.getHome()).recommendedUnit;
    const seenUsers: string[] = [];
    const model: LanguageModel = {
      stream: vi.fn(),
      json: vi.fn(async ({ user }) => {
        seenUsers.push(user);
        return {
          summary: "Great practice today.",
          wins: ["Stayed engaged throughout the call."],
          focus_next: ["Practice speaking independently."],
          mastered_unit: true,
          observed_patterns: [],
          resolved_categories: [],
          next_task: { title: "Keep going", description: "Try 3 sentences." },
        };
      }) as LanguageModel["json"],
    };

    const summarizer = createSummarizer(model);
    const baseInput = {
      unit,
      transcript: [],
      cards: [fineCard(), fineCard(), fineCard(), fineCard()],
      drillsCompleted: 3,
      naturalTurns: 4,
      turnsCount: 4,
      reachedStretch: false,
      priorWeakPatterns: [],
    };

    const sparing = await summarizer.summarize({ ...baseInput, hintsUsed: 2 });
    expect(sparing.mastered_unit).toBe(true);
    expect(seenUsers[0]).toContain("hintsUsed=2");

    const heavy = await summarizer.summarize({ ...baseInput, hintsUsed: 3 });
    expect(heavy.mastered_unit).toBe(false);
    expect(seenUsers[1]).toContain("hintsUsed=3");
  });
});
