import type { CapturedItem } from "./capture.js";
import { resolveSpokenDate } from "./dates.js";

/**
 * Action engine (pure part): plan platform actions from captured items and
 * build the portable artifacts (Google Calendar URL, mailto URL, .ics).
 * Apps only perform the final open/save/EventKit call.
 * Spec: spec/memory-action-contract.md.
 */

export interface PlannedAction {
  type: "reminder" | "calendar";
  title: string;
  start: Date;
  hasTime: boolean;
}

function defaultStart(now: Date): Date {
  const start = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
  start.setHours(9, 0, 0, 0);
  return start;
}

/** Reminder for tasks/reminders, calendar for events, null otherwise. */
export function planAction(item: CapturedItem, now: Date): PlannedAction | null {
  const type =
    item.kind === "task" || item.kind === "reminder"
      ? ("reminder" as const)
      : item.kind === "event"
        ? ("calendar" as const)
        : null;
  if (type === null) return null;

  const resolved = item.due ? resolveSpokenDate(item.due, now) : null;
  return {
    type,
    title: item.title,
    start: resolved?.date ?? defaultStart(now),
    hasTime: resolved?.hasTime ?? true,
  };
}

function pad(value: number): string {
  return value.toString().padStart(2, "0");
}

function formatLocalDate(date: Date): string {
  return `${date.getFullYear()}${pad(date.getMonth() + 1)}${pad(date.getDate())}`;
}

function formatLocalDateTime(date: Date): string {
  return `${formatLocalDate(date)}T${pad(date.getHours())}${pad(date.getMinutes())}${pad(date.getSeconds())}`;
}

export function buildGoogleCalendarUrl(
  title: string,
  start: Date,
  hasTime: boolean,
  details?: string,
): string {
  let dates: string;
  if (hasTime) {
    const end = new Date(start.getTime() + 60 * 60 * 1000);
    dates = `${formatLocalDateTime(start)}/${formatLocalDateTime(end)}`;
  } else {
    const end = new Date(start);
    end.setDate(end.getDate() + 1);
    dates = `${formatLocalDate(start)}/${formatLocalDate(end)}`;
  }
  const params = new URLSearchParams({ action: "TEMPLATE", text: title, dates });
  if (details) params.set("details", details);
  return `https://calendar.google.com/calendar/render?${params.toString()}`;
}

export function buildMailtoUrl(subject: string, body: string): string {
  const encode = (value: string) => encodeURIComponent(value);
  return `mailto:?subject=${encode(subject)}&body=${encode(body)}`;
}

/** Minimal RFC 5545 event; uid/stamp injected for deterministic tests. */
export function buildIcsEvent(
  title: string,
  start: Date,
  hasTime: boolean,
  uid: string,
  stamp: Date,
  details?: string,
): string {
  const escapeText = (value: string) =>
    value.replace(/\\/g, "\\\\").replace(/;/g, "\\;").replace(/,/g, "\\,").replace(/\n/g, "\\n");

  let dtStart: string;
  let dtEnd: string;
  if (hasTime) {
    const end = new Date(start.getTime() + 60 * 60 * 1000);
    dtStart = `DTSTART:${formatLocalDateTime(start)}`;
    dtEnd = `DTEND:${formatLocalDateTime(end)}`;
  } else {
    const end = new Date(start);
    end.setDate(end.getDate() + 1);
    dtStart = `DTSTART;VALUE=DATE:${formatLocalDate(start)}`;
    dtEnd = `DTEND;VALUE=DATE:${formatLocalDate(end)}`;
  }

  const lines = [
    "BEGIN:VCALENDAR",
    "VERSION:2.0",
    "PRODID:-//Yapping//EN",
    "BEGIN:VEVENT",
    `UID:${uid}`,
    `DTSTAMP:${formatLocalDateTime(stamp)}`,
    dtStart,
    dtEnd,
    `SUMMARY:${escapeText(title)}`,
    ...(details ? [`DESCRIPTION:${escapeText(details)}`] : []),
    "END:VEVENT",
    "END:VCALENDAR",
  ];
  return lines.join("\r\n") + "\r\n";
}
