import type { DictionaryRule } from "./types.js";

/** Standalone disfluencies stripped by default (word-boundary, case-insensitive). */
export const DEFAULT_FILLER_WORDS = [
  "uh",
  "uhh",
  "um",
  "umm",
  "er",
  "err",
  "hmm",
  "mmm",
  "ehm",
  "emm",
  "eee",
];

function escapeRegExp(value: string): string {
  return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

/**
 * Remove filler words and tidy the leftover punctuation gaps
 * (", ," / doubled spaces / leading commas).
 */
export function removeFillerWords(text: string, extraFillers: string[] = []): string {
  const fillers = [...DEFAULT_FILLER_WORDS, ...extraFillers]
    .filter((f) => f.trim().length > 0)
    .map(escapeRegExp);
  if (fillers.length === 0) return text.trim();

  const pattern = new RegExp(`\\b(?:${fillers.join("|")})\\b[,.]?\\s*`, "gi");
  return text
    .replace(pattern, "")
    .replace(/\s{2,}/g, " ")
    .replace(/\s+([,.!?;:])/g, "$1")
    .replace(/([,.!?;:])[,;]+/g, "$1")
    .replace(/^[\s,.;:]+/, "")
    .replace(/[\s,;]+$/, "")
    .trim();
}

/** Apply the user's personal dictionary: whole-word, case-insensitive, first match wins. */
export function applyDictionary(text: string, rules: DictionaryRule[]): string {
  let result = text;
  for (const rule of rules) {
    const from = rule.from.trim();
    if (!from) continue;
    // \b only works next to word characters; drop it when the rule's edge
    // is punctuation (e.g. "c++") so those rules still match.
    const lead = /^\w/.test(from) ? "\\b" : "";
    const tail = /\w$/.test(from) ? "\\b" : "";
    const pattern = new RegExp(`${lead}${escapeRegExp(from)}${tail}`, "gi");
    result = result.replace(pattern, rule.to);
  }
  return result;
}

export interface CleanupLlm {
  cleanup(text: string, options?: { model?: string; signal?: AbortSignal }): Promise<string>;
}

export interface PostProcessOptions {
  extraFillers?: string[];
  dictionary?: DictionaryRule[];
  /** e.g. an OpenRouterClient; omitted = offline-only processing. */
  llm?: CleanupLlm;
  llmModel?: string;
  signal?: AbortSignal;
}

/** Pipeline order is fixed by the spec: fillers → dictionary → optional LLM. */
export async function postProcess(text: string, options: PostProcessOptions = {}): Promise<string> {
  let result = removeFillerWords(text, options.extraFillers ?? []);
  result = applyDictionary(result, options.dictionary ?? []);
  if (options.llm && result.length > 0) {
    try {
      const cleaned = await options.llm.cleanup(result, {
        model: options.llmModel,
        signal: options.signal,
      });
      if (cleaned.trim().length > 0) result = cleaned.trim();
    } catch (error) {
      // Best-effort: a failed polish must never lose the dictation.
      if (options.signal?.aborted) throw error;
    }
  }
  return result;
}
