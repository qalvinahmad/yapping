import 'package:url_launcher/url_launcher.dart';
import 'package:yapping_core/yapping_core.dart';

import 'memory_store.dart';

/// What the Action Engine offers for a given inbox item, resolved once for
/// the UI. Portable fallback (no native EventKit-style API on Flutter
/// desktop/mobile without extra platform channels): reminders and events
/// both go through Google Calendar; email through the system mail client.
enum ItemActionKind { reminder, calendar }

class ItemAction {
  final ItemActionKind kind;
  final PlannedAction planned;

  const ItemAction(this.kind, this.planned);
}

ItemAction? resolveAction(InboxItem entry) {
  final planned = planAction(entry.item, DateTime.now());
  if (planned == null) return null;
  final kind = planned.type == PlannedActionType.reminder
      ? ItemActionKind.reminder
      : ItemActionKind.calendar;
  return ItemAction(kind, planned);
}

Future<void> openGoogleCalendar(ItemAction action, {String? details}) async {
  final url = buildGoogleCalendarUrl(
    action.planned.title,
    action.planned.start,
    action.planned.hasTime,
    details: details,
  );
  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

Future<void> openMailto(InboxItem entry) async {
  final url = buildMailtoUrl(entry.item.title, entry.item.details ?? '');
  await launchUrl(Uri.parse(url));
}
