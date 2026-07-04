/// Spoken-date resolution: capture stores "due" exactly as spoken; actions
/// resolve it to a real date at action time. Indonesian + English.
/// Spec: spec/memory-action-contract.md.
library;

class ResolvedDate {
  final DateTime date;
  final bool hasTime;

  const ResolvedDate({required this.date, required this.hasTime});
}

// DateTime.weekday: 1=Monday … 7=Sunday
const _weekdays = <String, int>{
  'senin': 1,
  'monday': 1,
  'selasa': 2,
  'tuesday': 2,
  'rabu': 3,
  'wednesday': 3,
  'kamis': 4,
  'thursday': 4,
  'jumat': 5,
  "jum'at": 5,
  'friday': 5,
  'sabtu': 6,
  'saturday': 6,
  'minggu': 7,
  'ahad': 7,
  'sunday': 7,
};

DateTime _atMidnight(DateTime date) => DateTime(date.year, date.month, date.day);

({int hours, int minutes})? _parseTime(String text) {
  // "15:00" / "15.30"
  final clock = RegExp(r'\b(\d{1,2})[:.](\d{2})\b').firstMatch(text);
  if (clock != null) {
    final hours = int.parse(clock.group(1)!);
    final minutes = int.parse(clock.group(2)!);
    if (hours < 24 && minutes < 60) return (hours: hours, minutes: minutes);
  }
  // id: "jam 3", "jam 3 sore", "jam 8 malam", "jam 9 pagi"
  final jam = RegExp(r'\bjam\s+(\d{1,2})(?:\s*(pagi|siang|sore|malam))?',
          caseSensitive: false)
      .firstMatch(text);
  if (jam != null) {
    var hours = int.parse(jam.group(1)!) % 24;
    final period = jam.group(2)?.toLowerCase();
    if ((period == 'sore' || period == 'malam') && hours < 12) hours += 12;
    return (hours: hours, minutes: 0);
  }
  // en: "at 3pm", "3 pm"
  final ampm = RegExp(r'\b(?:at\s+)?(\d{1,2})\s*(am|pm)\b', caseSensitive: false)
      .firstMatch(text);
  if (ampm != null) {
    var hours = int.parse(ampm.group(1)!) % 12;
    if (ampm.group(2)!.toLowerCase() == 'pm') hours += 12;
    return (hours: hours, minutes: 0);
  }
  final at = RegExp(r'\bat\s+(\d{1,2})\b', caseSensitive: false).firstMatch(text);
  if (at != null) {
    final hours = int.parse(at.group(1)!);
    if (hours < 24) return (hours: hours, minutes: 0);
  }
  return null;
}

/// Resolve a spoken due phrase relative to [now]. Null when unparseable.
ResolvedDate? resolveSpokenDate(String due, DateTime now) {
  final text = due.trim().toLowerCase();
  if (text.isEmpty) return null;

  DateTime? day;
  if (RegExp(r'\b(hari ini|today)\b').hasMatch(text)) {
    day = _atMidnight(now);
  } else if (RegExp(r'\b(besok|tomorrow)\b').hasMatch(text)) {
    day = _atMidnight(now).add(const Duration(days: 1));
  } else if (RegExp(r'\blusa\b').hasMatch(text)) {
    day = _atMidnight(now).add(const Duration(days: 2));
  } else if (RegExp(r'\b(minggu depan|next week)\b').hasMatch(text)) {
    day = _atMidnight(now).add(const Duration(days: 7));
  } else {
    for (final entry in _weekdays.entries) {
      // "minggu" alone is Sunday, but "minggu depan" was matched above.
      if (RegExp('\\b${RegExp.escape(entry.key)}\\b').hasMatch(text)) {
        var delta = (entry.value - now.weekday + 7) % 7;
        if (delta == 0) delta = 7; // strictly after today
        day = _atMidnight(now).add(Duration(days: delta));
        break;
      }
    }
  }

  final time = _parseTime(text);
  if (day == null && time == null) return null;
  final base = day ?? _atMidnight(now); // time-only defaults to today
  if (time != null) {
    return ResolvedDate(
      date: DateTime(base.year, base.month, base.day, time.hours, time.minutes),
      hasTime: true,
    );
  }
  return ResolvedDate(date: base, hasTime: false);
}
