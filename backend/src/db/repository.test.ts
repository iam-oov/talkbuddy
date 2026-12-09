import { describe, expect, it } from "vitest";
import { InMemoryTutorRepository } from "./memory-repository";
import { computeNextStreak, DEFAULT_LEARNER_ID } from "./repository";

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
});
