/// F-122 — the handoff reminder: one moment per person, off until chosen.
///
/// The server decides and writes every reminder (`handoff_reminders_due`);
/// this side names the choices, says what each one means and decides when the
/// calendar offers them. The due rule is repeated here because the sheet's
/// sentences promise it — `handoff_reminder_mirror_test` reads the migration
/// and pins the two.
library;

import 'date_math.dart';

/// The one moment a person picked. [wire] is `notification_prefs.handoff_moment`.
enum HandoffMoment {
  /// The evening before, 19:00.
  eve('eve'),

  /// The morning of the day, 08:00.
  morning('morning'),

  oneHour('h1'),
  twoHours('h2'),
  threeHours('h3');

  final String wire;
  const HandoffMoment(this.wire);

  /// Hours before the handoff, or null for the two fixed moments.
  int? get hoursBefore => switch (this) {
        oneHour => 1,
        twoHours => 2,
        threeHours => 3,
        _ => null,
      };

  /// Null for "off" and for a moment this build does not know.
  static HandoffMoment? fromWire(String? wire) =>
      values.where((m) => m.wire == wire).firstOrNull;
}

/// One planned day as the offer needs it: the date, the lane (F-07) and the
/// effective carer.
class HandoffReminderDay {
  final DateTime date;
  final int? childId;
  final int? effectiveParentId;
  const HandoffReminderDay(
      {required this.date, this.childId, required this.effectiveParentId});
}

abstract final class HandoffReminderRules {
  static const eveHour = 19;
  static const morningHour = 8;

  /// A morning reminder for a handoff before this hour goes on the eve: at
  /// 08:00 the child would already be at the door.
  static const morningNeedsHandoffFrom = 9;

  /// An hours-before reminder never rings before this hour; it goes on the eve.
  static const earliestHour = 7;

  /// The calendar offers the reminder only to somebody with a handoff of
  /// their own this close: the offer has to be about something.
  static const offerWindowDays = 14;

  /// When the reminder for a handoff on [day] is due, as a São Paulo wall
  /// clock. [time] is the plan's handoff time, null on most days.
  static DateTime dueAt(HandoffMoment moment, DateTime day,
      {({int hour, int minute})? time}) {
    final eve = DateTime(day.year, day.month, day.day - 1, eveHour);
    final morning = DateTime(day.year, day.month, day.day, morningHour);
    final hours = moment.hoursBefore;
    if (moment == HandoffMoment.eve) return eve;
    if (hours == null) {
      return time != null && time.hour < morningNeedsHandoffFrom
          ? eve
          : morning;
    }
    if (time == null) return morning;
    final minutes = (time.hour - hours) * 60 + time.minute;
    return minutes < earliestHour * 60
        ? eve
        : DateTime(day.year, day.month, day.day, 0, minutes);
  }

  /// Whether [me] is one of the two ends of a handoff in
  /// `[today, today + offerWindowDays]`. [days] holds yesterday on, in every
  /// lane; a day whose eve has no plan is not a handoff, as on the server.
  static bool hasOwnHandoff({
    required int me,
    required Iterable<HandoffReminderDay> days,
    required DateTime today,
  }) {
    final floor = dateOnly(today);
    final last = DateTime(floor.year, floor.month, floor.day + offerWindowDays);
    final carer = <(int?, DateTime), int?>{
      for (final d in days) (d.childId, dateOnly(d.date)): d.effectiveParentId,
    };
    for (final MapEntry(key: (lane, day), value: to) in carer.entries) {
      if (day.isBefore(floor) || day.isAfter(last)) continue;
      final from = carer[(lane, DateTime(day.year, day.month, day.day - 1))];
      if (to == null || from == null || to == from) continue;
      if (to == me || from == me) return true;
    }
    return false;
  }
}
