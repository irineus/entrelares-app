import 'package:entrelares_db_contracts/entrelares_db_contracts.dart';
import 'package:entrelares_db_gate/entrelares_db_gate.dart';
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

import '_helpers.dart';

/// F-137 — a SOLO family (one caregiver with a live account) writes the real
/// carer directly; the two-party rule returns by itself when a second one
/// joins, and holds untouched for everybody else.
///
/// `enforce_day_protection` decides from `active_member_count()` at write
/// time, so each case drives the real write path and moves the family between
/// the two states for real: a claim in, a departure out.
void soloFamilyTests(GateFixture fx) {
  const refusal = 'fluxo de aprovação';

  Future<int> addPending(SupabaseClient admin, String name) async {
    final result = await admin.rpc<dynamic>('add_pending_member', params: {
      'p_full_name': name,
      'p_role_id': fx.roleId('father'),
    });
    final row = (result is List ? result.first : result) as Map;
    return row['profile_id'] as int;
  }

  Future<CareSchedule> seedDay(
          SupabaseClient who, DateTime date, int planned) async =>
      CareSchedule.fromJson((await who.from('care_schedules').insert({
        'schedule_date': isoDate(date),
        'scheduled_parent_id': planned,
      }).select())
          .single);

  /// Writes the real carer the way the sheet does: fresh row, T-35 echo.
  Future<void> mark(SupabaseClient who, int dayId, int? actual) async {
    final fresh = await readDayById(who, dayId);
    await saveDay(
        who,
        actual == null
            ? CareSchedule(
                id: fresh.id,
                scheduleDate: fresh.scheduleDate,
                scheduledParentId: fresh.scheduledParentId,
                handoffTime: fresh.handoffTime,
                notes: fresh.notes,
                revision: fresh.revision,
                revisionToken: fresh.revisionToken,
                childId: fresh.childId,
              )
            : fresh.copyWith(actualParentId: actual));
  }

  Future<int> requestsOf(int familyId) async => (await fx.service
          .from('swap_requests')
          .select('id')
          .eq('family_id', familyId))
      .length;

  group('SoloFamilyTests', () {
    test('marks and unmarks a swapped day directly, both ways, with no '
        'request; the rule ends when the second caregiver joins', () async {
      final solo = await fx.createSoloFounder('f137');
      final family = solo.profile.familyId!;
      final other = await addPending(solo.client, 'E2E F137 Outro');

      final mine = await seedDay(
          solo.client, fx.nextFutureDate(), solo.profile.id);
      final theirs =
          await seedDay(solo.client, fx.nextFutureDate(), other);

      await mark(solo.client, mine.id, other);
      await mark(solo.client, theirs.id, solo.profile.id);
      expect((await readDayById(solo.client, mine.id)).actualParentId, other);
      expect((await readDayById(solo.client, theirs.id)).actualParentId,
          solo.profile.id);

      await mark(solo.client, mine.id, null);
      expect((await readDayById(solo.client, mine.id)).actualParentId, isNull);

      // The default answer: the plan itself moves.
      final plan = await readDayById(solo.client, mine.id);
      await saveDay(solo.client, plan.copyWith(scheduledParentId: other));
      expect((await readDayById(solo.client, mine.id)).scheduledParentId,
          other);

      expect(await requestsOf(family), 0);
      final log = (await fx.service
              .from('activity_logs')
              .select()
              .eq('schedule_id', theirs.id)
              .eq('action', 'UPDATE')
              .order('id', ascending: false)
              .limit(1))
          .single;
      final ctx = ActivityLog.fromJson(log).context!;
      expect(ctx.scheduledParentHasAccount, isFalse,
          reason: 'the record says the other had no account');
      expect(ctx.adminOverride, isTrue);

      // The second caregiver takes the seat: same days, two-party rules.
      final email = fx.testEmail('f137-claim');
      final invitation =
          await solo.client.rpc<dynamic>('create_invitation', params: {
        'p_email': email,
        'p_role_id': fx.roleId('father'),
        'p_profile_id': other,
      });
      final token =
          ((invitation is List ? invitation.first : invitation) as Map)['token']
              as String;
      await fx.createInvitedUser(email, token, fullName: 'E2E F137 Entrou');

      await expectRejected(() => mark(solo.client, theirs.id, null),
          contains: refusal);
      final later = await seedDay(
          solo.client, fx.nextFutureDate(), solo.profile.id);
      await expectRejected(() => mark(solo.client, later.id, other),
          contains: refusal);

      // A day marked while solo has no approved request and no snapshot. The
      // revert still works: the other answers, and only the mark goes.
      final joined = await fx.signIn(email);
      final request = (await solo.client.from('swap_requests').insert({
        'schedule_date': isoDate(theirs.scheduleDate),
        'schedule_id': theirs.id,
        'requesting_profile_id': solo.profile.id,
        'target_profile_id': other,
        'previous_actual_parent_id': solo.profile.id,
        'proposed_actual_parent_id': other,
        'status': 'revert_pending',
      }).select())
          .single;
      await joined.rpc<dynamic>('approve_swap_request',
          params: {'p_id': request['id']});
      final reverted = await readDayById(solo.client, theirs.id);
      expect(reverted.actualParentId, isNull);
      expect(reverted.scheduledParentId, other);
    });

    test('a Visualizador does not end it', () async {
      const viewersFlag = 'feature.viewers';
      final solo = await fx.createSoloFounder('f137v');
      final other = await addPending(solo.client, 'E2E F137 Nome');
      final before = await readFlag(fx, viewersFlag);
      await writeFlag(fx, viewersFlag, 'true');
      try {
        final email = fx.testEmail('f137-viewer');
        final rows = await solo.client.rpc<dynamic>('create_viewer_invitation',
            params: {'p_email': email, 'p_role_id': fx.roleId('grandmother')});
        await fx.createInvitedUser(
            email, (rows as List).single['token'] as String,
            fullName: 'E2E F137 Vó');
        final day = await seedDay(
            solo.client, fx.nextFutureDate(), solo.profile.id);
        await mark(solo.client, day.id, other);
        expect((await readDayById(solo.client, day.id)).actualParentId, other);
      } finally {
        await writeFlag(fx, viewersFlag, before);
      }
    });

    test('clearing and replacing a range take the marked day too; with two '
        'live caregivers a swapped day is still spared', () async {
      final solo = await fx.createSoloFounder('f137c');
      final other = await addPending(solo.client, 'E2E F137 Limpa');
      final date = fx.nextFutureDate();
      final iso = isoDate(date);
      final day = await seedDay(solo.client, date, solo.profile.id);
      await mark(solo.client, day.id, other);

      final replaced =
          await solo.client.rpc<dynamic>('replace_schedule_range', params: {
        'p_from': iso,
        'p_to': iso,
        'p_days': [
          {'schedule_date': iso, 'scheduled_parent_id': other}
        ],
      }) as Map;
      expect((replaced['deleted'], replaced['kept_swap'], replaced['inserted']),
          (1, 0, 1));
      final rows = await solo.client
          .from('care_schedules')
          .select()
          .eq('schedule_date', iso);
      final fresh = CareSchedule.fromJson(rows.single);
      expect(fresh.scheduledParentId, other);
      expect(fresh.actualParentId, isNull);

      await mark(solo.client, fresh.id, solo.profile.id);
      final cleared = await solo.client.rpc<dynamic>('clear_schedule_range',
          params: {'p_from': iso, 'p_to': iso}) as Map;
      expect((cleared['deleted'], cleared['kept_swap']), (1, 0));

      // The control: the same day in a two-caregiver family is a deal.
      final fam = await fx.createFamily('f137-kept');
      final agreed = CareSchedule.fromJson((await fx.service
              .from('care_schedules')
              .insert({
            'schedule_date': iso,
            'scheduled_parent_id': fam.adminProfile.id,
            'actual_parent_id': fam.memberProfile.id,
            'family_id': fam.adminProfile.familyId,
          }).select())
          .single);
      final kept = await fam.admin.rpc<dynamic>('clear_schedule_range',
          params: {'p_from': iso, 'p_to': iso}) as Map;
      expect((kept['deleted'], kept['kept_swap']), (0, 1));
      expect((await readDayById(fam.admin, agreed.id)).actualParentId,
          fam.memberProfile.id);
    });

    test('two live caregivers keep the workflow; a departure leaves the one '
        'who stayed solo, and the one who left writes nothing', () async {
      final fam = await fx.createFamily('f137-two');
      final day = await seedDay(
          fam.admin, fx.nextFutureDate(), fam.adminProfile.id);
      await expectRejected(
          () => mark(fam.admin, day.id, fam.memberProfile.id),
          contains: refusal);

      await fx.elevate(fam.adminProfile);
      await fam.admin.rpc<dynamic>('request_account_deletion',
          params: {'p_new_admin_id': fam.memberProfile.id});

      final other = await addPending(fam.member, 'E2E F137 Depois');
      final next = await seedDay(
          fam.member, fx.nextFutureDate(), fam.memberProfile.id);
      await mark(fam.member, next.id, other);
      expect((await readDayById(fam.member, next.id)).actualParentId, other);

      // The departed admin's session is still open: whatever answers first,
      // the mark must not move.
      try {
        await mark(fam.admin, next.id, null);
      } catch (_) {/* refused, or the row is invisible */}
      expect((await readDayById(fam.member, next.id)).actualParentId, other);
    });
  });
}
