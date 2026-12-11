import { Prisma, PrismaClient } from "@prisma/client";
import {
  A2_TO_B1_CURRICULUM,
  type B1StretchGuide,
  type DailyScene,
  type GrammarStructure,
} from "../curriculum/a2-to-b1";
import type { ChatMessage } from "../llm/language-model";
import {
  computeLearnerLevel,
  computeNextStreak,
  DEFAULT_LEARNER_ID,
  parseDailyScene,
  pickDeterministicSeed,
  selectRecommendedUnit,
  utcDayKey,
  type CompletedSessionResult,
  type CompleteSessionInput,
  type ErrorPatternRecord,
  type HomeSnapshot,
  type StudySessionDetail,
  type StudySessionSummary,
  type TaskRecord,
  type TutorRepository,
  type UnitStatus,
  type UnitWithProgress,
} from "./repository";

export class PrismaTutorRepository implements TutorRepository {
  constructor(private readonly prisma: PrismaClient) {}

  async ensureSeeded(learnerId = DEFAULT_LEARNER_ID): Promise<void> {
    await this.prisma.learner.upsert({
      where: { id: learnerId },
      update: {},
      create: { id: learnerId, level: "A2", streakDays: 0 },
    });

    for (const unit of A2_TO_B1_CURRICULUM) {
      await this.prisma.curriculumUnit.upsert({
        where: { slug: unit.slug },
        update: {
          orderIndex: unit.orderIndex,
          title: unit.title,
          cefrBand: unit.cefrBand,
          summary: unit.summary,
          structures: unit.structures as unknown as Prisma.InputJsonValue,
          drillSeeds: unit.drillSeeds as unknown as Prisma.InputJsonValue,
          sceneSeeds: unit.sceneSeeds as unknown as Prisma.InputJsonValue,
          b1Stretch: unit.b1Stretch as unknown as Prisma.InputJsonValue,
        },
        create: {
          slug: unit.slug,
          orderIndex: unit.orderIndex,
          title: unit.title,
          cefrBand: unit.cefrBand,
          summary: unit.summary,
          structures: unit.structures as unknown as Prisma.InputJsonValue,
          drillSeeds: unit.drillSeeds as unknown as Prisma.InputJsonValue,
          sceneSeeds: unit.sceneSeeds as unknown as Prisma.InputJsonValue,
          b1Stretch: unit.b1Stretch as unknown as Prisma.InputJsonValue,
        },
      });
    }
  }

  async listUnits(learnerId = DEFAULT_LEARNER_ID): Promise<UnitWithProgress[]> {
    const dayKey = utcDayKey();
    const [units, cachedRows, recentScenes] = await Promise.all([
      this.prisma.curriculumUnit.findMany({
        orderBy: { orderIndex: "asc" },
        include: {
          progress: {
            where: { learnerId },
            take: 1,
          },
        },
      }),
      this.prisma.dailySceneCache.findMany({
        where: { learnerId, dayKey },
      }),
      this.listRecentScenes(learnerId, 8),
    ]);
    const cachedByUnit = new Map<string, DailyScene>();
    for (const row of cachedRows) {
      const parsed = parseDailyScene(row.scene);
      if (parsed) cachedByUnit.set(row.unitId, parsed);
    }
    return units.map((unit) =>
      toUnitWithProgress(unit, unit.progress[0] ?? null, cachedByUnit.get(unit.id) ?? null, dayKey, recentScenes),
    );
  }

  async getUnit(unitId: string, learnerId = DEFAULT_LEARNER_ID): Promise<UnitWithProgress | null> {
    const unit = await this.prisma.curriculumUnit.findFirst({
      where: { OR: [{ id: unitId }, { slug: unitId }] },
      include: {
        progress: {
          where: { learnerId },
          take: 1,
        },
      },
    });
    if (!unit) return null;
    const dayKey = utcDayKey();
    const [cached, recentScenes] = await Promise.all([
      this.getCachedScene(learnerId, unit.id, dayKey),
      this.listRecentScenes(learnerId, 8),
    ]);
    return toUnitWithProgress(unit, unit.progress[0] ?? null, cached, dayKey, recentScenes);
  }

  async getHome(learnerId = DEFAULT_LEARNER_ID): Promise<HomeSnapshot> {
    await this.ensureSeeded(learnerId);

    const [learner, units, patterns, activeTask, lastSession] = await Promise.all([
      this.prisma.learner.findUniqueOrThrow({ where: { id: learnerId } }),
      this.listUnits(learnerId),
      this.prisma.errorPattern.findMany({
        where: { learnerId },
        orderBy: [{ occurrences: "desc" }, { lastSeenAt: "desc" }],
        take: 6,
      }),
      this.prisma.task.findFirst({
        where: { learnerId, status: "open" },
        orderBy: { createdAt: "desc" },
      }),
      this.prisma.studySession.findFirst({
        where: { learnerId, endedAt: { not: null } },
        orderBy: { endedAt: "desc" },
        include: { unit: true },
      }),
    ]);

    const weakPatterns = patterns.map(toErrorPatternRecord);
    const mastered = units.filter((u) => u.status === "mastered").length;
    const inProgress = units.filter((u) => u.status === "in_progress").length;

    return {
      learner: {
        id: learner.id,
        level: learner.level,
        streakDays: learner.streakDays,
        lastSessionAt: learner.lastSessionAt?.toISOString() ?? null,
      },
      progress: {
        mastered,
        inProgress,
        total: units.length,
      },
      recommendedUnit: selectRecommendedUnit(units, weakPatterns),
      activeTask: activeTask ? toTaskRecord(activeTask) : null,
      weakPatterns: weakPatterns.filter((p) => p.occurrences > p.resolvedCount).slice(0, 4),
      lastSession: lastSession ? toSessionSummary(lastSession, lastSession.unit.title) : null,
    };
  }

  async getSession(sessionId: string, learnerId = DEFAULT_LEARNER_ID): Promise<StudySessionDetail | null> {
    const row = await this.prisma.studySession.findFirst({
      where: { id: sessionId, learnerId },
      include: { unit: true },
    });
    if (!row) return null;
    return {
      ...toSessionSummary(row, row.unit.title),
      transcript: asChatMessages(row.transcript),
    };
  }

  async createSession(
    unitId: string,
    learnerId = DEFAULT_LEARNER_ID,
    scene: DailyScene | null = null,
  ): Promise<{ id: string }> {
    const row = await this.prisma.studySession.create({
      data: {
        learnerId,
        unitId,
        ...(scene ? { scene: scene as unknown as Prisma.InputJsonValue } : {}),
      },
      select: { id: true },
    });
    return row;
  }

  async completeSession(input: CompleteSessionInput): Promise<CompletedSessionResult> {
    const now = new Date();

    return this.prisma.$transaction(async (tx) => {
      const learner = await tx.learner.findUniqueOrThrow({ where: { id: input.learnerId } });
      const existingProgress = await tx.unitProgress.findUnique({
        where: { learnerId_unitId: { learnerId: input.learnerId, unitId: input.unitId } },
      });

      const nextStatus: UnitStatus =
        input.masteredUnit || existingProgress?.status === "mastered" ? "mastered" : "in_progress";

      await tx.unitProgress.upsert({
        where: { learnerId_unitId: { learnerId: input.learnerId, unitId: input.unitId } },
        update: {
          status: nextStatus,
          attempts: { increment: 1 },
          masteredAt: nextStatus === "mastered" ? (existingProgress?.masteredAt ?? now) : null,
        },
        create: {
          learnerId: input.learnerId,
          unitId: input.unitId,
          status: nextStatus,
          attempts: 1,
          masteredAt: nextStatus === "mastered" ? now : null,
        },
      });

      for (const pattern of input.observedPatterns) {
        await tx.errorPattern.upsert({
          where: { learnerId_category: { learnerId: input.learnerId, category: pattern.category } },
          update: {
            label: pattern.label,
            unitSlug: pattern.unitSlug ?? undefined,
            occurrences: { increment: 1 },
            example: pattern.example ?? undefined,
            lastSeenAt: now,
          },
          create: {
            learnerId: input.learnerId,
            category: pattern.category,
            label: pattern.label,
            unitSlug: pattern.unitSlug ?? null,
            occurrences: 1,
            example: pattern.example ?? null,
            lastSeenAt: now,
          },
        });
      }

      for (const category of input.resolvedCategories) {
        await tx.errorPattern.updateMany({
          where: { learnerId: input.learnerId, category },
          data: { resolvedCount: { increment: 1 } },
        });
      }

      await tx.task.updateMany({
        where: { learnerId: input.learnerId, status: "open" },
        data: { status: "done", completedAt: now },
      });

      let nextTask: TaskRecord | null = null;
      if (input.nextTask) {
        const createdTask = await tx.task.create({
          data: {
            learnerId: input.learnerId,
            unitId: input.nextTask.unitId ?? input.unitId,
            title: input.nextTask.title,
            description: input.nextTask.description,
            status: "open",
          },
        });
        nextTask = toTaskRecord(createdTask);
      }

      const [totalUnits, masteredUnits] = await Promise.all([
        tx.curriculumUnit.count(),
        tx.unitProgress.count({ where: { learnerId: input.learnerId, status: "mastered" } }),
      ]);

      await tx.learner.update({
        where: { id: input.learnerId },
        data: {
          streakDays: computeNextStreak(learner.lastSessionAt, learner.streakDays, now),
          lastSessionAt: now,
          level: computeLearnerLevel(masteredUnits, totalUnits),
        },
      });

      const updatedSession = await tx.studySession.update({
        where: { id: input.sessionId },
        data: {
          endedAt: now,
          turnsCount: input.turnsCount,
          naturalTurns: input.naturalTurns,
          drillsCompleted: input.drillsCompleted,
          reachedStretch: input.reachedStretch,
          recapSummary: input.recapSummary,
          wins: input.wins as unknown as Prisma.InputJsonValue,
          focusNext: input.focusNext as unknown as Prisma.InputJsonValue,
          transcript: input.transcript as unknown as Prisma.InputJsonValue,
          ...(input.scene !== undefined
            ? {
                scene:
                  input.scene === null
                    ? Prisma.DbNull
                    : (input.scene as unknown as Prisma.InputJsonValue),
              }
            : {}),
        },
        include: { unit: true },
      });

      return {
        session: toSessionSummary(updatedSession, updatedSession.unit.title),
        unitStatus: nextStatus,
        nextTask,
      };
    });
  }

  async getCachedScene(learnerId: string, unitId: string, dayKey: string): Promise<DailyScene | null> {
    const row = await this.prisma.dailySceneCache.findUnique({
      where: { learnerId_unitId_dayKey: { learnerId, unitId, dayKey } },
    });
    return row ? parseDailyScene(row.scene) : null;
  }

  async saveCachedScene(learnerId: string, unitId: string, dayKey: string, scene: DailyScene): Promise<void> {
    await this.prisma.dailySceneCache.upsert({
      where: { learnerId_unitId_dayKey: { learnerId, unitId, dayKey } },
      update: { scene: scene as unknown as Prisma.InputJsonValue },
      create: {
        learnerId,
        unitId,
        dayKey,
        scene: scene as unknown as Prisma.InputJsonValue,
      },
    });
  }

  async listRecentScenes(learnerId: string, limit = 8): Promise<DailyScene[]> {
    const rows = await this.prisma.studySession.findMany({
      where: { learnerId },
      orderBy: [{ endedAt: "desc" }, { startedAt: "desc" }],
      take: Math.max(limit * 3, 24),
      select: { scene: true },
    });
    const scenes: DailyScene[] = [];
    for (const row of rows) {
      const parsed = parseDailyScene(row.scene);
      if (parsed) {
        scenes.push(parsed);
        if (scenes.length >= limit) break;
      }
    }
    return scenes;
  }
}

function toUnitWithProgress(
  unit: {
    id: string;
    slug: string;
    orderIndex: number;
    title: string;
    cefrBand: string;
    summary: string;
    structures: Prisma.JsonValue;
    drillSeeds: Prisma.JsonValue;
    sceneSeeds: Prisma.JsonValue;
    b1Stretch: Prisma.JsonValue;
  },
  progress: { status: string; attempts: number; masteredAt: Date | null } | null,
  cachedScene: DailyScene | null,
  dayKey: string,
  recentScenes: DailyScene[],
): UnitWithProgress {
  const status: UnitStatus =
    progress?.status === "mastered" || progress?.status === "in_progress" ? progress.status : "pending";
  const parsedSeeds = Array.isArray(unit.sceneSeeds)
    ? unit.sceneSeeds.map(parseDailyScene).filter((scene): scene is DailyScene => scene !== null)
    : [];
  const sceneSeeds =
    parsedSeeds.length > 0
      ? parsedSeeds
      : (A2_TO_B1_CURRICULUM.find((seed) => seed.slug === unit.slug)?.sceneSeeds ?? []);
  return {
    id: unit.id,
    slug: unit.slug,
    orderIndex: unit.orderIndex,
    title: unit.title,
    cefrBand: unit.cefrBand,
    summary: unit.summary,
    structures: unit.structures as unknown as GrammarStructure[],
    drillSeeds: unit.drillSeeds as unknown as string[],
    sceneSeeds,
    b1Stretch: unit.b1Stretch as unknown as B1StretchGuide,
    status,
    attempts: progress?.attempts ?? 0,
    masteredAt: progress?.masteredAt?.toISOString() ?? null,
    todayScene:
      cachedScene ??
      pickDeterministicSeed(
        { slug: unit.slug, title: unit.title, orderIndex: unit.orderIndex, sceneSeeds },
        dayKey,
        recentScenes,
      ),
  };
}

function toErrorPatternRecord(row: {
  id: string;
  category: string;
  label: string;
  unitSlug: string | null;
  occurrences: number;
  resolvedCount: number;
  example: string | null;
  lastSeenAt: Date;
}): ErrorPatternRecord {
  return {
    id: row.id,
    category: row.category,
    label: row.label,
    unitSlug: row.unitSlug,
    occurrences: row.occurrences,
    resolvedCount: row.resolvedCount,
    example: row.example,
    lastSeenAt: row.lastSeenAt.toISOString(),
  };
}

function toTaskRecord(row: {
  id: string;
  unitId: string | null;
  title: string;
  description: string;
  status: string;
  createdAt: Date;
  completedAt: Date | null;
}): TaskRecord {
  return {
    id: row.id,
    unitId: row.unitId,
    title: row.title,
    description: row.description,
    status: row.status === "done" ? "done" : "open",
    createdAt: row.createdAt.toISOString(),
    completedAt: row.completedAt?.toISOString() ?? null,
  };
}

function toSessionSummary(
  row: {
    id: string;
    unitId: string;
    startedAt: Date;
    endedAt: Date | null;
    turnsCount: number;
    naturalTurns: number;
    drillsCompleted: number;
    reachedStretch: boolean;
    recapSummary: string | null;
    wins: Prisma.JsonValue | null;
    focusNext: Prisma.JsonValue | null;
    scene?: Prisma.JsonValue | null;
  },
  unitTitle: string,
): StudySessionSummary {
  return {
    id: row.id,
    unitId: row.unitId,
    unitTitle,
    startedAt: row.startedAt.toISOString(),
    endedAt: row.endedAt?.toISOString() ?? null,
    turnsCount: row.turnsCount,
    naturalTurns: row.naturalTurns,
    drillsCompleted: row.drillsCompleted,
    reachedStretch: row.reachedStretch,
    recapSummary: row.recapSummary,
    wins: Array.isArray(row.wins) ? (row.wins as string[]) : [],
    focusNext: Array.isArray(row.focusNext) ? (row.focusNext as string[]) : [],
    scene: parseDailyScene(row.scene),
  };
}

function asChatMessages(value: Prisma.JsonValue | null): ChatMessage[] {
  return Array.isArray(value) ? (value as unknown as ChatMessage[]) : [];
}
