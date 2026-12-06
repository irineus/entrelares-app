import 'dart:convert';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_gate/entrelares_db_gate.dart';
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

import '_helpers.dart';

/// F-118 — "Aprovar os N pedidos": `approve_swap_requests` answers every
/// request the caller is the target of in ONE transaction, each through
/// S-25's own approval, and writes ONE notification per reader.
///
/// What this suite pins, on the outputs (`care_schedules`, `swap_requests`,
/// `notifications`):
/// * every request approved exactly as a single approval would, in one call;
/// * a list holding a request that is not the caller's to answer — or not of
///   the caller's family — is refused WHOLE, before anything moves;
/// * a request no longer open is skipped and reported, never an error, and a
///   retry changes nothing and sends nothing;
/// * per reader and role: two or more requests are ONE row (`kind` `batch`,
///   `from`, never `date`) whose stored PT-BR heading and sentence are
///   byte-identical to the Dart catalog's; one request is the single draft
///   as is, with its `swap_request_id`;
/// * the child is named only when every request is one child's lane (F-07).
void swapApproveBatchTests(GateFixture fx) {
  group('F-118 · approve the N requests', () {
    final ptBr = Localization(AppLanguage.ptBr);
    late Member third;
    late List<MemberView> views;
    late ThrowawayFamily other;

    Future<int> plan(SupabaseClient who, int scheduled, DateTime date,
            {int? child}) async =>
        (await who
                .from('care_schedules')
                .insert({
                  'schedule_date': isoDate(date),
                  'scheduled_parent_id': scheduled,
                  'child_id': ?child,
                })
                .select('id'))
            .single['id'] as int;

    /// [requester] asks to take [target]'s day.
    Future<int> ask(SupabaseClient requester, int requesterId, int target,
            int scheduleId, DateTime date) async =>
        (await requester
                .from('swap_requests')
                .insert({
                  'schedule_date': isoDate(date),
                  'schedule_id': scheduleId,
                  'requesting_profile_id': requesterId,
                  'target_profile_id': target,
                  'previous_actual_parent_id': null,
                  'proposed_actual_parent_id': requesterId,
                  'status': 'pending',
                })
                .select('id'))
            .single['id'] as int;

    /// The member asks for one of the founder's days in family A.
    Future<({int id, int day, DateTime date})> request(DateTime date) async {
      final day = await plan(fx.founder, fx.founderProfile.id, date);
      final id = await ask(
          fx.member, fx.memberProfile.id, fx.founderProfile.id, day, date);
      return (id: id, day: day, date: date);
    }

    /// The drafts the app sends: a single approval's, tagged by request.
    List<Map<String, dynamic>> drafts(
            List<({int id, int day, DateTime date})> rs,
            {String? note,
            int? requester,
            int? target,
            List<MemberView>? members}) =>
        [
          for (final r in rs)
            for (final d in composeSwapApproved(
              scheduleDate: r.date,
              requestingProfileId: requester ?? fx.memberProfile.id,
              targetProfileId: target ?? fx.founderProfile.id,
              proposedActualParentId: requester ?? fx.memberProfile.id,
              approvalNote: note,
              allProfiles: members ?? views,
              environmentPrefix: '',
            ))
              {
                'request_id': r.id,
                'recipient_profile_id': d.recipientProfileId,
                'type': d.type,
                'title': d.title,
                'message': d.message,
                'params': d.params,
              },
        ];

    Future<Map> approveAll(SupabaseClient who, List<int> ids,
            {String? note, List<Map<String, dynamic>> notifications = const []}) async =>
        await who.rpc<dynamic>('approve_swap_requests', params: {
          'p_ids': ids,
          'p_note': note,
          'p_notifications': notifications,
        }) as Map;

    Future<int> lastNotificationId() async {
      final rows = await fx.service
          .from('notifications')
          .select('id')
          .order('id', ascending: false)
          .limit(1);
      return rows.isEmpty ? 0 : rows.first['id'] as int;
    }

    Future<List<Map<String, dynamic>>> since(int id, int recipient) async =>
        (await fx.service
                .from('notifications')
                .select()
                .gt('id', id)
                .eq('recipient_profile_id', recipient)
                .order('id'))
            .cast<Map<String, dynamic>>();

    /// The stored PT-BR row is what the Dart catalog renders from its params.
    void expectCatalogSentence(Map<String, dynamic> n) {
      final params = jsonEncode(n['params']);
      const sentinel = '«stored»';
      expect(
          NotificationRenderer.message(
              n['type'] as String, params, sentinel, ptBr),
          n['message'],
          reason: 'stored sentence = catalog (U-13): $n');
      expect(
          NotificationRenderer.title(n['type'] as String, params, sentinel, ptBr),
          n['title'],
          reason: 'stored heading = catalog (U-13): $n');
    }

    setUpAll(() async {
      third = await fx.ensureThirdMember();
      final profiles = await fx.service
          .from('profiles')
          .select()
          .eq('family_id', fx.founderProfile.familyId!);
      views = [for (final p in profiles) Member.fromJson(p).toView()];
      other = await fx.createFamily('f118oth');
    });

    test('three requests in one call: each day applied, each request '
        'approved, ONE notification per reader in the catalog\'s words',
        () async {
      final dates = fx.nextFutureDates(3);
      final rs = [for (final d in dates) await request(d)];
      final before = await lastNotificationId();

      final result = await approveAll(fx.founder, [for (final r in rs.reversed) r.id],
          note: '  combinado  ', notifications: drafts(rs, note: 'combinado'));
      expect(result['approved'], [for (final r in rs) r.id],
          reason: 'in date order, the order the preview replays them in');
      expect(result['skipped'], isEmpty);

      for (final r in rs) {
        final day = (await fx.service
                .from('care_schedules')
                .select()
                .eq('id', r.day))
            .single;
        expect(day['actual_parent_id'], fx.memberProfile.id);
        final req = (await fx.service
                .from('swap_requests')
                .select()
                .eq('id', r.id))
            .single;
        expect(req['status'], 'approved');
        expect(req['approval_note'], 'combinado');
        expect(req['resolved_by'], 'user');
      }

      final toRequester = await since(before, fx.memberProfile.id);
      expect(toRequester, hasLength(1), reason: 'not three "Troca aprovada!"');
      final n = toRequester.single;
      expect(n['type'], 'swap_approved');
      expect(n['swap_request_id'], isNull);
      final p = n['params'] as Map;
      expect(p['kind'], 'batch');
      expect(p['count'], '3');
      expect(p['from'], isoDate(dates.first));
      expect(p['to'], isoDate(dates.last));
      expect(p['msg'], 'combinado');
      expect(p.containsKey('date'), isFalse,
          reason: 'an older build reads `date` without `kind`');
      expectCatalogSentence(n);

      final receipt = (await since(before, fx.founderProfile.id)).single;
      expect(receipt['type'], 'swap_approved_self');
      expect((receipt['params'] as Map).containsKey('name'), isFalse);
      expectCatalogSentence(receipt);

      final info = (await since(before, third.id)).single;
      expect(info['type'], 'swap_family_info');
      expect((info['params'] as Map)['count'], '3');
      expectCatalogSentence(info);
    });

    test('a list holding a request that is not mine to answer is refused '
        'whole', () async {
      final mine = await request(fx.nextFutureDate());
      // The founder asks for the member's day: the member is its target.
      final date = fx.nextFutureDate();
      final theirs = await ask(fx.founder, fx.founderProfile.id,
          fx.memberProfile.id, await plan(fx.member, fx.memberProfile.id, date),
          date);
      await expectRejected(() => approveAll(fx.founder, [mine.id, theirs]),
          contains: 'Só quem recebeu');
      for (final id in [mine.id, theirs]) {
        expect(
            (await fx.service.from('swap_requests').select().eq('id', id))
                .single['status'],
            'pending',
            reason: 'nothing moved');
      }

      // Another family's request reads as missing, never as someone else's.
      final foreignDate = fx.nextFutureDate();
      final foreign = await ask(
          other.member,
          other.memberProfile.id,
          other.adminProfile.id,
          await plan(other.admin, other.adminProfile.id, foreignDate),
          foreignDate);
      await expectRejected(() => approveAll(fx.founder, [mine.id, foreign]),
          contains: 'não encontrada');
      await expectRejected(() => approveAll(fx.founder, const []),
          contains: 'Nenhum pedido');
    });

    test('pula e informa: a request cancelled in between is skipped; a single '
        'approval left per reader is the single notice; a retry is a no-op',
        () async {
      final dates = fx.nextFutureDates(2);
      final kept = await request(dates.first);
      final gone = await request(dates.last);
      await fx.member.rpc<dynamic>('cancel_swap_request', params: {
        'p_id': gone.id,
        'p_notifications': const [],
      });
      final before = await lastNotificationId();

      final result = await approveAll(fx.founder, [kept.id, gone.id],
          notifications: drafts([kept, gone]));
      expect(result['approved'], [kept.id]);
      expect(result['skipped'], [gone.id]);
      expect(
          (await fx.service.from('swap_requests').select().eq('id', gone.id))
              .single['status'],
          'cancelled');

      final n = (await since(before, fx.memberProfile.id)).single;
      expect(n['type'], 'swap_approved');
      expect(n['swap_request_id'], kept.id,
          reason: 'one request: the draft as is, so the F-07 stamp applies');
      expect((n['params'] as Map)['date'], isoDate(kept.date));

      final mark = await lastNotificationId();
      final again = await approveAll(fx.founder, [kept.id, gone.id],
          notifications: drafts([kept, gone]));
      expect(again['approved'], isEmpty);
      expect(again['skipped'], [kept.id, gone.id]);
      expect(await lastNotificationId(), mark, reason: 'nothing sent twice');
    });

    group('per-child lanes (F-07)', () {
      const agendaFlag = 'feature.child_agenda';
      late String agendaBefore;
      late ThrowawayFamily fam;
      late int lia;
      late int theo;
      late List<MemberView> famViews;

      setUpAll(() async {
        agendaBefore = await readFlag(fx, agendaFlag);
        await writeFlag(fx, agendaFlag, 'true');
        fam = await fx.createFamily('f118lane');
        await fx.service.from('families').update({
          'comp_premium_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', fam.familyId);
        lia = await fam.admin
            .rpc<dynamic>('add_child', params: {'p_first_name': 'Lia'}) as int;
        theo = await fam.admin
            .rpc<dynamic>('add_child', params: {'p_first_name': 'Theo'}) as int;
        await fx.service
            .from('families')
            .update({'schedule_mode': 'per_child'}).eq('id', fam.familyId);
        famViews = [fam.adminProfile.toView(), fam.memberProfile.toView()];
      });

      tearDownAll(() async => writeFlag(fx, agendaFlag, agendaBefore));

      Future<({int id, int day, DateTime date})> laneRequest(
          DateTime date, int child) async {
        final day =
            await plan(fam.admin, fam.adminProfile.id, date, child: child);
        final id = await ask(
            fam.member, fam.memberProfile.id, fam.adminProfile.id, day, date);
        return (id: id, day: day, date: date);
      }

      Future<Map<String, dynamic>> approveTwo(int childA, int childB) async {
        final dates = fx.nextFutureDates(2);
        final rs = [
          await laneRequest(dates.first, childA),
          await laneRequest(dates.last, childB),
        ];
        final before = await lastNotificationId();
        await approveAll(fam.admin, [for (final r in rs) r.id],
            notifications: drafts(rs,
                requester: fam.memberProfile.id,
                target: fam.adminProfile.id,
                members: famViews));
        return (await since(before, fam.memberProfile.id)).single;
      }

      test("one child's lane: the child follows the heading", () async {
        final n = await approveTwo(lia, lia);
        expect(n['title'], 'Pedidos aprovados · Lia');
        expect((n['params'] as Map)['child'], 'Lia');
        expectCatalogSentence(n);
      });

      test('two lanes: no child is named', () async {
        final n = await approveTwo(lia, theo);
        expect(n['title'], 'Pedidos aprovados');
        expect((n['params'] as Map).containsKey('child'), isFalse);
      });
    });

    // F-119 (owner, 06/12/2026): approving several at once is Premium while
    // `swap_tools.premium_only` is on. The app hides the button; the RPC is
    // the enforcement. One by one stays open to everybody — a free family
    // still answers every request (Terms: "trocas com aprovação").
    group('F-119 · the batch is Premium', () {
      const key = 'swap_tools.premium_only';
      late String keyBefore;
      late ThrowawayFamily free;

      setUpAll(() async {
        keyBefore = await readFlag(fx, key);
        free = await fx.createFamily('f119free');
        // A fresh family is Premium through its trial; this clears it.
        await fx.service.rpc<dynamic>('set_family_plan',
            params: {'p_family_id': free.familyId, 'p_plan': 'free'});
      });

      tearDownAll(() async => writeFlag(fx, key, keyBefore));

      Future<({int id, int day})> freeRequest() async {
        final date = fx.nextFutureDate();
        final day = await plan(free.admin, free.adminProfile.id, date);
        final id = await ask(
            free.member, free.memberProfile.id, free.adminProfile.id, day, date);
        return (id: id, day: day);
      }

      Future<String> status(int id) async =>
          (await fx.service.from('swap_requests').select().eq('id', id))
              .single['status'] as String;

      test('the key is public and on by default', () async {
        final row = await fx.service
            .from('app_settings')
            .select('value, value_type, is_public, impact')
            .eq('key', key)
            .single();
        expect(row, {
          'value': 'true',
          'value_type': 'bool',
          'is_public': true,
          'impact': 'sensitive',
        });
      });

      test('a free family: the batch is refused whole, one by one still '
          'approves', () async {
        await writeFlag(fx, key, 'true');
        final a = await freeRequest();
        final b = await freeRequest();
        await expectRejected(() => approveAll(free.admin, [a.id, b.id]),
            contains: 'recurso Premium');
        expect(await status(a.id), 'pending', reason: 'nothing moved');
        expect(await status(b.id), 'pending', reason: 'nothing moved');

        final one = await free.admin.rpc<dynamic>('approve_swap_request',
            params: {'p_id': a.id}) as Map;
        expect(one['changed'], isTrue);
        expect(await status(a.id), 'approved');
      });

      test('with the key off, a free family approves the batch', () async {
        await writeFlag(fx, key, 'false');
        try {
          final a = await freeRequest();
          final b = await freeRequest();
          final result = await approveAll(free.admin, [a.id, b.id]);
          expect(result['approved'], [a.id, b.id]);
          expect(await status(a.id), 'approved');
          expect(await status(b.id), 'approved');
        } finally {
          await writeFlag(fx, key, keyBefore);
        }
      });
    });
  });
}
