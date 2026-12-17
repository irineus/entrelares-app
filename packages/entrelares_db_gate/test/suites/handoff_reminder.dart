import 'package:entrelares_db_gate/entrelares_db_gate.dart';
import 'package:test/test.dart';

import '_helpers.dart';

/// F-122 — the handoff reminder: free, off until chosen, one moment per person.
///
/// `handoff_reminders_due(p_now)` is what the five-minute cron runs; the gate
/// hands it the instant to judge, so the dates stay the allocator's and nothing
/// here depends on the hour the gate happens to run. Every reminder belongs to
/// this suite's own family, whose two members are the only ones with a
/// preference.
void handoffReminderTests(GateFixture fx) {
  const agendaFlag = 'feature.child_agenda';

  group('F-122 · handoff reminder', () {
    late ThrowawayFamily fam;
    late int admin;
    late int member;
    late String agendaBefore;

    setUpAll(() async {
      agendaBefore = await readFlag(fx, agendaFlag);
      await writeFlag(fx, agendaFlag, 'true');
      fam = await fx.createFamily('f122hand');
      await fx.service.from('families').update({
        'comp_premium_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', fam.familyId);
      admin = fam.adminProfile.id;
      member = fam.memberProfile.id;
    });

    tearDownAll(() async => writeFlag(fx, agendaFlag, agendaBefore));

    Future<void> choose(String? mine, String? theirs) async {
      await fam.admin
          .rpc<dynamic>('set_handoff_reminder', params: {'p_moment': mine});
      await fam.member
          .rpc<dynamic>('set_handoff_reminder', params: {'p_moment': theirs});
    }

    Future<int> day(DateTime date, int carer, {String? at, int? child}) async =>
        (await fx.service
                .from('care_schedules')
                .insert({
                  'family_id': fam.familyId,
                  'schedule_date': isoDate(date),
                  'scheduled_parent_id': carer,
                  'handoff_time': ?at,
                  'child_id': ?child,
                })
                .select('id'))
            .single['id'] as int;

    /// A handoff from the admin to the member on the returned day.
    Future<DateTime> handoff({String? at}) async {
      final [eve, date] = fx.nextFutureDates(2);
      await day(eve, admin);
      await day(date, member, at: at);
      return date;
    }

    /// The São Paulo wall clock (UTC-3) as the instant the job is handed.
    String wall(DateTime d, int hour, [int minute = 0, int offset = 0]) =>
        DateTime.utc(d.year, d.month, d.day + offset, hour + 3, minute)
            .toIso8601String();

    /// Who was reminded at [pNow], each with the day.
    Future<Map<int, String>> run(String pNow) async => {
          for (final r in (await fx.service.rpc<dynamic>(
              'handoff_reminders_due',
              params: {'p_now': pNow})) as List)
            (r as Map)['profile_id'] as int: r['schedule_date'] as String,
        };

    Future<Map<String, dynamic>> notice(int who, DateTime date) async =>
        (await fx.service
                .from('notifications')
                .select()
                .eq('recipient_profile_id', who)
                .eq('type', 'handoff_reminder')
                .eq('params->>date', isoDate(date)))
            .cast<Map<String, dynamic>>()
            .single;

    String pt(DateTime d) => '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/${d.year}';

    test('off by default: nobody is reminded', () async {
      final date = await handoff();
      expect(await run(wall(date, 19, 5, -1)), isEmpty);
      expect(await run(wall(date, 8, 5)), isEmpty);
    });

    test('each end at their own moment, with their own sentence, once',
        () async {
      await choose('eve', 'h2');
      final date = await handoff(at: '18:00');

      expect(await run(wall(date, 18, 55, -1)), isEmpty);
      expect(await run(wall(date, 19, 0, -1)), {admin: isoDate(date)});
      expect(await run(wall(date, 19, 5, -1)), isEmpty, reason: 'once');
      expect(await run(wall(date, 15, 55)), isEmpty);
      expect(await run(wall(date, 16, 0)), {member: isoDate(date)});
      expect(await run(wall(date, 16, 5)), isEmpty, reason: 'once');

      final gives = await notice(admin, date);
      expect(gives['title'], 'Entrega de ${pt(date)}');
      expect(gives['message'],
          'Amanhã às 18:00, você entrega para ${fam.memberProfile.fullName}.');
      expect(gives['params'], {
        'kind': 'give',
        'when': 'tomorrow',
        'date': isoDate(date),
        'time': '18:00',
        'name': fam.memberProfile.fullName,
      });
      final receives = await notice(member, date);
      expect(receives['message'],
          'Hoje às 18:00, você recebe de ${fam.adminProfile.fullName}.');
      expect((receives['params'] as Map)['kind'], 'receive');
    });

    test('no time on the plan: hours-before arrives at 08:00', () async {
      await choose('h1', 'morning');
      final date = await handoff();
      expect(await run(wall(date, 7, 55)), isEmpty);
      expect((await run(wall(date, 8, 0))).keys.toSet(), {admin, member});
      expect((await notice(member, date))['message'],
          'Hoje, você recebe de ${fam.adminProfile.fullName}.');
    });

    test('an early handoff is reminded on the eve', () async {
      await choose('h3', 'morning');
      final date = await handoff(at: '07:30');
      expect((await run(wall(date, 19, 10, -1))).keys.toSet(), {admin, member});
      expect(await run(wall(date, 8, 0)), isEmpty);
    });

    test('past the half hour after the instant, nobody is chased', () async {
      await choose('eve', 'eve');
      final date = await handoff();
      expect(await run(wall(date, 19, 30, -1)), isEmpty);
    });

    test('a swapped day reminds whoever REALLY has the child', () async {
      await choose('eve', 'eve');
      final [a, b, c] = fx.nextFutureDates(3);
      await day(a, admin);
      final swapped = await day(b, member);
      await day(c, member);
      await fx.service
          .from('care_schedules')
          .update({'actual_parent_id': admin}).eq('id', swapped);

      expect(await run(wall(b, 19, 0, -1)), isEmpty,
          reason: 'the admin keeps the child: no handoff on b');
      expect((await run(wall(c, 19, 0, -1))).keys.toSet(), {admin, member});
    });

    test('a first planned day is not a handoff', () async {
      await choose('eve', 'eve');
      final [_, date] = fx.nextFutureDates(2);
      await day(date, member);
      expect(await run(wall(date, 19, 0, -1)), isEmpty);
    });

    test('turning it off stops it', () async {
      await choose('eve', null);
      final date = await handoff();
      expect((await run(wall(date, 19, 0, -1))).keys, [admin]);
    });

    test('the child: the only one by name, the lane\'s in a per-child plan',
        () async {
      await choose('eve', 'eve');
      Future<int> child(String name) async => await fam.admin
          .rpc<dynamic>('add_child', params: {'p_first_name': name}) as int;

      final lia = await child('Lia');
      final one = await handoff();
      await run(wall(one, 19, 0, -1));
      expect((await notice(member, one))['message'],
          'Amanhã, Lia fica com você.');
      final give = await notice(admin, one);
      expect(give['message'],
          'Amanhã, Lia vai para ${fam.memberProfile.fullName}.');
      expect((give['params'] as Map)['child_name'], 'Lia');
      expect((give['params'] as Map).containsKey('child'), isFalse,
          reason: '`child` is the heading suffix of F-07');

      final theo = await child('Theo');
      final two = await handoff();
      await run(wall(two, 19, 0, -1));
      expect((await notice(member, two))['message'],
          'Amanhã, você recebe de ${fam.adminProfile.fullName}.');

      await fx.service
          .from('families')
          .update({'schedule_mode': 'per_child'}).eq('id', fam.familyId);
      final [eve, date] = fx.nextFutureDates(2);
      await day(eve, admin, child: lia);
      await day(date, member, child: lia);
      await day(eve, admin, child: theo);
      await day(date, admin, child: theo);
      await run(wall(date, 19, 0, -1));
      expect((await notice(member, date))['message'],
          'Amanhã, Lia fica com você.',
          reason: 'one lane changes home, the other does not');
      await fx.service
          .from('families')
          .update({'schedule_mode': 'single'}).eq('id', fam.familyId);
    });

    test('the preference is the member\'s own, and only a known moment',
        () async {
      await choose('morning', 'h1');
      final mine = await fam.admin.from('notification_prefs').select();
      expect(mine, hasLength(1), reason: 'RLS: my row and no other');
      expect(mine.single['handoff_moment'], 'morning');
      await expectRejected(() => fam.admin.rpc<dynamic>('set_handoff_reminder',
          params: {'p_moment': 'h9'}));
      await expectRejected(() => fam.admin
          .from('notification_prefs')
          .update({'handoff_moment': 'eve'}).eq('profile_id', admin));
    });

    test('nobody but the service role runs it or reads the ledger', () async {
      await expectRejected(() => fam.admin.rpc<dynamic>('handoff_reminders_due',
          params: {'p_now': DateTime.now().toUtc().toIso8601String()}));
      await expectRejected(
          () => fam.admin.from('handoff_reminders').select('profile_id'));
    });

    // Last: the member does not come back. The viewer's refusal is in F-50's
    // suite, which has a real one (a caregiver never BECOMES a viewer).
    test('who left is not reminded by the choice they had made', () async {
      await choose('eve', 'eve');
      final date = await handoff();
      await fx.service
          .from('profiles')
          .update({'left_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', member);
      expect((await run(wall(date, 19, 0, -1))).keys, [admin]);
    });
  });
}
