/**
 * Voice Commands: deterministic (non-LLM) pattern matching over the raw
 * transcription, run before post-processing/Capture. Opt-in — see
 * spec/commands-contract.md for why raw text and why opt-in.
 */

export type VoiceCommand =
  | { type: "add_task"; title: string }
  | { type: "search"; query: string }
  | { type: "summarize" };

function trimmedGroup(match: RegExpMatchArray, index: number): string | null {
  const value = match[index]?.trim();
  return value && value.length > 0 ? value : null;
}

/** Match an explicit voice command. Null means: treat as normal dictation. */
export function matchVoiceCommand(text: string): VoiceCommand | null {
  // Speech engines punctuate ("Summarize."); that is not part of the command.
  const input = text.trim().replace(/[\s.,!?…。]+$/, "");
  if (!input) return null;

  const addTask =
    /^(?:tambah|buat|bikin)\s+tugas\b[:,.\-]?\s*(.+)$/i.exec(input) ??
    /^add\s+(?:a\s+)?task\b[:,.\-]?\s*(.+)$/i.exec(input);
  if (addTask) {
    const title = trimmedGroup(addTask, 1);
    if (title) return { type: "add_task", title };
  }

  const search =
    /^(?:cari|carikan)(?:\s+catatan)?\b[:,.\-]?\s*(.+)$/i.exec(input) ??
    /^search[:,.]?\s+(?:for\s+)?(.+)$/i.exec(input);
  if (search) {
    const query = trimmedGroup(search, 1);
    if (query) return { type: "search", query };
  }

  if (/^(?:ringkas|rangkum)(?:\s+.*)?$/i.test(input) || /^summarize(?:\s+.*)?$/i.test(input)) {
    return { type: "summarize" };
  }

  return null;
}
