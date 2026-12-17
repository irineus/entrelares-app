@Timeout(Duration(minutes: 5))
library;

import 'package:entrelares_db_gate/entrelares_db_gate.dart';
import 'package:test/test.dart';

import 'suites/account_deletion.dart';
import 'suites/acquisition_source.dart';
import 'suites/bulletin_activation.dart';
import 'suites/signup_child.dart';
import 'suites/invitation_decline.dart';
import 'suites/invitation_expiry.dart';
import 'suites/invitation_nudge.dart';
import 'suites/invitation_preview.dart';
import 'suites/premium_request.dart';
import 'suites/admin_bit_notice.dart';
import 'suites/admin_change_notice.dart';
import 'suites/admin_override_tier.dart';
import 'suites/admin_rpc.dart';
import 'suites/adversarial.dart';
import 'suites/app_settings.dart';
import 'suites/authorship_context.dart';
import 'suites/auto_approval.dart';
import 'suites/billing_avulso.dart';
import 'suites/billing_checkout.dart';
import 'suites/billing_grace.dart';
import 'suites/billing_grace_warning.dart';
import 'suites/billing_history.dart';
import 'suites/billing_reactivate.dart';
import 'suites/billing_store.dart';
import 'suites/billing_webhook.dart';
import 'suites/caregiver_gate.dart';
import 'suites/claim_invitation.dart';
import 'suites/consent_and_retention.dart';
import 'suites/_helpers.dart';
import 'suites/agenda.dart';
import 'suites/agenda_routine.dart';
import 'suites/agenda_notify.dart';
import 'suites/viewer.dart';
import 'suites/expenses.dart';
import 'suites/report_attestation.dart';
import 'suites/chat.dart';
import 'suites/paged_reads.dart';
import 'suites/pending_invitation_offer.dart';
import 'suites/children.dart';
import 'suites/custom_role.dart';
import 'suites/day_account.dart';
import 'suites/day_account_reply.dart';
import 'suites/history_search.dart';
import 'suites/day_notice.dart';
import 'suites/day_protection.dart';
import 'suites/e2e_date_allocator.dart';
import 'suites/edge_function_auth.dart';
import 'suites/elevation_code.dart';
import 'suites/family_deletion.dart';
import 'suites/family_isolation.dart';
import 'suites/handoff_range.dart';
import 'suites/handoff_transition.dart';
import 'suites/invitation_lifecycle.dart';
import 'suites/invitation_purge.dart';
import 'suites/invite_link.dart';
import 'suites/joined_via_invite.dart';
import 'suites/member_activity.dart';
import 'suites/multi_caregiver.dart';
import 'suites/notification_params.dart';
import 'suites/oauth_onboarding.dart';
import 'suites/optimistic_concurrency.dart';
import 'suites/pending_member.dart';
import 'suites/public_settings.dart';
import 'suites/server_parameters.dart';
import 'suites/plan_end_reminders.dart';
import 'suites/trial_end_reminders.dart';
import 'suites/unplanned_nudges.dart';
import 'suites/weekly_bulletin.dart';
import 'suites/sale_alert.dart';
import 'suites/planning_horizon_gate.dart';
import 'suites/platform_operator.dart';
import 'suites/premium_entitlement.dart';
import 'suites/profile_language.dart';
import 'suites/profile_self_service.dart';
import 'suites/push_subscriptions.dart';
import 'suites/referral.dart';
import 'suites/referral_reward.dart';
import 'suites/reconsent_gate.dart';
import 'suites/register_invitee.dart';
import 'suites/resolution_log_link.dart';
import 'suites/revert_notes.dart';
import 'suites/rls_hardening.dart';
import 'suites/schedule_range.dart';
import 'suites/schedule_lanes.dart';
import 'suites/notification_child.dart';
import 'suites/session_has_password.dart';
import 'suites/sudo_elevation.dart';
import 'suites/support_request.dart';
import 'suites/swap_message.dart';
import 'suites/swap_answer.dart';
import 'suites/swap_approve_batch.dart';
import 'suites/swap_eve_reminder.dart';
import 'suites/handoff_reminder.dart';
import 'suites/push_prefs.dart';
import 'suites/revert_party.dart';
import 'suites/handoff_party.dart';
import 'suites/solo_family.dart';
import 'suites/test_recipient_suppression.dart';

/// **The single entrypoint of the database gate, and why it is single.**
///
/// In xUnit, 41 of the C# suite's 43 classes shared ONE family through
/// `[Collection("e2e-family")]` — a collection fixture is constructed once for
/// the whole collection, whatever the class count. `dart test` has no such
/// thing: it runs each *file* in its own isolate, so a `setUpAll` is per FILE.
/// A file-per-suite port would therefore create one throwaway family per file
/// — 40-odd sign-up flows, invitations and purges per run, hammering the shared
/// QA project and multiplying the GoTrue rate-limit surface T-32 already had to
/// back off from.
///
/// So the suites are libraries, not test files: each exposes a function that
/// REGISTERS its groups against a fixture it is handed. This file is the only
/// `_test.dart` in the package, it owns the one `setUpAll`/`tearDownAll` pair,
/// and every suite runs inside it against the same family.
///
/// Two consequences worth knowing before adding a suite:
///   · a suite registers groups at CALL time but must only TOUCH the fixture
///     inside a `test` body — the fields are populated in `setUpAll`, which runs
///     after registration;
///   · order matters as little as it did in xUnit, and for the same reason:
///     every day comes from the fixture's allocators, never from local date
///     arithmetic.
void main() {
  final fx = GateFixture();

  // F-55: the agenda flag is OFF for the run (see `readFlag`), and whatever
  // the dev project had — ON, by T-84 — comes back at the end.
  const agendaFlag = 'feature.child_agenda';
  String? agendaFlagBefore;
  setUpAll(() async {
    await fx.initialize();
    agendaFlagBefore = await readFlag(fx, agendaFlag);
    await writeFlag(fx, agendaFlag, 'false');
  });
  tearDownAll(() async {
    final before = agendaFlagBefore;
    if (before != null) await writeFlag(fx, agendaFlag, before);
    await fx.dispose();
  });

  familyIsolationTests(fx);
  rlsHardeningTests(fx);
  adversarialTests(fx);
  consentAndRetentionTests(fx);
  reconsentGateTests(fx);
  caregiverGateTests(fx);
  dayProtectionTests(fx);
  handoffTransitionTests(fx);
  scheduleRangeTests(fx);
  // U-55: one handoff time for every future transition day without one.
  handoffRangeTests(fx);
  planningHorizonGateTests(fx);
  optimisticConcurrencyTests(fx);
  autoApprovalTests(fx);
  swapMessageTests(fx);
  swapAnswerTests(fx);
  // F-118: "Aprovar os N pedidos" — one call, one notice per reader.
  swapApproveBatchTests(fx);
  // F-94: the eve reminder at 19:00 São Paulo, once per request.
  swapEveReminderTests(fx);
  // F-122: the handoff reminder — one moment per person, both ends.
  handoffReminderTests(fx);
  // F-134: what rings the phone — muted categories and quiet hours.
  pushPrefsTests(fx);
  revertPartyTests(fx);
  // F-99: only the two ends of a handoff (or an admin) change its time.
  handoffPartyTests(fx);
  revertNotesTests(fx);
  // F-52: the aviso de imprevisto — who may send one, who may offer the DAY,
  // the daily cap, and the append-only shape the record rests on.
  dayNoticeTests(fx);
  dayAccountTests(fx);
  dayAccountReplyTests(fx);
  historySearchTests(fx);
  resolutionLogLinkTests(fx);
  accountDeletionTests(fx);
  familyDeletionTests(fx);
  profileSelfServiceTests(fx);
  profileLanguageTests(fx);
  invitationLifecycleTests(fx);
  invitationPurgeTests(fx);
  joinedViaInviteTests(fx);
  multiCaregiverTests(fx);
  registerInviteeTests(fx);
  oauthOnboardingTests(fx);
  claimInvitationTests(fx);
  pendingMemberTests(fx);
  soloFamilyTests(fx);
  authorshipContextTests(fx);
  adminRpcTests(fx);
  adminOverrideTierTests(fx);
  platformOperatorTests(fx);
  sudoElevationTests(fx);
  elevationCodeTests(fx);
  sessionHasPasswordTests(fx);
  customRoleTests(fx);
  // F-55: the child entity — dark by flag, admin-only, family-scoped.
  childrenTests(fx);
  // F-07 PR 2: the plan per child — every day rule reads its own lane.
  scheduleLaneTests(fx);
  // F-07 PR 5b: a swap notification names its child.
  notificationChildTests(fx);
  // F-81: an admin's direct change tells the caregivers it affects — one
  // notification per action and recipient, never one per day.
  adminChangeNoticeTests(fx);
  // F-55 PR 2: the agenda — kinds, the free note, Premium, the past, the
  // frozen observation and the conversion.
  agendaTests(fx);
  // F-55 PR 3: the routine — until the end of the plan, re-apply, stop.
  agendaRoutineTests(fx);
  // F-55 PR 4: the notice and the reminder — who, which channel, when.
  agendaNotifyTests(fx);
  // F-50: the Visualizador — its caps, no write path, no swap read, the
  // informative notifications, promotion one way, a complete exit.
  viewerTests(fx);
  // F-64: the verifiable report — issue, fingerprint, the public answer.
  reportAttestationTests(fx);
  // F-34: shared expenses — the split, the trail, the confirmed settlement.
  expenseTests(fx);
  // F-35: the family's Conversa — immutable, read by viewers, dark + Premium.
  chatTests(fx);
  pagedReadsTests(fx);
  pendingInvitationOfferTests(fx);
  inviteLinkTests(fx); // F-108
  appSettingsTests(fx);
  publicSettingsTests(fx);
  serverParametersTests(fx);
  edgeFunctionAuthTests(fx);
  notificationParamsTests(fx);
  pushSubscriptionsTests(fx);
  testRecipientSuppressionTests(fx);
  // F-68: the support door — who the reply goes to, the limit, retention,
  // and a table no client can read.
  supportRequestTests(fx);
  // T-78: one row per member × day × channel, readable by no client.
  memberActivityTests(fx);
  e2eDateAllocatorTests(fx);
  premiumEntitlementTests(fx);
  billingCheckoutTests(fx);
  billingGraceTests(fx);
  billingGraceWarningTests(fx);
  planEndReminderTests(fx);
  trialEndReminderTests(fx);
  unplannedNudgeTests(fx);
  // T-99: the operator's weekly bulletin — counts only, closed keys, no
  // client, and a week sent once.
  weeklyBulletinTests(fx);
  acquisitionSourceTests(fx);
  // T-119: the bulletin measures activation, each window against its sample.
  bulletinActivationTests(fx);
  // U-61: the child's first name at sign-up — one writer for both doors,
  // stripped from the auth row, dropped when invalid, dark when the flag is.
  signupChildTests(fx);
  // F-101: the inviting admin is told once when an invitation expires.
  invitationExpiryTests(fx);
  // F-112: the invitation was opened (stamped on the server), and one gentle
  // nudge to the founder / to the admins of a pending member never invited.
  invitationNudgeTests(fx);
  invitationDeclineTests(fx);
  // U-69: what a caregiver invitation shows before sign-up — first names and
  // the next 14 days, NULL for a dead/viewer/legacy token, and the F-112 stamp.
  invitationPreviewTests(fx);
  // F-102: a member's ask for Premium — to the admins, once a day.
  premiumRequestTests(fx);
  // F-103: the member whose admin bit changed is told, once per change.
  adminBitNoticeTests(fx);
  // F-80: family referral — dark by flag, an opaque code, first touch wins,
  // and nothing a client can read.
  referralTests(fx);
  // F-80 PR 3: qualification after the hold window and the free month on the
  // referrer's rail — capped, idempotent, naming no family.
  referralRewardTests(fx);
  billingHistoryTests(fx);
  billingReactivateTests(fx);
  billingAvulsoTests(fx);
  billingStoreTests(fx);
  billingWebhookTests(fx);
  // T-111: one e-mail to the operator per sale event — once per key, dark by
  // the switch, no family data in the ledger.
  saleAlertTests(fx);
}
