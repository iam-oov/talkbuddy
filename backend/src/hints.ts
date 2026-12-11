import { z } from "zod";
import type { CurriculumUnitData } from "./db/repository";
import type { LanguageModel } from "./llm/language-model";
import { HINTS_SYSTEM } from "./prompts";
import { TurnHintItemSchema, type DifficultyLevel, type SessionPhase, type TurnHintItem } from "./protocol";

const HintResponseSchema = z.object({
  hints: z.array(TurnHintItemSchema),
});

export interface HintInput {
  tutorLine: string;
  phase: Extract<SessionPhase, "drill" | "conversation">;
  difficulty: DifficultyLevel;
  unit: CurriculumUnitData;
  drillPrompt?: string;
  signal?: AbortSignal;
}

export interface HintGenerator {
  hints(input: HintInput): Promise<TurnHintItem[]>;
}

function cleanText(raw: string): string {
  return raw.trim().replace(/^["“”]+|["“”]+$/g, "").trim();
}

function formatStarter(raw: string): string {
  const cleaned = cleanText(raw)
    .replace(/\.{3}/g, "…")
    .replace(/(?:\.+|…+)$/, "")
    .trim();
  return cleaned ? `${cleaned}…` : "";
}

export function normalizeHints(items: TurnHintItem[], difficulty: DifficultyLevel): TurnHintItem[] {
  if (difficulty === "stretched") {
    const starter = items.find((item) => item.kind === "starter" && formatStarter(item.text).length > 0);
    if (!starter) return [];
    return [{ kind: "starter", text: formatStarter(starter.text) }];
  }

  const result: TurnHintItem[] = [];
  const full = items.find((item) => item.kind === "full" && cleanText(item.text).length > 0);
  if (full) {
    result.push({ kind: "full", text: cleanText(full.text) });
  }
  const starter = items.find((item) => item.kind === "starter" && formatStarter(item.text).length > 0);
  if (starter) {
    result.push({ kind: "starter", text: formatStarter(starter.text) });
  }
  return result;
}

export function createHintGenerator(model: LanguageModel): HintGenerator {
  return {
    async hints(input) {
      if (input.signal?.aborted) return [];
      const structuresText = input.unit.structures
        .map((s) => `${s.pattern} (examples: ${s.examples.join(" / ")})`)
        .join("; ");
      const user = [
        `Difficulty: ${input.difficulty}`,
        `Phase: ${input.phase}`,
        `Unit: ${input.unit.title} (${input.unit.cefrBand})`,
        `Target structures: ${structuresText}`,
        input.drillPrompt ? `Current drill prompt: ${input.drillPrompt}` : "",
        input.difficulty === "stretched"
          ? `B1 stretch connectors: ${input.unit.b1Stretch.connectors.join(", ")}\nB1 stretch guidance: ${input.unit.b1Stretch.stretchPrompt}`
          : "",
        `Tutor just said: "${input.tutorLine}"`,
      ]
        .filter(Boolean)
        .join("\n");

      const response = await model.json({
        system: HINTS_SYSTEM,
        user,
        schema: HintResponseSchema,
      });
      if (input.signal?.aborted) return [];
      return normalizeHints(response.hints, input.difficulty);
    },
  };
}
