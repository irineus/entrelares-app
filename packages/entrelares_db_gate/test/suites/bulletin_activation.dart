import 'dart:convert';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_gate/entrelares_db_gate.dart';
import 'package:test/test.dart';

import '_helpers.dart';
import 'day_notice.dart' show saoPauloToday;

/// T-119 — the weekly bulletin measures activation, per acquisition source
/// (`real_cohort.by_source`) and for the testers apart:
///   · founders who signed up by e-mail, and how many confirmed the address;
///   · each window pairs the families whose window is OVER with the ones that
///     did the step inside it — the invitee joined within 7 days (F-111's
///     rate), any member active in week 2 / week 4 (T-78's activity days);
///   · push as a picture of today: families with ≥ 2 live caregivers with an
///     account and how many have a push target at ≥ 2 of them, and caregivers
///     with / without one;
///   · how the family's FIRST swap request ended: open, by hand, by the
///     deadline (resolved_by = 'system').
///
/// The aggregate is global, so every count is a DELTA around the seeding, in
/// one test, on a source no other suite seeds (`google_app`). The cohort start
/// is moved 60 days back so a family aged 30 days stays in the real cohort.
void bulletinActivationTests(GateFixture fx) {
  const cohortKey = 'acquisition.real_cohort_start';
  const source = 'google_app';

  Future<Map<String, dynamic>> stats() async {
    final response = await fx.service.rpc<dynamic>(
      'admin_weekly_sales_bulletin',
      params: {'p_week_start': isoDate(saoPauloToday())},
    );
    final b =
        (response is String ? jsonDecode(response) : response)
            as Map<String, dynamic>;
    return ((b['real_cohort'] as Map)['by_source'] as Map)[source]
        as Map<String, dynamic>;
  }

  group('T-119 · bulletin activation', () {
    test(
      'every activation step counts, each window against its own sample',
      () async {
        final today = saoPauloToday();
        final cohortStart = isoDate(
          DateTime(today.year, today.month, today.day - 60),
        );
        final previousStart = await readFlag(fx, cohortKey);
        await writeFlag(fx, cohortKey, cohortStart);
        try {
          final before = await stats();
          Future<void> expectDeltas(Map<String, int> expected) async {
            final now = await stats();
            for (final e in expected.entries) {
              expect(
                (now[e.key] as int) - (before[e.key] as int),
                e.value,
                reason: e.key,
              );
            }
          }

          // ── A family 30 days old: two caregivers, both with push, the
          //    invitee in on day 1, a member active in week 2 only ──
          final fam = await fx.createFamily(
            't119a',
            founderMetadata: {AcquisitionRules.sourceMetadataKey: source},
          );
          final created = DateTime.now().toUtc().subtract(
            const Duration(days: 30),
          );
          await fx.service
              .from('families')
              .update({'created_at': created.toIso8601String()})
              .eq('id', fam.familyId);
          await fx.service
              .from('family_invitations')
              .update({
                'accepted_at': created
                    .add(const Duration(days: 1))
                    .toIso8601String(),
              })
              .eq('family_id', fam.familyId)
              .not('accepted_at', 'is', null);
          for (final p in [fam.adminProfile, fam.memberProfile]) {
            await fx.service.from('push_subscriptions').insert({
              'profile_id': p.id,
              'token': 'e2e-${uniqueMarker()}',
              'platform': 'android',
            });
          }
          // d0 is the family's São Paulo day; week 2 is d0+7 … d0+13.
          final d0 = DateTime(today.year, today.month, today.day - 30);
          await fx.service.from('member_activity_days').insert({
            'profile_id': fam.memberProfile.id,
            'day': isoDate(DateTime(d0.year, d0.month, d0.day + 8)),
            'channel': 'web',
          });

          // Its first swap request, still open.
          final date = fx.nextFutureDate();
          final scheduleId =
              (await fx.service
                          .from('care_schedules')
                          .insert({
                            'family_id': fam.familyId,
                            'schedule_date': isoDate(date),
                            'scheduled_parent_id': fam.adminProfile.id,
                          })
                          .select('id'))
                      .single['id']
                  as int;
          final swapId =
              (await fam.member
                          .from('swap_requests')
                          .insert({
                            'schedule_date': isoDate(date),
                            'schedule_id': scheduleId,
                            'requesting_profile_id': fam.memberProfile.id,
                            'target_profile_id': fam.adminProfile.id,
                            'previous_actual_parent_id': null,
                            'proposed_actual_parent_id': fam.memberProfile.id,
                            'status': 'pending',
                          })
                          .select('id'))
                      .single['id']
                  as int;

          await expectDeltas({
            'families': 1,
            'founder_email': 1,
            'founder_email_confirmed': 1,
            'families_7d_done': 1,
            'invitee_joined_7d_done': 1,
            'two_caregivers': 1,
            'push_both': 1,
            'caregivers': 2,
            'caregivers_with_push': 2,
            'swap_asked': 1,
            'first_swap_open': 1,
            'first_swap_by_hand': 0,
            'first_swap_auto': 0,
            'first_swap_cancelled': 0,
            'families_14d_done': 1,
            'active_week2': 1,
            'families_28d_done': 1,
            'active_week4': 0,
          });

          // The target answers by hand…
          await fam.admin.rpc<dynamic>(
            'reject_swap_request',
            params: {'p_id': swapId, 'p_reason': null, 'p_notifications': []},
          );
          await expectDeltas({
            'swap_asked': 1,
            'first_swap_open': 0,
            'first_swap_by_hand': 1,
          });

          // …whereas an outcome the deadline wrote reads as automatic.
          await fx.service
              .from('swap_requests')
              .update({'resolved_by': 'system'})
              .eq('id', swapId);
          await expectDeltas({'first_swap_by_hand': 0, 'first_swap_auto': 1});

          // One caregiver loses push: the family no longer has both ends.
          await fx.service
              .from('push_subscriptions')
              .delete()
              .eq('profile_id', fam.memberProfile.id);
          await expectDeltas({'push_both': 0, 'caregivers_with_push': 1});

          // ── A founder by e-mail who never confirmed: counted, not confirmed,
          //    and a family of one is outside the two-caregiver picture ──
          final unconfirmed = await fx.createUnconfirmedFounder(
            't119b',
            founderMetadata: {AcquisitionRules.sourceMetadataKey: source},
          );
          await expectDeltas({
            'families': 2,
            'founder_email': 2,
            'founder_email_confirmed': 1,
            'families_7d_done': 1,
            'two_caregivers': 1,
            'caregivers': 3,
          });

          await fx.confirmUser(unconfirmed.userId);
          await expectDeltas({
            'founder_email': 2,
            'founder_email_confirmed': 2,
          });
        } finally {
          await writeFlag(fx, cohortKey, previousStart);
        }
      },
    );
  });
}
