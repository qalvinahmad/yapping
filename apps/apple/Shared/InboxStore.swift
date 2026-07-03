import Foundation
import YappingCore

/// AI Inbox: captured intents persisted in UserDefaults (Memory Engine v1).
struct InboxEntry: Identifiable, Codable {
    let id: String
    let item: CapturedItem
    var done: Bool
    let createdAt: Date
}

struct InboxStore {
    private let defaults = UserDefaults.standard
    private static let inboxKey = "yapping.inbox.v1"
    private static let maxItems = 500

    func read() -> [InboxEntry] {
        guard let data = defaults.data(forKey: Self.inboxKey),
            let entries = try? JSONDecoder().decode([InboxEntry].self, from: data)
        else { return [] }
        return entries
    }

    func write(_ entries: [InboxEntry]) {
        guard let data = try? JSONEncoder().encode(Array(entries.prefix(Self.maxItems)))
        else { return }
        defaults.set(data, forKey: Self.inboxKey)
    }

    func clear() {
        defaults.removeObject(forKey: Self.inboxKey)
    }

    /// Prepend captured intents as fresh inbox entries.
    static func withCaptured(
        _ existing: [InboxEntry], _ captured: [CapturedItem]
    ) -> [InboxEntry] {
        let now = Date()
        let fresh = captured.map { item in
            InboxEntry(id: UUID().uuidString, item: item, done: false, createdAt: now)
        }
        return fresh + existing
    }
}
