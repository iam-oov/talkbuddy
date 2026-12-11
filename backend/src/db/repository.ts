import type { B1StretchGuide, DailyScene, GrammarStructure } from "../curriculum/a2-to-b1";
import type { ChatMessage } from "../llm/language-model";

export type UnitStatus = "pending" | "in_progress" | "mastered";

export interface CurriculumUnitData {
  id: string;
  slug: string;
  orderIndex: number;
  title: string;
  cefrBand: string;
  summary: string;
  structures: GrammarStructure[];
  drillSeeds: string[];
  sceneSeeds: DailyScene[];
  b1Stretch: B1StretchGuide;
}

export interface UnitWithProgress extends CurriculumUnitData {
  status: UnitStatus;
  attempts: number;
  masteredAt: string | null;
  todayScene: DailyScene;
}

export interface ErrorPatternRecord {
  id: string;
  category: string;
  label: string;
  unitSlug: string | null;
  occurrences: number;
  resolvedCount: number;
  example: string | null;
  lastSeenAt: string;
}

export interface TaskRecord {
  id: string;
  unitId: string | null;
  title: string;
  description: string;
  status: "open" | "done";
  createdAt: string;
  completedAt: string | null;
}

export interface StudySessionSummary {
  id: string;
  unitId: string;
  unitTitle: string;
  startedAt: string;
  endedAt: string | null;
  turnsCount: number;
  naturalTurns: number;
  drillsCompleted: number;
  reachedStretch: boolean;
  recapSummary: string | null;
  wins: string[];
  focusNext: string[];
  scene: DailyScene | null;
}

export interface StudySessionDetail extends StudySessionSummary {
  transcript: ChatMessage[];
}

export interface HomeSnapshot {
  learner: {
    id: string;
    level: string;
    streakDays: number;
    lastSessionAt: string | null;
  };
  progress: {
    mastered: number;
    inProgress: number;
    total: number;
  };
  recommendedUnit: UnitWithProgress;
  activeTask: TaskRecord | null;
  weakPatterns: ErrorPatternRecord[];
  lastSession: StudySessionSummary | null;
}

export interface PatternObservation {
  category: string;
  label: string;
  unitSlug?: string | null;
  example?: string | null;
}

export interface CompleteSessionInput {
  sessionId: string;
  learnerId: string;
  unitId: string;
  turnsCount: number;
  naturalTurns: number;
  drillsCompleted: number;
  reachedStretch: boolean;
  recapSummary: string;
  wins: string[];
  focusNext: string[];
  transcript: ChatMessage[];
  scene?: DailyScene | null;
  masteredUnit: boolean;
  observedPatterns: PatternObservation[];
  resolvedCategories: string[];
  nextTask: {
    title: string;
    description: string;
    unitId?: string | null;
  } | null;
}

export interface CompletedSessionResult {
  session: StudySessionSummary;
  unitStatus: UnitStatus;
  nextTask: TaskRecord | null;
}

export interface TutorRepository {
  ensureSeeded(learnerId?: string): Promise<void>;
  getHome(learnerId?: string): Promise<HomeSnapshot>;
  listUnits(learnerId?: string): Promise<UnitWithProgress[]>;
  getUnit(unitId: string, learnerId?: string): Promise<UnitWithProgress | null>;
  getSession(sessionId: string, learnerId?: string): Promise<StudySessionDetail | null>;
  createSession(unitId: string, learnerId?: string, scene?: DailyScene | null): Promise<{ id: string }>;
  completeSession(input: CompleteSessionInput): Promise<CompletedSessionResult>;
  getCachedScene(learnerId: string, unitId: string, dayKey: string): Promise<DailyScene | null>;
  saveCachedScene(learnerId: string, unitId: string, dayKey: string, scene: DailyScene): Promise<void>;
  listRecentScenes(learnerId: string, limit?: number): Promise<DailyScene[]>;
}

export const DEFAULT_LEARNER_ID = "default";

export function selectRecommendedUnit(
  units: UnitWithProgress[],
  weakPatterns: ErrorPatternRecord[],
): UnitWithProgress {
  const activeWeak = weakPatterns
    .filter((pattern) => pattern.occurrences > pattern.resolvedCount && pattern.unitSlug)
    .sort((a, b) => b.occurrences - a.occurrences);

  for (const pattern of activeWeak) {
    const match = units.find((unit) => unit.slug === pattern.unitSlug && unit.status !== "mastered");
    if (match) return match;
  }

  const inProgress = units.find((unit) => unit.status === "in_progress");
  if (inProgress) return inProgress;

  const nextPending = units.find((unit) => unit.status === "pending");
  if (nextPending) return nextPending;

  for (const pattern of activeWeak) {
    const review = units.find((unit) => unit.slug === pattern.unitSlug);
    if (review) return review;
  }

  return units[0];
}

export function computeNextStreak(lastSessionAt: Date | null, currentStreak: number, now: Date): number {
  if (!lastSessionAt) return 1;
  const lastDay = utcDayNumber(lastSessionAt);
  const today = utcDayNumber(now);
  if (today === lastDay) return Math.max(currentStreak, 1);
  if (today === lastDay + 1) return currentStreak + 1;
  return 1;
}

export function computeLearnerLevel(mastered: number, total: number): string {
  if (total === 0) return "A2";
  const ratio = mastered / total;
  if (ratio >= 0.75) return "B1";
  if (ratio >= 0.35) return "A2+";
  return "A2";
}

export function utcDayKey(date = new Date()): string {
  return date.toISOString().slice(0, 10);
}

export function parseDailyScene(value: unknown): DailyScene | null {
  if (!value || typeof value !== "object") return null;
  const record = value as Record<string, unknown>;
  if (
    typeof record.id === "string" &&
    typeof record.title === "string" &&
    typeof record.setting === "string" &&
    typeof record.tutorRole === "string" &&
    typeof record.openingQuestion === "string" &&
    record.id.length > 0 &&
    record.title.length > 0
  ) {
    return {
      id: record.id,
      title: record.title,
      setting: record.setting,
      tutorRole: record.tutorRole,
      openingQuestion: record.openingQuestion,
    };
  }
  return null;
}

export function pickDeterministicSeed(
  unit: { slug: string; title: string; orderIndex: number; sceneSeeds: DailyScene[] },
  dayKey: string,
  recentScenes: DailyScene[],
): DailyScene {
  if (unit.sceneSeeds.length === 0) {
    return {
      id: `fallback-${unit.slug}`,
      title: unit.title,
      setting: `You are having a relaxed everyday chat practicing ${unit.title.toLowerCase()}.`,
      tutorRole: "A friendly English conversation partner",
      openingQuestion: "Hey! How is your week going so far?",
    };
  }

  const recentIds = new Set(recentScenes.map((scene) => scene.id));
  const recentTitles = new Set(recentScenes.map((scene) => scene.title.trim().toLowerCase()));
  const freshSeeds = unit.sceneSeeds.filter(
    (seed) => !recentIds.has(seed.id) && !recentTitles.has(seed.title.trim().toLowerCase()),
  );

  let candidates = freshSeeds;
  if (candidates.length === 0 && unit.sceneSeeds.length > 1) {
    const mostRecent = recentScenes.find((scene) =>
      unit.sceneSeeds.some(
        (seed) => seed.id === scene.id || seed.title.trim().toLowerCase() === scene.title.trim().toLowerCase(),
      ),
    );
    if (mostRecent) {
      candidates = unit.sceneSeeds.filter(
        (seed) =>
          seed.id !== mostRecent.id &&
          seed.title.trim().toLowerCase() !== mostRecent.title.trim().toLowerCase(),
      );
    }
  }
  if (candidates.length === 0) candidates = unit.sceneSeeds;

  const dayNumber = dayKeySeedNumber(dayKey);
  const index = Math.abs(dayNumber + unit.orderIndex) % candidates.length;
  return candidates[index];
}

function dayKeySeedNumber(dayKey: string): number {
  const parsed = Date.parse(`${dayKey}T00:00:00Z`);
  if (!Number.isNaN(parsed)) return Math.floor(parsed / 86_400_000);
  let hash = 0;
  for (let i = 0; i < dayKey.length; i++) {
    hash = (hash * 31 + dayKey.charCodeAt(i)) | 0;
  }
  return Math.abs(hash);
}

function utcDayNumber(date: Date): number {
  return Math.floor(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()) / 86_400_000);
}
