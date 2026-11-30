import 'package:entrelares_db_gate/entrelares_db_gate.dart';
import 'package:test/test.dart';

import '_helpers.dart';

/// F-112 — knowing whether an invitation was OPENED, and one gentle nudge.
///
/// * `opened_at` is stamped by the invitee's first screen — the token-keyed
///   `get_invite_info` — ONCE, never by a live member of the inviting family
///   (the founder checking their own link), and it leaves a durable row in
///   `invitation_opens` for the T-99 bulletin (the S-15 purge erases the
///   invitation row, never the ledger).
/// * `invitation_founder_nudges_due()` tells the inviter once per open
///   caregiver invitation, `invitation.founder_nudge_hours` after it was
///   created: kind `not_opened` or `opened`, in the catalog's words.
/// * `pending_invite_nudges_due()` tells the family's ADMINS once per pending
///   member that was never invited, `onboarding.pending_invite_nudge_hours`
///   after the placeholder was created: kind `no_invite`.
/// * Both are silenced by a pending family deletion; neither reaches a member
///   who is not the inviter / an admin; both keys refuse a value out of range.
///
/// Time is simulated through the service client (`created_at` backdated), the
/// way the F-101 suite backdates `expires_at`. Every call is scoped to the
/// test's family.
void invitationNudgeTests(GateFixture fx) {
  Map<String, dynamic> rowOf(dynamic result) => result is List
      ? Map<String, dynamic>.from(result.first as Map)
      : Map<String, dynamic>.from(result as Map);

  Future<void> premium(ThrowawayFamily fam) => fx.service.rpc<dynamic>(
      'set_family_plan',
      params: {'p_family_id': fam.familyId, 'p_plan': 'premium'});

  /// A placeholder with an e-mailed invitation (F-56's shape).
  Future<({int profileId, int invitationId})> invitePending(
      ThrowawayFamily fam, String name, String tag) async {
    await premium(fam);
    final born = rowOf(await fam.admin.rpc<dynamic>('add_pending_member', params: {
      'p_full_name': name,
      'p_role_id': fx.roleId('father'),
      'p_email': fx.testEmail(tag),
    }));
    return (
      profileId: born['profile_id'] as int,
      invitationId: born['invitation_id'] as int,
    );
  }

  /// A placeholder nobody invited.
  Future<int> addPendingOnly(ThrowawayFamily fam, String name) async {
    await premium(fam);
    final born = rowOf(await fam.admin.rpc<dynamic>('add_pending_member', params: {
      'p_full_name': name,
      'p_role_id': fx.roleId('father'),
    }));
    return born['profile_id'] as int;
  }

  Future<Map<String, dynamic>> invitation(int id) async =>
      Map<String, dynamic>.from(
          (await fx.service.from('family_invitations').select().eq('id', id))
              .single);

  Future<String> tokenOf(int id) async => (await invitation(id))['token'] as String;

  String hoursAgo(int h) =>
      DateTime.now().toUtc().subtract(Duration(hours: h)).toIso8601String();

  Future<void> ageInvitation(int id, int hours) => fx.service
      .from('family_invitations')
      .update({'created_at': hoursAgo(hours)}).eq('id', id);

  Future<void> agePlaceholder(int profileId, int hours) => fx.service
      .from('profiles')
      .update({'created_at': hoursAgo(hours)}).eq('id', profileId);

  Future<List<Map<String, dynamic>>> runFounder(ThrowawayFamily fam) async =>
      ((await fx.service.rpc<dynamic>('invitation_founder_nudges_due',
              params: {'p_family_id': fam.familyId})) as List)
          .cast<Map<String, dynamic>>();

  Future<List<Map<String, dynamic>>> runPending(ThrowawayFamily fam) async =>
      ((await fx.service.rpc<dynamic>('pending_invite_nudges_due',
              params: {'p_family_id': fam.familyId})) as List)
          .cast<Map<String, dynamic>>();

  Future<List<Map<String, dynamic>>> nudges(int profileId) async =>
      (await fx.service
              .from('notifications')
              .select()
              .eq('recipient_profile_id', profileId)
              .eq('type', 'invitation_nudge')
              .order('id', ascending: true))
          .cast<Map<String, dynamic>>();

  Future<String> familyName(ThrowawayFamily fam) async => (await fx.service
          .from('families')
          .select('name')
          .eq('id', fam.familyId))
      .single['name'] as String;

  Future<List<Map<String, dynamic>>> opens(int invitationId) async =>
      (await fx.service
              .from('invitation_opens')
              .select()
              .eq('invitation_id', invitationId))
          .cast<Map<String, dynamic>>();

  group('F-112 · the invitation was opened', () {
    test('the invitee\'s first read stamps opened_at once, and the ledger '
        'keeps it', () async {
      final fam = await fx.createFamily('f112open');
      final inv = await invitePending(fam, 'E2E Pai Aberto', 'f112-open');
      final token = await tokenOf(inv.invitationId);
      expect((await invitation(inv.invitationId))['opened_at'], isNull);

      final anon = fx.newAnonClient();
      final info = rowOf(await anon
          .rpc<dynamic>('get_invite_info', params: {'p_token': token}));
      expect(info['invitee_name'], 'E2E Pai Aberto',
          reason: 'the read still answers what it always did');

      final first = (await invitation(inv.invitationId))['opened_at'];
      expect(first, isNotNull);
      final ledger = await opens(inv.invitationId);
      expect(ledger, hasLength(1));
      expect(ledger.single['family_id'], fam.familyId);

      // A second read moves nothing.
      await anon.rpc<dynamic>('get_invite_info', params: {'p_token': token});
      expect((await invitation(inv.invitationId))['opened_at'], first);
      expect(await opens(inv.invitationId), hasLength(1));
    });

    test('the inviting family reading its own link never stamps', () async {
      final fam = await fx.createFamily('f112own');
      final inv = await invitePending(fam, 'E2E Pai Proprio', 'f112-own');
      final token = await tokenOf(inv.invitationId);

      await fam.admin.rpc<dynamic>('get_invite_info', params: {'p_token': token});
      await fam.member.rpc<dynamic>('get_invite_info', params: {'p_token': token});
      expect((await invitation(inv.invitationId))['opened_at'], isNull,
          reason: 'the founder checking the link is not the other parent');
      expect(await opens(inv.invitationId), isEmpty);
    });

    test('a signed-in reader of another family does stamp', () async {
      final fam = await fx.createFamily('f112other');
      final other = await fx.createFamily('f112stranger');
      final inv = await invitePending(fam, 'E2E Pai Outro', 'f112-other');
      final token = await tokenOf(inv.invitationId);

      await other.admin
          .rpc<dynamic>('get_invite_info', params: {'p_token': token});
      expect((await invitation(inv.invitationId))['opened_at'], isNotNull);
    });

    test('a dead token stamps nothing', () async {
      final fam = await fx.createFamily('f112dead');
      final inv = await invitePending(fam, 'E2E Pai Revogado', 'f112-dead');
      final token = await tokenOf(inv.invitationId);
      await fam.admin.rpc<dynamic>('revoke_invitation',
          params: {'p_invitation_id': inv.invitationId});

      final anon = fx.newAnonClient();
      final answer =
          await anon.rpc<dynamic>('get_invite_info', params: {'p_token': token});
      expect(answer is List ? answer : [answer], anyOf(isEmpty, [null]));
      expect((await invitation(inv.invitationId))['opened_at'], isNull);
      expect(await opens(inv.invitationId), isEmpty);
    });

    test('no client can read the ledger or call the stamp directly', () async {
      final fam = await fx.createFamily('f112grant');
      await expectRejected(() => fam.admin.from('invitation_opens').select());
      await expectRejected(() => fam.admin.rpc<dynamic>(
          'note_invitation_opened',
          params: {'p_token': '00000000-0000-0000-0000-000000000000'}));
      await expectRejected(() => fam.admin.rpc<dynamic>(
          'invitation_founder_nudges_due',
          params: {'p_family_id': fam.familyId}));
      await expectRejected(() => fam.admin.rpc<dynamic>(
          'pending_invite_nudges_due',
          params: {'p_family_id': fam.familyId}));
    });
  });

  group('F-112 · the founder\'s nudge', () {
    test('not opened: once, after the delay, in the catalog\'s words', () async {
      final fam = await fx.createFamily('f112nopen');
      final inv = await invitePending(fam, 'E2E Pai Calmo', 'f112-nopen');
      expect(await runFounder(fam), isEmpty, reason: 'too early');

      await ageInvitation(inv.invitationId, 25);
      final due = await runFounder(fam);
      expect(due, hasLength(1));
      expect(due.single['invitation_id'], inv.invitationId);
      expect(due.single['profile_id'], fam.adminProfile.id);
      expect(due.single['kind'], 'not_opened');

      final n = await nudges(fam.adminProfile.id);
      expect(n, hasLength(1));
      expect(n.single['title'], 'Que tal falar sobre o convite?');
      final family = await familyName(fam);
      expect(n.single['message'],
          'E2E Pai Calmo ainda não abriu o convite para se juntar à família '
          '$family. Para ajudar a entender o objetivo de se juntar a você no '
          'Entrelares, preparamos mensagens prontas para você mandar pelo '
          'WhatsApp.');
      expect(n.single['params'], {
        'kind': 'not_opened',
        'name': 'E2E Pai Calmo',
        'family': family,
        'invitation_id': inv.invitationId,
      });
      // The other member did not send it and hears nothing.
      expect(await nudges(fam.memberProfile.id), isEmpty);

      // Once — opening it now does not earn a second message.
      await fx.newAnonClient().rpc<dynamic>('get_invite_info',
          params: {'p_token': await tokenOf(inv.invitationId)});
      expect(await runFounder(fam), isEmpty);
      expect(await nudges(fam.adminProfile.id), hasLength(1));
      expect((await invitation(inv.invitationId))['founder_nudged_at'],
          isNotNull);
    });

    test('opened and not joined: the second wording', () async {
      final fam = await fx.createFamily('f112seen');
      final inv = await invitePending(fam, 'E2E Pai Viu', 'f112-seen');
      await fx.newAnonClient().rpc<dynamic>('get_invite_info',
          params: {'p_token': await tokenOf(inv.invitationId)});
      await ageInvitation(inv.invitationId, 25);

      final due = await runFounder(fam);
      expect(due.single['kind'], 'opened');
      final n = (await nudges(fam.adminProfile.id)).single;
      expect(n['title'], 'O convite foi visto');
      final family = await familyName(fam);
      expect(n['message'],
          'E2E Pai Viu abriu o convite, mas ainda não se juntou a você na '
          'família $family. Para ajudar a outra pessoa a entender a ideia do '
          'Entrelares, no que ele pode ajudar e como entrar, preparamos '
          'mensagens prontas, com o passo a passo, para você mandar pelo '
          'WhatsApp.');
      expect(n['params']['kind'], 'opened');
    });

    test('a revoked, accepted or expired invitation is nobody\'s news',
        () async {
      // Two placeholders per family: admin + member + two is the caregiver
      // ceiling (max_caregivers), so the accepted case gets its own family.
      final fam = await fx.createFamily('f112closed');
      final other = await fx.createFamily('f112closed2');
      final revoked = await invitePending(fam, 'E2E Pai Revogado', 'f112-rev');
      await fam.admin.rpc<dynamic>('revoke_invitation',
          params: {'p_invitation_id': revoked.invitationId});
      await ageInvitation(revoked.invitationId, 25);

      final expired = await invitePending(fam, 'E2E Pai Expirado', 'f112-exp');
      await fx.service.from('family_invitations').update({
        'created_at': hoursAgo(200),
        'expires_at': hoursAgo(1),
      }).eq('id', expired.invitationId);

      final accepted = await invitePending(other, 'E2E Pai Aceito', 'f112-acc');
      await fx.service.from('family_invitations').update({
        'created_at': hoursAgo(25),
        'accepted_at': hoursAgo(1),
      }).eq('id', accepted.invitationId);

      expect(await runFounder(fam), isEmpty);
      expect(await runFounder(other), isEmpty);
      expect(await nudges(fam.adminProfile.id), isEmpty);
      expect(await nudges(other.adminProfile.id), isEmpty);
    });

    test('a pending family deletion silences it, and nothing is stamped',
        () async {
      final fam = await fx.createFamily('f112del');
      final inv = await invitePending(fam, 'E2E Pai Silencio', 'f112-del');
      await ageInvitation(inv.invitationId, 25);
      await fx.service.from('family_deletion_requests').insert({
        'family_id': fam.familyId,
        'requested_by': fam.adminProfile.id,
        'scheduled_for':
            DateTime.now().toUtc().add(const Duration(days: 30)).toIso8601String(),
      });
      expect(await runFounder(fam), isEmpty);
      expect((await invitation(inv.invitationId))['founder_nudged_at'], isNull,
          reason: 'no reader, no stamp: if the deletion is withdrawn the '
              'inviter is still told');
    });
  });

  group('F-112 · a pending member nobody invited', () {
    test('the admins are told once, the other caregiver is not', () async {
      final fam = await fx.createFamily('f112pend');
      final pending = await addPendingOnly(fam, 'E2E Mae Pendente');
      expect(await runPending(fam), isEmpty, reason: 'too early');

      await agePlaceholder(pending, 49);
      final due = await runPending(fam);
      expect(due, hasLength(1));
      expect(due.single['member_profile_id'], pending);
      expect(due.single['profile_id'], fam.adminProfile.id);

      final n = (await nudges(fam.adminProfile.id)).single;
      expect(n['title'], 'O convite ainda não foi enviado');
      expect(n['message'],
          'E2E Mae Pendente já está na família, mas ainda não recebeu o '
          'convite. Quando se sentir à vontade, mande o convite — o calendário '
          'fica pronto para quando E2E Mae Pendente chegar.');
      expect(n['params'], {
        'kind': 'no_invite',
        'name': 'E2E Mae Pendente',
        'profile_id': pending,
      });
      expect(await nudges(fam.memberProfile.id), isEmpty,
          reason: 'only an admin can invite');

      expect(await runPending(fam), isEmpty);
      expect(await nudges(fam.adminProfile.id), hasLength(1));
    });

    test('a placeholder ever invited is not told, even after the purge',
        () async {
      final fam = await fx.createFamily('f112purged');
      final inv = await invitePending(fam, 'E2E Pai Convidado', 'f112-purged');
      await agePlaceholder(inv.profileId, 49);
      expect(await runPending(fam), isEmpty, reason: 'it has an invitation');

      // The S-15 purge erases the never-accepted row; the log survives.
      await fx.service
          .from('family_invitations')
          .delete()
          .eq('id', inv.invitationId);
      expect(await runPending(fam), isEmpty,
          reason: 'account_logs still says an invitation was created');
    });

    test('a pending family deletion silences it', () async {
      final fam = await fx.createFamily('f112pdel');
      final pending = await addPendingOnly(fam, 'E2E Mae Silencio');
      await agePlaceholder(pending, 49);
      await fx.service.from('family_deletion_requests').insert({
        'family_id': fam.familyId,
        'requested_by': fam.adminProfile.id,
        'scheduled_for':
            DateTime.now().toUtc().add(const Duration(days: 30)).toIso8601String(),
      });
      expect(await runPending(fam), isEmpty);
    });
  });

  group('F-112 · the keys refuse what the product cannot hold', () {
    for (final (key, low, high) in [
      ('invitation.founder_nudge_hours', '5', '73'),
      ('onboarding.pending_invite_nudge_hours', '23', '169'),
    ]) {
      test('$key stays in range', () async {
        final row = (await fx.service
                .from('app_settings')
                .select('value, min_value, max_value, help')
                .eq('key', key))
            .single;
        expect(row['help'], isA<Map>());
        for (final bad in [low, high]) {
          await expectRejected(() => fx.service
              .from('app_settings')
              .update({'value': bad}).eq('key', key));
        }
      });
    }
  });
}
