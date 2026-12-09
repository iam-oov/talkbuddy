import type { LanguageModel } from "./llm/language-model";
import { buildTutorSystemPrompt, type TutorPromptContext } from "./prompts";
import type { Tutor } from "./session";

export function createTutor(model: LanguageModel): Tutor {
  return {
    reply: (history, onText, signal, context?: TutorPromptContext) =>
      model.stream({
        system: buildTutorSystemPrompt(context),
        messages: history,
        onText,
        signal,
      }),
  };
}
