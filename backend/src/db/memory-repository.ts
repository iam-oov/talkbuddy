import { A2_TO_B1_CURRICULUM, type DailyScene } from "../curriculum/a2-to-b1";
import type { ChatMessage } from "../llm/language-model";
import {
  computeLearnerLevel,
  computeNextStreak,
  DEFAULT_LEARNER_ID,
  pickDeterministicSeed,
  selectRecommendedUnit,
  utcDayKey,
  type CompletedSessionResult,
  type CompleteSessionInput,
  type CurriculumUnitData,
  type ErrorPatternRecord,
  type HomeSnapshot,
  type StudySessionDetail,
  type StudySessionSummary,
  type TaskRecord,
  type TutorRepository,
  type UnitStatus,
  type UnitWithProgress,
} from "./repository";

interface StoredProgress {
  status: UnitStatus;
  attempts: number;
  masteredAt: string | null;
}

interface StoredSession extends StudySessionDetail {
  learnerId: string;
}

export class InMemoryTutorRepository implements TutorRepository {
  private readonly units: CurriculumUnitData[] = A2_TO_B1_CURRICULUM.map((unit) => ({
    ...unit,
    id: `unit-${unit.orderIndex}`,
  }));
  private readonly learners = new Map<
    string,
    { id: string; level: string; streakDays: number; lastSessionAt: Date | null }
  >();
  private readonly progress = new Map<string, StoredProgress>();
  private readonly patterns = new Map<string, ErrorPatternRecord & { learnerId: string }>();
  private readonly tasks: Array<TaskRecord & { learnerId: string }> = [];
  private readonly sessions = new Map<string, StoredSession>();
  private readonly sceneCache = new Map<string, DailyScene>();
  private seq = 1;

  async ensureSeeded(learnerId = DEFAULT_LEARNER_ID): Promise<void> {
    if (!this.learners.has(learnerId)) {
      this.learners.set(learnerId, { id: learnerId, level: "A2", streakDays: 0, lastSessionAt: null });
    }
  }

  async listUnits(learnerId = DEFAULT_LEARNER_ID): Promise<UnitWithProgress[]> {
    const dayKey = utcDayKey();
    const recentScenes = await this.listRecentScenes(learnerId, 8);
    return this.units.map((unit) => {
      const entry = this.progress.get(`${learnerId}:${unit.id}`);
      const cached = this.sceneCache.get(`${learnerId}:${unit.id}:${dayKey}`) ?? null;
      return {
        ...unit,
        status: entry?.status ?? "pending",
        attempts: entry?.attempts ?? 0,
        masteredAt: entry?.masteredAt ?? null,
        todayScene: cached ?? pickDeterministicSeed(unit, dayKey, recentScenes),
      };
    });
  }

  async getUnit(unitId: string, learnerId = DEFAULT_LEARNER_ID): Promise<UnitWithProgress | null> {
    const units = await this.listUnits(learnerId);
    return units.find((u) => u.id === unitId || u.slug === unitId) ?? null;
  }

  async getHome(learnerId = DEFAULT_LEARNER_ID): Promise<HomeSnapshot> {
    await this.ensureSeeded(learnerId);
    const learner = this.learners.get(learnerId)!;
    const units = await this.listUnits(learnerId);
    const patterns = [...this.patterns.values()]
      .filter((p) => p.learnerId === learnerId)
      .sort((a, b) => b.occurrences - a.occurrences);
    const activeTask =
      [...this.tasks].reverse().find((task) => task.learnerId === learnerId && task.status === "open") ?? null;
    const finishedSessions = [...this.sessions.values()]
      .filter((s) => s.learnerId === learnerId && s.endedAt !== null)
      .sort((a, b) => (b.endedAt ?? "").localeCompare(a.endedAt ?? ""));
    const lastSession = finishedSessions[0] ? stripTranscript(finishedSessions[0]) : null;

    return {
      learner: {
        id: learner.id,
        level: learner.level,
        streakDays: learner.streakDays,
        lastSessionAt: learner.lastSessionAt?.toISOString() ?? null,
      },
      progress: {
        mastered: units.filter((u) => u.status === "mastered").length,
        inProgress: units.filter((u) => u.status === "in_progress").length,
        total: units.length,
      },
      recommendedUnit: selectRecommendedUnit(units, patterns),
      activeTask: activeTask ? stripLearnerId(activeTask) : null,
      weakPatterns: patterns.filter((p) => p.occurrences > p.resolvedCount).slice(0, 4).map(stripPatternLearner),
      lastSession,
    };
  }

  async getSession(sessionId: string, learnerId = DEFAULT_LEARNER_ID): Promise<StudySessionDetail | null> {
    const row = this.sessions.get(sessionId);
    if (!row || row.learnerId !== learnerId) return null;
    const { learnerId: _, ...detail } = row;
    return detail;
  }

  async createSession(
    unitId: string,
    learnerId = DEFAULT_LEARNER_ID,
    scene: DailyScene | null = null,
  ): Promise<{ id: string }> {
    await this.ensureSeeded(learnerId);
    const unit = await this.getUnit(unitId, learnerId);
    const id = `session-${this.seq++}`;
    this.sessions.set(id, {
      id,
      learnerId,
      unitId: unit?.id ?? unitId,
      unitTitle: unit?.title ?? "Lesson",
      startedAt: new Date().toISOString(),
      endedAt: null,
      turnsCount: 0,
      naturalTurns: 0,
      drillsCompleted: 0,
      reachedStretch: false,
      recapSummary: null,
      wins: [],
      focusNext: [],
      scene,
      transcript: [],
    });
    return { id };
  }

  async completeSession(input: CompleteSessionInput): Promise<CompletedSessionResult> {
    await this.ensureSeeded(input.learnerId);
    const now = new Date();
    const learner = this.learners.get(input.learnerId)!;
    const progressKey = `${input.learnerId}:${input.unitId}`;
    const existing = this.progress.get(progressKey);
    const nextStatus: UnitStatus =
      input.masteredUnit || existing?.status === "mastered" ? "mastered" : "in_progress";

    this.progress.set(progressKey, {
      status: nextStatus,
      attempts: (existing?.attempts ?? 0) + 1,
      masteredAt: nextStatus === "mastered" ? (existing?.masteredAt ?? now.toISOString()) : null,
    });

    for (const obs of input.observedPatterns) {
      const key = `${input.learnerId}:${obs.category}`;
      const prev = this.patterns.get(key);
      this.patterns.set(key, {
        id: prev?.id ?? `pattern-${this.seq++}`,
        learnerId: input.learnerId,
        category: obs.category,
        label: obs.label,
        unitSlug: obs.unitSlug ?? prev?.unitSlug ?? null,
        occurrences: (prev?.occurrences ?? 0) + 1,
        resolvedCount: prev?.resolvedCount ?? 0,
        example: obs.example ?? prev?.example ?? null,
        lastSeenAt: now.toISOString(),
      });
    }

    for (const category of input.resolvedCategories) {
      const key = `${input.learnerId}:${category}`;
      const prev = this.patterns.get(key);
      if (prev) prev.resolvedCount += 1;
    }

    for (const task of this.tasks) {
      if (task.learnerId === input.learnerId && task.status === "open") {
        task.status = "done";
        task.completedAt = now.toISOString();
      }
    }

    let nextTask: TaskRecord | null = null;
    if (input.nextTask) {
      const created: TaskRecord & { learnerId: string } = {
        id: `task-${this.seq++}`,
        learnerId: input.learnerId,
        unitId: input.nextTask.unitId ?? input.unitId,
        title: input.nextTask.title,
        description: input.nextTask.description,
        status: "open",
        createdAt: now.toISOString(),
        completedAt: null,
      };
      this.tasks.push(created);
      nextTask = stripLearnerId(created);
    }

    const units = await this.listUnits(input.learnerId);
    const masteredCount = units.filter((u) => u.status === "mastered").length;
    learner.streakDays = computeNextStreak(learner.lastSessionAt, learner.streakDays, now);
    learner.lastSessionAt = now;
    learner.level = computeLearnerLevel(masteredCount, units.length);

    const existingSession = this.sessions.get(input.sessionId);
    const unit = await this.getUnit(input.unitId, input.learnerId);
    const updated: StoredSession = {
      id: input.sessionId,
      learnerId: input.learnerId,
      unitId: input.unitId,
      unitTitle: existingSession?.unitTitle ?? unit?.title ?? "Lesson",
      startedAt: existingSession?.startedAt ?? now.toISOString(),
      endedAt: now.toISOString(),
      turnsCount: input.turnsCount,
      naturalTurns: input.naturalTurns,
      drillsCompleted: input.drillsCompleted,
      reachedStretch: input.reachedStretch,
      recapSummary: input.recapSummary,
      wins: input.wins,
      focusNext: input.focusNext,
      scene: input.scene !== undefined ? input.scene : (existingSession?.scene ?? null),
      transcript: input.transcript as ChatMessage[],
    };
    this.sessions.set(input.sessionId, updated);

    return {
      session: stripTranscript(updated),
      unitStatus: nextStatus,
      nextTask,
    };
  }

  async getCachedScene(learnerId: string, unitId: string, dayKey: string): Promise<DailyScene | null> {
    return this.sceneCache.get(`${learnerId}:${unitId}:${dayKey}`) ?? null;
  }

  async saveCachedScene(learnerId: string, unitId: string, dayKey: string, scene: DailyScene): Promise<void> {
    this.sceneCache.set(`${learnerId}:${unitId}:${dayKey}`, scene);
  }

  async listRecentScenes(learnerId: string, limit = 8): Promise<DailyScene[]> {
    return [...this.sessions.values()]
      .filter((session) => session.learnerId === learnerId && session.scene !== null)
      .sort((a, b) => (b.endedAt ?? b.startedAt).localeCompare(a.endedAt ?? a.startedAt))
      .slice(0, limit)
      .map((session) => session.scene!);
  }
}

function stripTranscript(row: StoredSession): StudySessionSummary {
  const { transcript: _t, learnerId: _l, ...summary } = row;
  return summary;
}

function stripLearnerId(task: TaskRecord & { learnerId: string }): TaskRecord {
  const { learnerId: _, ...rest } = task;
  return rest;
}

function stripPatternLearner(pattern: ErrorPatternRecord & { learnerId: string }): ErrorPatternRecord {
  const { learnerId: _, ...rest } = pattern;
  return rest;
}
