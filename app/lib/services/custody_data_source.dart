import 'package:entrelares_core/entrelares_core.dart'
    show
        Acquisition,
        AgendaNotify,
        ApproveAllResult,
        AppLanguage,
        HandoffMoment,
        HandoffRangeResult,
        HandoffTime,
        PreEditNotes,
        PushCategory,
        PushPrefs,
        PushTargetKind,
        QuietTime,
        ScheduleRangeResult,
        SignInIdentity,
        SplitPart,
        SwapOrigin,
        auditPageSize;

import 'package:entrelares_db_contracts/models/account_log.dart';
import 'package:entrelares_db_contracts/models/activity_log.dart';
import 'package:entrelares_db_contracts/models/app_notification.dart';
import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/child.dart';
import 'package:entrelares_db_contracts/models/child_event.dart';
import 'package:entrelares_db_contracts/models/child_routine.dart';
import 'package:entrelares_db_contracts/models/chat_message.dart';
import 'package:entrelares_db_contracts/models/expense.dart';
import 'package:entrelares_db_contracts/models/report_attestation.dart';
import 'package:entrelares_db_contracts/models/day_account.dart';
import 'package:entrelares_db_contracts/models/day_account_reply.dart';
import 'package:entrelares_db_contracts/models/history_search_hit.dart';
import 'package:entrelares_db_contracts/models/day_notice.dart';
import 'package:entrelares_db_contracts/models/family.dart';
import 'package:entrelares_db_contracts/models/family_deletion.dart';
import 'package:entrelares_db_contracts/models/family_invitation.dart';
import 'package:entrelares_db_contracts/models/invitation_preview.dart';
import 'package:entrelares_db_contracts/models/invite_info.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/role.dart';
import 'package:entrelares_db_contracts/models/subscription.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';

import 'analytics_service.dart';

/// What the calendar slice needs from the backend — an interface so widget
/// tests run against a fake while the real implementation talks to Supabase.
abstract class CustodyDataSource {
  /// T-78: the product analytics every screen holding the data source can
  /// reach, so an action is counted where it HAPPENS without threading a new
  /// parameter through every sheet. Null with analytics off (dev, tests).
  /// Events for actions that go through this class fire HERE, after the write
  /// succeeded — the `swap_requested` shape — so no screen can forget one.
  AnalyticsService? get analytics;

  Future<List<Member>> fetchMembers();

  /// The signed-in user's OWN profile row, or null when none exists. Read at
  /// gate time for the U-13 language adoption/detection sync — before the
  /// calendar loads, not inside it.
  Future<Member?> fetchOwnProfile();

  /// U-13: persists the user's explicit language CHOICE. Best-effort at the
  /// call site — the client's language does not depend on the server write.
  Future<void> updateOwnLanguage(int profileId, String languageCode);

  /// U-13: records what this session renders in (`language_detected`), so a
  /// sender with no browser can match the screen. Best-effort, every boot
  /// where it disagrees.
  Future<void> updateDetectedLanguage(int profileId, String languageCode);

  /// All rows of [year]/[month]. RLS scopes the family server-side.
  Future<List<CareSchedule>> fetchMonth(int year, int month);

  /// Rows from [from] (inclusive) through [from] + [days], date-ascending —
  /// the Today card's row + next-handoff scan window (mirror of the web's
  /// `GetNextHandoffDateAsync` fetch; the scan itself is pure, in core).
  Future<List<CareSchedule>> fetchUpcoming(DateTime from, int days);

  /// F-70: the family's LAST planned day, or null when it never planned. One
  /// row, served by the UNIQUE (family_id, schedule_date) index.
  Future<DateTime?> fetchLastPlannedDay();

  /// F-32: the signed-in user's family row (RLS yields at most one), or null.
  /// The entitlement mirror fails CLOSED on null by construction.
  Future<Family?> fetchOwnFamily();

  /// T-41: the PUBLIC `app_settings` rows as key→value (RLS exposes only the
  /// public ones). Callers cache load-once and fall back to the seeded
  /// defaults on failure, as the web does.
  Future<Map<String, String>> fetchPublicSettings();

  /// T-39: the family's subscription row (RLS scopes the read), or null when
  /// the family never started a checkout. Bookkeeping only — entitlement stays
  /// on `families.plan` (F-32). Mirror of `BillingService.GetSubscriptionAsync`
  /// including its fail-closed contract: a failed read reaches the caller as
  /// null, i.e. "no subscription", never as premium.
  Future<Subscription?> fetchSubscription();

  /// F-43: the family's sanitized billing timeline, newest first. The RPC is
  /// admin-only and the DATABASE enforces it — a non-admin simply never gets
  /// the panel offered.
  Future<List<BillingHistoryEntry>> fetchBillingHistory();

  /// F-32: whether this family already registered interest in Premium (the
  /// waitlist row exists). RLS scopes the read to the caller's family.
  Future<bool> hasRegisteredPremiumInterest();

  /// F-32: records this family's interest in Premium through the SECURITY
  /// DEFINER RPC. Idempotent per family — re-registering just refreshes the
  /// row. [feature] is a coarse tag for which previewed feature drew them
  /// (optional, no PII).
  Future<void> registerPremiumInterest({String? feature});

  /// T-39: starts the hosted checkout for [cycle] (`monthly`/`annual`) and
  /// returns the gateway's payment URL to open. The call is NOT retried by
  /// construction — a retry would create a second payment link.
  Future<String> startCheckout(String cycle);

  /// F-48: starts the Pix AVULSO checkout — one single, non-recurring charge
  /// for [cycle]'s period (no card on file, no auto-renew). Same contract and
  /// the same no-retry rule as [startCheckout].
  Future<String> startAvulso(String cycle);

  /// T-48: hands a Play purchase token to the server, which verifies it with
  /// the Play Developer API and applies the effect through the SAME
  /// `set_family_plan` + `billing_events` the Asaas webhook uses (idempotent
  /// by purchase token). The client never grants anything on its own — this
  /// call is the whole entitlement path for the store rail.
  Future<void> verifyStorePurchase({
    required String productId,
    required String purchaseToken,
  });

  /// T-39: cancels the subscription. No further charges; paid time is honored
  /// SERVER-side — the client never computes what the family keeps. Throws
  /// [BillingRefused] carrying the function's own text when it refuses.
  Future<void> cancelSubscription();

  /// F-42: comes back with NO charge today — the server recreates the gateway
  /// subscription with the first invoice due at the end of the already-paid
  /// period. The refusals are user-facing text (e.g. the card guidance), so
  /// they travel verbatim in [BillingRefused].
  Future<void> reactivateSubscription();

  /// F-84: the URL of the Asaas invoice still open for an `overdue`
  /// subscription (from the ledger, or the gateway when the ledger has none).
  /// Refuses with the function's own text — a Play subscription, nothing
  /// overdue, or no invoice found.
  Future<String> overdueInvoiceUrl();

  /// One day's row, or null when unassigned — mirror of the web's
  /// `GetScheduleForDateAsync` (the T-27 transition check on the 1st of the
  /// month needs the previous month's last day).
  /// F-07: the day in ONE lane — [childId] null is the family's lane (a
  /// single-plan family), a child is that child's lane.
  Future<CareSchedule?> fetchDay(DateTime date, {int? childId});

  Future<void> insertDay(CareSchedule day);

  /// Full-row update carrying the T-33/T-35 echo (see CareSchedule).
  Future<void> updateDay(CareSchedule day);

  /// Clears an assigned day. Admin-only by DB rule (QA July 2026 — the UI
  /// mirrors with [isClearDayBlocked]); the trigger enforces regardless.
  Future<void> deleteDay(int id);

  /// The wizard's write path — mirror of `CustodyService.BulkUpsertAsync`:
  /// inserts only NEW future days (past and already-assigned days are
  /// skipped, never overwritten) and returns how many were created; the
  /// caller derives the "kept" count. [onProgress] reports 0–100.
  Future<int> bulkInsertNewDays(List<CareSchedule> days,
      {void Function(int percent)? onProgress});

  /// F-51 — "Limpar mês": deletes the family's planned days in [from, to] in
  /// ONE server-side statement, as the caller (`clear_schedule_range`,
  /// SECURITY INVOKER). The server floors [from] to today and keeps frozen
  /// and approved-swap days; the counts it answers are the toast. Admin-only
  /// by DB rule — the UI offers it only under the admin bypass.
  /// F-07: [childId] null clears every lane; a child, that child's only.
  Future<ScheduleRangeResult> clearScheduleRange(DateTime from, DateTime to,
      {int? childId});

  /// F-51 — the wizard's "substituir os dias já planejados": clears
  /// [from, to] and inserts [days] in the SAME transaction
  /// (`replace_schedule_range`). Every day must fall inside the range — the
  /// server refuses otherwise. An insert that fails leaves the old plan
  /// untouched: the whole call rolls back.
  /// F-07: with [childId], only that child's lane is cleared, and every day
  /// must carry the same `childId`.
  Future<ScheduleRangeResult> replaceScheduleRange(
      DateTime from, DateTime to, List<CareSchedule> days,
      {int? childId});

  /// U-55 — one handoff time for every TRANSITION day in [from, to] (null =
  /// no upper bound) that has none, in ONE statement as the caller
  /// (`set_handoff_time_range`, SECURITY INVOKER). The server floors [from]
  /// to today, keeps frozen days and never overwrites a time already set;
  /// the counts it answers are the closing line. Admin-only by DB rule.
  /// F-07: [childId] null times every lane; a child, that child's only.
  Future<HandoffRangeResult> setHandoffTimeRange(
      DateTime from, DateTime? to, HandoffTime time,
      {int? childId});

  /// F-07 — `set_schedule_mode`: 'single' or 'per_child', from today on.
  /// Back to 'single' names the child whose plan becomes the family's
  /// ([baseChildId]). Returns how many days the switch moved.
  Future<int> setScheduleMode(String mode, {int? baseChildId});

  /// Starts listening for care_schedules changes; [onChange] fires on any
  /// insert/update/delete visible to this session. [onStatus] reports socket
  /// health (true = subscribed) — the F-23 safety poll adapts its cadence to
  /// it (owner decision 19/08/2026: the poll survives until the socket proves
  /// itself under real load). Returns a dispose callback.
  Future<void Function()> watchChanges(void Function() onChange,
      {void Function(bool connected)? onStatus});

  // ── Lote 3: swap-approval workflow (mirror of SwapRequestService.cs) ──────
  // No RPCs: the whole workflow is PostgREST CRUD plus one best-effort Edge
  // Function invoke. The mutations also write the workflow's in-app
  // notifications (composed in core, byte-identical to the web's stored
  // PT-BR sentences) — the DB stays the enforcement throughout.

  /// The month's OPEN requests (`pending`/`revert_pending`) — the F-12 frozen
  /// source. Months entirely in the past return empty without a round-trip.
  Future<List<SwapRequest>> fetchFrozenRequestsForMonth(int year, int month);

  /// F-115: every OPEN request of the family (`pending`/`revert_pending`),
  /// any date, any direction — what the "como fica se aprovar" preview
  /// applies. RLS scopes it to the family; a viewer reads none (F-50).
  Future<List<SwapRequest>> fetchOpenRequests();

  /// F-115: the pre-edit snapshots (`activity_logs.old_data`) of open
  /// reverts, by log id — `restore_pre_edit_state` restores exactly these, so
  /// the preview reads them too. A missing id maps to null (the day was
  /// created by the swapped edit).
  Future<Map<int, Object?>> fetchPreEditSnapshots(List<int> logIds);

  /// Open requests awaiting MY response — the nav badge count and the
  /// "Para você" tab (⚠️ the bell badge counts THESE, not unread rows).
  Future<List<SwapRequest>> fetchPendingForMe(int myProfileId);

  /// Requests I sent, any status, newest 100 — the "Enviadas" tab is a
  /// recent-activity view, not an unbounded archive.
  Future<List<SwapRequest>> fetchSentRequests(int myProfileId);

  /// Opens a swap request for [schedule] (already upserted by the caller with
  /// scheduled parent + notes only). Enforces the F-28 scenario-C gate,
  /// snapshots the pre-edit log reference (F-26), inserts the request and the
  /// two notifications, then fires the best-effort e-mail.
  Future<void> createSwapRequest({
    required CareSchedule schedule,
    required int proposedActualParentId,
    String? proposedHandoffTime,
    String? requestMessage,
    required Member myProfile,
    required List<Member> allProfiles,
  });

  /// Applies the proposed change to the day (full-row T-33/T-35 echo), marks
  /// the request approved and notifies requester + self + uninvolved (F-28).
  Future<void> approveSwap(int swapRequestId,
      {String? approvalNote, required List<Member> allProfiles});

  /// F-118 — "Aprovar os N pedidos": every request in [requests] (each one
  /// waiting for me) approved in ONE server transaction, swaps and reverts
  /// alike, with [approvalNote] sent once. A request no longer open is
  /// skipped and reported, never an error; a request that is not mine to
  /// answer refuses the whole call.
  Future<ApproveAllResult> approveSwaps(List<SwapRequest> requests,
      {String? approvalNote, required List<Member> allProfiles});

  Future<void> rejectSwap(int swapRequestId,
      {String? reason, required List<Member> allProfiles});

  Future<void> cancelSwap(int swapRequestId,
      {required List<Member> allProfiles});

  /// Opens a revert request for an approved swap. [restoreNotes] is the F-47
  /// answer — it travels WITH the request because the restore runs later and
  /// on the other side (approver's client or the 48h auto-approval).
  Future<void> requestRevert({
    required DateTime scheduleDate,
    required int currentActualProfileId,
    required int scheduledParentId,
    String? requestMessage,
    bool restoreNotes = false,
    required Member myProfile,
    required List<Member> allProfiles,
    // F-07: the day's lane and row. A swap approved before a plan-mode switch
    // lost its `schedule_id` with the row it named, so the revert takes the
    // lane's own row.
    int? childId,
    int? scheduleId,
  });

  /// Restores the day to its pre-edit snapshot (F-26 plan computed in core),
  /// marks the request revert_approved and notifies.
  Future<void> approveRevert(int swapRequestId,
      {String? approvalNote, required List<Member> allProfiles});

  Future<void> rejectRevert(int swapRequestId,
      {String? reason, required List<Member> allProfiles});

  Future<void> cancelRevert(int swapRequestId,
      {required List<Member> allProfiles});

  /// F-47: the day's observation as the pre-edit snapshot holds it, or null
  /// when there is nothing to restore FROM (no approved swap on the date, no
  /// snapshot reference, or an old_data-less snapshot).
  Future<PreEditNotes?> fetchPreEditNotes(DateTime scheduleDate,
      {int? childId});

  // ── F-67 relato do dia ──

  /// The family's relatos whose DAY falls in [start]…[end] (inclusive), by
  /// day and then by the instant written — the day sheet reads one day, the
  /// Histórico and the F-33 document a period.
  Future<List<DayAccount>> fetchDayAccounts(DateTime start, DateTime end);

  /// Records a relato about [date] (or a correction of [correctsId]) and
  /// returns its id. Every rule — the window, the author, the length, the
  /// correction target, the daily cap — is the database's; the sheet mirrors
  /// them only to refuse upfront.
  Future<int> addDayAccount({
    required DateTime date,
    required String body,
    int? correctsId,
  });

  /// How many relatos [authorId] has written TODAY in `America/Sao_Paulo` —
  /// the day the RPC's daily cap counts — so the sheet can say how many are
  /// left before the database says no.
  Future<int> countDayAccountsWrittenToday(int authorId);

  // ── F-75 the reply to a relato ──

  /// The replies to the relatos [accountIds], in the order they were
  /// written. Empty ids read nothing.
  Future<List<DayAccountReply>> fetchDayAccountReplies(List<int> accountIds);

  /// Records a reply to the relato [accountId] (or a correction of
  /// [correctsId]) and returns its id. Every rule — the flag, who, the
  /// window, the length, one reply per member per relato and one correction —
  /// is the database's; the sheet mirrors them only to offer the button.
  Future<int> addDayAccountReply({
    required int accountId,
    required String body,
    int? correctsId,
  });

  // ── F-76 search the Histórico ──

  /// The texts the Histórico shows that match every word of [query]
  /// (accents and case forgiven — the Conversa's rule), newest day first.
  /// Read as the caller: the server returns only what the reader can see.
  /// Counts the search in Umami — the number of results, never the words.
  Future<List<HistorySearchHit>> searchHistory(String query);

  // ── F-52 aviso de imprevisto ──

  /// The family's avisos for [date] — at most a handful, newest first, with
  /// the outcome row folded in. Read by the Hoje card's banner.
  Future<List<DayNotice>> fetchDayNotices(DateTime date);

  /// Sends an aviso about TODAY and returns its id. The day is the SERVER's
  /// today in `America/Sao_Paulo` — never a date the client picks, or a device
  /// with a wrong clock would write a notice about the wrong day.
  ///
  /// Every guard (who may send, the daily cap, `keep` needing the day and no
  /// estimate) is refused by the database; the sheet mirrors them only so it
  /// can disable rather than let the server say no.
  Future<int> sendDayNotice({
    required String reason,
    int? etaMinutes,
    required String request,
    String? note,
  });

  /// Answers somebody else's open aviso and returns the swap it produced, or
  /// null when it produced none.
  ///
  /// `keeping` is the only answer that moves the calendar, and it does so
  /// through the ordinary two-party workflow — the server opens the request,
  /// applies the day as its target and approves it, in one transaction. There
  /// is no second path, and this method must never grow one.
  Future<int?> answerDayNotice({
    required int noticeId,
    required String outcome,
    String? note,
  });

  /// Withdraws my own open aviso about today. Whoever received it is told,
  /// because somebody may already be on their way.
  Future<void> cancelDayNotice(int noticeId);

  /// My notifications, newest 100 — the "Todas" tab.
  Future<List<AppNotification>> fetchNotifications(int myProfileId);

  /// Opening the Notifications page marks EVERYTHING read (web parity) — one
  /// bulk PATCH on my unread rows.
  Future<void> markAllNotificationsRead(int myProfileId);

  /// T-78: records that the caller used the app today on [channel]
  /// (`ActivityChannel.wire`). The server picks the profile (the caller's own)
  /// and the day (America/Sao_Paulo); a repeat on the same day writes nothing.
  /// Nothing reads it back from a client — the table is service-role only.
  Future<void> touchActivity(String channel);

  /// F-09: registers this device's FCM token for [myProfileId], or refreshes
  /// the `last_seen_at` of a token already registered.
  ///
  /// Upsert on the TOKEN, not on the pair: FCM rotates a token on its own
  /// schedule and hands the same one to whoever signs in next on that device.
  /// Re-pointing the existing row is what stops the previous account's notices
  /// from continuing to arrive on a phone that changed hands.
  ///
  /// T-109: [kind] says what [token] holds — an installation ID since that
  /// item, a registration token before it — and the server picks the FCM v1
  /// field by it. Each call also refreshes `last_seen_at`, which the daily
  /// prune reads.
  Future<void> registerPushToken({
    required int myProfileId,
    required String token,
    required String platform,
    PushTargetKind kind = PushTargetKind.token,
    String? deviceLabel,
  });

  /// F-09: drops this device's registration — pressed on sign-out, and when
  /// the person turns push off.
  Future<void> deletePushToken(String token);

  /// F-09: whether THIS DEVICE — the one holding [token] — is registered for
  /// [myProfileId]. Read rather than a stored flag: the permission can be
  /// revoked in the OS, and a flag would keep claiming push was on.
  ///
  /// **Keyed on the token, not on the profile alone**, and the difference is a
  /// silent break. "Does this profile have any device?" answers yes on a
  /// SECOND phone that has never registered, so the control reads `on` while
  /// nothing was ever sent to that device — and the silent repair in
  /// [PushService.start] never runs, because it believes the work is done.
  Future<bool> isDeviceRegistered({
    required int myProfileId,
    required String token,
  });

  /// F-59 — what the Hoje strip needs to tell that a notice reached nobody:
  /// whether ANY device of [myProfileId] receives push (here the profile-wide
  /// question is the right one — a reader whose other phone rings was told),
  /// and when the newest unread notification addressed to them was written.
  Future<({bool accountHasPush, DateTime? newestUnreadAt})> fetchPushReach(
      int myProfileId);

  /// Listens for swap_requests + notifications changes — the lote-3 twin of
  /// [watchChanges] (frozen paint, badge, page refresh). Safe to call from
  /// more than one subscriber. Returns a dispose callback.
  Future<void Function()> watchWorkflowChanges(void Function() onChange,
      {void Function(bool connected)? onStatus});

  // ── Lote 4: sudo elevation (S-10) ─────────────────────────────────────────

  /// Exchanges the current password for the server's elevation window. Returns
  /// the `elevated_until` ISO instant the `elevate` Edge Function reports, or
  /// null when the response omits it (the caller falls back to the local
  /// 5-minute estimate).
  ///
  /// Throws [ElevationRefused] when the function answers with an error — the
  /// caller distinguishes a wrong password (which feeds the local throttle)
  /// from anything else. The identity always comes from the JWT: the password
  /// is proof, never a claim about WHO is elevating.
  Future<String?> elevate(String password);

  /// S-21 — asks the server to mail a one-time code to the account's address.
  ///
  /// Grants nothing by itself. Returns how many minutes the code lasts, so the
  /// prompt can say so without repeating the number; throws [ElevationRefused]
  /// with [ElevationRefused.rateLimited] when a code was already sent recently,
  /// in which case the message says the OLD one is still good.
  Future<int> requestElevationCode();

  /// S-21 — redeems a code. Same return and the same window as [elevate]:
  /// `is_elevated()` cannot tell which proof was given, by design.
  ///
  /// Throws [ElevationRefused] with [ElevationRefused.wrongCode] when the
  /// server refused it. That flag exists so a refused CODE never feeds the
  /// password throttle — the server already destroys a code after three wrong
  /// guesses, and a local cooldown on top would lock someone out of a code they
  /// are still holding.
  Future<String?> elevateWithCode(String code);

  // ── Lote 4: sign-up and invitations ───────────────────────────────────────

  /// Resolves an invitation token for an anonymous visitor, or null when the
  /// invitation is not usable. Unknown, accepted, revoked and expired tokens
  /// are all null — the RPC does not distinguish them, and neither may the UI.
  ///
  /// F-88: a server that could not be REACHED is not an invalid invitation —
  /// it throws [InviteUnreachable], and the screen offers "Tentar de novo".
  /// 4G at the school gate used to read "Convite inválido ou expirado — peça
  /// um novo", and its only button dropped the token.
  Future<InviteInfo?> fetchInviteInfo(String token);

  /// U-69: `invitation_preview` — the warm page a caregiver invitation for a
  /// pending member opens on, before the form. Null for everything else (a
  /// dead token, a viewer's, a legacy one) AND for a failure of any kind: the
  /// preview is a kindness, never a gate — the screen then shows the form
  /// exactly as before. The read also stamps F-112's `opened_at` on the server.
  Future<InvitationPreview?> fetchInvitationPreview(String token);

  /// F-88: `pending` / `accepted` / `unusable` — so an invitation already
  /// accepted reads "é só entrar" instead of "peça um novo". F-113 adds
  /// `declined`: the invitee said no, and the link opens a calm page.
  Future<String> fetchInviteTokenStatus(String token);

  /// F-113: `decline_invitation` — the invitee declines a caregiver invitation
  /// for a pending member. Answers the inviter's first name (`''` when there is
  /// none), also on a retry; null when there was nothing to decline (accepted,
  /// revoked, expired meanwhile). Throws when the server could not be reached.
  Future<String?> declineInvitation(String token);

  /// F-113: for a declined token, the inviter's first name (`''` when there is
  /// none) — the reopened link's "peça um novo convite a Ana". Null otherwise
  /// and on any failure.
  Future<String?> fetchDeclinedInviter(String token);

  /// F-88: the open invitation to the caller's VERIFIED e-mail from another
  /// family, offered only while the caller's own family is empty (nobody
  /// else, nothing planned). Null otherwise.
  Future<PendingInvitationOffer?> fetchMyPendingInvitation();

  /// F-108: `invitation_offer_for_token` — F-88's offer keyed on a link's
  /// token: answers only for a founder alone in an EMPTY family, about a
  /// pending invitation the token makes claimable. Null otherwise.
  Future<PendingInvitationOffer?> fetchInvitationOfferForToken(String token);

  /// F-88: accepts [token] and discards the caller's empty family — the
  /// server re-checks both and refuses with a PT-BR sentence.
  Future<void> joinInvitationFromEmptyFamily(String token);

  /// The FOUNDER branch. GoTrue creates the auth user carrying the metadata
  /// `handle_new_user` reads; the trigger is what creates family + profile
  /// atomically, so nothing here is a two-step the client could half-finish.
  ///
  /// Throws [SignUpFailure] with the catalog key to show — including for the
  /// anti-enumeration "silent duplicate" shape.
  ///
  /// F-80: [referralCode] — the code of the family that referred this one,
  /// sent ONLY while `feature.referral` is on (the caller asks
  /// [fetchReferralEnabled] first). It rides in the sign-up metadata because
  /// the founder has no session until the e-mail is confirmed; the server
  /// strips it from the auth row and attributes it in the same transaction
  /// that creates the family.
  ///
  /// F-80 PR 2: [referralChannel] — where the code came from (`web` for a
  /// `?ref=` link, `android` for the Install Referrer), the server's CHECK
  /// vocabulary. Null derives it from the platform.
  ///
  /// T-101: [acquisition] — where the new family came from, decided by
  /// `AcquisitionRules`; it rides the sign-up metadata (stripped by the server
  /// before the auth row is stored) and is recorded once on the family.
  Future<void> signUpFounder({
    required String email,
    required String password,
    required String fullName,
    required String role,
    required String familyName,
    required String languageCode,
    String? referralCode,
    String? referralChannel,
    Acquisition? acquisition,
    // U-61: the child's optional first name — rides the metadata, written by
    // the server as the family's first child and stripped from the auth row.
    String? childFirstName,
  });

  /// F-108: the invitee whose address is NOT the invitation's — or whose
  /// invitation is a link, with none — signs up like a founder does: GoTrue's
  /// normal confirmation, the token in the metadata. `handle_new_user` makes
  /// no profile yet; confirming the address takes the seat
  /// (`claim_invitation_on_confirm`), so a mistyped address never holds it.
  /// The invitation's own address keeps the pre-confirmed [registerInvitee].
  /// Throws [SignUpFailure] with a catalog key, like [signUpFounder].
  Future<void> signUpInvitee({
    required String email,
    required String password,
    required String fullName,
    required String inviteToken,
    required String languageCode,
  });

  // ── F-80: family referral (built dark) ────────────────────────────────────

  /// Whether `feature.referral` is on — answerable WITHOUT a session (the
  /// `referral_enabled` RPC), because the register screen runs before one.
  /// Any failure is `false`: a module that cannot prove it is on is off.
  Future<bool> fetchReferralEnabled();

  /// `attribute_referral` — the founder of a family created in the last 24 h
  /// names the code that brought it. Returns the server's closed answer
  /// (`attributed` / `ignored`), or null when the call failed or was refused.
  /// Never throws: attribution is fire-and-forget.
  Future<String?> attributeReferral(
      {required String code, required String channel});

  /// F-80 PR 2 — `my_referral_code()`: the family's opaque code (created on
  /// the first ask), for the Família card's link. Null when the module is off,
  /// the caller is not an active full member, or the call failed — the card
  /// then simply does not show. Never throws.
  Future<String?> fetchMyReferralCode();

  /// The INVITEE branch (U-17), which is auto-confirmed and therefore cannot
  /// go through GoTrue sign-up: the `register-invitee` Edge Function creates
  /// the user with the service role after re-validating the invitation.
  Future<InviteeResult> registerInvitee({
    required String token,
    required String fullName,
    required String password,
    bool confirmMigration = false,
  });

  // ── F-57: social-login onboarding (deferred profile) ──────────────────────

  /// The FOUNDER half of the deferred onboarding: `complete_oauth_onboarding`
  /// creates family + admin profile for a session whose profile
  /// `handle_new_user` deferred, stamping the S-13 consent after validating
  /// the policy version server-side (S-15 posture). Throws with the server's
  /// PT-BR message on refusal.
  ///
  /// T-101: [acquisition] — where the new family came from
  /// (`AcquisitionRules`), recorded once by the server at creation; null is
  /// an older caller and reads `organic`.
  Future<void> completeOauthOnboarding({
    required String fullName,
    required String role,
    required String familyName,
    Acquisition? acquisition,
    String? childFirstName,
  });

  /// The INVITEE half: the `claim-invitation` Edge Function attaches the
  /// CURRENT session to the invitation's family. Same result vocabulary as
  /// [registerInvitee] — including the S-11 migration question, which the
  /// onboarding screen answers with the same dialog the register form uses.
  Future<InviteeResult> claimInvitation({
    required String token,
    required String fullName,
    bool confirmMigration = false,
  });

  /// The identity providers of the current session (`email`, `google`, …) —
  /// the PROVIDER doors the profile screen lists (U-30). Empty when there is
  /// no session. Since U-50 this says nothing about a password: see
  /// [sessionHasPassword].
  List<String> authProviders();

  /// U-50 — whether the signed-in account has a password, asked of the only
  /// party that can know (`session_has_password()`, which reads
  /// `auth.users.encrypted_password` for `auth.uid()`). The provider list is
  /// not an answer: production carries an account whose providers are `google`
  /// alone and which has one.
  ///
  /// `null` means the server did not answer (no signal, a refused call). It
  /// never throws — one unanswered question must not take the profile screen
  /// down with it — and the caller must not round `null` to a guess.
  Future<bool?> sessionHasPassword();

  /// U-30 — the identities of the current session, each with the address it
  /// signs in under. Beside [authProviders] because the two are different
  /// session facts: `app_metadata.providers` names the doors, `identities`
  /// says which e-mail each one answers to — and after an e-mail change only
  /// the second still shows the OLD address the Google door keeps opening.
  /// Empty when there is no session or the SDK carried no identities.
  List<SignInIdentity> signInIdentities();

  /// The display name the OAuth provider sent with the session, for
  /// prefilling the onboarding form. Null when absent or blank.
  String? sessionDisplayName();

  /// The e-mail of the CURRENT session — what the onboarding screen shows so
  /// "wrong Google account" is identifiable. The display name is not enough:
  /// two accounts of the same person routinely carry the same name, and the
  /// address is the only thing that always differs.
  String? sessionEmail();

  // ── Lote 4: family page, invitations and custom roles (F-41) ──────────────

  /// Every role this family may use: the 21 built-ins plus its own custom
  /// rows. RLS does the narrowing.
  Future<List<Role>> fetchRoles();

  /// Admin-only by DB rule; the rename is audited into `account_logs`.
  Future<void> renameFamily(String name);

  /// Invitations that are neither accepted nor revoked — pending AND expired,
  /// since the page offers a resend for the latter.
  Future<List<FamilyInvitation>> fetchOpenInvitations();

  /// `create_invitation` — which also REVOKES this address's previous open
  /// invitation before counting seats, so a resend never trips its own cap.
  /// That is what makes the call safe to retry. Returns the new row's id.
  ///
  /// F-56: with [profileId] the invitation is FOR that pending member — its
  /// role, its previous open invitation revoked, no seat gate (the placeholder
  /// already holds the seat). A resend of a placeholder's invitation MUST pass
  /// it, or the RPC would issue a placeholder-less invitation for the address.
  ///
  /// F-108: a null or blank [email] with [profileId] is a LINK invitation
  /// (`feature.invite_link` on): the RPC returns the placeholder's open one
  /// when there is one, so sharing again never kills a link already sent. An
  /// [email] typed for a placeholder whose open invitation is a link is
  /// written onto THAT row — same token.
  Future<int> createInvitation({
    required String? email,
    required int roleId,
    int? profileId,
  });

  /// F-56: `add_pending_member` — the admin describes a caregiver who has no
  /// account yet (name, role; colour by the system). With [email] the
  /// invitation goes out in the same transaction. Returns the new profile id
  /// and, when an e-mail was given, the invitation id.
  Future<({int profileId, int? invitationId})> addPendingMember({
    required String fullName,
    required int roleId,
    String? email,
  });

  /// F-56: `remove_pending_member` — deleted outright when nothing references
  /// the placeholder, otherwise an S-11 tombstone (future days cleared, name
  /// kept on the past). Admin only, placeholder only; the RPC refuses the rest.
  Future<void> removePendingMember(int profileId);

  /// F-62: `attach_pending_member` — gives a LEGACY open invitation (one with
  /// no placeholder behind it) its pending member: the invitation's role, a
  /// colour by the system, and the SAME token, so the link already sent keeps
  /// working. Admin only; the RPC refuses accepted, revoked and already
  /// attached invitations. Returns the new profile id.
  Future<int> attachPendingMember({
    required int invitationId,
    required String fullName,
  });

  Future<void> revokeInvitation(int invitationId);

  // ── F-50: the Visualizador ───────────────────────────────────────────────

  /// `create_viewer_invitation` — admin only, `feature.viewers` on, the viewer
  /// caps (`free_viewers` / `max_viewers`), never a caregiver seat. Returns the
  /// invitation id (the e-mail goes out through [sendInvitationEmail]).
  Future<int> createViewerInvitation({required String email, required int roleId});

  /// `promote_member_to_full` — admin only; needs a caregiver seat AND a free
  /// colour. There is no way back.
  Future<void> promoteMemberToFull(int profileId);

  /// `remove_viewer` — admin only. The viewer is deleted outright, account
  /// included.
  Future<void> removeViewer(int profileId);

  /// `leave_family_as_viewer` — the viewer leaves: deleted outright, account
  /// included. Sudo-gated.
  Future<void> leaveFamilyAsViewer();

  /// Best-effort: the invitation exists either way, and the copyable link is
  /// the fallback the page always shows. Returns whether the mail went out.
  Future<bool> sendInvitationEmail(int invitationId);

  /// F-41. Server-enforced: admin, Premium, no duplicate (case-insensitive,
  /// against built-ins too). The client pre-checks only length/emoji.
  Future<void> createCustomRole({required String label, String? emoji});

  /// Omitting [emoji] CLEARS it — the RPC nulls a blank value.
  Future<void> updateCustomRole(
      {required int roleId, required String label, String? emoji});

  /// Delete is deliberately NOT Premium-gated (a family that lapses must still
  /// be able to clean up), but the DB refuses a role still in use.
  Future<void> deleteCustomRole(int roleId);

  // ── F-55: the child entity ───────────────────────────────────────────────

  /// The family's children, in display order. Every member reads them.
  Future<List<Child>> fetchChildren();

  /// Admin only, flag on — the server refuses otherwise, and its PT-BR
  /// sentence reaches the user verbatim (`ChildRules` mirrors the two cheap
  /// checks with the same words).
  Future<int> addChild(String firstName);

  Future<void> renameChild({required int childId, required String firstName});

  Future<void> removeChild(int childId);

  // ── F-55 PR 2: the day agenda ────────────────────────────────────────────

  /// Listens for child_events changes — the calendar's agenda marks follow a
  /// write on another device. Returns a dispose callback.
  Future<void Function()> watchAgendaChanges(void Function() onChange);

  /// The family's agenda events in [from]..[to] (date-only, inclusive).
  /// [includeDeleted] brings the soft-deleted rows too — the Histórico says
  /// that they were removed; the day sheet shows only the live ones.
  Future<List<ChildEvent>> fetchChildEvents(DateTime from, DateTime to,
      {bool includeDeleted = false});

  /// Server-enforced: flag on, an active member, today on, the Premium gate,
  /// the free note cap, the day cap and the text limit — the RPC's PT-BR
  /// sentence reaches the user verbatim.
  Future<int> addChildEvent({
    required DateTime date,
    required String kind,
    int? childId,
    String? start,
    String? end,
    String? body,
    AgendaNotify notify = AgendaNotify.none,
  });

  Future<void> updateChildEvent({
    required int id,
    required DateTime date,
    required String kind,
    int? childId,
    String? start,
    String? end,
    String? body,
    AgendaNotify notify = AgendaNotify.none,
  });

  /// A soft delete: the row stays with who and when.
  Future<void> deleteChildEvent(int id);

  /// F-124: `clear_child_event_reminder` — turns off a reminder still due,
  /// and nothing else. The one change a family off Premium may make to a
  /// Premium item (besides deleting it); refused when there is no reminder
  /// left to turn off.
  Future<void> clearChildEventReminder(int id);

  // ── F-64: the verifiable report ──────────────────────────────────────────

  /// `issue_report_attestation` — the server attests a summary (initials and
  /// counts) of [from]..[to]. Refused with `feature.report_attestation` off or
  /// without Premium; the PDF then goes out without its QR.
  Future<({String id, DateTime expiresAt})> issueReportAttestation(
      DateTime from, DateTime to);

  /// `attach_report_hash` — the SHA-256 of the final PDF bytes, once.
  Future<void> attachReportHash(String id, String sha256);

  /// The family's issued reports, newest first.
  Future<List<ReportAttestation>> fetchReportAttestations();

  /// `revoke_report_attestation` — admin only.
  Future<void> revokeReportAttestation(String id);

  /// `verify_report_attestation` — PUBLIC (anon): the closed state and, while
  /// valid, the period, the attested summary and the fingerprint.
  Future<Map<String, dynamic>> verifyReportAttestation(String id);

  // ── F-35: the family's Conversa ──────────────────────────────────────────

  /// Every text of the family's conversation, oldest first. A viewer reads
  /// them too (RLS).
  ///
  /// T-104: one PAGE — the newest [chatPageSize] texts, or the newest older
  /// than [beforeId] — oldest first. An unpaged read was cut by PostgREST's
  /// `max_rows` at the OLD end of an ascending list: past ~1,000 texts the
  /// newest stopped showing.
  Future<List<ChatMessage>> fetchChatPage({int? beforeId});

  /// T-104: every text newer than [afterId], oldest first — what a poll or a
  /// change on the channel adds to a Conversa already on screen.
  Future<List<ChatMessage>> fetchChatMessagesAfter(int afterId);

  /// T-104: every text written in [fromUtc, toUtcExclusive) — the PDF's
  /// section — plus the texts those replies quote from before the period.
  Future<List<ChatMessage>> fetchChatMessagesForPeriod(
      DateTime fromUtc, DateTime toUtcExclusive);

  /// The texts with these ids (a quote older than the loaded pages).
  Future<List<ChatMessage>> fetchChatMessagesByIds(List<int> ids);

  /// "Lida por" — the read marks of THESE texts (T-104: of the loaded ones,
  /// never the family's whole table, which a cap would cut).
  Future<List<ChatRead>> fetchChatReads(List<int> messageIds);

  /// Server-enforced: flag on, a full seat, Premium, the length key and the
  /// hourly brake — the RPC's PT-BR sentence reaches the user verbatim.
  Future<int> sendChatMessage(
      {required String body, int? quoteId, DateTime? quotedDay});

  /// Marks every text up to [upToId] (not mine) as read now.
  Future<int> markChatRead(int upToId);

  /// Whether I silenced the chat's push.
  Future<bool> fetchChatPushMuted();

  Future<void> setChatPushMuted(bool muted);

  /// S-27: whether this member's Conversa pushes carry the text (default
  /// false: "Nova mensagem de Nome na Conversa").
  Future<bool> fetchChatPushPreview();

  Future<void> setChatPushPreview(bool on);

  /// F-122: when MY handoff reminder arrives; null is off (the default).
  Future<HandoffMoment?> fetchHandoffMoment();

  /// The server refuses a viewer — never one of the two ends of a handoff.
  Future<void> setHandoffMoment(HandoffMoment? moment);

  /// F-134: everything that decides what rings MY phone, defaults resolved
  /// (`my_push_prefs`). A viewer has them too.
  Future<PushPrefs> fetchPushPrefs();

  Future<void> setPushCategory(PushCategory category, {required bool on});

  Future<void> setQuietHours(
      {required bool on, required QuietTime from, required QuietTime to});

  /// How many texts of others arrived after the newest one [profileId] read
  /// (capped at 100 — the badge prints "99+" past that).
  Future<int> fetchChatUnreadCount(int profileId);

  /// Listens for chat_messages inserts and chat_reads changes — a text or a
  /// read mark written on another device reaches an open Conversa and the
  /// counters without a pull (owner's validation, 25/09/2026). [onStatus] as
  /// in [watchChanges]. Returns a dispose callback.
  Future<void Function()> watchChatChanges(void Function() onChange,
      {void Function(bool connected)? onStatus});

  // ── F-34: shared expenses ────────────────────────────────────────────────

  /// The family's expenses with their shares, newest first. A viewer reads
  /// none (RLS). [includeDeleted] brings the soft-deleted rows too.
  Future<List<Expense>> fetchExpenses(
      {DateTime? from, DateTime? to, bool includeDeleted = false});

  /// The append-only trail of the given expenses, oldest first.
  Future<List<ExpenseHistoryEntry>> fetchExpenseHistory(List<int> expenseIds);

  Future<List<ExpenseSettlement>> fetchSettlements();

  /// Server-enforced: flag on, a full seat, the Premium gate, the category,
  /// the ceiling and the split — the RPC's PT-BR sentence reaches the user.
  Future<int> addExpense({
    int? childId,
    required String description,
    required String category,
    required int amountCents,
    required int paidBy,
    required DateTime spentOn,
    required String method,
    required List<SplitPart> parts,
  });

  Future<void> updateExpense({
    required int id,
    int? childId,
    required String description,
    required String category,
    required int amountCents,
    required int paidBy,
    required DateTime spentOn,
    required String method,
    required List<SplitPart> parts,
  });

  /// A soft delete: the row and its trail stay.
  Future<void> deleteExpense(int id);

  /// "I paid [amountCents] to [toProfileId]" — waits for the receiver.
  /// [reference] (F-93): optional, e.g. the Pix id.
  Future<int> requestSettlement(
      {int? childId,
      required int toProfileId,
      required int amountCents,
      String? reference});

  /// The receiver's answer — final. [note] (F-93): optional.
  Future<void> answerSettlement(int id,
      {required bool received, String? note});

  /// The one who recorded it takes it back while it waits.
  Future<void> cancelSettlement(int id);

  /// "Lembrar": the one who is owed reminds [toProfileId] — refused while the
  /// debt is not open or inside `expenses.reminder_cooldown_hours`.
  Future<void> remindSettlement({int? childId, required int toProfileId});

  /// F-102: a member who is not an admin tells the family's admins they
  /// want Premium (`request_premium_from_admin`): push + in-app to each
  /// live admin, once per requester per day — the server judges. [gate] is
  /// the F-79 token of the gate met, or `premium`. Returns how many admins
  /// were told; a refusal is the RPC's own PT-BR sentence.
  Future<int> requestPremiumFromAdmin({required String gate});

  /// Listens for expense, share and settle-up changes, so both phones see a
  /// payment and its confirmation as they happen (owner's validation,
  /// 25/09/2026). [onStatus] as in [watchChanges].
  Future<void Function()> watchExpenseChanges(void Function() onChange,
      {void Function(bool connected)? onStatus});

  // ── F-55 PR 3: the routine ───────────────────────────────────────────────

  /// The family's routines still running (not stopped).
  Future<List<ChildRoutine>> fetchChildRoutines();

  /// Creates a routine ([routineId] null) or re-applies one from [from] on:
  /// every [weekdays] day (ISO, 1 = Monday) from [from] to the last planned
  /// day becomes an event. Server-enforced, per day, with the single event's
  /// rule; one refused day refuses the whole routine, naming the day.
  Future<({String routineId, int created, DateTime until})> saveChildRoutine({
    String? routineId,
    required DateTime from,
    required String kind,
    required List<int> weekdays,
    int? childId,
    String? start,
    String? end,
    String? body,
    AgendaNotify notify = AgendaNotify.none,
  });

  /// Removes the routine's events from [from] on and stops it. Returns how
  /// many events left the agenda.
  Future<int> stopChildRoutine(
      {required String routineId, required DateTime from});

  // ── Lote 4: profile, account and the LGPD export ──────────────────────────

  /// My own name. A plain profile update — RLS bounds it to my row.
  Future<void> updateOwnName(int profileId, String fullName);

  /// Another member's name, admin-only by DB rule.
  Future<void> updateMemberName(int profileId, String fullName);

  /// Admin-only; audited into `account_logs` as `role_changed`.
  Future<void> setMemberRole({required int profileId, required int roleId});

  /// Admin-only AND sudo-gated (`ELEVATION_REQUIRED:`) — granting admin is the
  /// one membership change that hands out powers, so it costs a password.
  Future<void> setMemberAdmin({required int profileId, required bool isAdmin});

  /// Sends the password-reset e-mail to [email]. Used both for "I forgot mine"
  /// and for an admin helping another member.
  ///
  /// [language] is the language of the SCREEN the request was made from, and it
  /// rides along in the redirect (U-13 — see `AuthMail.languageQueryParam`).
  /// It is the reader's language in the case that matters, which is the person
  /// who cannot sign in asking for their own reset; when an admin asks on
  /// someone else's behalf it is the ADMIN's screen, and that is accepted
  /// because it only decides anything for a recipient whose profile declares
  /// no language of its own — an explicit `profiles.language` outranks it.
  Future<void> sendPasswordReset(String email, AppLanguage language);

  /// Starts an e-mail change. GoTrue only APPLIES it once the confirmation
  /// link is clicked, so success here means "link sent", never "changed".
  Future<void> updateOwnEmail(String email);

  Future<void> updateOwnPassword(String password);

  /// The `log_account_action` RPC — a whitelist of three self-actions
  /// (`password_changed`, `email_change_requested`, `data_exported`). The
  /// account log is append-only and family-scoped.
  Future<void> logAccountAction(String action);

  /// F-17: every row RLS lets this member read, for the LGPD export.
  Future<ExportBundle> fetchExportData(int myProfileId);

  // ── Lote 4: leaving, family deletion (S-11) and re-consent (S-15) ─────────

  /// The family's live deletion request and its answers, or null when there is
  /// none. At most one `pending` row can exist (partial unique index).
  Future<PendingFamilyDeletion?> fetchPendingFamilyDeletion();

  /// Sudo-gated. Admin-only, and refused while the family has a single live
  /// member — that person deletes the family by leaving instead.
  Future<void> requestFamilyDeletion();

  /// [agree] null REMOVES my answer (back to "aguardando"). Deliberately NOT
  /// sudo-gated: agreeing is not the destructive act, executing is.
  Future<void> respondFamilyDeletion(bool? agree);

  /// Sudo-gated; the requester's own way out.
  Future<void> withdrawFamilyDeletion();

  /// Sudo-gated. Admin-only and re-checks unanimity server-side; sets the
  /// deadline to now.
  Future<void> executeFamilyDeletion();

  /// Runs the purge immediately after [executeFamilyDeletion] instead of
  /// waiting for the cron. Best-effort: the row is already scheduled.
  Future<void> purgeNow();

  /// S-11: schedules MY exit (30 days). [successorProfileId] is required by the
  /// DB when I am the only admin — it promotes them BEFORE letting me go.
  /// Sudo-gated.
  Future<void> requestAccountDeletion({int? successorProfileId});

  /// Sudo-gated. Refused when the family already filled my seat.
  Future<void> cancelAccountDeletion();

  /// Best-effort account e-mails (`member_left`, `member_returned`,
  /// `family_deletion_requested` and friends) through `send-account-email`.
  Future<void> sendAccountEmail(String emailType, {int? profileId});

  /// S-15: records acceptance of [PolicyVersions.current]. The RPC REFUSES a
  /// version that is not the one `app_settings` declares, so a client that is
  /// behind fails loudly instead of stamping an unconsented version.
  Future<void> acceptCurrentPolicy();

  // ── Lote 4: first-run onboarding (U-23) ───────────────────────────────────

  /// Whether an invitation is still open. Bounded to one row: the checklist
  /// only needs to know THAT one exists.
  Future<bool> hasOpenInvitation();

  /// The two facts only a query can answer. [includeSwapParticipation] is
  /// false whenever the explanation stamp already settles that step, so the
  /// calendar does not pay for a read it cannot use.
  Future<OnboardingFacts> fetchOnboardingFacts({
    required int myProfileId,
    bool includeSwapParticipation = true,
  });

  /// Writes one of the three U-23 stamps on MY profile row. Idempotent: a
  /// stamp that already exists is left alone, so "seen" keeps its first date.
  Future<void> stampOnboarding(OnboardingStamp stamp);

  /// Reopening the checklist from the profile clears the dismissal.
  Future<void> clearChecklistDismissal();

  // ── Lote 6: reports (audit trail reads) ───────────────────────────────────
  // All family-scoped by RLS; the client only READS here — every audit row is
  // written by a trigger or a definer RPC.

  /// Every `care_schedules` row of the period, date-ascending — the Resumo
  /// screen and the F-33 document read the same way (mirror of
  /// `CustodyService.GetSchedulesForPeriodAsync`).
  Future<List<CareSchedule>> fetchSchedulesForPeriod(
      DateTime start, DateTime end);

  /// The newest page of calendar changes ("Recentes" tab). One page is
  /// [auditPageSize] rows; a FULL page means "there may be more".
  Future<List<ActivityLog>> fetchRecentActivityLogs({int offset = 0});

  /// Every calendar change whose AFFECTED DATE falls in the period — the
  /// month/year tabs and the F-33 document both read this way (the web filters
  /// on `affected_date`, not on when the change was made).
  Future<List<ActivityLog>> fetchActivityLogsForPeriod(
      DateTime start, DateTime end);

  /// S-10: the newest page of account operations ("Conta" tab).
  Future<List<AccountLog>> fetchAccountLogs({int offset = 0});

  /// F-61: every account operation of the given kinds, OLDEST first and
  /// unpaged — section 2 of the F-33 document reads a family's whole trail
  /// of caregiver events (`caregiverTimelineActions`). Enrichment: a failure
  /// costs the section's lines, never the document.
  Future<List<AccountLog>> fetchAccountLogsByAction(List<String> actions);

  /// F-45: batch reverse lookup — which swap request produced each of these
  /// log rows (keyed by `resolution_log_id`, stamped by the DB on both
  /// resolution paths). Enrichment only: a failure costs the origin line, never
  /// the timeline.
  Future<Map<int, SwapOrigin>> fetchResolutionOrigins(List<int> logIds);

  /// F-95: the approved swap that put [date] (in [childId]'s lane) in its
  /// current state — who asked, who approved, when, and the messages. Null
  /// when the day was never swapped through a request.
  Future<SwapRequest?> fetchDaySwapOrigin(DateTime date, {int? childId});

  /// F-95: one request, read fresh — a sheet opened from an old push must not
  /// act on a request that was answered, cancelled or auto-approved since.
  Future<SwapRequest?> fetchSwapRequest(int id);

  /// F-96: which of [logIds] are a swap request's base write — the no-op
  /// update made just before the request (`swap_requests.pre_edit_log_id`).
  Future<Set<int>> fetchSwapBaseLogIds(List<int> logIds);
}

/// The three U-23 stamps, named rather than passed as column strings.
enum OnboardingStamp {
  swapExplained('onboarding_swap_explained_at'),
  tourSeen('onboarding_tour_seen_at'),
  dismissed('onboarding_dismissed_at');

  const OnboardingStamp(this.column);

  final String column;
}

class OnboardingFacts {
  /// At least one row in `care_schedules`, ANY date — someone who planned
  /// August in July has done that step.
  final bool hasAnyPlannedDay;

  /// This member requested, or was asked to approve, a swap.
  final bool hasTakenPartInASwap;

  const OnboardingFacts({
    this.hasAnyPlannedDay = false,
    this.hasTakenPartInASwap = false,
  });
}

/// The family-deletion request together with the answers to it — they are
/// always read as a pair, and the panel needs both to say anything true.
class PendingFamilyDeletion {
  final FamilyDeletionRequest request;
  final List<FamilyDeletionResponse> responses;

  const PendingFamilyDeletion(this.request, this.responses);
}

/// The raw material of the F-17 export. Assembling it into the published JSON
/// shape is a pure step (`ExportService.buildPayload`), so the payload can be
/// asserted without a backend.
class ExportBundle {
  final List<CareSchedule> schedules;
  final List<SwapRequest> swapRequests;
  final List<AppNotification> notifications;

  /// The audit trail, still untyped: the audit MODEL arrives with the reports
  /// slice (lote 6). Carrying the rows through as maps keeps the export
  /// COMPLETE meanwhile — an LGPD export missing a category would be the
  /// wrong thing to defer.
  final List<Map<String, dynamic>> activityLog;

  const ExportBundle({
    this.schedules = const [],
    this.swapRequests = const [],
    this.notifications = const [],
    this.activityLog = const [],
  });
}

/// A sign-up refusal, already translated to a catalog KEY (GoTrue answers in
/// English whatever the reader's language).
class SignUpFailure implements Exception {
  final String errorKey;

  const SignUpFailure(this.errorKey);

  @override
  String toString() => 'SignUpFailure($errorKey)';
}

/// How the invitee branch ended.
sealed class InviteeResult {
  const InviteeResult();
}

/// The account exists and is confirmed — the caller signs in immediately.
class InviteeRegistered extends InviteeResult {
  const InviteeRegistered();
}

/// S-11 cross-family migration: this address already belongs to another
/// family, and joining this one DELETES that registration. The Edge Function
/// refuses until the visitor confirms, so this is a question, not an error.
class InviteeNeedsMigration extends InviteeResult {
  final String? previousFamilyName;

  const InviteeNeedsMigration(this.previousFamilyName);
}

/// A refusal. [message] is the function's own PT-BR text when it sent one —
/// still not localized server-side, so it reaches an English reader in
/// Portuguese (same as the web).
class InviteeFailed extends InviteeResult {
  final String? message;

  const InviteeFailed(this.message);
}

/// F-57: the server refused `complete_oauth_onboarding`. [message] is the
/// RPC's own PT-BR text (stale policy version, invalid role, account already
/// attached) when one arrived — null means unreachable, and the screen shows
/// its generic sentence instead.
class OnboardingRefused implements Exception {
  final String? message;

  const OnboardingRefused(this.message);

  @override
  String toString() => 'OnboardingRefused($message)';
}

/// Why the `elevate` Edge Function refused.
///
/// [serverMessage] is the function's OWN text and is preferred over any
/// client-side guess (pilot lesson 4: never collapse the server's error into a
/// generic one). The flags exist so the local throttle counts only genuine
/// wrong-password answers — a network hiccup must not spend an attempt.
class ElevationRefused implements Exception {
  final String? serverMessage;
  final bool wrongPassword;
  final bool rateLimited;

  /// S-21: the refusal came from the CODE path. Kept apart from
  /// [wrongPassword] because the two have different throttles — the code's
  /// ceiling lives on the server and destroys the code, so counting it locally
  /// as well would punish the same mistake twice.
  final bool wrongCode;

  const ElevationRefused({
    this.serverMessage,
    this.wrongPassword = false,
    this.rateLimited = false,
    this.wrongCode = false,
  });

  @override
  String toString() => 'ElevationRefused(${serverMessage ?? 'no message'})';
}

/// T-39: the `billing-checkout` Edge Function refused.
///
/// [serverMessage] is the function's OWN text and is preferred over any
/// client-side guess (pilot lesson 4: never collapse the server's error into a
/// generic one) — its refusals are written to be read by the payer, e.g. why
/// a card subscription cannot be resumed without paying today.
/// T-104: how many texts one Conversa page carries.
const int chatPageSize = 200;

/// S-25: the request was already answered another way (cancelled, rejected,
/// auto-approved) — nothing changed. A batch counts it and goes on.
class SwapAlreadyAnswered implements Exception {
  final String message;
  const SwapAlreadyAnswered(this.message);

  @override
  String toString() => message;
}

/// F-88: an invitation to a founder whose own family is still empty.
class PendingInvitationOffer {
  final String token;
  final String familyName;
  final String inviterName;

  const PendingInvitationOffer({
    required this.token,
    required this.familyName,
    required this.inviterName,
  });
}

/// F-88: the invitation could not be checked — no answer from the server.
class InviteUnreachable implements Exception {
  const InviteUnreachable();
}

class BillingRefused implements Exception {
  final String? serverMessage;

  const BillingRefused([this.serverMessage]);

  @override
  String toString() => 'BillingRefused(${serverMessage ?? 'no message'})';
}
