import { createAzureSynthesizer } from "./azure";
import { createDeepgramSynthesizer } from "./deepgram";
import type { SpeechSynthesizer } from "./synthesizer";

export interface VoiceOption {
  id: string;
  label: string;
  provider: string;
  available: boolean;
}

type Env = Record<string, string | undefined>;

interface VoiceCatalogEntry {
  id: string;
  label: string;
  provider: string;
  isAvailable: (env: Env) => boolean;
  create: (env: Env) => SpeechSynthesizer | null;
}

export const DEVICE_VOICE_ID = "device";
export const DEFAULT_VOICE_ID = "deepgram-thalia";

const hasAzure = (env: Env) => Boolean(env.AZURE_SPEECH_KEY && env.AZURE_SPEECH_REGION);
const hasDeepgram = (env: Env) => Boolean(env.DEEPGRAM_API_KEY);

const CATALOG: VoiceCatalogEntry[] = [
  {
    id: "deepgram-thalia",
    label: "Thalia (Aura-2)",
    provider: "Deepgram",
    isAvailable: hasDeepgram,
    create: (env) => createDeepgramSynthesizer(env.DEEPGRAM_API_KEY!, "aura-2-thalia-en"),
  },
  {
    id: "deepgram-apollo",
    label: "Apollo (Aura-2)",
    provider: "Deepgram",
    isAvailable: hasDeepgram,
    create: (env) => createDeepgramSynthesizer(env.DEEPGRAM_API_KEY!, "aura-2-apollo-en"),
  },
  {
    id: "azure-ava",
    label: "Ava (Neural)",
    provider: "Azure",
    isAvailable: hasAzure,
    create: (env) => createAzureSynthesizer(env.AZURE_SPEECH_KEY!, env.AZURE_SPEECH_REGION!, "en-US-AvaMultilingualNeural"),
  },
  {
    id: "azure-andrew",
    label: "Andrew (Neural)",
    provider: "Azure",
    isAvailable: hasAzure,
    create: (env) => createAzureSynthesizer(env.AZURE_SPEECH_KEY!, env.AZURE_SPEECH_REGION!, "en-US-AndrewMultilingualNeural"),
  },
  {
    id: DEVICE_VOICE_ID,
    label: "Phone voice",
    provider: "Device",
    isAvailable: () => true,
    create: () => null,
  },
];

export function listVoices(env: Env = process.env): VoiceOption[] {
  return CATALOG.map(({ id, label, provider, isAvailable }) => ({
    id,
    label,
    provider,
    available: isAvailable(env),
  }));
}

export function defaultVoiceId(env: Env = process.env): string {
  return CATALOG.find((entry) => entry.isAvailable(env))?.id ?? DEVICE_VOICE_ID;
}

export function resolveVoice(id: string, env: Env = process.env): SpeechSynthesizer | null | undefined {
  const entry = CATALOG.find((candidate) => candidate.id === id);
  if (!entry || !entry.isAvailable(env)) return undefined;
  return entry.create(env);
}
