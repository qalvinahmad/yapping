import type { CapturedItem } from "@yapping/core";

/** AI Inbox: captured intents persisted in localStorage (Memory Engine v1). */
export interface InboxItem extends CapturedItem {
  id: string;
  done: boolean;
  createdAt: string; // ISO 8601
}

const INBOX_KEY = "yapping.inbox.v1";
const MAX_ITEMS = 500;

export function loadInbox(): InboxItem[] {
  try {
    return JSON.parse(localStorage.getItem(INBOX_KEY) ?? "[]") as InboxItem[];
  } catch {
    return [];
  }
}

export function saveInbox(items: InboxItem[]): void {
  localStorage.setItem(INBOX_KEY, JSON.stringify(items.slice(0, MAX_ITEMS)));
}

/** Pure: prepend captured intents as inbox items. Persistence is the caller's job. */
export function withCaptured(existing: InboxItem[], captured: CapturedItem[]): InboxItem[] {
  const now = new Date().toISOString();
  const fresh = captured.map((item) => ({
    ...item,
    id: crypto.randomUUID(),
    done: false,
    createdAt: now,
  }));
  return [...fresh, ...existing];
}
