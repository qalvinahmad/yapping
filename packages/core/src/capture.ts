import { CAPTURE_SYSTEM_PROMPT } from "./prompts.js";
import { TranscriptionError } from "./types.js";

/**
 * Capture Engine: cleaned transcript → structured intents.
 * Behavior is defined by spec/capture-contract.md — change the spec first.
 */

export const CAPTURED_KINDS = [
  "task",
  "idea",
  "reminder",
  "journal",
  "note",
  "question",
  "shopping",
  "event",
] as const;

export type CapturedKind = (typeof CAPTURED_KINDS)[number];

export interface CapturedItem {
  kind: CapturedKind;
  title: string;
  details?: string;
  /** Date/time as spoken ("Jumat", "besok 15:00") — never computed. */
  due?: string;
  person?: string;
  project?: string;
  tags: string[];
  priority?: "low" | "medium" | "high";
  /** Journal entries only. */
  mood?: string;
}

/** Generic chat completion used by capture/translate. OpenRouterClient implements it. */
export interface IntentLlm {
  complete(
    system: string,
    user: string,
    options?: { model?: string; signal?: AbortSignal },
  ): Promise<string>;
}

function asOptionalString(value: unknown): string | undefined {
  return typeof value === "string" && value.trim().length > 0 ? value.trim() : undefined;
}

/** Parse a (possibly sloppy) LLM reply into typed items. Exported for tests. */
export function parseCaptureJson(raw: string): CapturedItem[] {
  // Strip markdown fences and any prose around the JSON object.
  const start = raw.indexOf("{");
  const end = raw.lastIndexOf("}");
  if (start === -1 || end <= start) {
    throw new TranscriptionError("invalid_response", "Capture LLM returned no JSON object");
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(raw.slice(start, end + 1));
  } catch (error) {
    throw new TranscriptionError("invalid_response", "Capture LLM returned unparseable JSON", {
      cause: error,
    });
  }

  const items = (parsed as { items?: unknown }).items;
  if (!Array.isArray(items)) {
    throw new TranscriptionError("invalid_response", "Capture JSON missing items array");
  }

  const result: CapturedItem[] = [];
  for (const entry of items) {
    if (typeof entry !== "object" || entry === null) continue;
    const record = entry as Record<string, unknown>;
    const title = asOptionalString(record.title);
    if (!title) continue; // items without a title are dropped

    const rawKind = asOptionalString(record.kind)?.toLowerCase();
    const kind: CapturedKind = (CAPTURED_KINDS as readonly string[]).includes(rawKind ?? "")
      ? (rawKind as CapturedKind)
      : "note";

    const rawPriority = asOptionalString(record.priority)?.toLowerCase();
    const priority =
      rawPriority === "low" || rawPriority === "medium" || rawPriority === "high"
        ? rawPriority
        : undefined;

    result.push({
      kind,
      title,
      details: asOptionalString(record.details),
      due: asOptionalString(record.due),
      person: asOptionalString(record.person),
      project: asOptionalString(record.project),
      tags: Array.isArray(record.tags)
        ? record.tags.filter((t): t is string => typeof t === "string")
        : [],
      priority,
      mood: asOptionalString(record.mood),
    });
  }
  return result;
}

/** Extract structured intents from a cleaned transcript. Empty text skips the LLM. */
export async function extractIntents(
  text: string,
  llm: IntentLlm,
  options?: { model?: string; signal?: AbortSignal },
): Promise<CapturedItem[]> {
  if (text.trim().length === 0) return [];
  const reply = await llm.complete(CAPTURE_SYSTEM_PROMPT, text, options);
  return parseCaptureJson(reply);
}
