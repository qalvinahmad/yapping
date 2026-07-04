import EventKit
import Foundation
import YappingCore

#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

enum ActionEngineError: Error, LocalizedError {
    case accessDenied

    var errorDescription: String? {
        "Permission denied. Grant access in System Settings to use this action."
    }
}

/// Native action engine: real Reminders/Calendar entries via EventKit (not a
/// web-URL fallback), plus a plain mailto: open for email drafts.
@MainActor
final class ActionEngine {
    private let eventStore = EKEventStore()

    private func requestReminderAccess() async -> Bool {
        if #available(iOS 17.0, macOS 14.0, *) {
            return (try? await eventStore.requestFullAccessToReminders()) ?? false
        }
        return await withCheckedContinuation { continuation in
            eventStore.requestAccess(to: .reminder) { granted, _ in
                continuation.resume(returning: granted)
            }
        }
    }

    private func requestCalendarAccess() async -> Bool {
        if #available(iOS 17.0, macOS 14.0, *) {
            return (try? await eventStore.requestFullAccessToEvents()) ?? false
        }
        return await withCheckedContinuation { continuation in
            eventStore.requestAccess(to: .event) { granted, _ in
                continuation.resume(returning: granted)
            }
        }
    }

    /// Adds a real Reminders.app entry with an alarm at the resolved due time.
    func addReminder(title: String, due: Date, notes: String?) async throws {
        guard await requestReminderAccess() else { throw ActionEngineError.accessDenied }
        let reminder = EKReminder(eventStore: eventStore)
        reminder.title = title
        reminder.notes = notes
        reminder.calendar = eventStore.defaultCalendarForNewReminders()
        reminder.dueDateComponents = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute], from: due)
        reminder.addAlarm(EKAlarm(absoluteDate: due))
        try eventStore.save(reminder, commit: true)
    }

    /// Adds a real Calendar.app event.
    func addCalendarEvent(title: String, start: Date, hasTime: Bool, notes: String?) async throws {
        guard await requestCalendarAccess() else { throw ActionEngineError.accessDenied }
        let event = EKEvent(eventStore: eventStore)
        event.title = title
        event.notes = notes
        event.calendar = eventStore.defaultCalendarForNewEvents
        event.startDate = start
        event.isAllDay = !hasTime
        event.endDate =
            hasTime
            ? start.addingTimeInterval(3600)
            : Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start
        try eventStore.save(event, span: .thisEvent, commit: true)
    }

    /// Opens the system mail client with a prefilled draft.
    func openMailto(subject: String, body: String) {
        guard let url = URL(string: buildMailtoURL(subject, body)) else { return }
        #if os(macOS)
            NSWorkspace.shared.open(url)
        #else
            UIApplication.shared.open(url)
        #endif
    }
}
