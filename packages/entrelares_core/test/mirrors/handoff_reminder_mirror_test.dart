/// F-122 — the handoff reminder's moments and hours live twice on purpose:
/// the database decides when a reminder is due (`handoff_reminder_due_at`) and
/// the sheet's sentences say it (`HandoffReminderRules`). Drift is silent: the
/// app would promise 19:00 while the job rings at 20:00, and a moment added on
/// one side only is refused by the RPC after the tap.
library;

import 'dart:io';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

import 'repo_files.dart';

/// The newest migration that (re)defines [marker], as CREATE OR REPLACE works.
String _newest(String marker) {
  final files = migrationsDirectory()
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final hits = files
      .map((f) => f.readAsStringSync())
      .where((s) => s.contains(marker))
      .toList();
  expect(hits, isNotEmpty, reason: 'no migration holds `$marker`');
  return hits.last;
}

String _body(String marker) {
  final sql = _newest(marker);
  final start = sql.indexOf(marker);
  return sql.substring(start, sql.indexOf(r'$$;', start));
}

Set<String> _quoted(String list) =>
    RegExp("'([^']+)'").allMatches(list).map((m) => m[1]!).toSet();

void main() {
  final wires = {for (final m in HandoffMoment.values) m.wire};

  test('the column and the RPC accept exactly the moments the app offers', () {
    final check = RegExp(r'handoff_moment text CHECK \(handoff_moment IN \(([^)]*)\)')
        .firstMatch(_newest('handoff_moment text CHECK'));
    expect(_quoted(check![1]!), wires);

    final rpc = RegExp(r'p_moment NOT IN \(([^)]*)\)')
        .firstMatch(_body('FUNCTION public.set_handoff_reminder('));
    expect(_quoted(rpc![1]!), wires);
  });

  test('the hours the app states are the hours the job uses', () {
    final body = _body('FUNCTION public.handoff_reminder_due_at(');
    String hh(int h) => "time '${h.toString().padLeft(2, '0')}:00'";
    final times = RegExp(r"time '\d{2}:\d{2}'")
        .allMatches(body)
        .map((m) => m[0]!)
        .toSet();
    expect(times, {
      hh(HandoffReminderRules.eveHour),
      hh(HandoffReminderRules.morningHour),
      hh(HandoffReminderRules.morningNeedsHandoffFrom),
      hh(HandoffReminderRules.earliestHour),
    });
    expect(body, contains("p_moment = 'eve' THEN (p_day - 1) + ${hh(HandoffReminderRules.eveHour)}"));
    expect(body, contains('p_time < ${hh(HandoffReminderRules.morningNeedsHandoffFrom)}'));
    expect(body, contains('p_time IS NULL THEN p_day + ${hh(HandoffReminderRules.morningHour)}'));
    expect(body, contains('< p_day + ${hh(HandoffReminderRules.earliestHour)}'));
    // `h2` IS the number of hours the interval subtracts.
    for (final m in HandoffMoment.values) {
      final hours = m.hoursBefore;
      if (hours != null) expect(m.wire, 'h$hours');
    }
  });
}
