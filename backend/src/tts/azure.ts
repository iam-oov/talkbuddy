import { streamPcm, TTS_SAMPLE_RATE, type SpeechSynthesizer } from "./synthesizer";

function escapeXml(text: string): string {
  return text
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&apos;");
}

export function createAzureSynthesizer(
  apiKey: string,
  region: string,
  voiceName: string,
  fetchImpl: typeof fetch = fetch,
): SpeechSynthesizer {
  const endpoint = `https://${region}.tts.speech.microsoft.com/cognitiveservices/v1`;
  return {
    sampleRate: TTS_SAMPLE_RATE,
    async synthesize({ text, onAudio, signal }) {
      const ssml = `<speak version="1.0" xml:lang="en-US"><voice name="${escapeXml(voiceName)}">${escapeXml(text)}</voice></speak>`;
      const response = await fetchImpl(endpoint, {
        method: "POST",
        headers: {
          "Ocp-Apim-Subscription-Key": apiKey,
          "Content-Type": "application/ssml+xml",
          "X-Microsoft-OutputFormat": "raw-24khz-16bit-mono-pcm",
          "User-Agent": "talkbuddy",
        },
        body: ssml,
        signal,
      });
      if (!response.ok || !response.body) {
        throw new Error(`Azure TTS ${response.status}: ${(await response.text()).slice(0, 200)}`);
      }
      await streamPcm(response.body, onAudio, signal);
    },
  };
}
