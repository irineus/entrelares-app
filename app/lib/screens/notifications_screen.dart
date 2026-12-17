import 'dart:async';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import '../widgets/ui/ui.dart';
import '../theme/tokens.dart';

import 'package:entrelares_db_contracts/models/app_notification.dart';
import 'package:entrelares_db_contracts/models/family.dart';
import 'package:entrelares_db_contracts/models/day_notice.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import '../services/analytics_service.dart';
import '../services/connectivity_status.dart';
import '../services/custody_data_source.dart';
import '../services/handoff_offer_prefs.dart';
import '../services/notification_badge.dart';
import '../services/push_service.dart';
import '../widgets/account_button.dart';
import '../widgets/app_l10n.dart';
import '../widgets/pending_summary_launcher.dart';
import '../widgets/premium_mark.dart';
import '../widgets/app_snack.dart';
import '../widgets/approve_all_sheet.dart';
import '../widgets/install_hint_sheet.dart';
import 'handoff_reminder_sheet.dart';
import 'push_prefs_sheet.dart';
import 'notice_sheet.dart';
import 'frozen_day_sheet.dart';

/// The Notifications page — port of `Notifications.razor`: three tabs
/// ("Para você" = open requests where I am the approver, "Enviadas" = my
/// newest 100 requests, "Todas" = my newest 100 notification rows,
/// rebuilt in the READER's language by the NotificationRenderer). Opening the
/// page marks everything read (web parity — one bulk PATCH); the F-45 diff
/// list arrives with the audit mirror in lote 6 (decision 19/08/2026).
///
/// U-42: the first two tabs are LISTS, not forms. Each request is one compact
/// row and tapping it opens [showFrozenDaySheet] — the same sheet the calendar
/// opens for a frozen day, which already knows the three roles (target
/// approves/rejects with the F-44 note, requester cancels, observer reads).
/// Approve/reject/cancel therefore exist in ONE place; this screen renders no
/// action button of its own. Before U-42 every incoming card carried a text
/// field and two buttons, so four open requests were four fields and eight
/// buttons on one screen, and the two copies of the action had already
/// drifted apart.
class NotificationsScreen extends StatefulWidget {
  final CustodyDataSource dataSource;
  final NotificationBadge badge;

  /// F-09. Null on a build with no push transport at all — the screen then says
  /// so (U-43: a line after the list) rather than staying silent, because
  /// "where are my alerts?" is a question a blank space answers badly.
  final PushService? push;

  /// F-09: which tab a TAPPED notification asked for ([PushRouting]).
  final NotificationLanding? landing;

  /// The tapped notification's id. It exists only to make the landing apply
  /// AGAIN: this screen lives in a shell branch, so its State survives a second
  /// navigation, and comparing the landing alone would silently ignore a second
  /// tap that wants the same tab the person has since navigated away from.
  final String? landingNonce;

  /// T-18: offline, a request opens without its answer buttons (see
  /// `showFrozenDaySheet`). Null in tests that do not exercise it.
  final ConnectivityStatus? connectivity;

  /// U-54: what the browser said about itself (U-51's seam), or null in the
  /// native app. With the push state it picks the ONE next step this device
  /// can take ([PushNudgeRules]).
  final BrowserInstallFacts? installFacts;

  /// U-54: the nudge's impressions and taps, and the enable result.
  final AnalyticsService? analytics;

  /// F-70: a plan-end row's "Planejar os próximos meses" — the host takes the
  /// reader to the calendar with the wizard open on this day. Null hides the
  /// action (tests, hosts without a calendar).
  final ValueChanged<DateTime>? onPlanFrom;

  /// F-115: "Ver no calendário como fica" — the host opens the calendar in
  /// the preview of every open request; the value is the door
  /// (`PendingPreviewRules.fromIncoming` / `fromSent`). Null hides it.
  final ValueChanged<String>? onOpenPreview;

  /// F-117: "Enviar resumo para {nome}" in Enviadas, one per person my open
  /// requests wait for. Null hides it.
  final PendingSummaryActions? pendingSummary;

  /// F-117: the "Enviar resumo" door of Enviadas, per person.
  static Key summaryEntryKey(int targetId) =>
      Key('notif-summary-$targetId');

  /// F-34: an expense or settle-up row's "Abrir Despesas". Null hides it.
  final VoidCallback? onOpenExpenses;

  /// F-77: a Premium-trial row's "Ver o plano" — the host opens
  /// `/family/plan`. Null hides it.
  final VoidCallback? onOpenPlan;

  /// F-119: a locked door of the F-114 conveniences (the preview, the
  /// summary, "Aprovar os N pedidos") — the host opens the plan page with
  /// the door's token. Null: a locked door is not shown.
  final void Function(String gate)? onOpenPlanFor;

  static Key trialActionKey(int id) => Key('notif-trial-$id');

  /// F-101: an expired invitation's "Compartilhar de novo" — the host opens
  /// the Família page, where the card makes a new link. Null hides it.
  final VoidCallback? onOpenFamily;

  static Key familyActionKey(int id) => Key('notif-family-$id');

  /// F-112: a gentle nudge about an open invitation opens Família WITH the
  /// "Ajudar a entender o convite" sheet of that invitation. Null falls back
  /// to [onOpenFamily].
  final void Function(int invitationId, String? kind)? onOpenInviteHelp;

  /// F-81: an admin's direct change of one of my days — "Ver o dia" opens
  /// the calendar on that day's sheet. Null hides it.
  final ValueChanged<DateTime>? onOpenDay;

  /// F-81: the same about several days — "Ver o Histórico" opens Relatórios
  /// → Histórico; the row's id makes a second tap re-apply the tab. Null
  /// hides it.
  final ValueChanged<int>? onOpenAuditTrail;

  static Key adminChangeActionKey(int id) => Key('notif-admin-change-$id');

  /// U-65: an agenda row's "Ver o dia" — through [onOpenDay].
  /// U-74: a swap or revert outcome's row too, through the same door.
  static Key agendaActionKey(int id) => Key('notif-agenda-$id');

  /// U-74: a relato (or a reply to one) about a past day — "Ver o relato"
  /// opens that day with its relatos in view. Null falls back to
  /// [onOpenDay].
  final ValueChanged<DateTime>? onOpenDayAccounts;

  static Key dayAccountActionKey(int id) => Key('notif-day-account-$id');

  /// U-74: someone joined or came back — "Ver o perfil" opens that member's
  /// profile; null id (a row from before U-74) is Família. Null hides it.
  final ValueChanged<int?>? onOpenMember;

  /// U-74: the reader's own admin bit changed — "Ver meu perfil". Null
  /// hides it.
  final VoidCallback? onOpenOwnProfile;

  static Key profileActionKey(int id) => Key('notif-profile-$id');

  /// U-65: the Conversa's rows left "Todas"; while it has unread texts, one
  /// line at the top says how many and opens it. Null (no Conversa here)
  /// hides the line.
  final VoidCallback? onOpenChat;

  static const Key chatPointerKey = Key('notif-chat-pointer');

  /// F-122: the "Agora não" of the handoff reminder's offer, shared with the
  /// calendar's strip. Null (an old host) keeps no memory of it.
  final HandoffOfferPrefs? handoffOfferPrefs;

  /// F-115: the "Ver no calendário como fica" door of a tab.
  static Key previewEntryKey(String from) => Key('notif-preview-$from');

  /// F-118: "Aprovar os N pedidos", on top of "Para você".
  static const Key approveAllKey = Key('notif-approve-all');

  /// The notification types whose row opens Despesas.
  static const Set<String> expenseTypes = {
    'expense_changed',
    'settlement_requested',
    'settlement_answered',
    'settlement_reminder',
  };

  static Key expenseActionKey(int id) => Key('notif-expense-$id');

  /// F-35: inside Comunicação — no Scaffold of its own (the host's app bar
  /// and tabs sit above), and the three lists become chips (no tabs inside
  /// tabs). Off, the screen is exactly what it was.
  final bool embedded;

  /// F-73 — the list shows, for the first time, an approval the other side
  /// gave to one of MY swap requests (`ReviewPromptRules.isTrigger`). `main`
  /// hands it to the review prompt, which owns every floor.
  final VoidCallback? onApprovalSeen;

  const NotificationsScreen(
      {super.key,
      required this.dataSource,
      required this.badge,
      this.connectivity,
      this.push,
      this.installFacts,
      this.handoffOfferPrefs,
      this.analytics,
      this.onPlanFrom,
      this.onOpenPreview,
      this.pendingSummary,
      this.onOpenExpenses,
      this.onOpenPlan,
      this.onOpenPlanFor,
      this.onOpenFamily,
      this.onOpenInviteHelp,
      this.onOpenDay,
      this.onOpenDayAccounts,
      this.onOpenMember,
      this.onOpenOwnProfile,
      this.onOpenAuditTrail,
      this.onOpenChat,
      this.embedded = false,
      this.onApprovalSeen,
      this.landing,
      this.landingNonce});

  /// U-43 — the three shapes of the push control, so a test finds each without
  /// a localized finder: the app-bar icon (on), the sheet's way out, and the
  /// line after the list (blocked / unsupported).
  static const pushStatusKey = Key('push-status');
  static const pushDisableKey = Key('push-disable');

  /// F-122: the push sheet's way to the handoff reminder.
  static const pushHandoffKey = Key('push-handoff-reminder');
  static const pushFooterKey = Key('push-footer');

  /// U-54: the iPhone-in-Safari step, above the list.
  static const pushInstallKey = Key('push-install');

  /// F-134: the push sheet's way into the categories and the quiet hours.
  static const pushPrefsKey = Key('push-prefs');

  /// F-70: the plan-end row's action, per notification.
  static Key planActionKey(Object notificationId) =>
      ValueKey('plan-end-action-$notificationId');

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

enum _Tab { incoming, sent, history }

/// What the push-ON sheet was asked for.
enum _PushSheetAnswer { disable, handoffReminder, preferences }

/// Mirror of `GetNotifIcon` — a vector icon per type since U-31, one family
/// of outlined Material glyphs so the rail reads as one voice.
IconData notifIcon(String type) => switch (type) {
      'swap_requested' => Icons.swap_horiz,
      'swap_sent' || 'revert_sent' => Icons.outbox_outlined,
      'swap_approved' ||
      'swap_approved_self' ||
      'revert_approved' ||
      'revert_approved_self' =>
        Icons.check_circle_outline,
      'swap_rejected' || 'revert_rejected' => Icons.highlight_off,
      'swap_cancelled' || 'revert_cancelled' => Icons.block,
      'swap_reverted' || 'revert_requested' => Icons.undo,
      'auto_reminder' => Icons.alarm,
      'auto_approved' => Icons.smart_toy_outlined,
      'swap_family_info' => Icons.groups_outlined,
      'email_cap_80' => Icons.warning_amber_rounded,
      'email_cap_last' || 'email_cap_reached' => Icons.mail_outline,
      'billing' => Icons.credit_card,
      'plan_ending' => Icons.event_note_outlined,
      'premium_trial' => Icons.workspace_premium_outlined,
      'referral_reward' => Icons.card_giftcard_outlined,
      'day_admin_change' => Icons.edit_calendar_outlined,
      'handoff_reminder' => Icons.alarm,
      _ => Icons.notifications_none,
    };

class _NotificationsScreenState extends State<NotificationsScreen> {
  _Tab _tab = _Tab.incoming;
  bool _loading = true;
  String? _loadError;
  List<Member> _allProfiles = const [];
  Member? _ownProfile;
  List<SwapRequest> _incoming = const [];

  /// F-52: the avisos about TODAY that are still open, are somebody else's and
  /// ASK for something. They sit in "Para você" because that is the tab a push
  /// of a PICKUP or KEEP opens — `PushRouting.landingFor` sends those two
  /// kinds here and every other one to "Todas". A notice that asks something,
  /// arrives on this phone and is not listed here is exactly the empty-tab
  /// defect that rule exists to prevent.
  List<DayNotice> _openNotices = const [];
  List<SwapRequest> _sent = const [];

  /// F-119: the family's entitlement for the F-114 conveniences — null while
  /// unknown (not read, failed, no row), which keeps the doors OPEN: the
  /// batch approval is the server's to refuse.
  bool? _swapToolsPremium;

  /// F-119: `swap_tools.premium_only`, the seeded default until read.
  bool _swapToolsPremiumOnly = true;

  bool get _swapToolsLocked => SwapToolsRules.locked(
      premiumOnly: _swapToolsPremiumOnly, isPremium: _swapToolsPremium);

  /// F-119: a locked door was tapped — the funnel's click (F-79), then the
  /// plan page with the door's token (U-35).
  void _openPlanFor(String gate) {
    widget.analytics?.trackEvent(AnalyticsEvents.premiumGateClick,
        props: {'gate': gate});
    widget.onOpenPlanFor?.call(gate);
  }
  List<AppNotification> _history = const [];

  @override
  void initState() {
    super.initState();
    _applyLanding();
    widget.push?.addListener(_onPushChanged);
    _trackNudgeView();
    _init();
  }

  @override
  void didUpdateWidget(NotificationsScreen old) {
    super.didUpdateWidget(old);
    if (widget.landingNonce != old.landingNonce) _applyLanding();
    if (widget.push != old.push) {
      old.push?.removeListener(_onPushChanged);
      widget.push?.addListener(_onPushChanged);
    }
  }

  @override
  void dispose() {
    widget.push?.removeListener(_onPushChanged);
    super.dispose();
  }

  /// U-43: WHERE the push control sits now depends on its state, so a state
  /// that settles after this screen mounted (the service is still reading the
  /// permission) has to move it — not wait for the next unrelated rebuild.
  void _onPushChanged() {
    if (!mounted) return;
    setState(() {});
    _trackNudgeView();
  }

  /// U-54 — the next step toward push for THIS device, and only for the
  /// member holding it: nothing here is ever shown about another member.
  PushNudgeStep get _nudge =>
      PushNudgeRules.step(state: _pushState, facts: widget.installFacts);

  PushNudgePlatform get _platform =>
      PushNudgeRules.platform(widget.installFacts);

  /// One impression per app session (T-76), fired where the answer is KNOWN,
  /// never from `build`. The two "unsupported" steps are left out on purpose:
  /// `unsupported` is also the service's state BEFORE it settles, so counting
  /// them would count a phone that is about to say `off`. Every step counted
  /// here is one the service only reaches by settling — or, on an iPhone
  /// tab, one that cannot change.
  void _trackNudgeView() {
    final analytics = widget.analytics;
    final step = _nudge;
    if (analytics == null) return;
    if (step == PushNudgeStep.none ||
        step == PushNudgeStep.unsupportedHere ||
        step == PushNudgeStep.unsupportedBrowser) {
      return;
    }
    unawaited(analytics.trackEventOnce(AnalyticsEvents.pushNudgeView,
        props: analyticsFunnelProps(
            channel: analytics.channel, platform: _platform, step: step)));
  }

  void _trackNudgeClick(PushNudgeStep step) {
    final analytics = widget.analytics;
    if (analytics == null) return;
    unawaited(analytics.trackEvent(AnalyticsEvents.pushNudgeClick,
        props: analyticsFunnelProps(
            channel: analytics.channel, platform: _platform, step: step)));
  }

  /// F-09 — a tapped notification chooses the tab.
  ///
  /// Without this the tap lands on "Para você", which lists OPEN requests, and
  /// a notice saying a swap was APPROVED is about a request that is now closed
  /// — so the person taps the notification and arrives at "nada pendente para
  /// você", which reads as the app having lost what it just told them.
  void _applyLanding() {
    final landing = widget.landing;
    if (landing == null) return;
    _tab = switch (landing) {
      NotificationLanding.incoming => _Tab.incoming,
      NotificationLanding.history => _Tab.history,
      NotificationLanding.chat => _Tab.history,
      NotificationLanding.plan => _Tab.history,
      NotificationLanding.planFirst => _Tab.history,
      NotificationLanding.day => _Tab.history,
      NotificationLanding.auditTrail => _Tab.history,
      NotificationLanding.family => _Tab.history,
      NotificationLanding.expenses => _Tab.history,
      NotificationLanding.member => _Tab.history,
      NotificationLanding.ownProfile => _Tab.history,
    };
  }

  Future<void> _init() async {
    await _loadAll();
    // F-73: read BEFORE the marks below — "the first time" is an unread row.
    final me = _ownProfile;
    if (me != null &&
        widget.onApprovalSeen != null &&
        _history.any((n) => ReviewPromptRules.isTrigger(
            type: n.type,
            addressedToMe: n.recipientProfileId == me.id,
            isRead: n.isRead))) {
      widget.onApprovalSeen!();
    }
    // Web parity (OnInitializedAsync): refresh the badge, then mark
    // everything read — best-effort, never blocks the page.
    await widget.badge.refresh();
    try {
      final me = _ownProfile;
      if (me != null) {
        await widget.dataSource.markAllNotificationsRead(me.id);
      }
    } catch (_) {/* best-effort */}
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      // T-114: two waves instead of six steps. The roster and the reader's
      // profile go together; everything else needs only the profile id and
      // goes together after it. Same failures as before: the avisos are
      // best-effort, any other read takes the page to its error state.
      final profilesF = widget.dataSource.fetchMembers();
      final meF = widget.dataSource.fetchOwnProfile();
      // F-119: best-effort, like the avisos — a failed read leaves the
      // Premium doors open, never the page shut.
      final familyF = widget.dataSource
          .fetchOwnFamily()
          .then<Family?>((f) => f, onError: (Object _) => null);
      final settingsF = widget.dataSource.fetchPublicSettings().then(
          (v) => v,
          onError: (Object _) => const <String, String>{});
      await Future.wait<Object?>([profilesF, meF]);
      final profiles = await profilesF;
      final me = await meF;
      var incoming = <SwapRequest>[];
      var sent = <SwapRequest>[];
      var notices = <DayNotice>[];
      var history = <AppNotification>[];
      if (me != null) {
        final incomingF = widget.dataSource.fetchPendingForMe(me.id);
        final sentF = widget.dataSource.fetchSentRequests(me.id);
        // Best-effort: the notifications page must not fail to open because
        // an aviso could not be counted.
        final noticesF = widget.dataSource
            .fetchDayNotices(FamilyTime.now())
            .then<List<DayNotice>>(
                (all) => [
                      for (final n in all)
                        if (n.isOpen &&
                            n.senderProfileId != me.id &&
                            NoticeRequest.fromWire(n.request) != null &&
                            NoticeRequest.fromWire(n.request) !=
                                NoticeRequest.info)
                          n
                    ],
                onError: (Object _) => <DayNotice>[]);
        final historyF = widget.dataSource.fetchNotifications(me.id);
        await Future.wait<Object?>([incomingF, sentF, noticesF, historyF]);
        incoming = await incomingF;
        sent = await sentF;
        notices = await noticesF;
        history = await historyF;
      }
      final family = await familyF;
      final settings = await settingsF;
      if (!mounted) return;
      setState(() {
        _swapToolsPremium = family == null
            ? null
            : Family.isPremiumFamily(family, DateTime.now().toUtc());
        // An empty answer is a failed read (RLS without a session): the
        // last good value, or the seed, stays.
        if (settings.isNotEmpty) {
          _swapToolsPremiumOnly = PublicSettings(settings).swapToolsPremiumOnly;
        }
        _allProfiles = profiles;
        _ownProfile = me;
        _incoming = incoming;
        _openNotices = notices;
        _sent = sent;
        // U-65: the Conversa's rows are not "Todas"'s (the read already
        // leaves them out; this holds for any source).
        _history = [
          for (final n in history)
            if (!PushRouting.chatTypes.contains(n.type)) n
        ];
        _loading = false;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      final l = AppL10n.of(context).l;
      setState(() {
        _loading = false;
        _loadError = isSessionExpired(e.toString())
            ? sessionExpiredMessage(l)
            : l[KApp.errNotificationsLoad];
      });
    }
  }

  String? _nameOf(int? id) {
    for (final p in _allProfiles) {
      if (p.id == id) return p.fullName;
    }
    return null;
  }

  /// The one way to act on a request from this screen (U-42). The sheet does
  /// the work and reports the outcome; this screen reloads, refreshes the bell
  /// and shows the SAME toast the calendar shows for the same outcome.
  Future<void> _openRequest(SwapRequest req) async {
    _trackListOpen(req.isRevertPending ? 'revert_request' : 'swap_request');
    final outcome = await showFrozenDaySheet(
      context: context,
      request: req,
      allProfiles: _allProfiles,
      ownProfileId: _ownProfile?.id,
      dataSource: widget.dataSource,
      offline: widget.connectivity?.offline ?? false,
    );
    if (outcome == null || !mounted) return;
    await _loadAll();
    await widget.badge.refresh();
    if (mounted) {
      showAppSnack(
          context, AppL10n.of(context).l[frozenOutcomeToastKey(outcome)]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final body = _body(l);
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(
          title: Text(l[K.notifPageTitle]),
          actions: [
            // U-43: with push ON the control is this icon, not a card — the
            // first fold belongs to the list.
            if (_pushState == PushState.on)
              IconButton(
                key: NotificationsScreen.pushStatusKey,
                icon: const Icon(Icons.notifications_active_outlined),
                tooltip: l[KApp.pushStatusOnTooltip],
                onPressed: () => _openPushSheet(l),
              ),
            const AppAccountButton(),
          ]),
      body: body,
    );
  }

  Widget _body(Localization l) {
    return Column(
        children: [
          if (widget.embedded) _chipsRow(l) else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: AppSegmented<_Tab>(
              options: [
                (
                  value: _Tab.incoming,
                  // F-52: an aviso waiting on an answer counts here too — the
                  // number on the tab is "things asking something of you", and
                  // leaving it out would put a row in a tab that claims to be
                  // empty.
                  label: _incoming.isEmpty && _openNotices.isEmpty
                      ? l[K.notifTabIncoming]
                      : '${l[K.notifTabIncoming]} '
                          '(${_incoming.length + _openNotices.length})'
                ),
                (value: _Tab.sent, label: l[K.notifTabSent]),
                (value: _Tab.history, label: l[K.notifTabHistory]),
              ],
              selected: _tab,
              onChanged: (v) => setState(() => _tab = v),
            ),
          ),
          if (_nudge == PushNudgeStep.enable) _pushCard(l),
          if (_nudge == PushNudgeStep.install) _installCard(l),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                await _loadAll();
                await widget.badge.refresh();
              },
              child: _loading
                  ? AppSkeletonList(rows: 3, semanticsLabel: l[K.famLoading])
                  // U-29: same recovery shape as the calendar and the reports
                  // tabs — a danger banner plus a visible retry.
                  : _loadError != null
                      ? ListView(children: [
                          Padding(
                            padding: const EdgeInsets.all(Spacing.lg),
                            child: Column(children: [
                              AppBanner(
                                  tone: context.tokens.danger,
                                  icon: Icons.error_outline,
                                  message: _loadError!),
                              const SizedBox(height: Spacing.sm),
                              OutlinedButton(
                                  onPressed: _loadAll,
                                  child: Text(l[K.layoutErrorReload])),
                            ]),
                          ),
                          ..._pushFooter(l),
                        ])
                      : switch (_tab) {
                          _Tab.incoming => _incomingTab(l),
                          _Tab.sent => _sentTab(l),
                          _Tab.history => _historyTab(l),
                        },
            ),
          ),
        ],
      );
  }

  /// F-35: the three lists as chips, with the push control's icon at the end
  /// of the row (the host's app bar carries no screen actions).
  Widget _chipsRow(Localization l) {
    final incomingCount = _incoming.length + _openNotices.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.xs,
              children: [
                for (final (tab, label) in [
                  (
                    _Tab.incoming,
                    incomingCount == 0
                        ? l[K.notifTabIncoming]
                        : '${l[K.notifTabIncoming]} ($incomingCount)'
                  ),
                  (_Tab.sent, l[K.notifTabSent]),
                  (_Tab.history, l[K.notifTabHistory]),
                ])
                  ChoiceChip(
                    key: ValueKey('notif-chip-${tab.name}'),
                    label: Text(label),
                    selected: _tab == tab,
                    onSelected: (_) => setState(() => _tab = tab),
                  ),
              ],
            ),
          ),
          if (_pushState == PushState.on)
            IconButton(
              key: NotificationsScreen.pushStatusKey,
              icon: const Icon(Icons.notifications_active_outlined),
              tooltip: l[KApp.pushStatusOnTooltip],
              onPressed: () => _openPushSheet(l),
            ),
        ],
      ),
    );
  }

  /// F-09 — the push control, and the reason it lives on THIS screen.
  ///
  /// The permission dialog is a one-shot resource on Android 13+: it appears
  /// once per install and a refusal is only undone in Settings. Asking on app
  /// load spends it on someone who has no idea yet what the product does. Here,
  /// the person is looking at the list of things they would have been told
  /// about — the one moment where "get these on your phone" answers a question
  /// they already have.
  ///
  /// U-43 — the control keeps this home and changes SHAPE with its state. Only
  /// OFF is a card above the list: it is a nudge, and it sits over exactly the
  /// list it promises. ON is an icon in the app bar ([_openPushSheet]); blocked
  /// and unsupported are a quiet line after the list ([_pushFooter]). Before,
  /// all four were this card, on every visit — a settings row holding the first
  /// fold of a screen whose purpose is the list.
  ///
  /// Every state still renders something. A blocked permission and a browser
  /// both look identical to a control that hides itself: alerts that never
  /// come, and no explanation anywhere.
  PushState get _pushState => widget.push?.state ?? PushState.unsupported;

  Widget _pushCard(Localization l) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, Spacing.sm),
      child: AppCard(
        title: l[KApp.pushTitle],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l[KApp.pushHintOff],
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: Spacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                  onPressed: () => _setPush(l, on: true),
                  child: Text(l[KApp.pushEnable])),
            ),
          ],
        ),
      ),
    );
  }

  /// U-54 — Safari on an iPhone or iPad, still in a tab. It has a button, so
  /// it sits where the U-43 card sits: over the list it promises. It opens the
  /// U-51 sheet, whatever became of the shell strip.
  ///
  /// The sentence states Apple's CONDITION, never that our delivery works on
  /// an iPhone — T-75 measures that on a real device (owner, 21/09/2026).
  Widget _installCard(Localization l) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, Spacing.sm),
      child: AppBanner(
        key: NotificationsScreen.pushInstallKey,
        tone: context.tokens.info,
        icon: Icons.add_to_home_screen,
        message: l[KApp.pushHintInstallIos],
        actionLabel: l[KApp.pushInstallHow],
        onAction: () {
          _trackNudgeClick(PushNudgeStep.install);
          showInstallHintSheet(context);
        },
      ),
    );
  }

  /// U-43 — push is ON: the state and the way out, two taps from any tab.
  Future<void> _openPushSheet(Localization l) async {
    final answer = await showAppSheet<_PushSheetAnswer>(
      context: context,
      builder: (sheetContext) => AppSheetFrame(
        title: l[KApp.pushTitle],
        onClose: () => Navigator.of(sheetContext).pop(),
        closeLabel: l[K.commonClose],
        extraAction: OutlinedButton.icon(
          key: NotificationsScreen.pushDisableKey,
          onPressed: () =>
              Navigator.of(sheetContext).pop(_PushSheetAnswer.disable),
          icon: const Icon(Icons.notifications_off_outlined),
          label: Text(l[KApp.pushDisable]),
        ),
        children: [
          Text(l[KApp.pushHintOn]),
          // F-122: a viewer is never one of the two ends of a handoff.
          if (_ownProfile?.isViewer == false) ...[
            const SizedBox(height: Spacing.sm),
            ListTile(
              key: NotificationsScreen.pushHandoffKey,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.alarm),
              title: Text(l[KApp.handoffReminderTitle]),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(sheetContext)
                  .pop(_PushSheetAnswer.handoffReminder),
            ),
          ],
          ListTile(
            key: NotificationsScreen.pushPrefsKey,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.tune),
            title: Text(l[KApp.pushPrefsTitle]),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                Navigator.of(sheetContext).pop(_PushSheetAnswer.preferences),
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (answer) {
      case _PushSheetAnswer.disable:
        await _setPush(l, on: false);
      case _PushSheetAnswer.handoffReminder:
        await _editHandoffReminder(l);
      case _PushSheetAnswer.preferences:
        await showPushPrefsSheet(
          context: context,
          dataSource: widget.dataSource,
          isViewer: _ownProfile?.isViewer == true,
          analytics: widget.analytics,
        );
      case null:
    }
  }

  Future<void> _editHandoffReminder(Localization l) async {
    final HandoffMoment? current;
    try {
      current = await widget.dataSource.fetchHandoffMoment();
    } catch (_) {
      if (!mounted) return;
      showAppSnack(context, l[K.errSaveFailed], type: AppSnackType.error);
      return;
    }
    if (!mounted) return;
    await showHandoffReminderSheet(
      context: context,
      dataSource: widget.dataSource,
      current: current,
      analytics: widget.analytics,
    );
  }

  /// F-122 (owner, 16/12/2026): the reminder is off by default and OFFERED the
  /// moment this phone can ring — to somebody who has a handoff ahead, on
  /// U-54's rhythm. Best-effort: an unanswered read offers nothing, and the
  /// strip under the Hoje card asks later.
  Future<void> _offerHandoffReminder() async {
    final me = _ownProfile;
    if (me == null || me.isViewer) return;
    final prefs = widget.handoffOfferPrefs;
    if (prefs != null &&
        InstallHintRules.isQuiet(prefs.read(), DateTime.now())) {
      return;
    }
    final today = dateOnly(FamilyTime.now());
    try {
      final (moment, rows) = await (
        widget.dataSource.fetchHandoffMoment(),
        widget.dataSource.fetchUpcoming(
            DateTime(today.year, today.month, today.day - 1),
            HandoffReminderRules.offerWindowDays + 1),
      ).wait;
      if (moment != null ||
          !HandoffReminderRules.hasOwnHandoff(
              me: me.id, days: handoffReminderDays(rows), today: today)) {
        return;
      }
    } catch (_) {
      return;
    }
    if (!mounted) return;
    final choice = await showHandoffReminderSheet(
      context: context,
      dataSource: widget.dataSource,
      current: null,
      offer: true,
      analytics: widget.analytics,
    );
    if (choice == null) {
      await prefs?.dismiss(DateTime.now());
      handoffReminderSignal.tell(null);
    }
  }

  /// U-43 — blocked / unsupported: the explanation, as the LAST item of
  /// whatever the tab shows (the empty state and the load error included).
  ///
  /// No button on purpose: the OS will not show the dialog again, so a button
  /// here would do nothing when pressed — the failure that makes an app look
  /// broken while it behaves exactly as designed.
  ///
  /// U-54: the line now says WHERE to go on this device — the Android
  /// Settings path, the iPhone's Ajustes path or the site permission beside
  /// the address — each read from the vendor's own guide (see the catalog).
  List<Widget> _pushFooter(Localization l) {
    final hint = switch (_nudge) {
      PushNudgeStep.needsSafari => l[KApp.pushHintNeedsSafari],
      PushNudgeStep.reallowApp => l[KApp.pushHintReallowApp],
      PushNudgeStep.reallowIos => l[KApp.pushHintReallowIos],
      PushNudgeStep.reallowBrowser => l[KApp.pushHintReallowBrowser],
      PushNudgeStep.unsupportedHere => l[KApp.pushHintUnsupportedHere],
      PushNudgeStep.unsupportedBrowser => l[KApp.pushHintUnsupported],
      PushNudgeStep.none ||
      PushNudgeStep.enable ||
      PushNudgeStep.install =>
        null,
    };
    if (hint == null) return const [];
    final muted = context.tokens.textMuted;
    return [
      Padding(
        key: NotificationsScreen.pushFooterKey,
        padding: const EdgeInsets.fromLTRB(
            Spacing.md, Spacing.sm, Spacing.md, Spacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
                child: Icon(Icons.notifications_off_outlined,
                    size: 18, color: muted)),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(hint,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: muted)),
            ),
          ],
        ),
      ),
    ];
  }

  Future<void> _setPush(Localization l, {required bool on}) async {
    final push = widget.push;
    if (push == null) return;

    if (on) {
      _trackNudgeClick(PushNudgeStep.enable);
      final result = await push.enable();
      final analytics = widget.analytics;
      if (analytics != null) {
        unawaited(analytics.trackEvent(AnalyticsEvents.pushEnableResult,
            props: analyticsFunnelProps(
                channel: analytics.channel,
                platform: _platform,
                outcome: PushNudgeRules.enableOutcome(result))));
      }
      if (!mounted) return;
      setState(() {});
      // The message reads off the RESULTING state, never off the fact that a
      // button was pressed: a dialog the person dismissed leaves the state
      // exactly where it was, and "alerts are on" would be a lie they discover
      // the next time a swap goes unanswered.
      showAppSnack(context,
          result == PushState.on ? l[KApp.pushToastOn] : l[KApp.pushErrEnable],
          type: result == PushState.on
              ? AppSnackType.success
              : AppSnackType.error);
      if (result == PushState.on) await _offerHandoffReminder();
      return;
    }

    await push.disable();
    if (!mounted) return;
    setState(() {});
    showAppSnack(context, l[KApp.pushToastOff]);
  }

  // Still a ListView: the empty tab has to stay pull-to-refreshable, which is
  // the one thing the shared component cannot know about.
  Widget _empty(IconData icon, String textKey, Localization l) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: Spacing.md),
          AppEmptyState(icon: icon, title: l[textKey]),
          ..._pushFooter(l),
        ],
      );

  /// U-28 — a row's first line: the day on the left, its state pills on the
  /// right, and a SECOND LINE for the pills when they do not fit.
  ///
  /// It was a `Row` with the date in an `Expanded` beside a `Wrap` of up to
  /// three badges. `Row` lays the inflexible child out first, so the badges took
  /// the width they wanted and the `Expanded` got what was left — around ten
  /// pixels, which the date then filled ONE CHARACTER PER LINE while the badges
  /// still reported `RIGHT OVERFLOWED BY 85 PIXELS`. A `Wrap` cannot do that to
  /// itself: what does not fit moves down.
  Widget _rowHeader(String title, List<Widget> badges) => Wrap(
        spacing: Spacing.sm,
        runSpacing: Spacing.xs,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.event_outlined,
                  size: 18, color: context.tokens.textMuted),
              const SizedBox(width: Spacing.xs),
              Text(title, style: Theme.of(context).textTheme.titleSmall),
            ],
          ),
          Wrap(spacing: Spacing.xs, runSpacing: Spacing.xs, children: badges),
        ],
      );

  Widget _statusBadge(String text, {ToneColors? tone, String? semantics}) =>
      AppBadge(
        text: text,
        tone: tone ?? context.tokens.neutral,
        semantics: semantics,
      );

  /// F-20 urgency as a pill. The banner it replaces took a full line per card;
  /// on a row the state is a badge beside the date, and the sheet still says
  /// the whole sentence.
  Widget _tagBadge(SwapPriorityTag tag, Localization l,
          {bool dayStarted = false}) =>
      _statusBadge(
        // U-63: a day with no handoff time "started" — it is not late.
        l[tag == SwapPriorityTag.overdue
            ? (dayStarted
                ? KApp.notifTagDayStartedShort
                : K.notifTagOverdueShort)
            : K.notifTagUrgentShort],
        tone: tag == SwapPriorityTag.overdue
            ? context.tokens.danger
            : context.tokens.warning,
      );

  /// One request, one compact row (U-42): the date and its pills, one line of
  /// facts, and a chevron when tapping it leads somewhere. [onTap] null is a
  /// resolved request in "Enviadas" — there is nothing left to do on it, so it
  /// is read-only here rather than opening a sheet whose only content would be
  /// an action the database is about to refuse.
  ///
  /// The key names the request so the E2E lane can find THIS row without
  /// depending on how the date or a name is rendered.
  Widget _requestRow({
    required SwapRequest req,
    required String title,
    required List<Widget> badges,
    required List<String> lines,
    required VoidCallback? onTap,
    List<Widget> actions = const [],
  }) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm + Spacing.xs, vertical: Spacing.sm - 2),
      child: AppCard(
        key: ValueKey('swap-request-${req.id}'),
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
            horizontal: Spacing.md, vertical: Spacing.sm + Spacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _rowHeader(title, badges),
                  const SizedBox(height: Spacing.xs),
                  for (final line in lines)
                    Text(line, style: theme.bodySmall),
                  // U-60: the answer on the row itself. The card then has no
                  // tap of its own (U-47: no button inside a tappable tile).
                  if (actions.isNotEmpty) ...[
                    const SizedBox(height: Spacing.sm),
                    Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.xs,
                      children: actions,
                    ),
                  ],
                ],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: Spacing.xs),
              Icon(Icons.chevron_right,
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ],
          ],
        ),
      ),
    );
  }

  // ── "Para você" ────────────────────────────────────────────────────────────

  Widget _incomingTab(Localization l) {
    if (_incoming.isEmpty && _openNotices.isEmpty) {
      return _empty(Icons.task_alt, K.notifEmptyIncoming, l);
    }
    final now = FamilyTime.now();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        // F-52 first, and not by accident: an aviso is about RIGHT NOW, and a
        // swap request has 48 h. Sorting by urgency here means sorting by
        // what the reader can still do something about.
        if (_incoming.isNotEmpty)
          ?_previewEntry(PendingPreviewRules.fromIncoming, l),
        ?_approveAllEntry(l),
        for (final notice in _openNotices) _noticeRow(notice, l),
        for (final req in _incoming) _incomingRow(req, now, l),
        const SizedBox(height: 12),
        ..._pushFooter(l),
      ],
    );
  }

  /// F-52 — an open aviso, in the tab its push opens. The sentence is the one
  /// `noticeSentence` composes, the same the card's strip and the notification
  /// show; a second copy of it here is how "30 min" on one screen and "sem
  /// previsão" on another both end up well-formed and disagreeing.
  Widget _noticeRow(DayNotice notice, Localization l) {
    final reason = NoticeReason.fromWire(notice.reason);
    final request = NoticeRequest.fromWire(notice.request);
    if (reason == null || request == null) return const SizedBox.shrink();
    final theme = Theme.of(context).textTheme;
    final sentence = noticeSentence(
      l: l,
      senderName: _nameOf(notice.senderProfileId) ??
          l[K.notifRenderFbOtherCap],
      reason: reason,
      etaMinutes: notice.etaMinutes,
      request: request,
      note: notice.note,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm + Spacing.xs, vertical: Spacing.sm - 2),
      child: AppCard(
        key: ValueKey('day-notice-${notice.id}'),
        // F-50: a Visualizador reads the aviso and answers nothing.
        onTap: _ownProfile?.isViewer == true
            ? null
            : () => _answerNotice(notice, sentence),
        padding: const EdgeInsets.symmetric(
            horizontal: Spacing.md, vertical: Spacing.sm + Spacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _rowHeader(l[K.notifRenderTitleDayNotice], [
                    _statusBadge(l[KApp.noticeAnswerTitle],
                        tone: context.tokens.warning),
                  ]),
                  const SizedBox(height: Spacing.xs),
                  Text(sentence, style: theme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: Spacing.xs),
            Icon(Icons.chevron_right,
                color: Theme.of(context).colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  /// T-78: a row of *Para você* opened — the push twin fires in main.dart.
  void _trackListOpen(String type) => unawaited(widget.analytics?.trackEvent(
          AnalyticsEvents.notificationOpen,
          props: {'source': 'list', 'type': type}) ??
      Future<void>.value());

  Future<void> _answerNotice(DayNotice notice, String sentence) async {
    _trackListOpen('day_notice');
    final outcome = await showAnswerNoticeSheet(
      context: context,
      dataSource: widget.dataSource,
      notice: notice,
      sentence: sentence,
    );
    if (outcome == null || !mounted) return;
    await _loadAll();
    if (!mounted) return;
    showAppSnack(
        context,
        AppL10n.of(context).l[outcome == NoticeOutcome.keeping
            ? KApp.noticeAnsweredKeeping
            : KApp.noticeAnsweredHelping]);
  }

  String _firstNameOf(int? id) =>
      (_nameOf(id) ?? '').trim().split(' ').first;

  /// U-60: the answer straight from the row, through the S-25 RPCs the
  /// frozen-day sheet calls. The sheet stays one tap away ("Detalhes") for a
  /// note or a reason.
  Future<void> _answerInline(SwapRequest req, {required bool approve}) async {
    if (_answering != null) return;
    final l = AppL10n.of(context).l;
    setState(() => _answering = req.id);
    final revert = req.isRevertPending;
    try {
      if (approve) {
        await (revert
            ? widget.dataSource
                .approveRevert(req.id, allProfiles: _allProfiles)
            : widget.dataSource
                .approveSwap(req.id, allProfiles: _allProfiles));
      } else {
        await (revert
            ? widget.dataSource.rejectRevert(req.id, allProfiles: _allProfiles)
            : widget.dataSource.rejectSwap(req.id, allProfiles: _allProfiles));
      }
      if (!mounted) return;
      showAppSnack(
          context,
          l[frozenOutcomeToastKey(approve
              ? (revert
                  ? FrozenDayOutcome.revertConfirmed
                  : FrozenDayOutcome.approved)
              : (revert
                  ? FrozenDayOutcome.revertRejected
                  : FrozenDayOutcome.rejected))]);
    } catch (e) {
      if (!mounted) return;
      showAppSnack(
          context, translateSaveError(e.toString(), l[K.errSaveFailed], l));
    }
    if (mounted) setState(() => _answering = null);
    await _loadAll();
    await widget.badge.refresh();
  }

  /// U-60: the request being answered from its row — both buttons wait.
  int? _answering;

  /// F-118: "Aprovar os N pedidos" is reading or running — every answer
  /// button on the tab waits.
  bool _approvingAll = false;

  /// F-118: the door, on top of "Para você" — only with two or more open
  /// requests waiting for me, never for a viewer (F-50) or offline.
  Widget? _approveAllEntry(Localization l) {
    final me = _ownProfile;
    if (me == null || me.isViewer || (widget.connectivity?.offline ?? false)) {
      return null;
    }
    final requests = ApproveAllLauncher.requests(_incoming, me.id);
    if (requests == null) return null;
    final label = Text(l.format(KApp.approveAllAction, [requests.length]));
    // F-119: a free family sees the door, tonal, with the Premium mark; the
    // tap opens the plan page (the server refuses the batch all the same).
    final locked = _swapToolsLocked;
    if (locked && widget.onOpenPlanFor == null) return null;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
          start: Spacing.sm + Spacing.xs,
          end: Spacing.sm + Spacing.xs,
          top: Spacing.xs),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: locked
            ? FilledButton.tonalIcon(
                key: NotificationsScreen.approveAllKey,
                icon: const PremiumLeadingIcon(),
                label: label,
                onPressed: () =>
                    _openPlanFor(SwapToolsRules.approveAllGate),
              )
            : FilledButton.icon(
                key: NotificationsScreen.approveAllKey,
                icon: const Icon(Icons.done_all),
                label: label,
                onPressed: _approvingAll || _answering != null
                    ? null
                    : () => _approveAll(requests, me),
              ),
      ),
    );
  }

  Future<void> _approveAll(List<SwapRequest> requests, Member me) async {
    setState(() => _approvingAll = true);
    ApproveAllResult? result;
    try {
      result = await ApproveAllLauncher.open(
        context,
        dataSource: widget.dataSource,
        requests: requests,
        me: me,
        members: _allProfiles,
        analytics: widget.analytics,
      );
    } finally {
      if (mounted) setState(() => _approvingAll = false);
    }
    if (result == null || !mounted) return;
    final l = AppL10n.of(context).l;
    showAppSnack(context, ApproveAllRules.outcome(l, result),
        type: result.approved.isEmpty ? AppSnackType.info : AppSnackType.success);
    await _loadAll();
    await widget.badge.refresh();
  }

  Widget _incomingRow(SwapRequest req, DateTime now, Localization l) {
    final isRevert = req.isRevertPending;
    final tag = req.toView().priorityTag(now); // F-20: pending → clock
    final requester = _firstNameOf(req.requestingProfileId);
    final message = (req.requestMessage ?? '').trim();
    final canAnswer = _ownProfile?.isViewer != true &&
        !(widget.connectivity?.offline ?? false);
    final busy = _answering == req.id;
    return _requestRow(
      req: req,
      title: l.formatDate(req.scheduleDate),
      badges: [
        _statusBadge(
          l[isRevert ? K.notifRevertPendingBadge : K.notifPendingBadge],
          tone: isRevert ? context.tokens.accent : context.tokens.warning,
        ),
        if (tag != SwapPriorityTag.none)
          _tagBadge(tag, l,
              dayStarted: req.toView().dayStartedWithoutTime(now)),
      ],
      // U-60: a sentence, not "Solicitante: · Proposto:" to decode — who
      // asks, what for, and the weekday; then the message and the deadline.
      lines: [
        swapRequestSentence(
          l: l,
          requesterName: requester.isEmpty ? '—' : requester,
          date: req.scheduleDate,
          isRevert: isRevert,
          requesterIsProposed:
              req.proposedActualParentId == req.requestingProfileId,
        ),
        if (message.isNotEmpty)
          l.format(KApp.swapRowMessage, [requester, message]),
        // F-60: a request waiting on YOU says when it stops waiting.
        '${l[K.frozenAutoApproval]}: '
            '${l.formatFamilyDeadline(autoApprovalDeadline(req.scheduleDate, req.proposedHandoffTime))}',
      ],
      onTap: canAnswer ? null : () => _openRequest(req),
      actions: !canAnswer
          ? const []
          : [
              FilledButton(
                key: ValueKey('swap-request-approve-${req.id}'),
                onPressed: busy || _answering != null || _approvingAll
                    ? null
                    : () => _answerInline(req, approve: true),
                child: Text(l[K.frozenApprove]),
              ),
              OutlinedButton(
                key: ValueKey('swap-request-reject-${req.id}'),
                onPressed: busy || _answering != null || _approvingAll
                    ? null
                    : () => _answerInline(req, approve: false),
                child: Text(l[K.frozenRejectAction]),
              ),
              TextButton(
                key: ValueKey('swap-request-details-${req.id}'),
                onPressed: busy ? null : () => _openRequest(req),
                child: Text(l[KApp.swapRowDetails]),
              ),
            ],
    );
  }

  // ── "Enviadas" ─────────────────────────────────────────────────────────────

  Widget _sentTab(Localization l) {
    if (_sent.isEmpty) return _empty(Icons.outbox_outlined, K.notifEmptySent, l);
    final now = FamilyTime.now();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (_sent.any((r) =>
            r.status == 'pending' || r.status == 'revert_pending'))
          ?_previewEntry(PendingPreviewRules.fromSent, l),
        ..._summaryEntries(l),
        for (final req in _sent) _sentRow(req, now, l),
        const SizedBox(height: 12),
        ..._pushFooter(l),
      ],
    );
  }

  Widget _sentRow(SwapRequest req, DateTime now, Localization l) {
    final isPending = req.status == 'pending' || req.status == 'revert_pending';
    // F-20: pending → live tag; resolved → frozen at resolved_at.
    final tag = req.toView().priorityTag(now);
    final statusKey = swapStatusLabelKey(req.status);

    return _requestRow(
      req: req,
      title: l.formatDate(req.scheduleDate),
      badges: [
        // The state the request had AT RESOLUTION, kept forever (F-20).
        if (!isPending && tag != SwapPriorityTag.none)
          _statusBadge(
            l[tag == SwapPriorityTag.overdue
                ? K.notifTagOverdueShort
                : K.notifTagUrgentShort],
            tone: tag == SwapPriorityTag.overdue
                ? context.tokens.danger
                : context.tokens.warning,
            semantics: l[K.notifResolvedStateTitle],
          ),
        _statusBadge(statusKey == null ? req.status : l[statusKey]),
        if (isPending && tag != SwapPriorityTag.none)
          _tagBadge(tag, l,
              dayStarted: req.toView().dayStartedWithoutTime(now)),
        // F-24: resolved by the 48h server cron.
        if (req.isAutoResolved)
          _statusBadge(l[K.notifAutoBadge],
              tone: context.tokens.info,
              semantics: l[K.notifAutoBadgeTitle]),
      ],
      lines: [
        '${l[K.notifLabelTo]}: ${_nameOf(req.targetProfileId) ?? '—'} · '
            '${l[K.notifLabelProposed]}: '
            '${_nameOf(req.proposedActualParentId) ?? '—'}',
        // F-60: the same deadline the approver sees, so neither side has to
        // do arithmetic on a window that was never measured from here.
        if (isPending)
          '${l[K.frozenAutoApproval]}: '
              '${l.formatFamilyDeadline(autoApprovalDeadline(req.scheduleDate, req.proposedHandoffTime))}',
        // F-44 on a RESOLVED request: the sheet never opens for it again, so
        // the two messages live on the row — the sender's own and the
        // approver's note or rejection reason. A pending one shows them in
        // the sheet, where the cancel action is.
        if (!isPending) ...[
          if ((req.requestMessage ?? '').isNotEmpty)
            '${l[K.notifLabelYourMessage]}: ${req.requestMessage}',
          if ((req.approvalNote ?? '').isNotEmpty)
            '${l[K.notifLabelApproverMessage]}: ${req.approvalNote}',
          if ((req.rejectionReason ?? '').isNotEmpty)
            '${l[K.notifLabelApproverMessage]}: ${req.rejectionReason}',
        ],
      ],
      onTap: isPending ? () => _openRequest(req) : null,
    );
  }

  // ── "Todas" ────────────────────────────────────────────────────────────

  Widget _historyTab(Localization l) {
    return ListenableBuilder(
      listenable: widget.badge,
      builder: (context, _) {
        final pointer = _chatPointer(l);
        if (_history.isEmpty && pointer == null) {
          return _empty(Icons.notifications_none, K.notifEmptyHistory, l);
        }
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ?pointer,
            ..._historyRows(l),
          ],
        );
      },
    );
  }

  /// U-65 — "N mensagens novas na Conversa · Abrir a Conversa", the one line
  /// that replaced a row per text.
  Widget? _chatPointer(Localization l) {
    final open = widget.onOpenChat;
    final unread = widget.badge.chatUnread;
    if (open == null || !widget.badge.chatOn || unread <= 0) return null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          Spacing.md, Spacing.sm, Spacing.md, Spacing.xs),
      child: AppCard(
        child: Row(
          children: [
            Icon(Icons.forum_outlined, color: context.tokens.accent.solid),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                unread == 1
                    ? l[KApp.notifChatUnreadOne]
                    : l.format(KApp.notifChatUnreadMany, [unread]),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            TextButton(
              key: NotificationsScreen.chatPointerKey,
              onPressed: open,
              child: Text(l[KApp.notifOpenChat]),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _historyRows(Localization l) {
    if (_history.isEmpty) return const [];
    return [
      for (final notif in _history) _historyItem(notif, l),
      const SizedBox(height: 12),
      ..._pushFooter(l),
    ];
  }

  Widget _historyItem(AppNotification notif, Localization l) {
    final createdLocal = notif.createdAt == null
        ? null
        : DateTime.tryParse(notif.createdAt!)?.toLocal();
    // U-28: an entry on a rail, not a free-floating stack of three greys.
    //
    // Title, body and timestamp all had nearly the same weight and colour, and
    // nothing connected one entry to the next — the tab read as a wall of text
    // where the web reads as a sequence. [AppTimelineEntry] restores the rail
    // and gives the timestamp its own (quieter, right-aligned) place.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
      child: AppTimelineEntry(
        tone: notif.isRead ? context.tokens.neutral : context.tokens.accent,
        marker: notifIcon(notif.type),
        isLast: identical(notif, _history.last),
        // U-13: the row was written in the LANGUAGE OF WHOEVER ACTED, so the
        // stored sentence is only correct by accident. Rebuild from type +
        // params in THIS reader's language; rows written before the item carry
        // no params and render as stored.
        title: Text(
          NotificationRenderer.title(
              notif.type, notif.paramsJson, notif.title, l),
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight:
                  notif.isRead ? FontWeight.w600 : FontWeight.w700),
        ),
        body: Text(
          NotificationRenderer.message(
              notif.type, notif.paramsJson, notif.message, l),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        timestamp:
            createdLocal == null ? '' : l.formatDateTime(createdLocal),
        detail: _planAction(notif, l) ??
            _expenseAction(notif, l) ??
            _trialAction(notif, l) ??
            _familyAction(notif, l) ??
            _adminChangeAction(notif, l) ??
            _dayAction(notif, l) ??
            _profileAction(notif, l),
      ),
    );
  }

  /// F-34: an expense or settle-up row opens Despesas, where the balance and
  /// the "Recebi / Não recebi" answer live.
  Widget? _expenseAction(AppNotification notif, Localization l) {
    final open = widget.onOpenExpenses;
    if (open == null ||
        _ownProfile?.isViewer == true ||
        !NotificationsScreen.expenseTypes.contains(notif.type)) {
      return null;
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: NotificationsScreen.expenseActionKey(notif.id),
        icon: const Icon(Icons.receipt_long_outlined),
        label: Text(l[KApp.expenseOpen]),
        onPressed: open,
      ),
    );
  }

  /// F-101: an expired invitation's row opens the Família page, where the
  /// card's "Compartilhar de novo" makes a new link. The row only reaches the
  /// inviter.
  Widget? _familyAction(AppNotification notif, Localization l) {
    final open = widget.onOpenFamily;
    if (open == null || !PushRouting.familyTypes.contains(notif.type)) {
      return null;
    }
    // F-112: the nudge's kinds say what the row offers — the ready-made
    // messages of an open invitation, or the way to send one at all.
    final kind = notif.params?['kind'] as String?;
    final helpId = InviteHelpRules.helpInvitationId(
        notif.type, kind, notif.params?['invitation_id']);
    final openHelp = widget.onOpenInviteHelp;
    final isNudge = notif.type == InviteHelpRules.nudgeType;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: NotificationsScreen.familyActionKey(notif.id),
        icon: Icon(helpId != null
            ? Icons.forum_outlined
            : isNudge
                ? Icons.person_add_alt_1_outlined
                : Icons.share_outlined),
        label: Text(l[helpId != null
            ? KApp.notifInviteHelpAction
            : isNudge
                ? KApp.notifSendInviteAction
                : KApp.famShareAgain]),
        onPressed: () {
          _trackListOpen(notif.type);
          if (helpId != null && openHelp != null) {
            openHelp(helpId, kind);
          } else {
            open();
          }
        },
      ),
    );
  }

  /// F-77: a Premium-trial row opens the plan page, where the subscribe
  /// button is. Any member may see the page; the row only reaches admins.
  /// F-80 PR 3: a referral-reward row opens it too, where the new end shows.
  Widget? _trialAction(AppNotification notif, Localization l) {
    final open = widget.onOpenPlan;
    if (open == null ||
        !PushRouting.planTypes.contains(notif.type)) {
      return null;
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: NotificationsScreen.trialActionKey(notif.id),
        icon: const Icon(Icons.workspace_premium_outlined),
        label: Text(l[K.notifTrialAction]),
        onPressed: () {
          _trackListOpen(notif.type);
          open();
        },
      ),
    );
  }

  /// F-81: an admin changed one of my days directly. One day opens it; several
  /// open the Histórico, where the action reads as one entry. A row whose
  /// params the rule cannot read offers nothing and still renders.
  Widget? _adminChangeAction(AppNotification notif, Localization l) {
    final target = AdminChangeRules.targetOf(notif.type, notif.paramsJson);
    final day = AdminChangeRules.dayOf(notif.type, notif.paramsJson);
    final VoidCallback? onPressed = switch (target) {
      AdminChangeTarget.day when day != null && widget.onOpenDay != null =>
        () => widget.onOpenDay!(day),
      AdminChangeTarget.auditTrail when widget.onOpenAuditTrail != null =>
        () => widget.onOpenAuditTrail!(notif.id),
      _ => null,
    };
    if (onPressed == null) return null;
    final isDay = target == AdminChangeTarget.day;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: NotificationsScreen.adminChangeActionKey(notif.id),
        icon: Icon(isDay ? Icons.event_outlined : Icons.history),
        label: Text(l[isDay
            ? K.notifDayAdminChangeDayAction
            : K.notifDayAdminChangeTrailAction]),
        onPressed: () {
          _trackListOpen(notif.type);
          onPressed();
        },
      ),
    );
  }

  /// U-65: an agenda notice or reminder opens its day — the payload already
  /// carried the date; the row did not use it (T-103 audit).
  /// U-74: so does the outcome of a swap or a revert, and a relato or a reply
  /// to one — the latter with the day's relatos brought into view. A row
  /// whose params hold no real day (F-118's batch approval, an older row)
  /// offers nothing and still renders.
  Widget? _dayAction(AppNotification notif, Localization l) {
    final open = widget.onOpenDay;
    final day = PushRouting.dayOf(notif.type, notif.paramsJson);
    if (open == null || day == null) return null;
    final isAccount = PushRouting.dayAccountTypes.contains(notif.type);
    final openAccounts = widget.onOpenDayAccounts ?? open;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: isAccount
            ? NotificationsScreen.dayAccountActionKey(notif.id)
            : NotificationsScreen.agendaActionKey(notif.id),
        icon: Icon(isAccount ? Icons.notes_outlined : Icons.event_outlined),
        label: Text(
            l[isAccount ? KApp.dayAccountNotifSee : KApp.notifAgendaSeeDay]),
        onPressed: () {
          _trackListOpen(notif.type);
          isAccount ? openAccounts(day) : open(day);
        },
      ),
    );
  }

  /// U-74: a member who joined or came back opens their profile (Família
  /// when the row predates the id); the reader's own admin bit changing
  /// opens the reader's own profile.
  Widget? _profileAction(AppNotification notif, Localization l) {
    final VoidCallback? onPressed;
    final String label;
    if (PushRouting.memberTypes.contains(notif.type) &&
        widget.onOpenMember != null) {
      final id = PushRouting.memberIdOf(notif.type, notif.paramsJson);
      onPressed = () => widget.onOpenMember!(id);
      label = l[KApp.notifSeeMemberProfile];
    } else if (PushRouting.ownProfileTypes.contains(notif.type) &&
        widget.onOpenOwnProfile != null) {
      onPressed = widget.onOpenOwnProfile;
      label = l[KApp.notifSeeOwnProfile];
    } else {
      return null;
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: NotificationsScreen.profileActionKey(notif.id),
        icon: const Icon(Icons.person_outline),
        label: Text(label),
        onPressed: () {
          _trackListOpen(notif.type);
          onPressed!();
        },
      ),
    );
  }

  /// F-115: the door to the calendar's "como fica se aprovar" preview, on
  /// top of a list that holds open requests.
  Widget? _previewEntry(String from, Localization l) {
    final open = widget.onOpenPreview;
    if (open == null || _ownProfile?.isViewer == true) return null;
    // F-119: a free family sees the door with the Premium mark; the tap
    // opens the plan page.
    final locked = _swapToolsLocked;
    if (locked && widget.onOpenPlanFor == null) return null;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
          start: Spacing.sm, end: Spacing.sm, top: Spacing.xs),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: NotificationsScreen.previewEntryKey(from),
          icon: locked
              ? const PremiumLeadingIcon()
              : const Icon(Icons.preview_outlined),
          label: Text(l[KApp.previewSeeInCalendar]),
          onPressed: locked
              ? () => _openPlanFor(SwapToolsRules.previewGate)
              : () => open(from),
        ),
      ),
    );
  }

  /// F-117: "Enviar resumo para {nome}" — one per person my OPEN requests
  /// wait for, next to the preview's door. A viewer sends nothing (F-50).
  List<Widget> _summaryEntries(Localization l) {
    final actions = widget.pendingSummary;
    final me = _ownProfile;
    if (actions == null || me == null || me.isViewer) return const [];
    // F-119: a free family sees each door with the Premium mark.
    final locked = _swapToolsLocked;
    if (locked && widget.onOpenPlanFor == null) return const [];
    return [
      for (final e in PendingSummaryLauncher.entries(_sent, me.id, _allProfiles))
        Padding(
          padding: const EdgeInsetsDirectional.only(
              start: Spacing.sm, end: Spacing.sm),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: NotificationsScreen.summaryEntryKey(e.targetId),
              icon: locked
                  ? const PremiumLeadingIcon()
                  : const Icon(Icons.forward_to_inbox_outlined),
              label: Text(e.firstName.isEmpty
                  ? l[KApp.pendingSummarySend]
                  : l.format(KApp.pendingSummarySendTo, [e.firstName])),
              onPressed: locked
                  ? () => _openPlanFor(SwapToolsRules.summaryGate)
                  : () => PendingSummaryLauncher.open(
                context,
                dataSource: widget.dataSource,
                actions: actions,
                analytics: widget.analytics,
                from: PendingSummaryRules.fromSent,
                targetId: e.targetId,
              ),
            ),
          ),
        ),
    ];
  }

  /// F-70: the one thing a plan-end row asks for, on the row itself. A row
  /// whose params the rule cannot read offers nothing and still renders.
  Widget? _planAction(AppNotification notif, Localization l) {
    final onPlanFrom = widget.onPlanFrom;
    if (onPlanFrom == null || _ownProfile?.isViewer == true) return null;
    final start =
        PlanEndRules.actionStart(notif.type, notif.paramsJson, FamilyTime.now());
    if (start == null) return null;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: NotificationsScreen.planActionKey(notif.id),
        icon: const Icon(Icons.edit_calendar_outlined),
        label: Text(l[PlanEndRules.isUnplanned(notif.paramsJson)
            ? K.notifPlanFirstAction
            : K.notifPlanAction]),
        onPressed: () {
          _trackListOpen(PlanEndRules.type);
          onPlanFrom(start);
        },
      ),
    );
  }
}
