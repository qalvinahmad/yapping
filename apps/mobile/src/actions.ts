import { buildGoogleCalendarUrl, buildMailtoUrl, planAction } from "@yapping/core";
import { Linking } from "react-native";

import type { InboxItem } from "./db";

/** What the Action Engine offers for a given inbox item, resolved once for the UI. */
export type ItemAction =
  | { kind: "reminder"; title: string; start: Date; hasTime: boolean }
  | { kind: "calendar"; title: string; start: Date; hasTime: boolean };

export function resolveAction(item: InboxItem): ItemAction | null {
  const planned = planAction(item, new Date());
  if (!planned) return null;
  return { kind: planned.type, title: planned.title, start: planned.start, hasTime: planned.hasTime };
}

/**
 * No native EventKit-style API on React Native without extra platform
 * channels — reminders and calendar events both open Google Calendar's
 * prefilled "add event" page, which is a practical portable action.
 */
export async function openGoogleCalendar(action: ItemAction, details?: string): Promise<void> {
  const url = buildGoogleCalendarUrl(action.title, action.start, action.hasTime, details);
  await Linking.openURL(url);
}

export async function openMailto(item: InboxItem): Promise<void> {
  const url = buildMailtoUrl(item.title, item.details ?? "");
  await Linking.openURL(url);
}
