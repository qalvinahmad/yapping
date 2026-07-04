import Foundation

/// Spoken-date resolution: capture stores "due" exactly as spoken; actions
/// resolve it to a real date at action time. Indonesian + English.
/// Spec: spec/memory-action-contract.md.

public struct ResolvedDate: Sendable, Equatable {
    public let date: Date
    public let hasTime: Bool
}

// getDay()-style: 0 = Sunday … 6 = Saturday.
private let weekdays: [String: Int] = [
    "minggu": 0, "ahad": 0, "sunday": 0,
    "senin": 1, "monday": 1,
    "selasa": 2, "tuesday": 2,
    "rabu": 3, "wednesday": 3,
    "kamis": 4, "thursday": 4,
    "jumat": 5, "jum'at": 5, "friday": 5,
    "sabtu": 6, "saturday": 6,
]

private let calendar = Calendar(identifier: .gregorian)

private func atMidnight(_ date: Date) -> Date {
    calendar.startOfDay(for: date)
}

private func addDays(_ date: Date, _ days: Int) -> Date {
    calendar.date(byAdding: .day, value: days, to: date) ?? date
}

/// 0 = Sunday … 6 = Saturday, matching the `weekdays` table above.
private func dayOfWeek(_ date: Date) -> Int {
    calendar.component(.weekday, from: date) - 1
}

private struct TimeMatch {
    let hours: Int
    let minutes: Int
}

private func firstMatch(_ pattern: String, in text: String) -> [String?]? {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    else { return nil }
    let range = NSRange(text.startIndex..., in: text)
    guard let match = regex.firstMatch(in: text, range: range) else { return nil }
    return (0 ..< match.numberOfRanges).map { index in
        guard let r = Range(match.range(at: index), in: text) else { return nil }
        return String(text[r])
    }
}

private func parseTime(_ text: String) -> TimeMatch? {
    // "15:00" / "15.30"
    if let m = firstMatch(#"\b(\d{1,2})[:.](\d{2})\b"#, in: text),
        let hours = Int(m[1] ?? ""), let minutes = Int(m[2] ?? ""),
        hours < 24, minutes < 60
    {
        return TimeMatch(hours: hours, minutes: minutes)
    }
    // id: "jam 3", "jam 3 sore", "jam 8 malam", "jam 9 pagi"
    if let m = firstMatch(#"\bjam\s+(\d{1,2})(?:\s*(pagi|siang|sore|malam))?"#, in: text),
        let raw = Int(m[1] ?? "")
    {
        var hours = raw % 24
        let period = m[2]?.lowercased()
        if (period == "sore" || period == "malam"), hours < 12 { hours += 12 }
        return TimeMatch(hours: hours, minutes: 0)
    }
    // en: "at 3pm", "3 pm"
    if let m = firstMatch(#"\b(?:at\s+)?(\d{1,2})\s*(am|pm)\b"#, in: text),
        let raw = Int(m[1] ?? "")
    {
        var hours = raw % 12
        if m[2]?.lowercased() == "pm" { hours += 12 }
        return TimeMatch(hours: hours, minutes: 0)
    }
    if let m = firstMatch(#"\bat\s+(\d{1,2})\b"#, in: text), let hours = Int(m[1] ?? ""),
        hours < 24
    {
        return TimeMatch(hours: hours, minutes: 0)
    }
    return nil
}

/// Resolve a spoken due phrase relative to `now`. Nil when unparseable.
public func resolveSpokenDate(_ due: String, _ now: Date) -> ResolvedDate? {
    let text = due.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !text.isEmpty else { return nil }

    var day: Date?
    if text.range(of: #"\b(hari ini|today)\b"#, options: .regularExpression) != nil {
        day = atMidnight(now)
    } else if text.range(of: #"\b(besok|tomorrow)\b"#, options: .regularExpression) != nil {
        day = addDays(atMidnight(now), 1)
    } else if text.range(of: #"\blusa\b"#, options: .regularExpression) != nil {
        day = addDays(atMidnight(now), 2)
    } else if text.range(of: #"\b(minggu depan|next week)\b"#, options: .regularExpression)
        != nil
    {
        day = addDays(atMidnight(now), 7)
    } else {
        for (name, weekday) in weekdays {
            if text.range(of: "\\b\(NSRegularExpression.escapedPattern(for: name))\\b",
                options: .regularExpression) != nil
            {
                var delta = (weekday - dayOfWeek(now) + 7) % 7
                if delta == 0 { delta = 7 } // strictly after today
                day = addDays(atMidnight(now), delta)
                break
            }
        }
    }

    let time = parseTime(text)
    guard day != nil || time != nil else { return nil }
    let base = day ?? atMidnight(now) // time-only defaults to today
    if let time {
        let combined = calendar.date(
            bySettingHour: time.hours, minute: time.minutes, second: 0, of: base) ?? base
        return ResolvedDate(date: combined, hasTime: true)
    }
    return ResolvedDate(date: base, hasTime: false)
}
