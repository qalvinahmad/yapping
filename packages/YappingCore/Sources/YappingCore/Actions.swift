import Foundation

/// Action engine (pure part): plan platform actions from captured items and
/// build the portable artifacts (Google Calendar URL, mailto URL, .ics).
/// Apps only perform the final open/save/EventKit call.
/// Spec: spec/memory-action-contract.md.

public enum PlannedActionType: Sendable {
    case reminder, calendar
}

public struct PlannedAction: Sendable {
    public let type: PlannedActionType
    public let title: String
    public let start: Date
    public let hasTime: Bool
}

private let calendar = Calendar(identifier: .gregorian)

private func defaultStart(_ now: Date) -> Date {
    let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
    return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
}

/// Reminder for tasks/reminders, calendar for events, nil otherwise.
public func planAction(_ item: CapturedItem, _ now: Date) -> PlannedAction? {
    let type: PlannedActionType?
    switch item.kind {
    case .task, .reminder: type = .reminder
    case .event: type = .calendar
    default: type = nil
    }
    guard let type else { return nil }

    let resolved = item.due.flatMap { resolveSpokenDate($0, now) }
    return PlannedAction(
        type: type,
        title: item.title,
        start: resolved?.date ?? defaultStart(now),
        hasTime: resolved?.hasTime ?? true)
}

private func pad(_ value: Int) -> String {
    value < 10 ? "0\(value)" : "\(value)"
}

private func components(_ date: Date) -> DateComponents {
    calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
}

private func formatLocalDate(_ date: Date) -> String {
    let c = components(date)
    return "\(c.year!)\(pad(c.month!))\(pad(c.day!))"
}

private func formatLocalDateTime(_ date: Date) -> String {
    let c = components(date)
    return "\(formatLocalDate(date))T\(pad(c.hour!))\(pad(c.minute!))\(pad(c.second!))"
}

public func buildGoogleCalendarURL(
    _ title: String, _ start: Date, _ hasTime: Bool, details: String? = nil
) -> String {
    var components = URLComponents(string: "https://calendar.google.com/calendar/render")!
    let dates: String
    if hasTime {
        let end = calendar.date(byAdding: .hour, value: 1, to: start) ?? start
        dates = "\(formatLocalDateTime(start))/\(formatLocalDateTime(end))"
    } else {
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        dates = "\(formatLocalDate(start))/\(formatLocalDate(end))"
    }
    var items = [
        URLQueryItem(name: "action", value: "TEMPLATE"),
        URLQueryItem(name: "text", value: title),
        URLQueryItem(name: "dates", value: dates),
    ]
    if let details { items.append(URLQueryItem(name: "details", value: details)) }
    components.queryItems = items
    return components.url!.absoluteString
}

public func buildMailtoURL(_ subject: String, _ body: String) -> String {
    let allowed = CharacterSet.alphanumerics
    func encode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
    return "mailto:?subject=\(encode(subject))&body=\(encode(body))"
}

/// Minimal RFC 5545 event; uid/stamp injected for deterministic tests.
public func buildICSEvent(
    _ title: String, _ start: Date, _ hasTime: Bool, uid: String, stamp: Date,
    details: String? = nil
) -> String {
    func escapeText(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    let dtStart: String
    let dtEnd: String
    if hasTime {
        let end = calendar.date(byAdding: .hour, value: 1, to: start) ?? start
        dtStart = "DTSTART:\(formatLocalDateTime(start))"
        dtEnd = "DTEND:\(formatLocalDateTime(end))"
    } else {
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        dtStart = "DTSTART;VALUE=DATE:\(formatLocalDate(start))"
        dtEnd = "DTEND;VALUE=DATE:\(formatLocalDate(end))"
    }

    var lines = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//Yapping//EN",
        "BEGIN:VEVENT",
        "UID:\(uid)",
        "DTSTAMP:\(formatLocalDateTime(stamp))",
        dtStart,
        dtEnd,
        "SUMMARY:\(escapeText(title))",
    ]
    if let details { lines.append("DESCRIPTION:\(escapeText(details))") }
    lines.append(contentsOf: ["END:VEVENT", "END:VCALENDAR"])
    return lines.joined(separator: "\r\n") + "\r\n"
}
