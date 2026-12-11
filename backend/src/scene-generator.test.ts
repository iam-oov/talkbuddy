import { describe, expect, it, vi } from "vitest";
import { A2_TO_B1_CURRICULUM } from "./curriculum/a2-to-b1";
import type { CurriculumUnitData } from "./db/repository";
import type { JsonRequest, LanguageModel } from "./llm/language-model";
import { createSceneGenerator } from "./scene-generator";

const sampleUnit: CurriculumUnitData = {
  ...A2_TO_B1_CURRICULUM[0],
  id: "unit-1",
};

describe("SceneGenerator", () => {
  it("passes weak patterns, active task, recent sessions, and excluded scenes to the model", async () => {
    let capturedRequest: JsonRequest<unknown> | null = null;
    const model: LanguageModel = {
      stream: vi.fn(),
      async json<T>(req: JsonRequest<T>): Promise<T> {
        capturedRequest = req as JsonRequest<unknown>;
        return {
          title: "Bakery Counter Morning Rush",
          setting: "You bump into a colleague while ordering pastries before work.",
          tutorRole: "A friendly colleague in the bakery line",
          openingQuestion: "Hey! I usually grab toast at home, so what are you picking up today?",
        } as T;
      },
    };

    const generator = createSceneGenerator(model);
    const scene = await generator.generate({
      unit: sampleUnit,
      weakPatterns: [
        {
          id: "wp-1",
          category: "present-continuous-ing",
          label: "Use am/is/are + -ing",
          unitSlug: sampleUnit.slug,
          occurrences: 3,
          resolvedCount: 0,
          example: "I am work -> I am working",
          lastSeenAt: "2026-12-10T10:00:00.000Z",
        },
      ],
      activeTask: {
        id: "task-1",
        unitId: sampleUnit.id,
        title: "Contrast today with your routine",
        description: "Share one thing that changed in your schedule this week.",
        status: "open",
        createdAt: "2026-12-10T10:00:00.000Z",
        completedAt: null,
      },
      recentSessions: [
        {
          id: "sess-1",
          unitId: sampleUnit.id,
          unitTitle: sampleUnit.title,
          startedAt: "2026-12-10T09:00:00.000Z",
          endedAt: "2026-12-10T09:10:00.000Z",
          turnsCount: 6,
          naturalTurns: 5,
          drillsCompleted: 3,
          reachedStretch: false,
          recapSummary: "Practiced routines vs right now.",
          wins: [],
          focusNext: [],
          scene: sampleUnit.sceneSeeds[0],
        },
      ],
      excludedScenes: [
        { title: sampleUnit.sceneSeeds[0].title, setting: sampleUnit.sceneSeeds[0].setting },
      ],
    });

    expect(scene.id).toMatch(/^scene-/);
    expect(scene.title).toBe("Bakery Counter Morning Rush");
    expect(scene.tutorRole).toBe("A friendly colleague in the bakery line");
    expect(capturedRequest).not.toBeNull();
    expect(capturedRequest!.user).toContain("Use am/is/are + -ing");
    expect(capturedRequest!.user).toContain("Contrast today with your routine");
    expect(capturedRequest!.user).toContain(sampleUnit.sceneSeeds[0].title);
  });

  it("falls back to an unexcluded curated sceneSeed when the model throws", async () => {
    const model: LanguageModel = {
      stream: vi.fn(),
      json: vi.fn(async () => {
        throw new Error("LLM timeout");
      }),
    };

    const generator = createSceneGenerator(model);
    const scene = await generator.generate({
      unit: sampleUnit,
      weakPatterns: [],
      activeTask: null,
      excludedScenes: [{ title: sampleUnit.sceneSeeds[0].title }],
    });

    expect(scene.id).toBe(sampleUnit.sceneSeeds[1].id);
    expect(scene.title).toBe(sampleUnit.sceneSeeds[1].title);
  });
});
