import 'dart:convert';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:yapping_core/yapping_core.dart';

/// AI Inbox entry: a captured intent plus its embedding vector, once the
/// Memory Engine has processed it.
class InboxItem {
  final String id;
  final CapturedItem item;
  final bool done;
  final DateTime createdAt;
  final List<double>? vector;

  const InboxItem({
    required this.id,
    required this.item,
    required this.done,
    required this.createdAt,
    this.vector,
  });

  InboxItem copyWith({bool? done, List<double>? vector}) => InboxItem(
        id: id,
        item: item,
        done: done ?? this.done,
        createdAt: createdAt,
        vector: vector ?? this.vector,
      );
}

class RelatedDisplay {
  final String id;
  final String title;
  final double score;

  const RelatedDisplay({required this.id, required this.title, required this.score});
}

/// SQLite-backed memory store (v0.5) — replaces the v0.3 shared_preferences
/// JSON inbox. Tables per spec/memory-action-contract.md: memory_items,
/// memory_links.
class MemoryStore {
  static const _legacyInboxKey = 'yapping.inbox.v1';
  static const _maxItems = 500;

  final Database _db;

  MemoryStore._(this._db);

  static Future<MemoryStore> open() async {
    final dir = await getApplicationSupportDirectory();
    final db = sqlite3.open('${dir.path}/yapping.db');
    db.execute('''
      CREATE TABLE IF NOT EXISTS memory_items (
        id TEXT PRIMARY KEY,
        json TEXT NOT NULL,
        done INTEGER NOT NULL,
        createdAt TEXT NOT NULL,
        vector TEXT
      )
    ''');
    db.execute('''
      CREATE TABLE IF NOT EXISTS memory_links (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        itemA TEXT NOT NULL,
        itemB TEXT NOT NULL,
        score REAL NOT NULL
      )
    ''');
    final store = MemoryStore._(db);
    await store._migrateLegacyInbox();
    return store;
  }

  /// One-time migration of the v0.3 shared_preferences JSON inbox.
  Future<void> _migrateLegacyInbox() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_legacyInboxKey);
    if (raw == null) return;
    try {
      final legacy = jsonDecode(raw) as List<dynamic>;
      for (final entry in legacy) {
        final map = entry as Map<String, dynamic>;
        final item = CapturedItem.fromJson(map['item'] as Map<String, dynamic>);
        _db.execute(
          'INSERT OR REPLACE INTO memory_items (id, json, done, createdAt, vector) '
          'VALUES (?, ?, ?, ?, NULL)',
          [
            map['id'],
            jsonEncode(item.toJson()),
            (map['done'] as bool? ?? false) ? 1 : 0,
            map['createdAt'],
          ],
        );
      }
    } catch (_) {
      // Corrupt legacy data — nothing to migrate.
    }
    await prefs.remove(_legacyInboxKey);
  }

  List<InboxItem> readAll() {
    final rows = _db.select(
      'SELECT id, json, done, createdAt, vector FROM memory_items '
      'ORDER BY createdAt DESC LIMIT ?',
      [_maxItems],
    );
    return rows.map((row) {
      final vectorRaw = row['vector'] as String?;
      return InboxItem(
        id: row['id'] as String,
        item: CapturedItem.fromJson(jsonDecode(row['json'] as String) as Map<String, dynamic>),
        done: (row['done'] as int) == 1,
        createdAt: DateTime.parse(row['createdAt'] as String),
        vector: vectorRaw == null
            ? null
            : (jsonDecode(vectorRaw) as List<dynamic>)
                .map((e) => (e as num).toDouble())
                .toList(),
      );
    }).toList();
  }

  void upsert(InboxItem entry) {
    _db.execute(
      'INSERT OR REPLACE INTO memory_items (id, json, done, createdAt, vector) '
      'VALUES (?, ?, ?, ?, ?)',
      [
        entry.id,
        jsonEncode(entry.item.toJson()),
        entry.done ? 1 : 0,
        entry.createdAt.toIso8601String(),
        entry.vector != null ? jsonEncode(entry.vector) : null,
      ],
    );
  }

  void delete(String id) {
    _db.execute('DELETE FROM memory_items WHERE id = ?', [id]);
    _db.execute('DELETE FROM memory_links WHERE itemA = ? OR itemB = ?', [id, id]);
  }

  void clear() {
    _db.execute('DELETE FROM memory_items');
    _db.execute('DELETE FROM memory_links');
  }

  /// Vectors for every item that has one, excluding [excludeId] (the new item
  /// being linked, so it never links to itself).
  List<VectorCandidate> vectorCandidates({String? excludeId}) {
    final rows = _db.select('SELECT id, vector FROM memory_items WHERE vector IS NOT NULL');
    return rows.where((row) => row['id'] != excludeId).map((row) {
      final vector = (jsonDecode(row['vector'] as String) as List<dynamic>)
          .map((e) => (e as num).toDouble())
          .toList();
      return VectorCandidate(id: row['id'] as String, vector: vector);
    }).toList();
  }

  void saveLinks(String itemId, List<RelatedItem> related) {
    for (final r in related) {
      _db.execute(
        'INSERT INTO memory_links (itemA, itemB, score) VALUES (?, ?, ?)',
        [itemId, r.id, r.score],
      );
    }
  }

  /// Related items for display, resolved to titles from the current item list.
  List<RelatedDisplay> relatedTitles(String id) {
    final rows = _db.select(
      'SELECT itemA, itemB, score FROM memory_links WHERE itemA = ? OR itemB = ?',
      [id, id],
    );
    if (rows.isEmpty) return [];
    final byId = {for (final item in readAll()) item.id: item.item.title};
    final related = <RelatedDisplay>[];
    for (final row in rows) {
      final a = row['itemA'] as String;
      final b = row['itemB'] as String;
      final partnerId = a == id ? b : a;
      final title = byId[partnerId];
      if (title != null) {
        related.add(RelatedDisplay(id: partnerId, title: title, score: row['score'] as double));
      }
    }
    related.sort((x, y) => y.score.compareTo(x.score));
    return related;
  }

  void close() => _db.dispose();
}
