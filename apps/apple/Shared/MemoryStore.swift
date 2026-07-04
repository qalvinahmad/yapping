import Foundation
import SQLite3
import YappingCore

/// Tells sqlite3_bind_text to copy the string immediately, so passing a
/// temporary Swift-bridged C string is always safe.
private let SQLiteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// AI Inbox entry: a captured intent plus its embedding vector, once the
/// Memory Engine has processed it.
struct InboxEntry: Identifiable, Codable {
    let id: String
    let item: CapturedItem
    var done: Bool
    let createdAt: Date
    var vector: [Double]?
}

struct RelatedDisplay {
    let id: String
    let title: String
    let score: Double
}

/// SQLite3-backed memory store (v0.5) — replaces the v0.3 UserDefaults JSON
/// inbox. Tables per spec/memory-action-contract.md: memory_items,
/// memory_links. Uses the C API directly (libsqlite3, no external package).
final class MemoryStore {
    private var db: OpaquePointer?
    private static let legacyInboxKey = "yapping.inbox.v1"
    private static let maxItems = 500

    init() {
        let dir = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first!
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let path = dir.appendingPathComponent("yapping.sqlite").path
        if sqlite3_open(path, &db) != SQLITE_OK {
            db = nil
        }
        createTables()
        migrateLegacyInbox()
    }

    deinit {
        sqlite3_close(db)
    }

    private func exec(_ sql: String) {
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    private func createTables() {
        exec(
            """
            CREATE TABLE IF NOT EXISTS memory_items (
                id TEXT PRIMARY KEY,
                json TEXT NOT NULL,
                done INTEGER NOT NULL,
                createdAt TEXT NOT NULL,
                vector TEXT
            )
            """)
        exec(
            """
            CREATE TABLE IF NOT EXISTS memory_links (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                itemA TEXT NOT NULL,
                itemB TEXT NOT NULL,
                score REAL NOT NULL
            )
            """)
    }

    /// One-time migration of the v0.3 UserDefaults JSON inbox.
    private func migrateLegacyInbox() {
        let defaults = UserDefaults.standard
        guard let data = defaults.data(forKey: Self.legacyInboxKey) else { return }
        if let legacy = try? JSONDecoder().decode([InboxEntry].self, from: data) {
            for entry in legacy { upsert(entry) }
        }
        defaults.removeObject(forKey: Self.legacyInboxKey)
    }

    func readAll() -> [InboxEntry] {
        var entries: [InboxEntry] = []
        var stmt: OpaquePointer?
        let sql = "SELECT id, json, done, createdAt, vector FROM memory_items " +
            "ORDER BY createdAt DESC LIMIT \(Self.maxItems)"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        let formatter = ISO8601DateFormatter()
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let idC = sqlite3_column_text(stmt, 0),
                let jsonC = sqlite3_column_text(stmt, 1),
                let createdC = sqlite3_column_text(stmt, 3)
            else { continue }

            let id = String(cString: idC)
            guard let jsonData = String(cString: jsonC).data(using: .utf8),
                let item = try? JSONDecoder().decode(CapturedItem.self, from: jsonData)
            else { continue }
            let done = sqlite3_column_int(stmt, 2) == 1
            let createdAt = formatter.date(from: String(cString: createdC)) ?? Date()

            var vector: [Double]?
            if let vecC = sqlite3_column_text(stmt, 4),
                let vecData = String(cString: vecC).data(using: .utf8)
            {
                vector = try? JSONDecoder().decode([Double].self, from: vecData)
            }

            entries.append(
                InboxEntry(id: id, item: item, done: done, createdAt: createdAt, vector: vector))
        }
        return entries
    }

    func upsert(_ entry: InboxEntry) {
        guard let itemData = try? JSONEncoder().encode(entry.item),
            let itemJSON = String(data: itemData, encoding: .utf8)
        else { return }
        let createdAt = ISO8601DateFormatter().string(from: entry.createdAt)
        var vectorJSON: String?
        if let vector = entry.vector, let data = try? JSONEncoder().encode(vector) {
            vectorJSON = String(data: data, encoding: .utf8)
        }

        var stmt: OpaquePointer?
        let sql =
            "INSERT OR REPLACE INTO memory_items (id, json, done, createdAt, vector) " +
            "VALUES (?, ?, ?, ?, ?)"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, entry.id, -1, SQLiteTransient)
        sqlite3_bind_text(stmt, 2, itemJSON, -1, SQLiteTransient)
        sqlite3_bind_int(stmt, 3, entry.done ? 1 : 0)
        sqlite3_bind_text(stmt, 4, createdAt, -1, SQLiteTransient)
        if let vectorJSON {
            sqlite3_bind_text(stmt, 5, vectorJSON, -1, SQLiteTransient)
        } else {
            sqlite3_bind_null(stmt, 5)
        }
        sqlite3_step(stmt)
    }

    func delete(_ id: String) {
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "DELETE FROM memory_items WHERE id = ?", -1, &stmt, nil)
            == SQLITE_OK
        {
            sqlite3_bind_text(stmt, 1, id, -1, SQLiteTransient)
            sqlite3_step(stmt)
        }
        sqlite3_finalize(stmt)

        stmt = nil
        if sqlite3_prepare_v2(
            db, "DELETE FROM memory_links WHERE itemA = ? OR itemB = ?", -1, &stmt, nil)
            == SQLITE_OK
        {
            sqlite3_bind_text(stmt, 1, id, -1, SQLiteTransient)
            sqlite3_bind_text(stmt, 2, id, -1, SQLiteTransient)
            sqlite3_step(stmt)
        }
        sqlite3_finalize(stmt)
    }

    func clear() {
        exec("DELETE FROM memory_items")
        exec("DELETE FROM memory_links")
    }

    /// Vectors for every item that has one, excluding [excludeId] (the new
    /// item being linked, so it never links to itself).
    func vectorCandidates(excludeId: String? = nil) -> [VectorCandidate] {
        var result: [VectorCandidate] = []
        var stmt: OpaquePointer?
        let sql = "SELECT id, vector FROM memory_items WHERE vector IS NOT NULL"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let idC = sqlite3_column_text(stmt, 0), let vecC = sqlite3_column_text(stmt, 1)
            else { continue }
            let id = String(cString: idC)
            if id == excludeId { continue }
            guard let data = String(cString: vecC).data(using: .utf8),
                let vector = try? JSONDecoder().decode([Double].self, from: data)
            else { continue }
            result.append(VectorCandidate(id: id, vector: vector))
        }
        return result
    }

    func saveLinks(_ itemId: String, _ related: [RelatedItem]) {
        for r in related {
            var stmt: OpaquePointer?
            let sql = "INSERT INTO memory_links (itemA, itemB, score) VALUES (?, ?, ?)"
            guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { continue }
            sqlite3_bind_text(stmt, 1, itemId, -1, SQLiteTransient)
            sqlite3_bind_text(stmt, 2, r.id, -1, SQLiteTransient)
            sqlite3_bind_double(stmt, 3, r.score)
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
        }
    }

    /// Related items for display, resolved to titles from the current item list.
    func relatedTitles(_ id: String) -> [RelatedDisplay] {
        var pairs: [(partner: String, score: Double)] = []
        var stmt: OpaquePointer?
        let sql = "SELECT itemA, itemB, score FROM memory_links WHERE itemA = ? OR itemB = ?"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        sqlite3_bind_text(stmt, 1, id, -1, SQLiteTransient)
        sqlite3_bind_text(stmt, 2, id, -1, SQLiteTransient)
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let aC = sqlite3_column_text(stmt, 0), let bC = sqlite3_column_text(stmt, 1)
            else { continue }
            let a = String(cString: aC)
            let b = String(cString: bC)
            let score = sqlite3_column_double(stmt, 2)
            pairs.append((partner: a == id ? b : a, score: score))
        }
        sqlite3_finalize(stmt)
        guard !pairs.isEmpty else { return [] }

        let byId = Dictionary(uniqueKeysWithValues: readAll().map { ($0.id, $0.item.title) })
        return
            pairs
            .compactMap { pair -> RelatedDisplay? in
                guard let title = byId[pair.partner] else { return nil }
                return RelatedDisplay(id: pair.partner, title: title, score: pair.score)
            }
            .sorted { $0.score > $1.score }
    }
}
