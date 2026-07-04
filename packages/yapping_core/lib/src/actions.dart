import 'capture.dart';
import 'dates.dart';

/// Action engine (pure part): plan platform actions from captured items and
/// build the portable artifacts (Google Calendar URL, mailto URL, .ics).
/// Apps only perform the final open/save/EventKit call.
/// Spec: spec/memory-action-contract.md.

enum PlannedActionType { reminder, calendar }

class PlannedAction {
  final PlannedActionType type;
  final String title;
  final DateTime start;
  final bool hasTime;

  const PlannedAction({
    required this.type,
    required this.title,
    required this.start,
    required this.hasTime,
  });
}

DateTime _defaultStart(DateTime now) =>
    DateTime(now.year, now.month, now.day + 1, 9);

/// Reminder for tasks/reminders, calendar for events, null otherwise.
PlannedAction? planAction(CapturedItem item, DateTime now) {
  final type = switch (item.kind) {
    CapturedKind.task || CapturedKind.reminder => PlannedActionType.reminder,
    CapturedKind.event => PlannedActionType.calendar,
    _ => null,
  };
  if (type == null) return null;

  final resolved = item.due != null ? resolveSpokenDate(item.due!, now) : null;
  return PlannedAction(
    type: type,
    title: item.title,
    start: resolved?.date ?? _defaultStart(now),
    hasTime: resolved?.hasTime ?? true,
  );
}

String _pad(int value) => value.toString().padLeft(2, '0');

String _formatLocalDate(DateTime date) =>
    '${date.year}${_pad(date.month)}${_pad(date.day)}';

String _formatLocalDateTime(DateTime date) =>
    '${_formatLocalDate(date)}T${_pad(date.hour)}${_pad(date.minute)}${_pad(date.second)}';

String buildGoogleCalendarUrl(
  String title,
  DateTime start,
  bool hasTime, {
  String? details,
}) {
  final String dates;
  if (hasTime) {
    final end = start.add(const Duration(hours: 1));
    dates = '${_formatLocalDateTime(start)}/${_formatLocalDateTime(end)}';
  } else {
    final end = start.add(const Duration(days: 1));
    dates = '${_formatLocalDate(start)}/${_formatLocalDate(end)}';
  }
  final params = <String, String>{
    'action': 'TEMPLATE',
    'text': title,
    'dates': dates,
    if (details != null) 'details': details,
  };
  return Uri.parse('https://calendar.google.com/calendar/render')
      .replace(queryParameters: params)
      .toString();
}

String buildMailtoUrl(String subject, String body) {
  String encode(String value) => Uri.encodeComponent(value);
  return 'mailto:?subject=${encode(subject)}&body=${encode(body)}';
}

/// Minimal RFC 5545 event; uid/stamp injected for deterministic tests.
String buildIcsEvent(
  String title,
  DateTime start,
  bool hasTime,
  String uid,
  DateTime stamp, {
  String? details,
}) {
  String escapeText(String value) => value
      .replaceAll('\\', r'\\')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,')
      .replaceAll('\n', r'\n');

  final String dtStart;
  final String dtEnd;
  if (hasTime) {
    final end = start.add(const Duration(hours: 1));
    dtStart = 'DTSTART:${_formatLocalDateTime(start)}';
    dtEnd = 'DTEND:${_formatLocalDateTime(end)}';
  } else {
    final end = start.add(const Duration(days: 1));
    dtStart = 'DTSTART;VALUE=DATE:${_formatLocalDate(start)}';
    dtEnd = 'DTEND;VALUE=DATE:${_formatLocalDate(end)}';
  }

  final lines = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Yapping//EN',
    'BEGIN:VEVENT',
    'UID:$uid',
    'DTSTAMP:${_formatLocalDateTime(stamp)}',
    dtStart,
    dtEnd,
    'SUMMARY:${escapeText(title)}',
    if (details != null) 'DESCRIPTION:${escapeText(details)}',
    'END:VEVENT',
    'END:VCALENDAR',
  ];
  return '${lines.join('\r\n')}\r\n';
}
