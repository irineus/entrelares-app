/// F-134 — the push categories live twice on purpose: the database decides what
/// rings (`push_category`, `push_decision`) and the sheet offers a switch per
/// category (`PushCategory`). Drift is silent on both ends: a new pushable type
/// left out of the CASE could never be turned off, and a category known to one
/// side only is refused by the RPC after the tap.
library;

import 'dart:io';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

import 'repo_files.dart';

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

/// The kill-switch list the dispatcher opens with: every type that may push.
Set<String> _pushable() => _quoted(RegExp(r'NEW\.type NOT IN \(([\s\S]*?)\)')
    .firstMatch(_body('FUNCTION public.dispatch_push_notification()'))![1]!);

/// `push_category`, as category → types.
Map<String, Set<String>> _categories() => {
      for (final m in RegExp(r"WHEN p_type IN \(([\s\S]*?)\) THEN '(\w+)'")
          .allMatches(_body('FUNCTION public.push_category(')))
        m[2]!: _quoted(m[1]!),
    };

void main() {
  final wires = {for (final c in PushCategory.values) c.wire};

  test('the column and the RPC accept exactly the categories the app offers',
      () {
    final check = RegExp(r'muted_categories <@ ARRAY\[([^\]]*)\]')
        .firstMatch(_newest('muted_categories <@ ARRAY['));
    expect(_quoted(check![1]!), wires);

    final rpc = RegExp(r'p_category NOT IN \(([^)]*)\)')
        .firstMatch(_body('FUNCTION public.set_push_category('));
    expect(_quoted(rpc![1]!), wires);
  });

  test('every pushable type has a category, and only a family deletion none',
      () {
    final categories = _categories();
    expect(categories.keys.toSet(), {...wires, 'handoff', 'chat'},
        reason: 'the two others keep the switch they already had');

    final listed = [for (final types in categories.values) ...types];
    expect(listed.toSet(), hasLength(listed.length),
        reason: 'a type in two categories is muted by the first only');
    expect(_pushable().difference(listed.toSet()), {'family_deletion'});
    expect(listed.toSet().difference(_pushable()), isEmpty,
        reason: 'a category for a type that never pushes');
  });

  test('what may ring at night is a type that pushes', () {
    final urgent = _quoted(RegExp(r'p_type IN \(([\s\S]*?)\)')
        .firstMatch(_body('FUNCTION public.push_cannot_wait('))![1]!);
    expect(urgent, isNotEmpty);
    expect(urgent.difference(_pushable()), isEmpty);
  });

  test('the dispatcher asks push_decision before it calls anything', () {
    final body = _body('FUNCTION public.dispatch_push_notification()');
    expect(body.indexOf('public.push_decision('), greaterThan(0));
    expect(body.indexOf('public.push_decision('),
        lessThan(body.indexOf('public.post_push(')));
  });

  test('the defaults the model falls back to are the seeds', () {
    final sql = _newest("'push.quiet_from_hour', '");
    String seed(String key) =>
        RegExp("\\('$key', '(\\d+)'").firstMatch(sql)![1]!;
    const prefs = PushPrefs();
    expect('${prefs.quietFrom.hour}', seed('push.quiet_from_hour'));
    expect('${prefs.quietTo.hour}', seed('push.quiet_to_hour'));
    expect(prefs.quietOn, isTrue);
    expect(sql, contains('quiet_on   boolean NOT NULL DEFAULT true'));
  });

  group('PushPrefs', () {
    test('reads what my_push_prefs returns', () {
      final p = PushPrefs.fromJson({
        'muted': ['agenda', 'a category of the future'],
        'chat_muted': true,
        'handoff_moment': 'eve',
        'quiet_on': false,
        'quiet_from': '21:30',
        'quiet_to': '06:05',
      });
      expect(p.muted, {PushCategory.agenda});
      expect(p.rings(PushCategory.swaps), isTrue);
      expect(p.chatMuted, isTrue);
      expect(p.handoffMoment, HandoffMoment.eve);
      expect(p.quietOn, isFalse);
      expect(PushPrefs.wireTime(p.quietFrom), '21:30');
      expect(PushPrefs.wireTime(p.quietTo), '06:05');
    });

    test('a change keeps everything else', () {
      const p = PushPrefs(handoffMoment: HandoffMoment.eve, chatMuted: true);
      final q = p
          .withCategory(PushCategory.swaps, on: false)
          .withQuiet(from: (hour: 23, minute: 0));
      expect(q.rings(PushCategory.swaps), isFalse);
      expect(q.handoffMoment, HandoffMoment.eve);
      expect(q.chatMuted, isTrue);
      expect(q.quietTo, p.quietTo);
      expect(q.withCategory(PushCategory.swaps, on: true).muted, isEmpty);
      expect(q.withHandoffMoment(null).handoffMoment, isNull);
      expect(q.withQuiet(to: (hour: 23, minute: 0)).quietIsValid, isFalse);
    });
  });
}
