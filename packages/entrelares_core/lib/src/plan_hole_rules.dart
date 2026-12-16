/// U-76 — a hole in the MIDDLE of the plan is told.
///
/// A member's exit clears their future days (S-11), and so do the removal of
/// a pending member and the bulk/month clear (F-51). F-70's strip reads only
/// the plan's LAST day and U-40's only a WHOLE empty month, so ten empty days
/// inside a planned semester were announced by nothing.
///
/// A hole is a run of unplanned days in one lane with a planned day on BOTH
/// sides (owner, 16/12/2026): yesterday counts as the left side, so a run
/// that starts today after a planned yesterday is a hole, while the days
/// before a plan that starts in the future are not — that plan has simply not
/// begun. A run that is not closed inside what the caller knows is the plan's
/// end, F-70's case, never this one.
///
/// The strip never notifies (owner: no push, no migration) and is dismissed
/// on U-54's rhythm — 14 days, three times ([InstallHintRules.isQuiet]) —
/// because some families plan only part of the days on purpose: production
/// had two such plans among 17 on 16/12/2026.
library;

import 'date_math.dart';

/// One planned day as the rule needs it: its date and its lane (F-07 — the
/// child, or null in a single plan).
class PlanHoleDay {
  final DateTime date;
  final int? childId;
  const PlanHoleDay({required this.date, this.childId});
}

/// A run of unplanned days, [from]..[to] inclusive, in one lane.
class PlanHole {
  final int? childId;
  final DateTime from;
  final DateTime to;
  const PlanHole({required this.childId, required this.from, required this.to});

  /// How many days the run holds.
  int get days =>
      DateTime.utc(to.year, to.month, to.day)
          .difference(DateTime.utc(from.year, from.month, from.day))
          .inDays +
      1;

  /// Every day of the run, in order — the bulk editor's selection.
  List<DateTime> get dates => [
        for (var i = 0; i < days; i++)
          DateTime(from.year, from.month, from.day + i),
      ];

  @override
  bool operator ==(Object other) =>
      other is PlanHole &&
      other.childId == childId &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(childId, from, to);

  @override
  String toString() => 'PlanHole($childId, $from..$to)';
}

abstract final class PlanHoleRules {
  /// A hole must START within this many days of today (the card's window).
  static const windowDays = 60;

  /// Every hole in [lanes] that starts in `[today, today + windowDays]`,
  /// ordered by start and then by the lanes' order.
  ///
  /// [planned] holds the planned days the caller read — from yesterday on;
  /// the calendar holds `[today, today + 91]` plus yesterday, so no query is
  /// added. [knownUntil] is the last day that read covers: a run still open
  /// there may be the plan's end, and is not reported. [lanes] are the
  /// current mode's lanes — `[null]` in a single plan, the children's ids in
  /// a per-child plan; a row of another lane is ignored.
  static List<PlanHole> holes({
    required Iterable<PlanHoleDay> planned,
    required Iterable<int?> lanes,
    required DateTime today,
    required DateTime knownUntil,
  }) {
    final floor = dateOnly(today);
    final last = dateOnly(knownUntil);
    final windowEnd = DateTime(floor.year, floor.month, floor.day + windowDays);
    final laneList = lanes.toList();
    final byLane = <int?, Set<DateTime>>{
      for (final lane in laneList) lane: <DateTime>{},
    };
    for (final day in planned) {
      byLane[day.childId]?.add(dateOnly(day.date));
    }

    final found = <(int, PlanHole)>[];
    for (var i = 0; i < laneList.length; i++) {
      final lane = laneList[i];
      final days = byLane[lane]!;
      var d = floor;
      while (!d.isAfter(windowEnd)) {
        if (days.contains(d)) {
          d = _next(d);
          continue;
        }
        final start = d;
        while (!days.contains(d) && !d.isAfter(last)) {
          d = _next(d);
        }
        // Still open at the end of what we know: the plan may end here.
        if (d.isAfter(last)) break;
        final before = DateTime(start.year, start.month, start.day - 1);
        if (days.contains(before)) {
          found.add((i, PlanHole(childId: lane, from: start, to: _prev(d))));
        }
      }
    }
    found.sort((a, b) {
      final byStart = a.$2.from.compareTo(b.$2.from);
      return byStart != 0 ? byStart : a.$1.compareTo(b.$1);
    });
    return [for (final f in found) f.$2];
  }

  /// The hole the strip tells: the nearest one, or null when there is none.
  static PlanHole? first({
    required Iterable<PlanHoleDay> planned,
    required Iterable<int?> lanes,
    required DateTime today,
    required DateTime knownUntil,
  }) {
    final all =
        holes(planned: planned, lanes: lanes, today: today, knownUntil: knownUntil);
    return all.isEmpty ? null : all.first;
  }

  static DateTime _next(DateTime d) => DateTime(d.year, d.month, d.day + 1);
  static DateTime _prev(DateTime d) => DateTime(d.year, d.month, d.day - 1);
}
