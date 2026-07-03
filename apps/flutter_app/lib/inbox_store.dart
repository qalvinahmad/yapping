import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:yapping_core/yapping_core.dart';

/// AI Inbox: captured intents persisted in shared_preferences (Memory Engine v1).
class InboxItem {
  final String id;
  final CapturedItem item;
  final bool done;
  final DateTime createdAt;

  const InboxItem({
    required this.id,
    required this.item,
    required this.done,
    required this.createdAt,
  });

  InboxItem copyWith({bool? done}) => InboxItem(
        id: id,
        item: item,
        done: done ?? this.done,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'item': item.toJson(),
        'done': done,
        'createdAt': createdAt.toIso8601String(),
      };

  factory InboxItem.fromJson(Map<String, dynamic> json) => InboxItem(
        id: json['id'] as String,
        item: CapturedItem.fromJson(json['item'] as Map<String, dynamic>),
        done: json['done'] as bool? ?? false,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
}

class InboxStore {
  static const _inboxKey = 'yapping.inbox.v1';
  static const _maxItems = 500;

  final SharedPreferences _prefs;

  InboxStore(this._prefs);

  List<InboxItem> read() {
    final raw = _prefs.getString(_inboxKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => InboxItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> write(List<InboxItem> items) => _prefs.setString(
        _inboxKey,
        jsonEncode(items.take(_maxItems).map((e) => e.toJson()).toList()),
      );

  Future<void> clear() async {
    await _prefs.remove(_inboxKey);
  }

  /// Prepend captured intents as fresh inbox items.
  static List<InboxItem> withCaptured(
    List<InboxItem> existing,
    List<CapturedItem> captured,
  ) {
    final now = DateTime.now();
    final fresh = captured
        .map((item) => InboxItem(
              id: '${now.microsecondsSinceEpoch}-${item.hashCode}',
              item: item,
              done: false,
              createdAt: now,
            ))
        .toList();
    return [...fresh, ...existing];
  }
}
