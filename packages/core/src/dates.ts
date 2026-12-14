/**
 * Spoken-date resolution: capture stores "due" exactly as spoken; actions
 * resolve it to a real date at action time. Indonesian + English.
 * Spec: spec/memory-action-contract.md.
 */

export interface ResolvedDate {
  date: Date;
  hasTime: boolean;
}

const WEEKDAYS: Record<string, number> = {
  // JS getDay(): 0=Sunday … 6=Saturday
  minggu: 0,
  ahad: 0,
  sunday: 0,
  senin: 1,
  monday: 1,
  selasa: 2,
  tuesday: 2,
  rabu: 3,
  wednesday: 3,
  kamis: 4,
  thursday: 4,
  jumat: 5,
  "jum'at": 5,
  friday: 5,
  sabtu: 6,
  saturday: 6,
};

function atMidnight(date: Date): Date {
  return new Date(date.getFullYear(), date.getMonth(), date.getDate());
}

function addDays(date: Date, days: number): Date {
  const result = new Date(date);
  result.setDate(result.getDate() + days);
  return result;
}

interface TimeMatch {
  hours: number;
  minutes: number;
}

/** "3" + "sore" -> 15. 24 means midnight at the end of the named day. */
function applyPeriod(hours: number, period?: string): number {
  switch (period?.toLowerCase()) {
    case "pagi":
    case "am":
      return hours === 12 ? 0 : hours;
    case "siang":
      return hours < 7 ? hours + 12 : hours;
    case "sore":
    case "pm":
      return hours < 12 ? hours + 12 : hours;
    case "malam":
      if (hours === 12) return 24;
      return hours >= 5 && hours < 12 ? hours + 12 : hours; // "jam 2 malam" = 02:00
    default:
      return hours;
  }
}

function parseTime(text: string): TimeMatch | null {
  // id: "jam 3", "jam 3.30 sore", "jam setengah 4", "pukul 15.00"
  const jam =
    /\b(?:jam|pukul)\s+(setengah\s+)?(\d{1,2})(?:[:.](\d{2}))?(?:\s*(pagi|siang|sore|malam))?/i.exec(
      text,
    );
  if (jam && Number(jam[2]) <= 24 && Number(jam[3] ?? 0) < 60) {
    const hours = applyPeriod(Number(jam[2]), jam[4]);
    return jam[1] && hours > 0
      ? { hours: hours - 1, minutes: 30 }
      : { hours, minutes: Number(jam[3] ?? 0) };
  }
  // "15:00", "15.30", "3:30 pm"
  const clock = /\b(\d{1,2})[:.](\d{2})\b(?:\s*(pagi|siang|sore|malam|am|pm)\b)?/i.exec(text);
  if (clock) {
    const hours = Number(clock[1]);
    const minutes = Number(clock[2]);
    if (hours < 24 && minutes < 60) return { hours: applyPeriod(hours, clock[3]), minutes };
  }
  // en: "at 3pm", "3 pm", "at 15"
  const ampm = /\b(?:at\s+)?(\d{1,2})\s*(am|pm)\b/i.exec(text);
  if (ampm && Number(ampm[1]) <= 12) {
    return { hours: applyPeriod(Number(ampm[1]), ampm[2]), minutes: 0 };
  }
  const at = /\bat\s+(\d{1,2})\b/i.exec(text);
  if (at) {
    const hours = Number(at[1]);
    if (hours < 24) return { hours, minutes: 0 };
  }
  return null;
}

/** Resolve a spoken due phrase relative to `now`. Null when unparseable. */
export function resolveSpokenDate(due: string, now: Date): ResolvedDate | null {
  const text = due.trim().toLowerCase();
  if (!text) return null;

  let day: Date | null = null;
  if (/\b(hari ini|today)\b/.test(text)) {
    day = atMidnight(now);
  } else if (/\b(besok|tomorrow)\b/.test(text)) {
    day = addDays(atMidnight(now), 1);
  } else if (/\blusa\b/.test(text)) {
    day = addDays(atMidnight(now), 2);
  } else if (/\b(minggu depan|next week)\b/.test(text)) {
    day = addDays(atMidnight(now), 7);
  } else {
    for (const [name, weekday] of Object.entries(WEEKDAYS)) {
      // "minggu" alone is Sunday, but "minggu depan" was matched above.
      if (new RegExp(`\\b${name}\\b`).test(text)) {
        let delta = (weekday - now.getDay() + 7) % 7;
        if (delta === 0) delta = 7; // strictly after today
        day = addDays(atMidnight(now), delta);
        break;
      }
    }
  }

  const time = parseTime(text);
  if (day === null && time === null) return null;
  const base = day ?? atMidnight(now); // time-only defaults to today
  if (time) {
    base.setHours(time.hours, time.minutes, 0, 0);
    return { date: base, hasTime: true };
  }
  return { date: base, hasTime: false };
}
