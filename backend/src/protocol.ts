import { z } from "zod";
import type { DailyScene, GrammarStructure } from "./curriculum/a2-to-b1";
import type { UnitStatus } from "./db/repository";
import type { ModelOption } from "./llm/catalog";
import type { VoiceOption } from "./tts/catalog";

export const DailySceneSchema = z.object({
  id: z.string().min(1),
  title: z.string().min(1),
  setting: z.string().min(1),
  tutorRole: z.string().min(1),
  openingQuestion: z.string().min(1),
});

export const CardSchema = z.object({
  was_fine: z.boolean(),
  severity: z.enum(["none", "minor", "major"]).default("none"),
  pattern_category: z.string().nullable().default(null),
  pattern_label: z.string().nullable().default(null),
  natural_version: z.string(),
  structure_notes: z.array(
    z.object({ issue: z.string(), fix: z.string(), why: z.string() }),
  ),
  pronunciation: z.object({ word: z.string(), tip: z.string() }).nullable(),
});
export type Card = z.infer<typeof CardSchema>;

export const TurnHintItemSchema = z.object({
  kind: z.enum(["full", "starter"]),
  text: z.string(),
});
export type TurnHintItem = z.infer<typeof TurnHintItemSchema>;

export type SessionPhase = "lesson" | "drill" | "conversation" | "micro_drill";
export type DifficultyLevel = "base" | "stretched";

export interface PhaseUpdate {
  phase: SessionPhase;
  difficulty: DifficultyLevel;
  unitId: string;
  unitTitle: string;
  cefrBand: string;
  structures: GrammarStructure[];
  drillIndex?: number;
  drillTotal?: number;
  drillPrompt?: string;
  drillStatus?: "prompt" | "retry" | "passed";
  mission?: string;
  stretchHint?: string;
  stretchConnectors?: string[];
  microDrillTip?: { issue: string; fix: string; why: string };
  scene?: DailyScene;
}

export interface SessionRecap {
  sessionId: string;
  unitId: string;
  unitTitle: string;
  summary: string;
  wins: string[];
  focusNext: string[];
  unitStatus: UnitStatus;
  drillsCompleted: number;
  turnsCount: number;
  naturalTurns: number;
  reachedStretch: boolean;
  nextTask: { title: string; description: string } | null;
  scene: DailyScene | null;
}

export const ClientMessageSchema = z.discriminatedUnion("type", [
  z.object({ type: z.literal("config"), silenceMs: z.number().min(1000).max(6000) }),
  z.object({ type: z.literal("send_now") }),
  z.object({ type: z.literal("tts_done"), turnId: z.number() }),
  z.object({ type: z.literal("interrupted"), turnId: z.number(), spokenText: z.string() }),
  z.object({ type: z.literal("set_model"), model: z.string() }),
  z.object({ type: z.literal("set_voice"), voice: z.string() }),
  z.object({ type: z.literal("start_session"), unitId: z.string().optional(), scene: DailySceneSchema.optional() }),
  z.object({ type: z.literal("skip_to_chat") }),
  z.object({ type: z.literal("hint_used"), turnId: z.number() }),
  z.object({ type: z.literal("end_session") }),
]);
export type ClientMessage = z.infer<typeof ClientMessageSchema>;

export type ServerMessage =
  | { type: "ready"; model: string; models: ModelOption[]; voice: string; voices: VoiceOption[] }
  | { type: "model"; model: string }
  | { type: "voice"; voice: string }
  | { type: "partial"; text: string }
  | { type: "user_turn"; turnId: number; text: string }
  | { type: "reply_delta"; turnId: number; text: string }
  | { type: "reply_done"; turnId: number }
  | { type: "tts_start"; turnId: number; sampleRate: number }
  | { type: "tts_sentence"; turnId: number; text: string }
  | { type: "tts_end"; turnId: number }
  | { type: "interrupt"; turnId: number }
  | { type: "card"; turnId: number; card: Card }
  | { type: "turn_hints"; turnId: number; difficulty: DifficultyLevel; hints: TurnHintItem[] }
  | { type: "phase_update"; state: PhaseUpdate }
  | { type: "session_recap"; recap: SessionRecap }
  | { type: "latency"; turnId: number; firstTextMs: number }
  | { type: "error"; message: string };

export function encodeAudioFrame(turnId: number, pcm: Buffer): Buffer {
  const frame = Buffer.allocUnsafe(4 + pcm.byteLength);
  frame.writeUInt32BE(turnId, 0);
  pcm.copy(frame, 4);
  return frame;
}

export function parseClientMessage(raw: string): ClientMessage | null {
  try {
    const result = ClientMessageSchema.safeParse(JSON.parse(raw));
    return result.success ? result.data : null;
  } catch {
    return null;
  }
}
