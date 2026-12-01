import 'package:entrelares_db_contracts/entrelares_db_contracts.dart';
import 'package:entrelares_db_gate/entrelares_db_gate.dart';
import 'package:test/test.dart';

import '_helpers.dart';
import 'day_notice.dart' show saoPauloToday;

/// U-69 — the invitation opens on a warm page: `invitation_preview(token)`.
///
/// Pinned on the RPC's output, read by an ANONYMOUS client (the invitee has no
/// session yet):
/// * exactly the listed keys — first names, never an e-mail or a surname, and
///   per day only (date, lane, effective profile id): no note, no aviso, no
///   relato, nothing of the past;
/// * the next 14 days of the CURRENT mode's lanes (F-07), the effective carer
///   after a swap;
/// * a dead token (revoked, expired, accepted, unknown), a viewer invitation
///   (F-50) and a legacy one (no placeholder) answer NULL — owner, 01/12/2026:
///   only a caregiver invitation for a pending member gets the preview;
/// * the first read stamps F-112's `opened_at`, like `get_invite_info`.
void invitationPreviewTests(GateFixture fx) {
  const keys = {
    'family_name', 'inviter_name', 'invitee_id', 'invitee_name', 'role_name',
    'expires_at', 'schedule_mode', 'today', 'horizon_days', 'children',
    'members', 'days',
  };

  Map<String, dynamic> rowOf(dynamic result) => result is List
      ? Map<String, dynamic>.from(result.first as Map)
      : Map<String, dynamic>.from(result as Map);

  /// The family's clock (America/Sao_Paulo — T-105).
  DateTime familyToday() => saoPauloToday();

  Future<void> premium(ThrowawayFamily fam) => fx.service.rpc<dynamic>(
      'set_family_plan',
      params: {'p_family_id': fam.familyId, 'p_plan': 'premium'});

  /// A pending member with an e-mailed caregiver invitation (F-56's shape).
  Future<({int profileId, int invitationId, String token})> invitePending(
      ThrowawayFamily fam, String name, String tag) async {
    await premium(fam);
    final born = rowOf(await fam.admin.rpc<dynamic>('add_pending_member', params: {
      'p_full_name': name,
      'p_role_id': fx.roleId('father'),
      'p_email': fx.testEmail(tag),
    }));
    final id = born['invitation_id'] as int;
    final token = (await fx.service
            .from('family_invitations')
            .select('token')
            .eq('id', id))
        .single['token'] as String;
    return (profileId: born['profile_id'] as int, invitationId: id, token: token);
  }

  Future<Map<String, dynamic>?> preview(String token) async {
    final r = await fx
        .newAnonClient()
        .rpc<dynamic>('invitation_preview', params: {'p_token': token});
    return r == null ? null : Map<String, dynamic>.from(r as Map);
  }

  Future<void> plan(ThrowawayFamily fam, DateTime day, int parent,
          {int? actual, int? childId, String? notes}) =>
      fx.service.from('care_schedules').insert({
        'family_id': fam.familyId,
        'schedule_date': isoDate(day),
        'scheduled_parent_id': parent,
        'actual_parent_id': ?actual,
        'child_id': ?childId,
        'notes': ?notes,
      });

  group('U-69 · invitation_preview', () {
    test('answers anonymously with exactly the listed keys, first names only',
        () async {
      final fam = await fx.createFamily('u69keys');
      final inv = await invitePending(fam, 'E2E Pai Prévia Sobrenome', 'u69-keys');
      await fx.service
          .from('children')
          .insert({'family_id': fam.familyId, 'first_name': 'Lia'});

      final p = (await preview(inv.token))!;
      expect(p.keys.toSet(), keys);
      expect(p['invitee_id'], inv.profileId);
      expect(p['invitee_name'], 'E2E', reason: 'first word only — no surname');
      expect(p['inviter_name'], 'E2E');
      expect(p['role_name'], 'father');
      expect(p['schedule_mode'], 'single');
      expect(p['horizon_days'], 14);
      final child = Map<String, dynamic>.from((p['children'] as List).single as Map);
      expect(child.keys.toSet(), {'id', 'first_name'});
      expect(child['first_name'], 'Lia');

      // Members: live, full, pending included; three keys each, no e-mail.
      final members = (p['members'] as List).cast<Map>();
      expect(members.map((m) => m['id']).toSet(),
          {fam.adminProfile.id, fam.memberProfile.id, inv.profileId});
      for (final m in members) {
        expect(m.keys.toSet(), {'id', 'first_name', 'color_slot'});
      }
      expect(p.toString(), isNot(contains('@')), reason: 'no e-mail anywhere');
      expect(p.toString(), isNot(contains('Sobrenome')));

      // The contract the app reads parses exactly this answer.
      final parsed = InvitationPreview.fromJson(p);
      expect(parsed.inviteeId, inv.profileId);
      expect(parsed.children.single.firstName, 'Lia');
      expect(parsed.members, hasLength(3));
      expect(parsed.horizonDays, 14);
    });

    test('the next 14 days only, the effective carer, and never the day\'s '
        'note', () async {
      final fam = await fx.createFamily('u69days');
      final inv = await invitePending(fam, 'E2E Pai Dias', 'u69-days');
      final today = familyToday();
      final a = fam.adminProfile.id, b = fam.memberProfile.id;
      await plan(fam, today.subtract(const Duration(days: 1)), a); // past
      await plan(fam, today, a, notes: 'U69-SEGREDO-NOTA');
      await plan(fam, today.add(const Duration(days: 1)), a, actual: b); // swap
      await plan(fam, today.add(const Duration(days: 2)), inv.profileId);
      await plan(fam, today.add(const Duration(days: 14)), a); // beyond

      final p = (await preview(inv.token))!;
      expect(p['today'], isoDate(today));
      final days = (p['days'] as List).cast<Map>();
      expect(days.map((d) => d['date']).toList(), [
        isoDate(today),
        isoDate(today.add(const Duration(days: 1))),
        isoDate(today.add(const Duration(days: 2))),
      ]);
      expect(days.map((d) => d['profile_id']).toList(), [a, b, inv.profileId],
          reason: 'the real carer after a swap; the invitee\'s own day');
      for (final d in days) {
        expect(d.keys.toSet(), {'date', 'child_id', 'profile_id'});
      }
      expect(p.toString(), isNot(contains('U69-SEGREDO-NOTA')));
    });

    test('a per-child family shows the children\'s lanes, not the old family '
        'lane', () async {
      final fam = await fx.createFamily('u69lanes');
      final inv = await invitePending(fam, 'E2E Pai Faixas', 'u69-lanes');
      final today = familyToday();
      final lia = rowOf(await fx.service
          .from('children')
          .insert({'family_id': fam.familyId, 'first_name': 'Lia', 'sort_order': 0})
          .select())['id'] as int;
      final theo = rowOf(await fx.service
          .from('children')
          .insert({'family_id': fam.familyId, 'first_name': 'Theo', 'sort_order': 1})
          .select())['id'] as int;
      // The old single lane, on a day inside the window (one mode per day — F-07).
      await plan(fam, today.add(const Duration(days: 3)), fam.adminProfile.id);
      await fx.service
          .from('families')
          .update({'schedule_mode': 'per_child'}).eq('id', fam.familyId);
      await plan(fam, today, fam.adminProfile.id, childId: lia);
      await plan(fam, today, fam.memberProfile.id, childId: theo);

      final p = (await preview(inv.token))!;
      expect(p['schedule_mode'], 'per_child');
      expect((p['children'] as List).map((c) => c['first_name']).toList(),
          ['Lia', 'Theo']);
      final days = (p['days'] as List).cast<Map>();
      expect(days.map((d) => d['child_id']).toSet(), {lia, theo},
          reason: 'the NULL lane of the old single plan never counts');
      expect(days, hasLength(2));
    });

    test('the e-mail\'s door — invitation_preview_data — answers the same by '
        'id, never stamps opened_at, and is closed to clients', () async {
      final fam = await fx.createFamily('u69data');
      final inv = await invitePending(fam, 'E2E Pai Email', 'u69-data');
      final data = Map<String, dynamic>.from(await fx.service.rpc<dynamic>(
          'invitation_preview_data',
          params: {'p_invitation_id': inv.invitationId}) as Map);
      expect(data.keys.toSet(), keys);
      expect(data['invitee_id'], inv.profileId);
      final row = (await fx.service
              .from('family_invitations')
              .select('opened_at')
              .eq('id', inv.invitationId))
          .single;
      expect(row['opened_at'], isNull,
          reason: 'our own send is never "the invitee opened it" (F-112)');

      await expectRejected(() => fx.newAnonClient().rpc<dynamic>(
          'invitation_preview_data',
          params: {'p_invitation_id': inv.invitationId}));
      await expectRejected(() => fam.admin.rpc<dynamic>(
          'invitation_preview_data',
          params: {'p_invitation_id': inv.invitationId}));
    });

    test('the first read stamps F-112\'s opened_at', () async {
      final fam = await fx.createFamily('u69open');
      final inv = await invitePending(fam, 'E2E Pai Aberto', 'u69-open');
      await preview(inv.token);
      final row = (await fx.service
              .from('family_invitations')
              .select('opened_at')
              .eq('id', inv.invitationId))
          .single;
      expect(row['opened_at'], isNotNull);
      final opens = await fx.service
          .from('invitation_opens')
          .select()
          .eq('invitation_id', inv.invitationId);
      expect(opens, hasLength(1));
    });

    test('a dead token answers NULL — revoked, expired, unknown', () async {
      final fam = await fx.createFamily('u69dead');
      final revoked = await invitePending(fam, 'E2E Pai Revogado', 'u69-rev');
      await fam.admin.rpc<dynamic>('revoke_invitation',
          params: {'p_invitation_id': revoked.invitationId});
      expect(await preview(revoked.token), isNull);

      final expired = await invitePending(fam, 'E2E Pai Expirado', 'u69-exp');
      await fx.service.from('family_invitations').update({
        'expires_at':
            DateTime.now().toUtc().subtract(const Duration(hours: 1)).toIso8601String(),
      }).eq('id', expired.invitationId);
      expect(await preview(expired.token), isNull);

      expect(await preview('00000000-0000-0000-0000-000000000000'), isNull);
    });

    test('an accepted invitation answers NULL — the seat is taken', () async {
      final fam = await fx.createFamily('u69acc');
      final inv = await invitePending(fam, 'E2E Pai Aceito', 'u69-acc');
      await fx.createInvitedUser(fx.testEmail('u69-acc'), inv.token,
          fullName: 'E2E Pai Aceito');
      expect(await preview(inv.token), isNull);
    });

    test('a legacy invitation (no placeholder) answers NULL', () async {
      final fam = await fx.createFamily('u69legacy');
      await premium(fam);
      final legacy = rowOf(await fam.admin.rpc<dynamic>('create_invitation', params: {
        'p_email': fx.testEmail('u69-legacy'),
        'p_role_id': fx.roleId('father'),
      }));
      expect(await preview(legacy['token'] as String), isNull);
    });
    test('a viewer invitation answers NULL — F-50 keeps today\'s screen',
        () async {
      const flag = 'feature.viewers';
      final before = await readFlag(fx, flag);
      await writeFlag(fx, flag, 'true');
      try {
        final fam = await fx.createFamily('u69viewer');
        final rows = await fam.admin.rpc<dynamic>('create_viewer_invitation',
            params: {
              'p_email': fx.testEmail('u69-viewer'),
              'p_role_id': fx.roleId('grandmother'),
            });
        final token = (rows as List).single['token'] as String;
        expect(await preview(token), isNull);
      } finally {
        await writeFlag(fx, flag, before);
      }
    });
  });
}
