export type DrillVerdict = "pass" | "retry" | null;

const MAX_TAG_BUFFER = 16;

export class ControlTagStripper {
  private decided = false;
  private buffer = "";
  private verdict: DrillVerdict = null;

  constructor(private readonly enabled: boolean) {
    if (!enabled) this.decided = true;
  }

  get result(): DrillVerdict {
    return this.verdict;
  }

  push(chunk: string): string {
    if (this.decided) return chunk;
    this.buffer += chunk;
    const trimmed = this.buffer.trimStart();
    if (!trimmed) return "";

    if (!trimmed.startsWith("[")) {
      this.decided = true;
      const out = this.buffer;
      this.buffer = "";
      return out;
    }

    const closeIndex = trimmed.indexOf("]");
    if (closeIndex !== -1) {
      const tag = trimmed.slice(1, closeIndex).trim().toUpperCase();
      if (tag === "PASS") this.verdict = "pass";
      else if (tag === "RETRY") this.verdict = "retry";
      this.decided = true;
      const rest = trimmed.slice(closeIndex + 1).replace(/^\s+/, "");
      this.buffer = "";
      return rest;
    }

    if (trimmed.length >= MAX_TAG_BUFFER) {
      this.decided = true;
      const out = this.buffer;
      this.buffer = "";
      return out;
    }

    return "";
  }

  flush(): string {
    if (this.decided || !this.buffer) return "";
    this.decided = true;
    const out = this.buffer;
    this.buffer = "";
    return out;
  }
}
