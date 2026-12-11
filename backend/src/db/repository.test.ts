import { describe, expect, it } from "vitest";
import type { DailyScene } from "../curriculum/a2-to-b1";
import { InMemoryTutorRepository } from "./memory-repository";
import { computeNextStreak, DEFAULT_LEARNER_ID, utcDayKey } from "./repository";

describe("TutorRepository", () => {
  it("seeds the 12-unit A2-to-B1 curriculum and recommends unit 1 first", async () => {
    const repo = new InMemoryTutorRepository();
    const home = await repo.getHome();

    expect(home.progress).toEqual({ mastered: 0, inProgress: 0, total: 12 });
    expect(home.recommendedUnit.orderIndex).toBe(1);
    expect(home.recommendedUnit.slug).toBe("present-continuous-vs-simple");
    expect(home.recommendedUnit.b1Stretch.connectors.length).toBeGreaterThan(0);
  });

  it("advances to unit 2 after mastering unit 1, or prioritizes a unit tied to a recurring weak pattern", async () => {
    const repo = new InMemoryTutorRepository();
    const units = await repo.listUnits();
    const unit1 = units[0];
    const created = await repo.createSession(unit1.id);

    await repo.completeSession({
      sessionId: created.id,
      learnerId: DEFAULT_LEARNER_ID,
      unitId: unit1.id,
      turnsCount: 6,
      naturalTurns: 5,
      drillsCompleted: 3,
      reachedStretch: true,
      recapSummary: "Great work contrasting routines and actions in progress.",
      wins: ["Used 'I'm practicing' cleanly in conversation."],
      focusNext: ["Remember 'how to + verb'."],
      transcript: [{ role: "user", content: "I'm practicing English." }],
      masteredUnit: true,
      observedPatterns: [
        {
          category: "infinitive-after-how",
          label: "Use 'how to + verb'",
          unitSlug: "infinitive-after-how-and-verbs",
          example: "how make an app -> how to make an app",
        },
      ],
      resolvedCategories: [],
      nextTask: {
        title: "Explain a tool using 'how to'",
        description: "Describe one skill you are learning with 'how to + verb'.",
      },
    });

    const home = await repo.getHome();
    expect(home.progress.mastered).toBe(1);
    expect(home.learner.streakDays).toBe(1);
    expect(home.recommendedUnit.slug).toBe("infinitive-after-how-and-verbs");
    expect(home.activeTask?.title).toBe("Explain a tool using 'how to'");
    expect(home.weakPatterns[0]?.category).toBe("infinitive-after-how");
    expect(home.lastSession?.reachedStretch).toBe(true);
  });

  it("computes daily streaks cleanly across same-day, next-day, and missed-day sessions", () => {
    const day1 = new Date("2026-12-08T10:00:00Z");
    const sameDay = new Date("2026-12-08T22:00:00Z");
    const nextDay = new Date("2026-12-09T08:00:00Z");
    const skippedDay = new Date("2026-12-11T08:00:00Z");

    expect(computeNextStreak(null, 0, day1)).toBe(1);
    expect(computeNextStreak(day1, 1, sameDay)).toBe(1);
    expect(computeNextStreak(day1, 1, nextDay)).toBe(2);
    expect(computeNextStreak(day1, 4, skippedDay)).toBe(1);
  });

  it("resolves todayScene from cache or curated seeds and persists scenes on sessions", async () => {
    const repo = new InMemoryTutorRepository();
    const initialHome = await repo.getHome();
    const unit1 = initialHome.recommendedUnit;

    // Cold-start immediately resolves a deterministic curated seed
    expect(unit1.sceneSeeds).toHaveLength(3);
    expect(unit1.sceneSeeds.map((seed) => seed.id)).toContain(unit1.todayScene.id);

    // Caching a generated scene for today overrides todayScene on listUnits/getUnit/getHome
    const cachedScene: DailyScene = {
      id: "scene-cached-1",
      title: "Bookshop Rain Break",
      setting: "You chat with a neighbor while waiting out a quick shower inside a bookshop.",
      tutorRole: "A friendly neighbor browsing books",
      openingQuestion: "This rain came out of nowhere! What are you reading these days?",
    };
    const today = utcDayKey();
    await repo.saveCachedScene(DEFAULT_LEARNER_ID, unit1.id, today, cachedScene);

    expect(await repo.getCachedScene(DEFAULT_LEARNER_ID, unit1.id, today)).toEqual(cachedScene);
    const updatedUnit = await repo.getUnit(unit1.id);
    expect(updatedUnit?.todayScene).toEqual(cachedScene);

    // Persisting a session stores its scene and surfaces it via lastSession and listRecentScenes
    const created = await repo.createSession(unit1.id, DEFAULT_LEARNER_ID, cachedScene);
    await repo.completeSession({
      sessionId: created.id,
      learnerId: DEFAULT_LEARNER_ID,
      unitId: unit1.id,
      turnsCount: 4,
      naturalTurns: 3,
      drillsCompleted: 3,
      reachedStretch: false,
      recapSummary: "Practiced in the bookshop scene.",
      wins: ["Used present continuous cleanly."],
      focusNext: ["Keep contrasting routines."],
      transcript: [{ role: "user", content: "I'm reading a sci-fi book this week." }],
      scene: cachedScene,
      masteredUnit: false,
      observedPatterns: [],
      resolvedCategories: [],
      nextTask: null,
    });

    const homeAfter = await repo.getHome();
    expect(homeAfter.lastSession?.scene).toEqual(cachedScene);
    const recentScenes = await repo.listRecentScenes(DEFAULT_LEARNER_ID);
    expect(recentScenes[0]).toEqual(cachedScene);
  });
});
