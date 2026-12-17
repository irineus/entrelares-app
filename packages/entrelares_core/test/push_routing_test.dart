import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

void main() {
  group('PushRouting.landingFor', () {
    test('a request awaiting me opens on "Para você"', () {
      for (final type in ['swap_requested', 'revert_requested']) {
        expect(PushRouting.landingFor(type), NotificationLanding.incoming,
            reason: '$type leaves the recipient with something to do');
      }
    });

    test('the 24h reminder opens on "Para você"', () {
      // The one worth pinning: it goes to the APPROVER and says the request
      // auto-approves if nobody replies. Burying the most deadline-bound notice
      // the product sends in a read-only list would be the worst placement of
      // any type here.
      expect(PushRouting.landingFor('auto_reminder'),
          NotificationLanding.incoming);
    });

    test('a swap or revert outcome opens the day it was about (U-74)', () {
      // These are about requests that are already closed. "Para você" lists
      // OPEN requests, so it is empty for exactly these; and "Todas" only
      // repeated the sentence that was just read — a dead end. The day shows
      // what the outcome did to it (T-118's flow review, pattern 3).
      for (final type in [
        'swap_approved',
        'swap_rejected',
        'swap_cancelled',
        'revert_approved',
        'revert_rejected',
        'revert_cancelled',
        'auto_approved',
      ]) {
        expect(PushRouting.landingFor(type), NotificationLanding.day,
            reason: '$type names a day');
        expect(PushRouting.outcomeDayTypes, contains(type));
      }
    });

    test('someone joining or coming back opens their profile (U-74)', () {
      expect(PushRouting.landingFor('member_joined'), NotificationLanding.member);
      expect(
          PushRouting.landingFor('member_returned'), NotificationLanding.member);
    });

    test("my own admin bit changing opens my own profile (U-74)", () {
      expect(PushRouting.landingFor('admin_changed', kind: 'granted'),
          NotificationLanding.ownProfile);
      expect(PushRouting.landingFor('admin_changed', kind: 'revoked'),
          NotificationLanding.ownProfile);
    });

    // F-52: one type, four wordings, two destinations. The first version
    // routed by type alone, so it had to pick ONE tab for all four — and
    // avoided the empty-tab defect by refusing to push the other three. The
    // owner's first real round sent a courtesy aviso twice and no phone rang.
    test('an aviso that ASKS lands on "Para você", where it is answered', () {
      expect(PushRouting.landingFor('day_notice', kind: 'pickup'),
          NotificationLanding.incoming);
      expect(PushRouting.landingFor('day_notice', kind: 'keep'),
          NotificationLanding.incoming);
    });

    test('an aviso that only TELLS lands on "Todas", where it is listed', () {
      for (final kind in ['info', 'cancelled', 'helping', 'keeping']) {
        expect(PushRouting.landingFor('day_notice', kind: kind),
            NotificationLanding.history,
            reason: kind);
      }
    });

    // A `day_notice` with no kind is a payload we could not read; Todas always
    // holds the row, so the wrong guess this way shows a full list.
    test('an aviso with no kind falls to "Todas"', () {
      expect(PushRouting.landingFor('day_notice'),
          NotificationLanding.history);
    });

    test('a plan that never started opens the wizard (F-78)', () {
      expect(PushRouting.landingFor('plan_ending', kind: 'unplanned'),
          NotificationLanding.planFirst);
      expect(PushRouting.landingFor('plan_ending', kind: 'ending'),
          NotificationLanding.history);
    });

    test("an admin's direct change opens the day or the Histórico (F-81)", () {
      expect(PushRouting.landingFor('day_admin_change', kind: 'single'),
          NotificationLanding.day);
      expect(PushRouting.landingFor('day_admin_change', kind: 'batch'),
          NotificationLanding.auditTrail);
      // A future kind is a receipt until someone decides otherwise.
      expect(PushRouting.landingFor('day_admin_change', kind: 'undone'),
          NotificationLanding.history);
      expect(PushRouting.landingFor('day_admin_change'),
          NotificationLanding.history);
    });

    test('the referral reward opens the plan page (F-80 PR 3)', () {
      expect(PushRouting.landingFor('referral_reward', kind: 'granted'),
          NotificationLanding.plan);
    });

    test('a member\'s ask for Premium opens the plan page (F-102)', () {
      expect(PushRouting.landingFor('premium_request', kind: 'ask'),
          NotificationLanding.plan);
    });

    test('an expired invitation opens the Família page (F-101)', () {
      expect(PushRouting.landingFor('invitation_expired', kind: 'expired'),
          NotificationLanding.family);
      expect(PushRouting.landingFor('invitation_expired'),
          NotificationLanding.family);
    });

    test('every invitation nudge opens the Família page (F-112)', () {
      for (final kind in ['not_opened', 'opened', 'no_invite', 'declined']) {
        expect(PushRouting.landingFor('invitation_nudge', kind: kind),
            NotificationLanding.family,
            reason: kind);
      }
    });

    test("the Premium trial's end opens the plan page (F-77)", () {
      expect(PushRouting.landingFor('premium_trial', kind: 'ending'),
          NotificationLanding.plan);
      expect(PushRouting.landingFor('premium_trial', kind: 'ended'),
          NotificationLanding.plan);
      // F-125: the end of a paid Premium lands on the same page.
      expect(PushRouting.landingFor('premium_trial', kind: 'subscription_ended'),
          NotificationLanding.plan);
    });

    // U-65 (T-103 audit): "Pedro diz que pagou R$ 300 a você" opened
    // Todas, and a second tap on "Abrir Despesas" reached the answer.
    test('a settle-up to confirm, its reminder and an expense open Despesas',
        () {
      for (final type in [
        'settlement_requested',
        'settlement_reminder',
        'expense_changed',
      ]) {
        expect(PushRouting.landingFor(type), NotificationLanding.expenses,
            reason: type);
      }
      expect(PushRouting.landingFor('settlement_answered'),
          NotificationLanding.history,
          reason: 'the answer to MY settle-up is a receipt');
    });

    test("the agenda's notice and reminder open the day (U-65)", () {
      expect(PushRouting.landingFor('agenda_notice', kind: 'medical'),
          NotificationLanding.day);
      expect(PushRouting.landingFor('agenda_reminder'), NotificationLanding.day);
    });

    test("an agenda row's day is read from its params (U-65)", () {
      expect(
          PushRouting.agendaDayOf(
              'agenda_reminder', '{"date":"2026-10-10","kind":"medical"}'),
          DateTime(2026, 10, 10));
      expect(PushRouting.agendaDayOf('agenda_notice', '{"kind":"x"}'), isNull);
      expect(PushRouting.agendaDayOf('agenda_notice', 'not json'), isNull);
      expect(PushRouting.agendaDayOf('swap_approved', '{"date":"2026-10-10"}'),
          isNull);
    });

    test('the handoff reminder opens its day (F-122)', () {
      expect(PushRouting.landingFor('handoff_reminder', kind: 'receive'),
          NotificationLanding.day);
      expect(
          PushRouting.dayOf('handoff_reminder',
              '{"date":"2026-12-18","kind":"give","when":"today"}'),
          DateTime(2026, 12, 18));
    });

    test("a row's day: agenda, outcome and relato, from params (U-74)", () {
      for (final type in [
        'agenda_reminder',
        'swap_approved',
        'auto_approved',
        'revert_cancelled',
        'day_account',
        'day_account_reply',
      ]) {
        expect(PushRouting.dayOf(type, '{"date":"2026-12-01","kind":"new"}'),
            DateTime(2026, 12, 1),
            reason: type);
      }
      // F-118's batch approval names a range, never a day: no way in.
      expect(
          PushRouting.dayOf('swap_approved',
              '{"kind":"batch","from":"2026-12-01","to":"2026-12-05","count":3}'),
          isNull);
      expect(PushRouting.dayOf('swap_approved', null), isNull);
      expect(PushRouting.dayOf('swap_approved', '{"date":"ontem"}'), isNull);
      expect(PushRouting.dayOf('member_joined', '{"date":"2026-12-01"}'),
          isNull);
      expect(PushRouting.dayAccountTypes,
          unorderedEquals(['day_account', 'day_account_reply']));
    });

    test("a member row's profile id, from params (U-74)", () {
      expect(
          PushRouting.memberIdOf(
              'member_joined', '{"name":"Ana","profile_id":42}'),
          42);
      expect(
          PushRouting.memberIdOf(
              'member_returned', '{"name":"Ana","profile_id":"7"}'),
          7);
      // A row written before U-74 carries the name alone: Família.
      expect(PushRouting.memberIdOf('member_joined', '{"name":"Ana"}'), isNull);
      expect(PushRouting.memberIdOf('member_joined', '{"profile_id":0}'),
          isNull);
      expect(PushRouting.memberIdOf('member_joined', '{"profile_id":"x1"}'),
          isNull);
      expect(PushRouting.memberIdOf('admin_changed', '{"profile_id":42}'),
          isNull);
    });

    test('the push payload member id and the location it opens (U-74)', () {
      expect(PushRouting.memberIdFromPayload('42'), 42);
      for (final bad in [null, '', '0', '-3', '04', '4a', ' 4']) {
        expect(PushRouting.memberIdFromPayload(bad), isNull, reason: '$bad');
      }
      expect(PushRouting.memberLocation(42), '/family/profile/42');
      expect(PushRouting.memberLocation(null), '/family');
    });

    test('an unknown or missing type falls to "Todas"', () {
      // A future writer's notice is a receipt until somebody decides
      // otherwise, and the wrong guess this way shows a full list rather than
      // an empty one.
      expect(PushRouting.landingFor('something_new_in_2027'),
          NotificationLanding.history);
      expect(PushRouting.landingFor(null), NotificationLanding.history);
    });
  });
}
