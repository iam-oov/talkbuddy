export const TTS_SAMPLE_RATE = 24000;

export interface SynthesisRequest {
  text: string;
  onAudio: (pcmChunk: Buffer) => void;
  signal: AbortSignal;
}

export interface SpeechSynthesizer {
  readonly sampleRate: number;
  synthesize(request: SynthesisRequest): Promise<void>;
}

export async function streamPcm(
  body: ReadableStream<Uint8Array>,
  onAudio: (pcmChunk: Buffer) => void,
  signal: AbortSignal,
): Promise<void> {
  const reader = body.getReader();
  let carry: Buffer | null = null;
  try {
    while (true) {
      if (signal.aborted) return;
      const { value, done } = await reader.read();
      if (done) break;
      if (signal.aborted) return;
      if (!value || value.byteLength === 0) continue;

      let buf = Buffer.from(value.buffer, value.byteOffset, value.byteLength);
      if (carry) {
        buf = Buffer.concat([carry, buf]);
        carry = null;
      }
      if (buf.byteLength % 2 === 1) {
        carry = buf.subarray(buf.byteLength - 1);
        buf = buf.subarray(0, buf.byteLength - 1);
      }
      if (buf.byteLength > 0) onAudio(buf);
    }
  } finally {
    reader.releaseLock();
  }
}
