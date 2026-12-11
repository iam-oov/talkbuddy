import type { DailyScene } from "./curriculum/a2-to-b1";
import {
  DEFAULT_LEARNER_ID,
  type CurriculumUnitData,
  type ErrorPatternRecord,
  type TaskRecord,
  type TutorRepository,
} from "./db/repository";
import type { HintGenerator } from "./hints";
import type { ChatMessage } from "./llm/language-model";
import { INTERRUPTED_MARK, REFUSAL_LINE, type TutorPromptContext } from "./prompts";
import type {
  Card,
  ClientMessage,
  DifficultyLevel,
  PhaseUpdate,
  ServerMessage,
  SessionPhase,
  SessionRecap,
} from "./protocol";
import { fallbackSummary, type SessionSummarizer } from "./summarizer";
import { SentenceBuffer } from "./tts/sentence-buffer";
import type { SpeechSynthesizer } from "./tts/synthesizer";
import { ControlTagStripper } from "./tutor-control";

export type { ChatMessage };

export interface LowWord {
  word: string;
  accuracy: number;
}
export interface SpeechSegment {
  text: string;
  lowWords: LowWord[];
}
export interface Tutor {
  reply(
    history: ChatMessage[],
    onText: (delta: string) => void,
    signal: AbortSignal,
    context?: TutorPromptContext,
  ): Promise<{ text: string; refused: boolean }>;
}
export interface Coach {
  card(input: {
    utterance: string;
    previousBotLine: string | null;
    lowWords: LowWord[];
    targetUnitTitle?: string;
    targetPatterns?: string[];
  }): Promise<Card>;
}

export const SEGMENT_SILENCE_MS = 800;
const DEFAULT_SILENCE_MS = 2000;
export const ECHO_GRACE_MS = SEGMENT_SILENCE_MS + 1200;
const DRILL_TOTAL = 3;
const MAX_DRILL_ATTEMPTS = 2;

interface BotTurn {
  turnId: number;
  text: string;
  abort: AbortController;
  entry: ChatMessage | null;
  expiry: ReturnType<typeof setTimeout> | null;
}

const words = (text: string) =>
  text
    .toLowerCase()
    .replace(/[^a-z0-9' ]+/g, " ")
    .split(/\s+/)
    .filter(Boolean);

const bigrams = (tokens: string[]) => tokens.slice(1).map((token, i) => `${tokens[i]} ${token}`);

export function isBargeIn(heard: string, botText: string): boolean {
  return words(heard).length >= 2 && !isEcho(heard, botText);
}

export function isEcho(heard: string, botText: string): boolean {
  const heardWords = words(heard);
  const botWords = words(botText);
  if (heardWords.length === 0) return true;
  if (heardWords.length === 1) return botWords.at(-1) === heardWords[0];
  const botPairs = new Set(bigrams(botWords));
  const heardPairs = bigrams(heardWords);
  const echoed = heardPairs.filter((pair) => botPairs.has(pair)).length;
  return echoed / heardPairs.length >= 0.5;
}

export class Session {
  private history: ChatMessage[] = [];
  private pending: SpeechSegment[] = [];
  private turnTimer: ReturnType<typeof setTimeout> | null = null;
  private silenceMs = DEFAULT_SILENCE_MS;
  private sendOnNextFinal = false;
  private turnId = 0;
  private bot: BotTurn | null = null;
  private interruptedBots = new Map<number, BotTurn>();
  private recentBot: { text: string; until: number } | null = null;
  private closed = false;

  private sessionRecordId: string | null = null;
  private unit: CurriculumUnitData | null = null;
  private scene: DailyScene | null = null;
  private activeTask: TaskRecord | null = null;
  private priorWeakPatterns: ErrorPatternRecord[] = [];
  private phase: SessionPhase = "conversation";
  private difficulty: DifficultyLevel = "base";
  private drillIndex = 0;
  private drillAttempts = 0;
  private drillsCompleted = 0;
  private cleanFirstTryDrills = 0;
  private consecutiveNaturalTurns = 0;
  private stretchFriction = 0;
  private reachedStretch = false;
  private learnerTurns = 0;
  private naturalTurns = 0;
  private cards: Card[] = [];
  private sessionPatternCounts = new Map<string, number>();
  private pendingMicroDrill: { issue: string; fix: string; why: string } | null = null;
  private hintedAssistantTurns = new Set<number>();
  private pendingHintForNextLearnerTurn = false;
  private assistedLearnerTurns = new Set<number>();
  private endingPromise: Promise<SessionRecap | null> | null = null;

  constructor(
    private deps: {
      send: (msg: ServerMessage) => void;
      sendAudio?: (turnId: number, pcm: Buffer) => void;
      tutor: Tutor;
      coach: Coach;
      summarizer?: SessionSummarizer;
      hints?: HintGenerator;
      repo?: TutorRepository;
      learnerId?: string;
      tts?: SpeechSynthesizer | null;
      onSessionCompleted?: (info: { learnerId: string; unitId: string; scene: DailyScene | null }) => void;
    },
  ) {}

  useAgents(agents: { tutor: Tutor; coach: Coach; summarizer?: SessionSummarizer; hints?: HintGenerator }): void {
    this.deps = { ...this.deps, ...agents };
  }

  useVoice(tts: SpeechSynthesizer | null): void {
    this.deps = { ...this.deps, tts };
  }

  handlePartial(text: string): void {
    if (!text.trim() || this.closed) return;
    if (this.bot && !this.tryInterrupt(text)) return;
    if (this.isLateEcho(text)) return;
    this.clearTurnTimer();
    this.deps.send({ type: "partial", text: this.pendingText(text) });
  }

  handleFinal(segment: SpeechSegment): void {
    if (!segment.text.trim() || this.closed) return;
    if (this.bot && !this.tryInterrupt(segment.text)) return;
    if (this.isLateEcho(segment.text)) return;
    this.pending.push(segment);
    this.deps.send({ type: "partial", text: this.pendingText() });
    if (this.sendOnNextFinal) {
      this.commit();
      return;
    }
    this.clearTurnTimer();
    this.turnTimer = setTimeout(() => this.commit(), Math.max(this.silenceMs - SEGMENT_SILENCE_MS, 300));
  }

  handleClient(msg: ClientMessage): void {
    switch (msg.type) {
      case "config":
        this.silenceMs = msg.silenceMs;
        break;
      case "send_now":
        if (this.pending.length > 0) this.commit();
        else this.sendOnNextFinal = true;
        break;
      case "tts_done":
        if (this.bot?.turnId === msg.turnId) this.endBotTurn();
        break;
      case "interrupted": {
        const bot = this.interruptedBots.get(msg.turnId);
        if (!bot) break;
        this.interruptedBots.delete(msg.turnId);
        this.setSpoken(bot, msg.spokenText);
        break;
      }
      case "start_session":
        void this.startStructuredSession(msg.unitId, msg.scene);
        break;
      case "skip_to_chat":
        this.skipToConversation();
        break;
      case "hint_used":
        this.recordHintUsed(msg.turnId);
        break;
      case "end_session":
        void this.finishSession();
        break;
    }
  }

  close(): void {
    if (this.closed) return;
    this.closed = true;
    this.clearTurnTimer();
    if (this.bot) {
      this.bot.abort.abort();
      this.endBotTurn();
    }
    if (!this.endingPromise && this.sessionRecordId && this.learnerTurns >= 2) {
      void this.persistRecap();
    }
  }

  get transcript(): readonly ChatMessage[] {
    return this.history;
  }

  get currentPhase(): SessionPhase {
    return this.phase;
  }

  get currentDifficulty(): DifficultyLevel {
    return this.difficulty;
  }

  async startStructuredSession(requestedUnitId?: string, requestedScene?: DailyScene): Promise<void> {
    if (!this.deps.repo || this.closed) return;
    const learnerId = this.deps.learnerId ?? DEFAULT_LEARNER_ID;
    const home = await this.deps.repo.getHome(learnerId);
    const chosen = (requestedUnitId ? await this.deps.repo.getUnit(requestedUnitId, learnerId) : null) ?? home.recommendedUnit;
    const scene = requestedScene ?? chosen.todayScene ?? chosen.sceneSeeds[0] ?? null;
    const created = await this.deps.repo.createSession(chosen.id, learnerId, scene);
    if (this.closed) return;

    this.sessionRecordId = created.id;
    this.unit = chosen;
    this.scene = scene;
    this.activeTask = home.activeTask;
    this.priorWeakPatterns = home.weakPatterns;
    this.phase = "lesson";
    this.difficulty = "base";
    this.drillIndex = 0;
    this.drillAttempts = 0;
    this.drillsCompleted = 0;
    this.cleanFirstTryDrills = 0;
    this.consecutiveNaturalTurns = 0;
    this.stretchFriction = 0;
    this.reachedStretch = false;
    this.pendingMicroDrill = null;
    this.hintedAssistantTurns.clear();
    this.pendingHintForNextLearnerTurn = false;
    this.assistedLearnerTurns.clear();

    this.emitPhaseUpdate();

    const openingTurnId = ++this.turnId;
    await this.runTutor(openingTurnId, {
      syntheticUserPrompt: "Begin today's lesson now and present Drill 1.",
    });

    if (!this.closed && this.phase === "lesson") {
      this.phase = "drill";
      this.drillIndex = 1;
      this.drillAttempts = 0;
      this.emitPhaseUpdate("prompt");
    }
  }

  skipToConversation(): void {
    if (!this.unit || this.closed) return;
    this.phase = "conversation";
    this.drillAttempts = 0;
    this.pendingMicroDrill = null;
    this.pendingHintForNextLearnerTurn = false;
    this.emitPhaseUpdate();
  }

  async finishSession(): Promise<SessionRecap | null> {
    if (this.endingPromise) return this.endingPromise;
    this.clearTurnTimer();
    if (this.bot) {
      this.bot.abort.abort();
      this.endBotTurn();
    }
    this.endingPromise = this.persistRecap();
    const recap = await this.endingPromise;
    if (recap && !this.closed) {
      this.deps.send({ type: "session_recap", recap });
    }
    return recap;
  }

  private async persistRecap(): Promise<SessionRecap | null> {
    if (!this.deps.repo || !this.unit || !this.sessionRecordId || this.learnerTurns < 2) {
      return null;
    }
    const learnerId = this.deps.learnerId ?? DEFAULT_LEARNER_ID;
    const summarizeInput = {
      unit: this.unit,
      transcript: [...this.history],
      cards: [...this.cards],
      drillsCompleted: this.drillsCompleted,
      naturalTurns: this.naturalTurns,
      turnsCount: this.learnerTurns,
      reachedStretch: this.reachedStretch,
      priorWeakPatterns: this.priorWeakPatterns,
      scene: this.scene,
      hintsUsed: this.assistedLearnerTurns.size,
    };

    let output = fallbackSummary(summarizeInput);
    if (this.deps.summarizer) {
      try {
        output = await this.deps.summarizer.summarize(summarizeInput);
      } catch (error) {
        console.error(`[summarizer] fallback used: ${describe(error)}`);
      }
    }

    const completed = await this.deps.repo.completeSession({
      sessionId: this.sessionRecordId,
      learnerId,
      unitId: this.unit.id,
      turnsCount: this.learnerTurns,
      naturalTurns: this.naturalTurns,
      drillsCompleted: this.drillsCompleted,
      reachedStretch: this.reachedStretch,
      recapSummary: output.summary,
      wins: output.wins,
      focusNext: output.focus_next,
      transcript: [...this.history],
      scene: this.scene,
      masteredUnit: output.mastered_unit,
      observedPatterns: output.observed_patterns.map((p) => ({
        category: p.category,
        label: p.label,
        unitSlug: p.unit_slug ?? this.unit?.slug ?? null,
        example: p.example,
      })),
      resolvedCategories: output.resolved_categories,
      nextTask: output.next_task,
    });

    this.deps.onSessionCompleted?.({ learnerId, unitId: this.unit.id, scene: this.scene });

    return {
      sessionId: completed.session.id,
      unitId: completed.session.unitId,
      unitTitle: completed.session.unitTitle,
      summary: output.summary,
      wins: output.wins,
      focusNext: output.focus_next,
      unitStatus: completed.unitStatus,
      drillsCompleted: this.drillsCompleted,
      turnsCount: this.learnerTurns,
      naturalTurns: this.naturalTurns,
      reachedStretch: this.reachedStretch,
      nextTask: completed.nextTask
        ? { title: completed.nextTask.title, description: completed.nextTask.description }
        : null,
      scene: this.scene,
    };
  }

  private emitPhaseUpdate(drillStatus?: "prompt" | "retry" | "passed"): void {
    if (!this.unit) return;
    const currentSeed =
      this.phase === "drill" && this.drillIndex >= 1
        ? this.unit.drillSeeds[this.drillIndex - 1]
        : undefined;

    const state: PhaseUpdate = {
      phase: this.phase,
      difficulty: this.difficulty,
      unitId: this.unit.id,
      unitTitle: this.unit.title,
      cefrBand: this.unit.cefrBand,
      structures: this.unit.structures,
      ...(this.phase === "drill" || this.phase === "lesson"
        ? { drillIndex: this.drillIndex, drillTotal: DRILL_TOTAL }
        : {}),
      ...(currentSeed ? { drillPrompt: currentSeed } : {}),
      ...(drillStatus ? { drillStatus } : {}),
      ...(this.phase === "conversation" ? { mission: this.unit.summary } : {}),
      ...(this.difficulty === "stretched"
        ? {
            stretchHint: this.unit.b1Stretch.upgrades[0] ?? this.unit.b1Stretch.stretchPrompt,
            stretchConnectors: this.unit.b1Stretch.connectors,
          }
        : {}),
      ...(this.phase === "micro_drill" && this.pendingMicroDrill ? { microDrillTip: this.pendingMicroDrill } : {}),
      ...(this.scene ? { scene: this.scene } : {}),
    };
    this.deps.send({ type: "phase_update", state });
  }

  private buildPromptContext(): TutorPromptContext | undefined {
    if (!this.unit) return undefined;
    return {
      unit: this.unit,
      phase: this.phase,
      difficulty: this.difficulty,
      drillIndex: this.drillIndex,
      drillTotal: DRILL_TOTAL,
      drillAttempts: this.drillAttempts,
      activeTask: this.activeTask,
      weakPatterns: this.priorWeakPatterns,
      pendingMicroDrill: this.pendingMicroDrill,
      scene: this.scene,
    };
  }

  private pendingText(extra = ""): string {
    return [...this.pending.map((segment) => segment.text), extra].filter(Boolean).join(" ");
  }

  private clearTurnTimer(): void {
    if (this.turnTimer) clearTimeout(this.turnTimer);
    this.turnTimer = null;
  }

  private endBotTurn(): void {
    if (!this.bot) return;
    if (this.bot.expiry) clearTimeout(this.bot.expiry);
    this.recentBot = { text: this.bot.text, until: Date.now() + ECHO_GRACE_MS };
    this.bot = null;
  }

  private isLateEcho(heard: string): boolean {
    return !this.bot && this.recentBot !== null && Date.now() < this.recentBot.until && isEcho(heard, this.recentBot.text);
  }

  private tryInterrupt(heard: string): boolean {
    const bot = this.bot;
    if (!bot) return true;
    if (!isBargeIn(heard, bot.text)) return false;
    bot.abort.abort();
    this.deps.send({ type: "interrupt", turnId: bot.turnId });
    this.setSpoken(bot, bot.text);
    this.interruptedBots.set(bot.turnId, bot);
    this.endBotTurn();
    return true;
  }

  private setSpoken(bot: BotTurn, spokenText: string): void {
    const spoken = spokenText.trim();
    if (!spoken) {
      if (bot.entry) this.history = this.history.filter((entry) => entry !== bot.entry);
      bot.entry = null;
      return;
    }
    const content = `${spoken} ${INTERRUPTED_MARK}`;
    if (bot.entry) bot.entry.content = content;
    else {
      bot.entry = { role: "assistant", content };
      this.history.push(bot.entry);
    }
  }

  private commit(): void {
    this.clearTurnTimer();
    this.sendOnNextFinal = false;
    if (this.pending.length === 0) return;
    const segments = this.pending;
    this.pending = [];
    const utterance = segments.map((segment) => segment.text).join(" ");
    const lowWords = segments.flatMap((segment) => segment.lowWords);
    const previousBotLine = this.history.findLast((entry) => entry.role === "assistant")?.content ?? null;
    const turnId = ++this.turnId;

    if (this.pendingHintForNextLearnerTurn) {
      this.assistedLearnerTurns.add(turnId);
      this.pendingHintForNextLearnerTurn = false;
    }

    this.learnerTurns += 1;
    this.history.push({ role: "user", content: utterance });
    this.deps.send({ type: "user_turn", turnId, text: utterance });

    void this.runTutor(turnId);
    void this.runCoach(turnId, {
      utterance,
      previousBotLine,
      lowWords,
      targetUnitTitle: this.unit?.title,
      targetPatterns: this.unit?.structures.map((s) => s.pattern),
    });
  }

  private async runTutor(turnId: number, options?: { syntheticUserPrompt?: string }): Promise<void> {
    const bot: BotTurn = { turnId, text: "", abort: new AbortController(), entry: null, expiry: null };
    this.bot = bot;
    const startedAt = Date.now();
    const tts = this.deps.tts ?? null;
    const sentences = tts ? new SentenceBuffer() : null;
    const phaseAtStart = this.phase;
    const hadPendingMicroDrill = phaseAtStart === "conversation" && this.pendingMicroDrill !== null;
    const usesControlTag = this.unit !== null && (phaseAtStart === "drill" || phaseAtStart === "micro_drill");
    const stripper = new ControlTagStripper(usesControlTag);
    let ttsStarted = false;
    let ttsFailed = false;
    let ttsChain: Promise<void> = Promise.resolve();

    const enqueueSentence = (sentence: string) => {
      if (!tts) return;
      ttsChain = ttsChain.then(async () => {
        if (bot.abort.signal.aborted || ttsFailed) return;
        if (!ttsStarted) {
          ttsStarted = true;
          this.deps.send({ type: "tts_start", turnId, sampleRate: tts.sampleRate });
        }
        this.deps.send({ type: "tts_sentence", turnId, text: sentence });
        try {
          await tts.synthesize({
            text: sentence,
            signal: bot.abort.signal,
            onAudio: (chunk) => {
              if (!bot.abort.signal.aborted) this.deps.sendAudio?.(turnId, chunk);
            },
          });
        } catch (error) {
          if (bot.abort.signal.aborted) return;
          ttsFailed = true;
          this.deps.send({ type: "error", message: `Voice: ${describe(error)}` });
        }
      });
    };

    const emitText = (delta: string) => {
      if (!delta || bot.abort.signal.aborted) return;
      if (!bot.text) this.deps.send({ type: "latency", turnId, firstTextMs: Date.now() - startedAt });
      bot.text += delta;
      this.deps.send({ type: "reply_delta", turnId, text: delta });
      if (sentences) {
        for (const sentence of sentences.add(delta)) enqueueSentence(sentence);
      }
    };

    const say = (rawDelta: string) => {
      if (bot.abort.signal.aborted) return;
      emitText(stripper.push(rawDelta));
    };

    const messages: ChatMessage[] = options?.syntheticUserPrompt
      ? [...this.history, { role: "user", content: options.syntheticUserPrompt }]
      : [...this.history];

    try {
      const result = await this.deps.tutor.reply(messages, say, bot.abort.signal, this.buildPromptContext());
      if (bot.abort.signal.aborted) return;
      emitText(stripper.flush());
      if (result.refused) emitText(bot.text ? ` ${REFUSAL_LINE}` : REFUSAL_LINE);
      bot.entry = { role: "assistant", content: bot.text };
      this.history.push(bot.entry);
      this.deps.send({ type: "reply_done", turnId });

      this.applyPhaseTransition(phaseAtStart, stripper.result, hadPendingMicroDrill, turnId);
      void this.generateTurnHints(turnId, phaseAtStart, bot.text, bot.abort.signal);

      if (sentences) {
        const tail = sentences.flush();
        if (tail) enqueueSentence(tail);
        await ttsChain;
        if (bot.abort.signal.aborted) return;
        if (ttsStarted) {
          this.deps.send({ type: "tts_end", turnId });
        } else if (this.bot === bot) {
          this.endBotTurn();
          return;
        }
      }

      const speakingMs = (bot.text.length / 10) * 1000 + 3000;
      bot.expiry = setTimeout(() => {
        if (this.bot === bot) this.endBotTurn();
      }, speakingMs);
    } catch (error) {
      if (bot.abort.signal.aborted) return;
      if (this.bot === bot) this.endBotTurn();
      this.deps.send({ type: "error", message: `Tutor: ${describe(error)}` });
    }
  }

  private recordHintUsed(turnId: number): void {
    if (this.closed || turnId !== this.turnId || this.hintedAssistantTurns.has(turnId)) return;
    this.hintedAssistantTurns.add(turnId);
    this.pendingHintForNextLearnerTurn = true;
  }

  private async generateTurnHints(
    turnId: number,
    phaseAtStart: SessionPhase,
    tutorLine: string,
    signal: AbortSignal,
  ): Promise<void> {
    if (!this.deps.hints || !this.unit || this.closed || signal.aborted || !tutorLine.trim()) return;
    const isOpeningLesson = phaseAtStart === "lesson" && this.phase === "lesson";
    const targetPhase: SessionPhase = isOpeningLesson ? "drill" : this.phase;
    if (targetPhase !== "drill" && targetPhase !== "conversation") return;

    const difficulty = this.difficulty;
    const drillPrompt =
      targetPhase === "drill"
        ? isOpeningLesson
          ? this.unit.drillSeeds[0]
          : this.unit.drillSeeds[this.drillIndex - 1]
        : undefined;

    try {
      const hints = await this.deps.hints.hints({
        tutorLine,
        phase: targetPhase,
        difficulty,
        unit: this.unit,
        drillPrompt,
        signal,
      });
      if (signal.aborted || this.closed || this.turnId !== turnId || hints.length === 0) return;
      this.deps.send({ type: "turn_hints", turnId, difficulty, hints });
    } catch (error) {
      if (signal.aborted) return;
      console.error(`[hints] turn ${turnId}: ${describe(error)}`);
    }
  }

  private applyPhaseTransition(
    phaseAtStart: SessionPhase,
    verdict: "pass" | "retry" | null,
    hadPendingMicroDrill: boolean,
    turnId: number,
  ): void {
    if (!this.unit) return;

    if (phaseAtStart === "drill") {
      if (verdict === "retry") {
        this.drillAttempts += 1;
        this.cleanFirstTryDrills = 0;
        if (this.difficulty === "stretched" && this.drillAttempts >= MAX_DRILL_ATTEMPTS) {
          this.difficulty = "base";
        }
        if (this.drillAttempts >= MAX_DRILL_ATTEMPTS) {
          this.drillAttempts = 0;
          this.advanceAfterDrill();
        } else {
          this.emitPhaseUpdate("retry");
        }
        return;
      }

      this.drillsCompleted += 1;
      const assisted = this.assistedLearnerTurns.has(turnId);
      if (this.drillAttempts === 0 && !assisted) {
        this.cleanFirstTryDrills += 1;
        if (this.cleanFirstTryDrills >= 2 && this.difficulty === "base") {
          this.difficulty = "stretched";
          this.reachedStretch = true;
        }
      }
      this.drillAttempts = 0;
      this.advanceAfterDrill();
      return;
    }

    if (phaseAtStart === "micro_drill") {
      if (verdict === "retry" && this.drillAttempts + 1 < MAX_DRILL_ATTEMPTS) {
        this.drillAttempts += 1;
        this.emitPhaseUpdate("retry");
        return;
      }
      this.pendingMicroDrill = null;
      this.drillAttempts = 0;
      this.phase = "conversation";
      this.emitPhaseUpdate();
      return;
    }

    if (phaseAtStart === "conversation" && hadPendingMicroDrill && this.pendingMicroDrill) {
      this.phase = "micro_drill";
      this.drillAttempts = 0;
      this.emitPhaseUpdate("prompt");
    }
  }

  private advanceAfterDrill(): void {
    if (this.drillIndex < DRILL_TOTAL) {
      this.drillIndex += 1;
      this.emitPhaseUpdate("prompt");
    } else {
      this.phase = "conversation";
      this.emitPhaseUpdate();
    }
  }

  private async runCoach(turnId: number, input: Parameters<Coach["card"]>[0]): Promise<void> {
    try {
      const card = await this.deps.coach.card(input);
      if (this.closed) return;
      this.cards.push(card);
      this.deps.send({ type: "card", turnId, card });
      this.applyCoachSignals(card, input.utterance, turnId);
    } catch (error) {
      console.error(`[coach] turn ${turnId}: ${describe(error)}`);
    }
  }

  private applyCoachSignals(card: Card, utterance: string, turnId: number): void {
    if (!this.unit) return;

    if (card.was_fine) {
      this.naturalTurns += 1;
      if (this.phase === "conversation" && !this.assistedLearnerTurns.has(turnId)) {
        this.consecutiveNaturalTurns += 1;
        this.stretchFriction = 0;
        if (this.consecutiveNaturalTurns >= 2 && this.difficulty === "base") {
          this.difficulty = "stretched";
          this.reachedStretch = true;
          this.emitPhaseUpdate();
        }
      }
      return;
    }

    this.consecutiveNaturalTurns = 0;
    const category = card.pattern_category;
    const seenCount = category ? (this.sessionPatternCounts.get(category) ?? 0) + 1 : 1;
    if (category) this.sessionPatternCounts.set(category, seenCount);

    if (this.phase === "conversation") {
      const isMajorOrRepeated = card.severity === "major" || seenCount >= 2;
      if (isMajorOrRepeated) {
        const firstNote = card.structure_notes[0];
        this.pendingMicroDrill = firstNote ?? {
          issue: utterance,
          fix: card.natural_version,
          why: card.pattern_label ?? "Key structure",
        };
        if (this.difficulty === "stretched") {
          this.stretchFriction += 1;
          if (this.stretchFriction >= 2) {
            this.difficulty = "base";
            this.stretchFriction = 0;
            this.emitPhaseUpdate();
          }
        }
      }
    }
  }
}

function describe(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}
