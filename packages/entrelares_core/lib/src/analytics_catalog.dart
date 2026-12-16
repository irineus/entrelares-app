/// T-78 — the closed catalogue of product events the app may send to Umami,
/// and the ONLY prop keys each one may carry.
///
/// Two failures this file exists to make loud:
///   · a renamed event silently ends one series and starts another (the U-35
///     cliff): the names below are pinned by `analytics_catalog_test`, and
///     `analytics_call_sites_test` (app) refuses a call site that spells a name
///     as a literal instead of naming a constant here;
///   · a prop that carries free text is a PII leak (T-37): `AnalyticsCatalog.
///     filterProps` drops any key the event did not declare and any value that
///     is not a short token — a sentence, an e-mail or a name cannot pass,
///     because they contain characters a token never does.
///
/// Every entry says WHEN it started counting, because a zero in a dashboard is
/// only "nothing since the instrument existed" (L-25). The dates are of the
/// Flutter client, from `git log -S`; the T-37 names were also sent by the
/// Blazor client before the 23/08/2026 cutover (Umami's first event 02/08/2026).
/// Names keep the spelling of their own time — snake_case for the T-37
/// originals, kebab-case since — because renaming is the defect.
library;

abstract final class AnalyticsEvents {
  // ── Acquisition and onboarding (T-37, 19/08/2026 unless noted) ───────────
  static const signupStarted = 'signup_started'; // type
  static const signupStep = 'signup_step'; // step — since U-44, 16/09/2026
  static const familyCreated = 'family_created';
  static const inviteeJoined = 'invitee_joined';
  // email = none/sent/link_only; `link` since F-108 (19/11/2026): an invitation
  // with no address, shared by the admin. Before it, a pending member added
  // without an e-mail was `none` and had no link at all — read the series
  // across that date as `none` turning into `link` (U-35 cliff).
  static const inviteSent = 'invite_sent';
  static const inviteNudgeShown = 'invite_nudge_shown'; // once — T-76, 18/09/2026
  static const inviteNudgeClick = 'invite_nudge_click'; // T-76, 18/09/2026
  // F-80, 02/10/2026 — built dark: no event until `feature.referral` is on.
  // A founder's sign-up carried a referral code the server took: e-mail
  // sign-up = the account was created carrying a valid-shaped code (the
  // server attributes in the same transaction and drops an unknown code
  // silently, so this may count a few the ledger does not); Google = the
  // RPC answered `attributed`. `family_referrals` is the exact count (T-99).
  // `channel` only — never the code.
  static const referralSignup = 'referral-signup';
  // F-80 PR 2, 02/10/2026 — built dark: the Família card's share sheet was
  // opened (the card exists only while `feature.referral` is on). Whether
  // anything was actually sent is the share sheet's secret. `channel` only —
  // never the code, never the link.
  static const referralShare = 'referral-share';
  // F-112, 30/11/2026 — the "help them understand the invitation" sheet.
  // `source` = push (the nudge's tap) / row (its in-app row) / card (the
  // invitation card's ⋮). A send is a tap on "Enviar pelo WhatsApp" or
  // "Copiar": `channel` = whatsapp / copy, `template` = the ready-made
  // message's token (InviteHelpRules.all) — never its text, never the link.
  // U-70 + U-71, 01/12/2026 — every "Compartilhar" opens the same sheet:
  // `source` gains share; `channel` gains share (the system sheet); the
  // templates are short / explain / child / steps (F-112's calendar and
  // together end there); `image` and `edited` are yes / no — the picture went
  // along, the founder changed the draft. Never a name, never the text.
  static const inviteHelpOpen = 'invite-help-open';
  static const inviteHelpSend = 'invite-help-send';
  // U-69, 01/12/2026 — the invitation's warm page, before the sign-up form:
  // seen once per app session (T-76), and each tap on "Aceitar e entrar".
  // `channel` = web / android — never a name, a family or the token.
  static const invitePreviewView = 'invite-preview-view';
  static const invitePreviewAccept = 'invite-preview-accept';
  // F-113, 03/12/2026 — the invitee declined on that page (after the
  // question). `channel` only, like the two above.
  static const invitePreviewDecline = 'invite-preview-decline';

  // ── Planning and the swap workflow ──────────────────────────────────────
  static const wizardStarted = 'wizard-started'; // T-78, 23/09/2026
  static const wizardCompleted = 'wizard_completed'; // handoff since U-55, 22/09/2026
  static const swapRequested = 'swap_requested'; // scenario
  static const swapAnswered = 'swap-answered'; // T-78: action × kind
  static const dayNoteSaved = 'day-note-saved'; // T-78
  static const daySheetClosed = 'day-sheet-closed'; // U-56, 23/09/2026: mode × outcome
  static const dayNoticeSent = 'day-notice-sent'; // T-78 (F-52 enums)
  static const dayNoticeAnswered = 'day-notice-answered'; // T-78
  static const dayAccountSaved = 'day-account-saved'; // T-78 (F-67)
  static const dayAccountReplySaved = 'day-account-reply-saved'; // F-75, 28/09/2026
  static const historySearch = 'history-search'; // F-76, 28/09/2026 — a count, never the words
  // F-08, 20/11/2026: a calendar file was handed to the share sheet / download.
  // `layers` = the picked layers as letters (h handoffs, e events, d days),
  // `period` month/year/custom, `scope` family/mine, `size` a count bucket.
  static const calendarExport = 'calendar-export';
  // F-115, 05/12/2026: the "como fica se aprovar" preview was opened.
  // `from` = calendar / incoming / sent (which door).
  static const calendarPreviewOpen = 'calendar-preview-open';
  // F-116, 05/12/2026: the `/pendentes` link was followed. `step` = open-in
  // (signed in, straight to Para você) / open-out (sent to the login) /
  // after-login (the login carried the destination to the end). An EVENT
  // because the redirect skips the pageview of `/pendentes` itself.
  static const pendingLink = 'pending-link';
  // F-117, 05/12/2026: the requester's summary of their open requests.
  // open: `from` = sent / today / preview (which door). send: `via` =
  // whatsapp / share / copy, `image` yes/no, `edited` yes/no — never the
  // text, a name or the link.
  static const pendingSummaryOpen = 'pending-summary-open';
  static const pendingSummarySend = 'pending-summary-send';
  // F-118, 06/12/2026: "Aprovar os N pedidos" confirmed. `count` = how many
  // were in the confirmation (2 / 3 / 4 / 5-9 / 10+), `skipped` yes/no (one
  // was answered or cancelled in between) — never a date or a name.
  static const swapApproveAll = 'swap-approve-all';
  static const adminModeOffer = 'admin-mode-offer'; // F-67, 21/09/2026
  static const adminModeToggle = 'admin-mode-toggle'; // T-78
  static const pdfExport = 'pdf-export'; // T-78

  // ── Presence, notifications and preferences ─────────────────────────────
  static const appOpen = 'app-open'; // once per session — T-78
  static const signIn = 'sign-in'; // T-78
  static const notificationOpen = 'notification-open'; // T-78
  static const pushNudgeView = 'push-nudge-view'; // once — U-54, 21/09/2026
  static const pushNudgeClick = 'push-nudge-click'; // U-54, 21/09/2026
  static const pushEnableResult = 'push-enable-result'; // U-54, 21/09/2026
  static const installHintView = 'install-hint-view'; // U-51, 15/09/2026
  static const installHintOpen = 'install-hint-open'; // U-51, 15/09/2026
  static const installHintDismiss = 'install-hint-dismiss'; // U-51, 15/09/2026
  static const playInviteView = 'play-invite-view'; // F-72, 27/09/2026
  static const playInviteOpen = 'play-invite-open'; // F-72, 27/09/2026
  static const playInviteDismiss = 'play-invite-dismiss'; // F-72, 27/09/2026
  static const inviteeWelcomeView = 'invitee-welcome-view'; // once — U-58, 28/09/2026
  // U-61, 08/10/2026 — the founder's first run, as it is actually taken:
  // which checklist step was tapped (`step`: plan / invite / swaps / tour),
  // how the tour ended (`outcome`: finished / skipped) and the Hoje card's
  // "Planejar" on a family with no plan (the F-31 nudge's sibling; from this
  // date `invite_nudge_shown` waits behind it, so its denominator shrinks —
  // the T-76/U-35 cliff again, read the series from here).
  static const checklistAction = 'checklist-action';
  static const tourEnded = 'tour-ended';
  static const planNudgeClick = 'plan-nudge-click';
  // F-73, 28/09/2026: the app ASKED Play for the review sheet. Play decides
  // whether it shows and never says whether anyone reviewed.
  static const reviewPromptRequested = 'review-prompt-requested';
  static const preferenceChanged = 'preference-changed'; // T-78
  static const supportContactSent = 'support-contact-sent'; // T-78 (F-68)

  // ── Monetization (T-37/F-48, 19/08/2026; paywall-view moved with U-35) ──
  static const premiumGateClick = 'premium-gate-click';
  static const premiumPaywallView = 'premium-paywall-view';
  // F-102, 08/10/2026: a member who cannot pay told the admins they want
  // Premium (`gate` = the F-79 token, or `premium`). The server allows one
  // a day; a refused tap is not counted.
  static const premiumAskAdmin = 'premium-ask-admin';
  static const premiumInterest = 'premium-interest';
  static const premiumCheckoutStart = 'premium-checkout-start';
  static const premiumCheckoutReturn = 'premium-checkout-return';
  static const premiumCheckoutOutcome = 'premium-checkout-outcome';
  static const premiumCancel = 'premium-cancel';
  static const premiumReactivate = 'premium-reactivate';
}

abstract final class AnalyticsCatalog {
  static const _funnel = {'channel', 'cycle', 'mode', 'outcome'};

  /// Event name → the prop keys it may carry. An event absent from this map
  /// may not be sent; a key absent from its set is dropped before sending.
  static const Map<String, Set<String>> props = {
    AnalyticsEvents.signupStarted: {'type'},
    AnalyticsEvents.signupStep: {'step'},
    // U-61, 08/10/2026: `child` = named / none — whether the founder gave
    // the child's first name on step 2. Never the name.
    AnalyticsEvents.familyCreated: {'child'},
    AnalyticsEvents.inviteeJoined: {},
    AnalyticsEvents.inviteSent: {'email'},
    AnalyticsEvents.inviteNudgeShown: {'channel'},
    AnalyticsEvents.inviteNudgeClick: {'channel'},
    AnalyticsEvents.referralSignup: {'channel'},
    AnalyticsEvents.referralShare: {'channel'},
    AnalyticsEvents.inviteHelpOpen: {'source'},
    AnalyticsEvents.inviteHelpSend: {'channel', 'template', 'image', 'edited'},
    AnalyticsEvents.invitePreviewView: {'channel'},
    AnalyticsEvents.invitePreviewAccept: {'channel'},
    AnalyticsEvents.invitePreviewDecline: {'channel'},
    AnalyticsEvents.wizardStarted: {},
    AnalyticsEvents.wizardCompleted: {'created', 'replaced', 'handoff'},
    AnalyticsEvents.swapRequested: {'scenario'},
    AnalyticsEvents.swapAnswered: {'action', 'kind'},
    AnalyticsEvents.dayNoteSaved: {'state'},
    AnalyticsEvents.daySheetClosed: {'mode', 'outcome'},
    AnalyticsEvents.dayNoticeSent: {'reason', 'request', 'eta'},
    AnalyticsEvents.dayNoticeAnswered: {'outcome'},
    AnalyticsEvents.dayAccountSaved: {'correction'},
    AnalyticsEvents.dayAccountReplySaved: {'correction'},
    AnalyticsEvents.historySearch: {'results'},
    AnalyticsEvents.adminModeOffer: {'action', 'result'},
    AnalyticsEvents.adminModeToggle: {'state'},
    // U-59 (28/09/2026): `source` tells the Conversa's door (`chat`) from
    // the Relatórios tab (`reports`); before it, every export was `reports`.
    AnalyticsEvents.pdfExport: {'period', 'source'},
    AnalyticsEvents.appOpen: {'channel', 'display'},
    AnalyticsEvents.signIn: {'method'},
    AnalyticsEvents.notificationOpen: {'source', 'type'},
    AnalyticsEvents.pushNudgeView: {'channel', 'platform', 'step'},
    AnalyticsEvents.pushNudgeClick: {'channel', 'platform', 'step'},
    AnalyticsEvents.pushEnableResult: {'channel', 'platform', 'outcome'},
    AnalyticsEvents.installHintView: {},
    AnalyticsEvents.installHintOpen: {},
    AnalyticsEvents.installHintDismiss: {},
    AnalyticsEvents.playInviteView: {},
    AnalyticsEvents.playInviteOpen: {},
    AnalyticsEvents.playInviteDismiss: {},
    AnalyticsEvents.inviteeWelcomeView: {'channel', 'member'},
    AnalyticsEvents.checklistAction: {'step'},
    AnalyticsEvents.tourEnded: {'outcome'},
    AnalyticsEvents.planNudgeClick: {'channel'},
    AnalyticsEvents.reviewPromptRequested: {},
    AnalyticsEvents.preferenceChanged: {'pref', 'value'},
    AnalyticsEvents.supportContactSent: {'category', 'signed_in'},
    AnalyticsEvents.calendarExport: {'layers', 'period', 'scope', 'size'},
    AnalyticsEvents.calendarPreviewOpen: {'channel', 'from'},
    AnalyticsEvents.pendingLink: {'channel', 'step'},
    AnalyticsEvents.pendingSummaryOpen: {'channel', 'from'},
    AnalyticsEvents.pendingSummarySend: {'channel', 'via', 'image', 'edited'},
    AnalyticsEvents.swapApproveAll: {'channel', 'count', 'skipped'},
    AnalyticsEvents.premiumGateClick: {'gate'},
    // F-79 (02/10/2026): `admin` (may this reader pay at all) and `buyable`
    // (were a price card and "Assinar" built for them) — before that date
    // every view counted as a buyer, the member who can only ask an
    // administrator and the store build with nothing on sale included.
    AnalyticsEvents.premiumPaywallView: {'channel', 'admin', 'buyable'},
    AnalyticsEvents.premiumAskAdmin: {'gate'},
    AnalyticsEvents.premiumInterest: {'source', 'trial'},
    AnalyticsEvents.premiumCheckoutStart: _funnel,
    AnalyticsEvents.premiumCheckoutReturn: _funnel,
    AnalyticsEvents.premiumCheckoutOutcome: _funnel,
    AnalyticsEvents.premiumCancel: _funnel,
    AnalyticsEvents.premiumReactivate: _funnel,
  };

  /// Every name the app may send.
  static Set<String> get names => props.keys.toSet();

  static bool isKnown(String name) => props.containsKey(name);

  /// A prop value is a TOKEN: an enum wire value, a bucket, a flag. Letters,
  /// digits, `_`, `-` and the `?` the billing funnel uses for an unknown
  /// cycle, at most 32 characters. No space, `@`, `.` or `/` can pass — so no
  /// sentence, e-mail, URL or full name can either.
  static final _token = RegExp(r'^[A-Za-z0-9_\-?]{1,32}$');

  /// [raw] reduced to what [name] declared, with every value a bool, a finite
  /// number or a token. Null when nothing survives (Umami then gets no `data`).
  static Map<String, Object>? filterProps(String name, Map<String, Object>? raw) {
    if (raw == null || raw.isEmpty) return null;
    final allowed = props[name];
    if (allowed == null) return null;
    final out = <String, Object>{};
    raw.forEach((key, value) {
      if (!allowed.contains(key)) return;
      if (value is bool || (value is num && value.isFinite)) {
        out[key] = value;
      } else if (value is String && _token.hasMatch(value)) {
        out[key] = value;
      }
    });
    return out.isEmpty ? null : out;
  }

  /// The notification types `notification-open` may name; anything else is
  /// reported as `other`. The ten F-09 push types, the F-52 aviso, the F-70
  /// plan end (from 23/09/2026 — its opens are that item's success measure),
  /// the F-55 agenda notice and reminder (from 24/09/2026), the F-59
  /// membership notices (from 02/10/2026, when they stopped being e-mail), the
  /// F-77 Premium trial's end (from 02/10/2026 — its opens are the first step
  /// of that item's funnel), the F-80 referral reward (counts once the module
  /// is on), the F-81 admin's direct change (from 03/10/2026), the F-112
  /// invitation nudge (from 30/11/2026), the F-122 handoff reminder (from
  /// 16/12/2026) and the three things a row in *Para
  /// você* opens.
  static const notificationTypes = {
    'plan_ending',
    'invitation_expired',
    'invitation_nudge',
    'admin_changed',
    'premium_request',
    'premium_trial',
    'referral_reward',
    'day_admin_change',
    'agenda_notice',
    'agenda_reminder',
    'handoff_reminder',
    'expense_changed',
    'settlement_requested',
    'settlement_answered',
    'settlement_reminder',
    'chat_message',
    'auto_reminder',
    'auto_approved',
    'swap_requested',
    'swap_approved',
    'swap_rejected',
    'swap_cancelled',
    'revert_requested',
    'revert_approved',
    'revert_rejected',
    'revert_cancelled',
    'day_notice',
    'swap_request',
    'revert_request',
    'member_joined',
    'member_returned',
    'account_deletion',
    'family_deletion',
  };

  static String notificationType(String? type) =>
      notificationTypes.contains(type) ? type! : 'other';
}
