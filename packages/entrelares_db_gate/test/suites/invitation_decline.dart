import 'dart:convert';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_gate/entrelares_db_gate.dart';
import 'package:http/http.dart' as http;
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

import '_helpers.dart';

/// F-113 — a respectful "no", and at most one reminder to the invitee.
///
/// * `decline_invitation(token)` — anonymous, the token is the capability —
///   closes a caregiver invitation for a pending member: `declined_at` AND
///   `revoked_at`, so every path that asks "is it still open?" refuses it (the
///   claim paths, F-88's offer, U-69's preview, F-101's expiry notice, F-112's
///   nudge). The inviter hears it once (`invitation_nudge` kind `declined`, in
///   the catalog's words); the family's account timeline never logs it as
///   `invitation_revoked`; the ledger keeps the count past the 30-day purge.
///   A live member of the inviting family cannot decline for the other person;
///   a dead, viewer or legacy token declines nothing.
/// * The reopened link answers `declined` and the inviter's first name.
/// * `invitee_reminders_due()` picks the ONE reminder per invitation: an
///   e-mailed caregiver invitation, not opened, not declined, after
///   `invitation.invitee_reminder_hours`, within the day's cap.
///   `invitee_reminder_sent()` stamps it once. `send-swap-email` runs the batch
///   for the secret key only, and stamps a suppressed test recipient as sent.
void invitationDeclineTests(GateFixture fx) {
  Map<String, dynamic> rowOf(dynamic result) => result is List
      ? Map<String, dynamic>.from(result.first as Map)
      : Map<String, dynamic>.from(result as Map);

  Future<void> premium(ThrowawayFamily fam) => fx.service.rpc<dynamic>(
      'set_family_plan',
      params: {'p_family_id': fam.familyId, 'p_plan': 'premium'});

  /// A placeholder with an e-mailed invitation (F-56's shape).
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

  Future<Map<String, dynamic>> invitation(int id) async =>
      Map<String, dynamic>.from(
          (await fx.service.from('family_invitations').select().eq('id', id))
              .single);

  String hoursAgo(int h) =>
      DateTime.now().toUtc().subtract(Duration(hours: h)).toIso8601String();

  Future<List<Map<String, dynamic>>> nudges(int profileId) async =>
      (await fx.service
              .from('notifications')
              .select()
              .eq('recipient_profile_id', profileId)
              .eq('type', 'invitation_nudge')
              .order('id', ascending: true))
          .cast<Map<String, dynamic>>();

  Future<dynamic> decline(SupabaseClient client, String token) =>
      client.rpc<dynamic>('decline_invitation', params: {'p_token': token});

  String firstName(String full) => full.trim().split(' ').first;

  group('F-113 · the invitee declines', () {
    test('closed everywhere, the inviter hears it once in the catalog\'s '
        'words, and the timeline never says "revoked"', () async {
      final fam = await fx.createFamily('f113no');
      final inv = await invitePending(fam, 'E2E Pai Recusa', 'f113-no');
      final anon = fx.newAnonClient();

      final answer = await decline(anon, inv.token);
      expect(answer, firstName(fam.adminProfile.fullName),
          reason: 'the confirmation names the inviter by first name');

      final row = await invitation(inv.invitationId);
      expect(row['declined_at'], isNotNull);
      expect(row['revoked_at'], isNotNull,
          reason: 'every "is it open" filter reads revoked_at');

      final ledger = await fx.service
          .from('invitation_declines')
          .select()
          .eq('invitation_id', inv.invitationId);
      expect(ledger, hasLength(1));
      expect(ledger.single['family_id'], fam.familyId);

      final told = await nudges(fam.adminProfile.id);
      expect(told, hasLength(1));
      expect(told.single['title'], 'Resposta ao convite');
      expect(told.single['message'],
          'E2E Pai Recusa preferiu não entrar por agora. O calendário segue '
          'funcionando com você, e você pode convidar de novo quando fizer '
          'sentido.');
      final params = Map<String, dynamic>.from(told.single['params'] as Map);
      expect(params['kind'], 'declined');
      expect(params['name'], 'E2E Pai Recusa');
      expect(params['invitation_id'], inv.invitationId);
      expect(await nudges(fam.memberProfile.id), isEmpty,
          reason: 'only the inviter hears it');

      final logs = await fx.service
          .from('account_logs')
          .select('action')
          .eq('family_id', fam.familyId)
          .eq('target_profile_id', inv.profileId);
      expect(logs.map((l) => l['action']), isNot(contains('invitation_revoked')),
          reason: 'nobody in the family revoked it');

      // A retry answers the same and tells nobody twice.
      expect(await decline(anon, inv.token), firstName(fam.adminProfile.fullName));
      expect(await nudges(fam.adminProfile.id), hasLength(1));

      // The reopened link: a calm page, not "invalid".
      expect(
          await anon.rpc<dynamic>('invite_token_status',
              params: {'p_token': inv.token}),
          'declined');
      expect(
          await anon.rpc<dynamic>('invitation_declined_inviter',
              params: {'p_token': inv.token}),
          firstName(fam.adminProfile.fullName));
    });

    test('a declined invitation is refused on every claim path', () async {
      final fam = await fx.createFamily('f113claim');
      final inv = await invitePending(fam, 'E2E Pai Fechado', 'f113-claim');
      await decline(fx.newAnonClient(), inv.token);

      // handle_new_user (register-invitee's pre-confirmed account).
      await expectRejected(() => fx.createInvitedUser(
          fx.testEmail('f113-claim'), inv.token,
          fullName: 'E2E Fechado'));

      // The F-108 confirmation path: refused already at the sign-up.
      await expectRejected(() => fx.createUnconfirmedInvitedUser(
          fx.testEmail('f113-claim-late'), inv.token,
          fullName: 'E2E Tarde'));

      // F-88: a solo founder is offered nothing and cannot join.
      final solo = await fx.createSoloFounder('f113-solo');
      expect(
          await solo.client.rpc<dynamic>('invitation_offer_for_token',
              params: {'p_token': inv.token}) as List,
          isEmpty);
      await expectRejected(() => solo.client.rpc<dynamic>(
              'join_invitation_from_empty_family', params: {
            'p_token': inv.token,
            'p_policy_version': PolicyVersions.current,
          }));

      // U-69's preview has nothing to show.
      final preview = await fx.newAnonClient()
          .rpc<dynamic>('invitation_preview', params: {'p_token': inv.token});
      expect(preview, isNull);

      final seat = (await fx.service
              .from('profiles')
              .select('user_id')
              .eq('id', inv.profileId))
          .single;
      expect(seat['user_id'], isNull, reason: 'the seat stays the family\'s');
    });

    test('a live member of the inviting family cannot decline for the other '
        'person', () async {
      final fam = await fx.createFamily('f113own');
      final inv = await invitePending(fam, 'E2E Pai Proprio', 'f113-own');

      await expectRejected(() => decline(fam.admin, inv.token),
          contains: 'não recusa');
      await expectRejected(() => decline(fam.member, inv.token),
          contains: 'não recusa');
      final row = await invitation(inv.invitationId);
      expect(row['declined_at'], isNull);
      expect(row['revoked_at'], isNull);
    });

    test('a revoked, expired or viewer token declines nothing', () async {
      final fam = await fx.createFamily('f113dead');
      final anon = fx.newAnonClient();

      final revoked = await invitePending(fam, 'E2E Pai Revogado', 'f113-rev');
      await fam.admin.rpc<dynamic>('revoke_invitation',
          params: {'p_invitation_id': revoked.invitationId});
      expect(await decline(anon, revoked.token), isNull);
      expect((await invitation(revoked.invitationId))['declined_at'], isNull);

      final expired = await invitePending(fam, 'E2E Pai Expirado', 'f113-exp');
      await fx.service.from('family_invitations').update(
          {'expires_at': hoursAgo(1)}).eq('id', expired.invitationId);
      expect(await decline(anon, expired.token), isNull);
      expect(
          await anon.rpc<dynamic>('invite_token_status',
              params: {'p_token': expired.token}),
          'unusable');

      final viewerToken = rowOf(await fam.admin.rpc<dynamic>(
          'create_viewer_invitation', params: {
        'p_email': fx.testEmail('f113-viewer'),
        'p_role_id': fx.roleId('grandmother'),
      }))['token'] as String;
      expect(await decline(anon, viewerToken), isNull);

      expect(await decline(anon, '00000000-0000-0000-0000-000000000000'),
          isNull);
      expect(await nudges(fam.adminProfile.id),
          isNot(contains(predicate<Map<String, dynamic>>(
              (n) => (n['params'] as Map)['kind'] == 'declined'))));
    });

    test('F-101 and F-112 stay quiet about a declined invitation', () async {
      final fam = await fx.createFamily('f113quiet');
      final inv = await invitePending(fam, 'E2E Pai Quieto', 'f113-quiet');
      await decline(fx.newAnonClient(), inv.token);

      await fx.service.from('family_invitations').update(
          {'created_at': hoursAgo(48)}).eq('id', inv.invitationId);
      await fx.service.rpc<dynamic>('invitation_founder_nudges_due',
          params: {'p_family_id': fam.familyId});
      final kinds = (await nudges(fam.adminProfile.id))
          .map((n) => (n['params'] as Map)['kind'])
          .toList();
      expect(kinds, ['declined'], reason: 'no "not opened" after a no');

      await fx.service.from('family_invitations').update(
          {'expires_at': hoursAgo(1)}).eq('id', inv.invitationId);
      await fx.service.rpc<dynamic>('invitation_expiry_notices_due',
          params: {'p_family_id': fam.familyId});
      expect(
          await fx.service
              .from('notifications')
              .select('id')
              .eq('recipient_profile_id', fam.adminProfile.id)
              .eq('type', 'invitation_expired'),
          isEmpty,
          reason: 'a declined invitation did not expire unanswered');
    });
  });

  group('F-113 · the one reminder to the invitee', () {
    Future<List<int>> due(ThrowawayFamily fam) async =>
        ((await fx.service.rpc<dynamic>('invitee_reminders_due',
                params: {'p_family_id': fam.familyId})) as List)
            .map((r) => (r as Map)['invitation_id'] as int)
            .toList();

    Future<void> emailLeft(int id, int hours) => fx.service
        .from('family_invitations')
        .update({'email_sent_at': hoursAgo(hours)}).eq('id', id);

    test('due once, after the delay, only while nobody opened or declined',
        () async {
      // Two placeholders per family: with the admin and the member that is
      // the four caregivers a family may hold.
      final fam = await fx.createFamily('f113due');
      final waiting = await invitePending(fam, 'E2E Pai Espera', 'f113-wait');
      final opened = await invitePending(fam, 'E2E Pai Abriu', 'f113-open');
      final other = await fx.createFamily('f113due-no');
      final declined = await invitePending(other, 'E2E Pai Nao', 'f113-nao');

      expect(await due(fam), isEmpty,
          reason: 'an e-mail that never left has nothing to remind');
      await emailLeft(waiting.invitationId, 10);
      expect(await due(fam), isEmpty, reason: '10 h is too early');

      for (final inv in [waiting, opened]) {
        await emailLeft(inv.invitationId, 73);
      }
      await emailLeft(declined.invitationId, 73);
      await fx.newAnonClient()
          .rpc<dynamic>('get_invite_info', params: {'p_token': opened.token});
      await decline(fx.newAnonClient(), declined.token);

      expect(await due(fam), [waiting.invitationId],
          reason: 'opened is the founder\'s conversation (F-112)');
      expect(await due(other), isEmpty, reason: 'a no is a no');

      expect(
          await fx.service.rpc<dynamic>('invitee_reminder_sent',
              params: {'p_invitation_id': waiting.invitationId}),
          isTrue);
      expect(
          await fx.service.rpc<dynamic>('invitee_reminder_sent',
              params: {'p_invitation_id': waiting.invitationId}),
          isFalse,
          reason: 'once per row');
      expect(await due(fam), isEmpty);
      expect(
          await fx.service
              .from('invitee_reminder_sends')
              .select()
              .eq('invitation_id', waiting.invitationId),
          hasLength(1));
    });

    test('0 switches it off; the day\'s cap holds the rest', () async {
      final fam = await fx.createFamily('f113cap');
      final inv = await invitePending(fam, 'E2E Pai Teto', 'f113-cap');
      await emailLeft(inv.invitationId, 100);

      const hoursKey = 'invitation.invitee_reminder_hours';
      const capKey = 'invitation.invitee_reminder_daily_cap';
      final hoursBefore = await readFlag(fx, hoursKey);
      final capBefore = await readFlag(fx, capKey);
      try {
        await writeFlag(fx, hoursKey, '0');
        expect(await due(fam), isEmpty);
        await writeFlag(fx, hoursKey, hoursBefore);
        expect(await due(fam), [inv.invitationId]);

        // A cap already spent today defers everybody (nothing is lost: the
        // row stays due for tomorrow). One send now, cap 1.
        await fx.service.from('invitee_reminder_sends').insert({
          'invitation_id': -fam.familyId,
          'family_id': fam.familyId,
        });
        await writeFlag(fx, capKey, '1');
        expect(await due(fam), isEmpty);
        expect(
            (await invitation(inv.invitationId))['invitee_reminded_at'], isNull);
      } finally {
        await writeFlag(fx, hoursKey, hoursBefore);
        await writeFlag(fx, capKey, capBefore);
        await fx.service
            .from('invitee_reminder_sends')
            .delete()
            .eq('invitation_id', -fam.familyId);
      }
    });

    test('the hours key refuses a value under a day, unless it is 0', () async {
      const key = 'invitation.invitee_reminder_hours';
      final before = await readFlag(fx, key);
      try {
        await expectRejected(() => writeFlag(fx, key, '12'),
            contains: 'pelo menos 24');
        await expectRejected(() => writeFlag(fx, key, '121'));
        await writeFlag(fx, key, '24');
        await writeFlag(fx, key, '0');
      } finally {
        await writeFlag(fx, key, before);
      }
    });

    test('send-swap-email runs the batch for the secret key only, and a test '
        'recipient counts as sent', () async {
      final fam = await fx.createFamily('f113edge');
      final inv = await invitePending(fam, 'E2E Pai Lembrete', 'f113-edge');
      await emailLeft(inv.invitationId, 80);

      Future<http.Response> post(Map<String, String> headers) => http.post(
            Uri.parse('${TestEnv.supabaseUrl.replaceAll(RegExp(r'/+$'), '')}'
                '/functions/v1/send-swap-email'),
            headers: {...headers, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'emailType': 'invitation_reminders',
              'familyId': fam.familyId,
            }),
          );

      final asMember = await post({
        'apikey': TestEnv.anonKey,
        'Authorization': 'Bearer ${fam.admin.auth.currentSession!.accessToken}',
      });
      expect(asMember.statusCode, 403,
          reason: 'a session never runs the batch. Body: ${asMember.body}');
      expect((await invitation(inv.invitationId))['invitee_reminded_at'], isNull);

      final asCron = await post({'apikey': TestEnv.serviceRoleKey});
      expect(asCron.statusCode, 200, reason: asCron.body);
      final body = jsonDecode(asCron.body) as Map<String, dynamic>;
      expect(body['suppressed'], 1, reason: asCron.body);
      expect(body['failed'], 0);
      expect((await invitation(inv.invitationId))['invitee_reminded_at'],
          isNotNull,
          reason: 'a suppressed test recipient is a message that left');
    });

    test('no client reads the ledgers or runs the batch functions', () async {
      final fam = await fx.createFamily('f113grant');
      for (final table in ['invitation_declines', 'invitee_reminder_sends']) {
        final rows = await fam.admin.from(table).select().then(
            (r) => r, onError: (_) => const <Map<String, dynamic>>[]);
        expect(rows, isEmpty, reason: '$table is service-role only');
      }
      await expectRejected(() => fam.admin.rpc<dynamic>(
          'invitee_reminders_due', params: {'p_family_id': fam.familyId}));
      await expectRejected(() => fx.newAnonClient().rpc<dynamic>(
          'invitee_reminder_sent', params: {'p_invitation_id': 1}));
    });
  });
}
