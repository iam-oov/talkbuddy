import { z } from "zod";
import type { DailyScene } from "./curriculum/a2-to-b1";
import type { CurriculumUnitData, ErrorPatternRecord, PatternObservation } from "./db/repository";
import type { ChatMessage, LanguageModel } from "./llm/language-model";
import { SUMMARIZER_SYSTEM } from "./prompts";
import type { Card } from "./protocol";

export const SessionSummaryOutputSchema = z.object({
  summary: z.string(),
  wins: z.array(z.string()),
  focus_next: z.array(z.string()),
  mastered_unit: z.boolean(),
  observed_patterns: z.array(
    z.object({
      category: z.string(),
      label: z.string(),
      unit_slug: z.string().nullable().default(null),
      example: z.string().nullable().default(null),
    }),
  ),
  resolved_categories: z.array(z.string()),
  next_task: z.object({
    title: z.string(),
    description: z.string(),
  }),
});

export type SessionSummaryOutput = z.infer<typeof SessionSummaryOutputSchema>;

export interface SummarizeInput {
  unit: CurriculumUnitData;
  transcript: ChatMessage[];
  cards: Card[];
  drillsCompleted: number;
  naturalTurns: number;
  turnsCount: number;
  reachedStretch: boolean;
  priorWeakPatterns: ErrorPatternRecord[];
  scene?: DailyScene | null;
  hintsUsed?: number;
}

export interface SessionSummarizer {
  summarize(input: SummarizeInput): Promise<SessionSummaryOutput>;
}

export function createSummarizer(model: LanguageModel): SessionSummarizer {
  return {
    async summarize(input) {
      const transcriptText = input.transcript
        .map((m) => `${m.role === "user" ? "Learner" : "Tutor"}: ${m.content}`)
        .join("\n");
      const cardsText = input.cards
        .map((c, idx) =>
          `Turn ${idx + 1}: was_fine=${c.was_fine}, severity=${c.severity}, pattern=${c.pattern_category ?? "none"}, notes=${c.structure_notes.map((n) => `${n.issue} -> ${n.fix}`).join("; ")}`,
        )
        .join("\n");
      const weakText = input.priorWeakPatterns.map((p) => `${p.category} (${p.label})`).join(", ") || "none";

      const user = [
        `Unit: ${input.unit.title} (slug: ${input.unit.slug}, band: ${input.unit.cefrBand})`,
        ...(input.scene
          ? [`Practiced scene: "${input.scene.title}" — ${input.scene.setting} (Tutor role: ${input.scene.tutorRole})`]
          : []),
        `Target structures: ${input.unit.structures.map((s) => s.pattern).join("; ")}`,
        `Stats: turns=${input.turnsCount}, naturalTurns=${input.naturalTurns}, drillsCompleted=${input.drillsCompleted}/3, reachedB1Stretch=${input.reachedStretch}, hintsUsed=${input.hintsUsed ?? 0}`,
        `Prior weak patterns: ${weakText}`,
        `Coach evaluations:\n${cardsText || "none"}`,
        `Transcript:\n${transcriptText}`,
      ].join("\n\n");

      const result = await model.json({
        system: SUMMARIZER_SYSTEM,
        user,
        schema: SessionSummaryOutputSchema,
      });
      const heavyHintUse = (input.hintsUsed ?? 0) > input.turnsCount / 2;
      return heavyHintUse ? { ...result, mastered_unit: false } : result;
    },
  };
}

export function fallbackSummary(input: SummarizeInput): SessionSummaryOutput {
  const majorCards = input.cards.filter((c) => c.severity === "major");
  const patternsMap = new Map<string, PatternObservation>();
  for (const card of input.cards) {
    if (!card.was_fine && card.pattern_category && card.pattern_label) {
      patternsMap.set(card.pattern_category, {
        category: card.pattern_category,
        label: card.pattern_label,
        unitSlug: input.unit.slug,
        example: card.structure_notes[0]
          ? `${card.structure_notes[0].issue} -> ${card.structure_notes[0].fix}`
          : card.natural_version,
      });
    }
  }
  const heavyHintUse = (input.hintsUsed ?? 0) > input.turnsCount / 2;
  const mastered =
    !heavyHintUse &&
    input.drillsCompleted >= 3 &&
    majorCards.length <= 1 &&
    input.naturalTurns >= Math.ceil(input.turnsCount * 0.5);
  return {
    summary: `You completed ${input.turnsCount} speaking turns on "${input.unit.title}"${input.scene ? ` in the "${input.scene.title}" scene` : ""}${input.reachedStretch ? " and scaled up to B1 stretch level" : ""}.`,
    wins: [
      input.drillsCompleted > 0 ? `Completed ${input.drillsCompleted} of 3 spoken drills.` : "Practiced live conversation smoothly.",
      ...(input.reachedStretch ? ["Escalated to B1 stretch connectors during the session."] : []),
    ],
    focus_next: patternsMap.size > 0 ? [...patternsMap.values()].slice(0, 2).map((p) => p.label) : [`Keep using ${input.unit.title} naturally.`],
    mastered_unit: mastered,
    observed_patterns: [...patternsMap.values()].map((p) => ({
      category: p.category,
      label: p.label,
      unit_slug: p.unitSlug ?? null,
      example: p.example ?? null,
    })),
    resolved_categories: [],
    next_task: {
      title: mastered ? "Apply this in a new story" : `Reinforce ${input.unit.title}`,
      description: mastered
        ? `Use today's structure naturally while answering a follow-up question in your next call.`
        : `Practice ${input.unit.structures[0]?.pattern ?? input.unit.title} in 3 clear sentences next time.`,
    },
  };
}
