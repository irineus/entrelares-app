import 'package:entrelares_db_gate/entrelares_db_gate.dart';
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

import '_helpers.dart';

/// F-134 — what rings the phone: muted categories, and quiet hours.
///
/// `push_decision(profile, type, params, now)` is what the dispatcher obeys and
/// `release_held_pushes(now)` is what the five-minute cron runs. The gate hands
/// both the instant to judge, so nothing here depends on the hour it runs at.
/// The cron itself is alive on this stack and judges by the real clock: the
/// rows this suite queues belong to members whose window covers the real now
/// only when the test needs them to stay, and each test queues and releases in
/// a breath.
void pushPrefsTests(GateFixture fx) {
  group('F-134 · push preferences', () {
    late ThrowawayFamily fam;
    late int admin;
    late int member;

    // A São Paulo evening (UTC-3) far from any real one.
    final today = DateTime.utc(2031, 3, 10);
    String at(int hour, [int minute = 0]) =>
        DateTime.utc(2031, 3, 10, hour + 3, minute).toIso8601String();
    String day(int offset) => isoDate(today.add(Duration(days: offset)));

    setUpAll(() async {
      fam = await fx.createFamily('f134pref');
      admin = fam.adminProfile.id;
      member = fam.memberProfile.id;
    });

    Future<String> decide(int who, String type, Map<String, String> params,
            String now) async =>
        (await fx.service.rpc<dynamic>('push_decision', params: {
          'p_profile': who,
          'p_type': type,
          'p_params': params,
          'p_now': now,
        })) as String;

    Future<Map<String, dynamic>> prefs(SupabaseClient who) async =>
        (await who.rpc<dynamic>('my_push_prefs') as Map)
            .cast<String, dynamic>();

    Future<void> category(SupabaseClient who, String name, bool on) =>
        who.rpc<dynamic>('set_push_category',
            params: {'p_category': name, 'p_on': on});

    Future<void> quiet(SupabaseClient who, bool on, [String? a, String? b]) =>
        who.rpc<dynamic>('set_quiet_hours',
            params: {'p_on': on, 'p_from': a, 'p_to': b});

    test('a member who chose nothing: all on, quiet from 22:00 to 07:00',
        () async {
      expect(await prefs(fam.admin), {
        'muted': <dynamic>[],
        'chat_muted': false,
        'handoff_moment': null,
        'quiet_on': true,
        'quiet_from': '22:00',
        'quiet_to': '07:00',
      });
    });

    test('the window is closed on its start and open on its end, over midnight',
        () async {
      const p = {'date': '2031-06-01'};
      expect(await decide(admin, 'swap_approved', p, at(21, 59)), 'send');
      expect(await decide(admin, 'swap_approved', p, at(22)), 'hold');
      expect(await decide(admin, 'swap_approved', p, at(2)), 'hold');
      expect(await decide(admin, 'swap_approved', p, at(6, 59)), 'hold');
      expect(await decide(admin, 'swap_approved', p, at(7)), 'send');
    });

    test('at night only today or tomorrow rings, and only what waits for you',
        () async {
      for (final type in [
        'swap_requested',
        'revert_requested',
        'day_notice',
        'agenda_reminder',
        'handoff_reminder',
      ]) {
        expect(await decide(admin, type, {'date': day(0)}, at(22, 30)), 'send',
            reason: type);
        expect(await decide(admin, type, {'date': day(1)}, at(22, 30)), 'send',
            reason: type);
        expect(await decide(admin, type, {'date': day(2)}, at(22, 30)), 'hold',
            reason: type);
      }
      // The day is past by then; the deadline is what cannot wait.
      expect(
          await decide(admin, 'auto_reminder',
              {'date': day(-1), 'deadline': '${day(1)}T00:00'}, at(22, 30)),
          'send');
      // An outcome is news, not a question — even about today.
      for (final type in ['auto_approved', 'swap_approved', 'chat_message']) {
        expect(await decide(admin, type, {'date': day(0)}, at(22, 30)), 'hold',
            reason: type);
      }
      // A payload without a day, or with an odd one, waits; it never raises.
      expect(await decide(admin, 'swap_requested', {}, at(22, 30)), 'hold');
      expect(
          await decide(
              admin, 'swap_requested', {'date': 'amanhã'}, at(22, 30)),
          'hold');
    });

    test('a muted category never rings, and only that one', () async {
      await category(fam.admin, 'swaps', false);
      await category(fam.admin, 'swaps', false);
      await category(fam.admin, 'agenda', false);
      expect((await prefs(fam.admin))['muted'], ['swaps', 'agenda']);

      expect(await decide(admin, 'swap_requested', {'date': day(0)}, at(12)),
          'mute');
      expect(await decide(admin, 'auto_reminder', {}, at(23)), 'mute');
      expect(await decide(admin, 'agenda_notice', {}, at(12)), 'mute');
      expect(await decide(admin, 'day_notice', {}, at(12)), 'send');
      expect(await decide(member, 'swap_requested', {}, at(12)), 'send',
          reason: 'the choice is one person\'s');

      await category(fam.admin, 'swaps', true);
      await category(fam.admin, 'agenda', true);
      expect((await prefs(fam.admin))['muted'], isEmpty);
    });

    test('a family deletion cannot be muted', () async {
      for (final c in ['swaps', 'notices', 'agenda', 'expenses', 'family']) {
        await category(fam.admin, c, false);
      }
      expect(await decide(admin, 'family_deletion', {}, at(12)), 'send');
      expect(await decide(admin, 'premium_trial', {}, at(12)), 'mute');
      for (final c in ['swaps', 'notices', 'agenda', 'expenses', 'family']) {
        await category(fam.admin, c, true);
      }
    });

    test('their own hours, then off, then the defaults again', () async {
      await quiet(fam.admin, true, '13:00', '14:30');
      expect(await decide(admin, 'swap_approved', {}, at(14, 29)), 'hold');
      expect(await decide(admin, 'swap_approved', {}, at(14, 30)), 'send');
      expect(await decide(admin, 'swap_approved', {}, at(23)), 'send');

      await quiet(fam.admin, false, '13:00', '14:30');
      expect(await decide(admin, 'swap_approved', {}, at(14)), 'send');
      final kept = await prefs(fam.admin);
      expect(kept['quiet_on'], isFalse);
      expect(kept['quiet_from'], '13:00', reason: 'off keeps the hours');

      await quiet(fam.admin, true);
      expect((await prefs(fam.admin))['quiet_from'], '22:00');
    });

    test('a window of nothing, half a window and an unknown category: refused',
        () async {
      await expectRejected(() => quiet(fam.admin, true, '22:00', '22:00'),
          contains: 'início e um fim diferentes');
      await expectRejected(() => quiet(fam.admin, true, '22:00'));
      await expectRejected(() => category(fam.admin, 'chat', false),
          contains: 'Categoria de notificação inválida');
      await expectRejected(() => category(fam.admin, 'family_deletion', false));
    });

    test('a choice here does not touch the handoff reminder', () async {
      await fam.admin.rpc<dynamic>('set_handoff_reminder',
          params: {'p_moment': 'eve'});
      await category(fam.admin, 'notices', false);
      await quiet(fam.admin, true, '21:00', '08:00');
      expect((await prefs(fam.admin))['handoff_moment'], 'eve');
      await fam.admin.rpc<dynamic>('set_handoff_reminder',
          params: {'p_moment': null});
      final after = await prefs(fam.admin);
      expect(after['muted'], ['notices']);
      expect(after['quiet_from'], '21:00');
      await category(fam.admin, 'notices', true);
      await quiet(fam.admin, true);
    });

    test('nobody writes the table, reads the queue or runs the job', () async {
      await expectRejected(() => fam.admin
          .from('notification_prefs')
          .update({'quiet_on': false}).eq('profile_id', admin));
      await expectRejected(
          () => fam.admin.from('held_pushes').select('notification_id'));
      await expectRejected(() => fam.admin.rpc<dynamic>('release_held_pushes',
          params: {'p_now': at(12)}));
      await expectRejected(() => fam.admin.rpc<dynamic>('push_decision',
          params: {
            'p_profile': member,
            'p_type': 'swap_requested',
            'p_params': <String, String>{},
            'p_now': at(12),
          }));
    });

    group('the queue', () {
      /// A window around the REAL now, so the dispatcher holds and the live
      /// cron leaves the queue alone; its two ends are a day apart.
      Future<void> quietNow(SupabaseClient who) async {
        final sp = DateTime.now().toUtc().subtract(const Duration(hours: 3));
        String hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:'
            '${d.minute.toString().padLeft(2, '0')}';
        await quiet(who, true, hm(sp.subtract(const Duration(hours: 6))),
            hm(sp.add(const Duration(hours: 6))));
      }

      /// The instant that window is over, a minute past its end.
      String after() => DateTime.now()
          .toUtc()
          .add(const Duration(hours: 6, minutes: 1))
          .toIso8601String();

      Future<int> notify(int who, String type) async =>
          (await fx.service
                  .from('notifications')
                  .insert({
                    'recipient_profile_id': who,
                    'type': type,
                    'title': 'F-134',
                    'message': 'F-134 ${uniqueMarker()}',
                    'params': {'date': '2031-06-01', 'actor': 'Ana'},
                  })
                  .select('id'))
              .single['id'] as int;

      Future<Set<int>> queued(int who) async => {
            for (final r in await fx.service
                .from('held_pushes')
                .select('notification_id')
                .eq('profile_id', who))
              r['notification_id'] as int,
          };

      /// What the job says it sent to this suite's two members.
      Future<Map<int, (int, int)>> release(String now) async => {
            for (final r in (await fx.service.rpc<dynamic>(
                'release_held_pushes', params: {'p_now': now})) as List)
              if ([admin, member].contains((r as Map)['profile_id']))
                r['profile_id'] as int: (
                  r['notification_id'] as int,
                  r['held'] as int
                ),
          };

      setUpAll(() async {
        for (final (who, client) in [(admin, fam.admin), (member, fam.member)]) {
          await fx.service.from('push_subscriptions').insert({
            'profile_id': who,
            'token': 'f134-${uniqueMarker()}',
            'platform': 'android',
          });
          await quietNow(client);
        }
      });

      test('one held push is told as itself, once', () async {
        final id = await notify(admin, 'swap_approved');
        expect(await queued(admin), {id});
        expect(await release(DateTime.now().toUtc().toIso8601String()), isEmpty,
            reason: 'still quiet');
        expect(await queued(admin), {id});
        expect(await release(after()), {admin: (id, 1)});
        expect(await queued(admin), isEmpty);
        expect(await release(after()), isEmpty, reason: 'once');
      });

      test('several are one push with the count; each reader their own',
          () async {
        await notify(admin, 'swap_approved');
        await notify(admin, 'day_notice');
        final last = await notify(admin, 'swap_rejected');
        final other = await notify(member, 'swap_approved');
        expect(await release(after()), {admin: (last, 3), member: (other, 1)});
      });

      test('what was read in the app meanwhile is not told again', () async {
        final read = await notify(admin, 'swap_approved');
        final left = await notify(admin, 'swap_rejected');
        await fx.service
            .from('notifications')
            .update({'is_read': true}).eq('id', read);
        expect(await release(after()), {admin: (left, 1)});
        expect(await queued(admin), isEmpty);
      });

      test('a category muted meanwhile is dropped', () async {
        await notify(admin, 'swap_approved');
        await category(fam.admin, 'swaps', false);
        expect(await release(after()), isEmpty);
        expect(await queued(admin), isEmpty);
        // And a muted one is never queued: the row is in the app, silent.
        final id = await notify(admin, 'swap_approved');
        expect(await queued(admin), isEmpty);
        expect(
            await fx.service.from('notifications').select('id').eq('id', id),
            hasLength(1));
        await category(fam.admin, 'swaps', true);
      });

      test('turning the quiet hours off lets go of what was waiting', () async {
        final id = await notify(admin, 'swap_approved');
        await quiet(fam.admin, false);
        // The live cron may get there first; both ways the queue empties.
        final told = await release(DateTime.now().toUtc().toIso8601String());
        expect(told.isEmpty || told[admin] == (id, 1), isTrue);
        expect(await queued(admin), isEmpty);
        await quietNow(fam.admin);
      });

      test('a day is the most anything waits', () async {
        final id = await notify(admin, 'swap_approved');
        await fx.service.from('held_pushes').update({
          'held_at': DateTime.now()
              .toUtc()
              .subtract(const Duration(hours: 25))
              .toIso8601String(),
        }).eq('notification_id', id);
        await release(DateTime.now().toUtc().toIso8601String());
        expect(await queued(admin), isEmpty);
      });

      // Last: the member does not come back.
      test('who left hears nothing of what was held', () async {
        await notify(member, 'swap_approved');
        await fx.service
            .from('profiles')
            .update({'left_at': DateTime.now().toUtc().toIso8601String()}).eq(
                'id', member);
        expect((await release(after())).containsKey(member), isFalse);
        expect(await queued(member), isEmpty);
        await expectRejected(() => prefs(fam.member));
      });
    });
  });
}
