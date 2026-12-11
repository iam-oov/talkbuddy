import { randomUUID } from "node:crypto";
import { z } from "zod";
import type { DailyScene } from "./curriculum/a2-to-b1";
import type {
  CurriculumUnitData,
  ErrorPatternRecord,
  StudySessionSummary,
  TaskRecord,
} from "./db/repository";
import type { LanguageModel } from "./llm/language-model";

export const DailySceneOutputSchema = z.object({
  title: z.string().min(1),
  setting: z.string().min(1),
  tutorRole: z.string().min(1),
  openingQuestion: z.string().min(1),
});

export type DailySceneOutput = z.infer<typeof DailySceneOutputSchema>;

export interface SceneGeneratorInput {
  unit: CurriculumUnitData;
  weakPatterns: ErrorPatternRecord[];
  activeTask: TaskRecord | null;
  recentSessions?: StudySessionSummary[];
  excludedScenes?: Array<{ title: string; setting?: string }>;
}

export interface SceneGenerator {
  generate(input: SceneGeneratorInput): Promise<DailyScene>;
}

const SCENE_GENERATOR_SYSTEM = `You design one short, everyday spoken-English micro-scenario for an A2-to-B1 adult learner practicing with a live voice tutor.

Requirements:
- Pick a grounded, relatable everyday situation (work, coffee shop, travel, errands, friends, tech, or daily life) where the unit's 1 to 2 target grammar structures and B1 stretch connectors arise naturally.
- Vary the domain and never repeat or closely paraphrase any excluded scene.
- title: 3 to 6 words, concise and scannable.
- setting: 1 short sentence of 10 to 20 words describing where the learner is and what is happening.
- tutorRole: 3 to 8 words naming the person the tutor plays in first person.
- openingQuestion: 1 to 2 short spoken plain-English sentences the tutor asks in character to kick off the scene. No markdown, no emojis, no stage directions, no parentheses.`;

export function fallbackSceneFromSeeds(
  unit: CurriculumUnitData,
  excludedTitles: string[] = [],
): DailyScene {
  const excluded = new Set(excludedTitles.map((title) => normalizeTitle(title)).filter(Boolean));
  const fresh = unit.sceneSeeds.find((seed) => !excluded.has(normalizeTitle(seed.title)));
  if (fresh) return fresh;
  if (unit.sceneSeeds.length > 0) return unit.sceneSeeds[0];
  return {
    id: `fallback-${unit.slug}`,
    title: unit.title,
    setting: `You are having a relaxed everyday chat practicing ${unit.title.toLowerCase()}.`,
    tutorRole: "A friendly English conversation partner",
    openingQuestion: "Hey! How is your week going so far?",
  };
}

export function createSceneGenerator(model: LanguageModel): SceneGenerator {
  return {
    async generate(input) {
      const structuresText = input.unit.structures
        .map((structure) => `- ${structure.pattern}: ${structure.explanation}`)
        .join("\n");
      const weakText =
        input.weakPatterns.length > 0
          ? input.weakPatterns.map((pattern) => `${pattern.label} (${pattern.category})`).join("; ")
          : "none";
      const taskText = input.activeTask
        ? `${input.activeTask.title} — ${input.activeTask.description}`
        : "none";
      const recentSessionsText =
        input.recentSessions && input.recentSessions.length > 0
          ? input.recentSessions
              .slice(0, 4)
              .map(
                (session) =>
                  `- ${session.unitTitle}: ${session.recapSummary ?? "practiced conversation"}${
                    session.scene ? ` [scene: ${session.scene.title}]` : ""
                  }`,
              )
              .join("\n")
          : "none";
      const excludedList = input.excludedScenes ?? [];
      const excludedText =
        excludedList.length > 0
          ? excludedList
              .map((scene) => (scene.setting ? `- ${scene.title} (${scene.setting})` : `- ${scene.title}`))
              .join("\n")
          : "none";

      const user = [
        `Unit: ${input.unit.title} (${input.unit.cefrBand})`,
        `Summary: ${input.unit.summary}`,
        `Target structures:\n${structuresText}`,
        `B1 stretch connectors: ${input.unit.b1Stretch.connectors.join(", ")}`,
        `B1 stretch guidance: ${input.unit.b1Stretch.stretchPrompt}`,
        `Learner weak patterns: ${weakText}`,
        `Active task: ${taskText}`,
        `Recent sessions:\n${recentSessionsText}`,
        `Excluded scenes (strictly do NOT repeat or closely paraphrase):\n${excludedText}`,
      ].join("\n\n");

      try {
        const output = await model.json({
          system: SCENE_GENERATOR_SYSTEM,
          user,
          schema: DailySceneOutputSchema,
        });
        return {
          id: `scene-${randomUUID()}`,
          title: output.title.trim(),
          setting: output.setting.trim(),
          tutorRole: output.tutorRole.trim(),
          openingQuestion: output.openingQuestion.trim(),
        };
      } catch {
        return fallbackSceneFromSeeds(
          input.unit,
          excludedList.map((scene) => scene.title),
        );
      }
    },
  };
}

function normalizeTitle(title: string): string {
  return title.trim().toLowerCase();
}
