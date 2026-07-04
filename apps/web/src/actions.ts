import { buildGoogleCalendarUrl, buildIcsEvent, buildMailtoUrl, planAction } from "@yapping/core";

import type { InboxItem } from "./db.js";

/** What the Action Engine offers for a given inbox item, resolved once for the UI. */
export type ItemAction =
  | { kind: "reminder"; title: string; start: Date; hasTime: boolean }
  | { kind: "calendar"; title: string; start: Date; hasTime: boolean };

export function resolveAction(item: InboxItem): ItemAction | null {
  const planned = planAction(item, new Date());
  if (!planned) return null;
  return { kind: planned.type, title: planned.title, start: planned.start, hasTime: planned.hasTime };
}

/** Reminders have no browser API — download a .ics the user's calendar app can import. */
export function downloadReminderIcs(item: InboxItem, action: ItemAction): void {
  const ics = buildIcsEvent(action.title, action.start, action.hasTime, item.id, new Date(), item.details);
  const blob = new Blob([ics], { type: "text/calendar;charset=utf-8" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = `${action.title.replace(/[^\w\- ]/g, "").trim() || "reminder"}.ics`;
  link.click();
  URL.revokeObjectURL(url);
}

export function openGoogleCalendar(action: ItemAction, details?: string): void {
  const url = buildGoogleCalendarUrl(action.title, action.start, action.hasTime, details);
  window.open(url, "_blank", "noopener");
}

export function openMailto(item: InboxItem): void {
  const url = buildMailtoUrl(item.title, item.details ?? "");
  window.location.href = url;
}
