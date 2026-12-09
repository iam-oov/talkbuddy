export class SentenceBuffer {
  private static readonly BOUNDARY = /[.!?]+["')\]]*\s/;
  private pending = "";

  add(delta: string): string[] {
    this.pending += delta;
    const sentences: string[] = [];
    while (true) {
      const match = SentenceBuffer.BOUNDARY.exec(this.pending);
      if (!match) break;
      const end = match.index + match[0].length;
      const sentence = this.pending.slice(0, end).trim();
      if (sentence) sentences.push(sentence);
      this.pending = this.pending.slice(end);
    }
    return sentences;
  }

  flush(): string | null {
    const rest = this.pending.trim();
    this.pending = "";
    return rest || null;
  }
}
