import { streamPcm, TTS_SAMPLE_RATE, type SpeechSynthesizer } from "./synthesizer";

export function createDeepgramSynthesizer(
  apiKey: string,
  model: string,
  fetchImpl: typeof fetch = fetch,
): SpeechSynthesizer {
  const params = new URLSearchParams({
    model,
    encoding: "linear16",
    sample_rate: String(TTS_SAMPLE_RATE),
    container: "none",
  });
  const endpoint = `https://api.deepgram.com/v1/speak?${params.toString()}`;
  return {
    sampleRate: TTS_SAMPLE_RATE,
    async synthesize({ text, onAudio, signal }) {
      const response = await fetchImpl(endpoint, {
        method: "POST",
        headers: {
          Authorization: `Token ${apiKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ text }),
        signal,
      });
      if (!response.ok || !response.body) {
        throw new Error(`Deepgram TTS ${response.status}: ${(await response.text()).slice(0, 200)}`);
      }
      await streamPcm(response.body, onAudio, signal);
    },
  };
}
