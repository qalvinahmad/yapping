import AsyncStorage from "@react-native-async-storage/async-storage";
import type { CapturedItem } from "@yapping/core";

/** AI Inbox: captured intents persisted in AsyncStorage (Memory Engine v1). */
export interface InboxItem extends CapturedItem {
  id: string;
  done: boolean;
  createdAt: string; // ISO 8601
}

const INBOX_KEY = "yapping.inbox.v1";
const MAX_ITEMS = 500;

export async function loadInbox(): Promise<InboxItem[]> {
  try {
    return JSON.parse((await AsyncStorage.getItem(INBOX_KEY)) ?? "[]") as InboxItem[];
  } catch {
    return [];
  }
}

export async function saveInbox(items: InboxItem[]): Promise<void> {
  await AsyncStorage.setItem(INBOX_KEY, JSON.stringify(items.slice(0, MAX_ITEMS)));
}

export async function clearInbox(): Promise<void> {
  await AsyncStorage.removeItem(INBOX_KEY);
}

/** Pure: prepend captured intents as inbox items. Persistence is the caller's job. */
export function withCaptured(existing: InboxItem[], captured: CapturedItem[]): InboxItem[] {
  const now = new Date().toISOString();
  const fresh = captured.map((item, index) => ({
    ...item,
    id: `${Date.now()}-${index}`,
    done: false,
    createdAt: now,
  }));
  return [...fresh, ...existing];
}
