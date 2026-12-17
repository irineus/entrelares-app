import 'dart:async';
import 'dart:math' as math;

import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import '../widgets/ui/ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/child.dart';
import 'package:entrelares_db_contracts/models/child_event.dart';
import 'package:entrelares_db_contracts/models/day_notice.dart';
import 'package:entrelares_db_contracts/models/family.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/role.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import '../services/admin_mode.dart';
import '../services/analytics_service.dart';
import '../services/connectivity_status.dart';
import '../services/custody_data_source.dart';
import '../services/pending_preview_reader.dart';
import '../services/offline_cache.dart';
import '../theme/slot_pattern.dart';
import '../theme/tokens.dart';
import '../widgets/account_button.dart';
import '../widgets/admin_mode_offer.dart';
import '../widgets/calendar_export_sheet.dart';
import '../widgets/app_l10n.dart';
import '../widgets/pending_summary_launcher.dart';
import '../widgets/app_snack.dart';
import '../widgets/day_agenda.dart';
import '../widgets/slot_pill.dart';
import '../widgets/today_card.dart';
import 'bulk_sheet.dart';
import 'notice_sheet.dart';
import 'day_sheet.dart';
import 'handoff_range_sheet.dart';
import 'handoff_reminder_sheet.dart';
import 'frozen_day_sheet.dart';
import 'quick_swap_sheet.dart';
import 'resolve_sheet.dart';
import '../services/handoff_nudge_prefs.dart';
import '../services/handoff_offer_prefs.dart';
import '../services/plan_hole_prefs.dart';
import '../services/onboarding_service.dart';
import '../services/push_service.dart';
import '../services/push_today_prefs.dart';
import '../widgets/invitee_welcome_sheet.dart';
import '../widgets/onboarding.dart';
import '../widgets/person_chip.dart';
import '../widgets/premium_mark.dart';
import 'wizard_sheet.dart';

/// U-28 — what one day of the grid is tall enough to hold: the day number, the
/// carer's initial, and the handoff mark under it. The width follows from the
/// screen; the height is a design decision, so it lives here.
///
/// **U-28 QA: it is a RANGE, not a number.** A fixed height sized for the worst
/// case — six weeks with the admin strip on — left a five-week month with a
/// band of dead space under the grid, and the owner was right that the number
/// we had was the FLOOR rather than the answer. The grid now spends whatever
/// height the screen actually gives it, divided by the weeks the month really
/// has, clamped at both ends.
///
/// The floor is measurement, not taste: the content is 12 + 2 + 18 + 2 + 11 =
/// 45 dp with every line's height pinned, inside a 2.5 dp "today" ring — 50 dp
/// exactly ([DayCellType.compact.needs] at 1.0×, which `calendar_fits_u28_test`
/// holds to the floor). A six-week month with the admin strip on and a
/// four-carer legend has to fit a 700 dp phone, and the same test fails if
/// either side of that stops being true.
///
/// The ceiling exists so a five-week month on a tall phone does not turn each
/// day into a letterbox: past about 76 dp the cell is mostly empty and the grid
/// stops reading as a month. U-39: what a 76 dp cell IS allowed to spend the
/// room on is bigger type — [DayCellType.comfortable], resolved once per
/// month from the cell this range produced ([DayCellType.resolve]).
const double _dayCellMinHeight = 50;
const double _dayCellMaxHeight = 76;

/// The vertical gap between two week rows.
const double _daySpacing = 3;

/// U-40: what the empty-month strip costs the grid, so the cells shrink
/// (down to their floor) before the list has to scroll. One line of muted
/// text beside a compact text button, plus its top gap.
const double _emptyStripHeight = 48;

/// U-27 — the F-27 slot palette lives in [AppTokens.slots], with a
/// [SlotPattern] alongside each hue and a dark set. U-72: a swapped day is the
/// REAL carer's slot ([DaySlot.swapped] marks it) — the amber identity it had
/// until then is gone from the calendar.
SlotColors _slotOf(BuildContext context, DayPaint paint) => switch (paint) {
      DaySlot(slot: final s) => context.tokens.slot(s),
      DayUnassigned() => context.tokens.slot(0),
    };

class CalendarScreen extends StatefulWidget {
  final CustodyDataSource dataSource;

  /// T-18 — the app's connectivity state. The calendar dates what it shows
  /// here (the strip names that moment) and reloads the moment the server
  /// answers again. Null in tests that do not exercise it.
  final ConnectivityStatus? connectivity;

  /// T-18 — the device's copy of the current month. Written after every good
  /// load of it, read when the network fails with nothing on screen. Null in
  /// tests that do not exercise it (and disabled inside on the web).
  final OfflineCache? offlineCache;

  /// T-37 — optional, and only passed through to the wizard.
  final AnalyticsService? analytics;
  final AdminMode adminMode;

  /// U-23 — the first-run surfaces. Null in tests that do not exercise them
  /// (and in any host that has no tour targets to offer).
  final OnboardingService? onboarding;
  final TourKeys? tourKeys;

  /// Where the checklist's "Convidar" step sends the user.
  final VoidCallback? onOpenFamily;

  /// F-09: the checklist's push step sends the person to Notificações,
  /// where the enable button lives. ONE place owns the OS prompt — a second
  /// entry point would be a second chance to spend a dialog that only
  /// appears once per install.
  final VoidCallback? onOpenNotifications;

  /// F-67 Part B: the free-tier gate on a past day beyond the 7-day reach
  /// sends the admin to `/family/plan` (U-49). Null leaves it a sentence.
  final VoidCallback? onOpenPlan;

  /// F-55: the agenda's "add the child" door (`/family/children`).
  final VoidCallback? onOpenChildren;

  /// F-08: the export's Premium gate (`/family/plan?gate=calendar-export`).
  final VoidCallback? onOpenPlanForExport;

  /// F-119: a Premium gate of the F-114 conveniences — the plan page with
  /// the door's own token (`SwapToolsRules.planLocation`). Null: a locked
  /// door has nowhere to go, so it is not shown.
  final void Function(String gate)? onOpenPlanFor;

  /// F-95: Relatórios → Histórico, from a swapped day's story line.
  final VoidCallback? onOpenHistory;

  /// Owner's QA of 3.1.10: the Conversa, from the day sheet's read-only time.
  final VoidCallback? onOpenChat;

  /// F-07 (owner's QA, 29/09/2026): a carer's legend chip leads to the
  /// person — my profile, anyone's for an admin, the Família otherwise.
  final void Function(MemberLinkTarget target, int memberId)? onOpenMember;

  /// U-55: where the "Definir horário" strip's dismissal is kept on this
  /// device. Null (tests, hosts without storage) keeps it for the session.
  final HandoffNudgePrefs? handoffNudgePrefs;

  /// U-76: where the hole strip's dismissals are kept on this device. Null
  /// (tests, hosts without storage) keeps the dismissal for the session.
  final PlanHolePrefs? planHolePrefs;

  /// F-122: the "Agora não" of the handoff reminder's offer on this device.
  final HandoffOfferPrefs? handoffOfferPrefs;

  /// F-70: the plan-end notification's "Planejar os próximos meses" lands
  /// here with the day the wizard should open on. A notifier and not a route
  /// argument: this screen's State outlives the navigation inside the shell
  /// branch (go_router caches the page), so only a listenable reaches it (T-65).
  /// The screen consumes the value — it sets it back to null when it opens.
  final ValueNotifier<DateTime?>? planRequest;

  /// F-35: a day a Conversa text cited — the calendar goes to its month and
  /// opens that day's sheet once the month has loaded.
  final ValueNotifier<DateTime?>? dayRequest;

  /// U-74: a relato's notice — the same as [dayRequest], with the sheet
  /// scrolled to the day's relatos once they have loaded.
  final ValueNotifier<DateTime?>? dayAccountsRequest;

  /// F-115: "Ver no calendário como fica" (*Para você*, *Enviadas*) and the
  /// `/?preview=pending` address land here with the door they came from
  /// ([PendingPreviewRules.fromToken]). Consumed like [planRequest].
  final ValueNotifier<String?>? previewRequest;

  /// F-117: "Enviar resumo" on the Hoje card (when nothing waits for MY
  /// answer — the card's one line) and under the preview's banner. Null
  /// hides both.
  final PendingSummaryActions? pendingSummary;

  /// F-59: this device's push, read for the *Ativar notificações* strip under
  /// the Hoje card. Null (tests, a host without push) shows no strip.
  final PushService? push;

  /// F-59: the U-51 browser facts (null in the native app), so the strip
  /// offers what THIS device can do — the same step Notificações shows.
  final BrowserInstallFacts? installFacts;

  /// F-59: where the strip's dismissals are kept on this device. Null keeps
  /// them for the session.
  final PushTodayPrefs? pushTodayPrefs;

  /// Owner's QA of 3.1.10: true while this screen shows one of its system
  /// strips ([_SystemStrip]) — the shell then holds back its own offers
  /// ("Abrir no app", the install invitation), so the calendar never carries
  /// more than one.
  final ValueNotifier<bool>? systemStripShowing;

  /// F-70: the plan-end strip, for tests.
  static const planEndStripKey = Key('plan-end-strip');
  static const planHoleStripKey = Key('plan-hole-strip');
  static const handoffOfferKey = Key('handoff-reminder-strip');

  /// F-59: the *Ativar notificações* strip, for tests.
  static const pushTodayKey = Key('push-today');

  /// F-07: the lane chips.
  static const laneChipsKey = Key('lane-chips');

  /// U-60: the ⋮ "Pedir troca de um dia" and the Hoje card's strip of the
  /// requests waiting for the reader's answer.
  static const askSwapMenuKey = Key('ask-swap-menu');
  static const exportMenuKey = Key('calendar-export-menu');
  static const requestStripKey = Key('request-strip');

  /// F-94: today's request, still unanswered, on the Hoje card.
  static const pendingTodayStripKey = Key('pending-today-strip');

  /// F-98: the Hoje card's own "Avisar" for whoever may send one today.
  static const noticeQuickActionKey = Key('notice-quick-action');

  /// F-115: the app bar's "Ver como fica se aprovar" — since U-73 also the
  /// preview's only control (the banner is gone; tapping it leaves).
  static const previewEntryKey = Key('calendar-preview-entry');

  /// U-73: the month title, which says "Prévia · …" while the preview is on.
  static const monthTitleKey = Key('calendar-month-title');

  /// F-117: the Hoje card's "Enviar resumo" (U-73: no longer in the preview).
  static const summaryEntryKey = Key('calendar-summary-entry');

  const CalendarScreen(
      {super.key,
      required this.dataSource,
      required this.adminMode,
      this.connectivity,
      this.offlineCache,
      this.onboarding,
      this.tourKeys,
      this.analytics,
      this.onOpenFamily,
      this.onOpenNotifications,
      this.onOpenPlan,
      this.onOpenChildren,
      this.onOpenPlanForExport,
      this.onOpenPlanFor,
      this.onOpenHistory,
      this.onOpenChat,
      this.onOpenMember,
      this.handoffNudgePrefs,
      this.planHolePrefs,
      this.handoffOfferPrefs,
      this.push,
      this.installFacts,
      this.pushTodayPrefs,
      this.systemStripShowing,
      this.planRequest,
      this.dayRequest,
      this.dayAccountsRequest,
      this.previewRequest,
      this.pendingSummary});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with WidgetsBindingObserver {
  // Improvement over the web (owner directive): months are swipeable pages.
  // _basePage maps to the month shown at startup; ±offset navigates.
  static const _basePage = 1200;
  late final PageController _pageController;
  late DateTime _anchorMonth; // month at _basePage — never reassigned
  late DateTime _visibleMonth;

  List<Member> _members = const [];

  /// U-28 — the roles, so the legend and the today card can say "Fernanda
  /// (Mãe)" the way the web does. The port dropped the role everywhere on this
  /// screen, which is what made the legend read as four unexplained colours.
  List<Role> _roles = const [];
  Map<String, CareSchedule> _daysByIso = const {};
  Member? _ownProfile;

  // U-23 — first-run onboarding.
  OnboardingSignals? _onboardingSignals;

  /// T-76 — whether this family already has an invitation waiting to be
  /// accepted. Read inside the load, and only when the F-31 precondition
  /// holds, so the card paints its final answer on the first frame instead of
  /// flashing the nudge at somebody who already invited the other caregiver.
  bool _openInvitation = false;
  bool _tourShown = false;

  /// U-58 — the welcome sheet is up; the tour waits for it.
  bool _welcomeOpen = false;

  /// U-55: the strip was sent away in THIS session (the prefs keep it for
  /// good; this covers a host without them and the frame before the write).
  bool _handoffNudgeDismissed = false;

  /// U-76: the hole strip was sent away in THIS session (the prefs keep the
  /// U-54 rhythm across openings).
  bool _planHoleDismissed = false;

  /// F-122: the reader's handoff reminder is OFF, as the server last said.
  /// False until it answered, so a failed read never offers.
  bool _handoffReminderOff = false;
  bool _handoffOfferDismissed = false;

  /// F-59: what the server said about this account's push, and the strip's
  /// dismissal in THIS session (the prefs keep the rhythm across openings).
  ({bool accountHasPush, DateTime? newestUnreadAt})? _pushReach;
  DateTime? _pushTodayDismissedAt;
  // Today + the next-handoff window ([today, today + 91] — the web scans
  // [tomorrow, tomorrow + 90]; one query serves the card's row and the scan).
  List<CareSchedule> _upcoming = const [];

  /// F-52: every aviso about today, open or closed, newest first. The strip
  /// under the Hoje card reads the OPEN ones; the closed ones are kept so a
  /// cancellation stops showing the instant the load returns.
  List<DayNotice> _todayNotices = const [];

  /// U-60: every open request waiting for MY answer, any date — the Hoje
  /// card names them (it was only a badge on the Comunicação tab).
  List<SwapRequest> _pendingForMe = const [];

  /// F-117: the requests I sent (any status; the entries keep the open
  /// ones) — read only when the host offers the summary.
  List<SwapRequest> _mySent = const [];

  /// F-52: yesterday's row, for the "who handed over today" end of the sender
  /// rule. Fetched on its own because `_upcoming` starts at today.
  CareSchedule? _yesterdayRow;
  // F-12: the visible month's OPEN swap requests — the frozen-day source
  // (paint, guards, panel). Keyed alongside _daysByIso on every load.
  Map<String, SwapRequest> _frozenByIso = const {};

  // ── F-07: the plan per child ──
  /// Every row of the visible month, EVERY lane — [_daysByIso] and
  /// [_frozenByIso] are the view of them the screen shows ([_applyLaneView]).
  List<CareSchedule> _monthRows = const [];
  List<SwapRequest> _monthFrozen = const [];
  List<CareSchedule> _upcomingRows = const [];

  /// The family's children, in their order — read only for a per-child plan.
  List<Child> _children = const [];

  /// F-07 (PR 5c): yesterday in every lane — the aviso's second end, per
  /// child. Read only for a per-child plan ([_yesterdayRow] is the family's).
  List<CareSchedule> _yesterdayRows = const [];

  /// The lane on screen in a per-child family: a child, or null for *Todas*.
  int? _lane;

  /// *Todas*: the dates whose children are with different carers, each with
  /// every lane's row — the cell paints the split, a tap asks which child.
  Map<String, List<CareSchedule>> _divergentByIso = const {};

  bool get _perChild => (_family?.isPerChild ?? false) && _children.isNotEmpty;

  String? _childName(int? id) =>
      _children.where((c) => c.id == id).firstOrNull?.firstName;

  /// Derives what the grid, the sheets and the today card read from the
  /// month's rows and the lane on screen. A single-plan family gets exactly
  /// what it always had: its rows are all in the family lane.
  void _applyLaneView() {
    final lane = _perChild ? _lane : null;
    final view = _laneViewOf(_monthRows, _monthFrozen, _monthEvents,
        month: _loadedMonth);
    final upcoming = LaneViewRules.view<CareSchedule>(
      rows: _upcomingRows,
      isoOf: (d) => CareSchedule.isoDate(d.scheduleDate),
      childOf: (d) => d.childId,
      effectiveOf: (d) => d.effectiveParentId,
      lane: lane,
      childOrder: [for (final c in _children) c.id],
    );
    _daysByIso = view.days;
    _divergentByIso = view.divergent;
    _agendaByIso = view.agenda;
    _frozenByIso = view.frozen;
    _upcoming = upcoming.byIso.values.toList()
      ..sort((a, b) => a.scheduleDate.compareTo(b.scheduleDate));
  }

  /// The grid's maps for one month's reads, in the lane on screen — the
  /// visible month's ([_applyLaneView]) and, since T-106, a cached
  /// neighbour's while the finger drags it in ([_neighbourView]).
  _MonthView _laneViewOf(List<CareSchedule> rows, List<SwapRequest> frozenRows,
      List<ChildEvent> events, {DateTime? month}) {
    final lane = _perChild ? _lane : null;
    final order = [for (final c in _children) c.id];
    // F-115: the preview changes the plan the grid paints, never the open
    // requests' marks — a previewed day still says it is waiting.
    final shown = _preview && month != null ? _previewed(rows, month) : rows;
    final days = LaneViewRules.view<CareSchedule>(
      rows: shown,
      isoOf: (d) => CareSchedule.isoDate(d.scheduleDate),
      childOf: (d) => d.childId,
      effectiveOf: (d) => d.effectiveParentId,
      lane: lane,
      childOrder: order,
    );
    // Web parity (Home's frozenRequests.First per day): one request per date
    // and lane — the DB's one-pending-per-date-per-lane index guarantees it.
    final frozen = LaneViewRules.view<SwapRequest>(
      rows: frozenRows,
      isoOf: (r) => CareSchedule.isoDate(r.scheduleDate),
      childOf: (r) => r.childId,
      effectiveOf: (r) => r.proposedActualParentId,
      lane: lane,
      childOrder: order,
    );
    return _MonthView(
      days: days.byIso,
      divergent: _perChild && lane == null ? days.divergent : const {},
      // F-07 (owner's QA, 29/09/2026): a child's lane marks only that child's
      // items and the family's notes; Todas marks them all.
      agenda: _groupAgenda([
        for (final e in events)
          if (lane == null || e.childId == null || e.childId == lane) e,
      ]),
      frozen: frozen.byIso,
    );
  }

  /// T-106: a cached month's view for a page that is not the visible one —
  /// derived once per lane, so a repaint during the drag costs nothing.
  _MonthView _neighbourView(DateTime month) {
    final data = _monthCache[_monthKey(month)];
    if (data == null) return _MonthView.empty;
    final key = '$_perChild|$_lane|${[for (final c in _children) c.id]}'
        '|$_preview|$_previewStamp';
    if (data.viewKey != key) {
      data.view =
          _laneViewOf(data.rows, data.frozen, data.events, month: month);
      data.viewKey = key;
    }
    return data.view!;
  }

  bool _loading = true;

  /// F-51: the Realtime burst of a range operation folds into one reload.
  Timer? _changeDebounce;
  static const _changeDebounceWindow = Duration(milliseconds: 300);
  String? _loadError;

  /// T-18: the month [_daysByIso] and [_frozenByIso] were last read for.
  /// Offline, a failed reload of THAT month keeps what is on screen — the strip
  /// dates it — while any other month has nothing to show and says so.
  DateTime? _loadedMonth;
  bool _wasOffline = false;
  void Function()? _unwatch;
  void Function()? _unwatchWorkflow;

  // F-23: the safety poll survives the native Realtime until the socket
  // proves itself under real load (owner decision 19/08/2026). Adaptive
  // cadence (25 s down / 120 s healthy), paused while backgrounded and
  // refreshed on resume — mirror of Home.razor's poll + visibility handling.
  Timer? _pollTimer;
  bool _socketConnected = false;

  // F-39 horizon inputs (T-41 settings + F-32 entitlement), loaded once like
  // the web's OnInitialized. The web call site is deliberately fail-OPEN: a
  // failed entitlement read defaults to premium so paging is never wrongly
  // blocked — the DB enforces the real limit regardless.
  Family? _family;
  bool _entitlementFailed = false;
  PublicSettings _settings = PublicSettings.unloaded;

  // T-105: the family's clock (America/Sao_Paulo), the one the server's day
  // rules read — not the device's.
  DateTime get _today => FamilyTime.now();

  bool get _isPremiumForPaging => _entitlementFailed ||
      Family.isPremiumFamily(_family, DateTime.now().toUtc());

  DateTime get _horizonDate => addMonthsClamped(
      _today,
      planningHorizonMonths(
        isPremium: _isPremiumForPaging,
        freeMonths: _settings.calendarMonthsFree,
        premiumMonths: _settings.calendarMonthsPremium,
      ));

  /// F-14: bypass only with the mode ON and the profile really an admin.
  ///
  /// F-137: or the family is solo — there is nobody the mode would protect.
  bool get _adminBypass =>
      _soloAdmin ||
      isAdminBypass(
          adminModeActive: widget.adminMode.isActive,
          isAdmin: _ownProfile?.isAdmin ?? false);

  /// F-137: the one caregiver with an account is always the admin (the
  /// succession rule), but the read says so rather than assuming it.
  bool get _soloAdmin => _soloFamily && (_ownProfile?.isAdmin ?? false);

  /// F-137: a solo family has no use for the mode, so its two doors go.
  bool get _showAdminMode => _ownProfile?.isAdmin == true && !_soloFamily;

  /// F-67 Part B: handed to the sheets ONLY for a real admin — a sheet with
  /// no offerer never asks, which is the whole "a non-admin never sees the
  /// question" rule.
  AdminModeOfferer? get _adminOfferer => _ownProfile?.isAdmin == true
      ? AdminModeOfferer(
          adminMode: widget.adminMode,
          analytics: widget.analytics,
          onOpenPlan: widget.onOpenPlan)
      : null;

  /// The F-40 entitlement the day sheet's gate reads: null when the read
  /// failed, so no client-side limit is guessed.
  bool? get _isPremiumForGate => _entitlementFailed
      ? null
      : Family.isPremiumFamily(_family, DateTime.now().toUtc());

  /// F-119: the F-114 conveniences' entitlement — null while the family read
  /// has not landed or failed, which keeps the doors OPEN (no wrongful block;
  /// the batch approval is the server's to refuse).
  bool? get _swapToolsPremium => _entitlementFailed || _family == null
      ? null
      : Family.isPremiumFamily(_family, DateTime.now().toUtc());

  /// F-119: whether the preview and the summary doors lead to the plan page.
  bool get _swapToolsLocked => SwapToolsRules.locked(
      premiumOnly: _settings.swapToolsPremiumOnly,
      isPremium: _swapToolsPremium);

  /// F-119: a locked door was tapped — the funnel's click (F-79), then the
  /// plan page with the door's token (U-35).
  void _openPlanFor(String gate) {
    widget.analytics?.trackEvent(AnalyticsEvents.premiumGateClick,
        props: {'gate': gate});
    widget.onOpenPlanFor?.call(gate);
  }

  /// F-119: `/?preview=pending` lands here from outside, possibly before the
  /// family read: a free family is answered from a read of its own, so the
  /// address never opens what the icon would have locked.
  Future<bool> _previewLockedNow() async {
    if (!_settings.swapToolsPremiumOnly) return false;
    var premium = _swapToolsPremium;
    if (premium == null && !_entitlementFailed) {
      try {
        final family = await widget.dataSource.fetchOwnFamily();
        // No family read back is unknown, not free: the door stays open.
        if (family != null) {
          premium = Family.isPremiumFamily(family, DateTime.now().toUtc());
        }
      } catch (_) {
        // Unknown stays open, like the icon.
      }
    }
    return SwapToolsRules.locked(premiumOnly: true, isPremium: premium);
  }

  // ── Bulk selection (U-11): long-press arms it; the ☑️ button is the
  //    accessible entry point. Mirror of Home.razor's selection state.
  final Set<DateTime> _selectedDays = {};
  bool _selectionArmed = false;

  bool get _isSelectionMode => isSelectionMode(
      selectedCount: _selectedDays.length, armed: _selectionArmed);

  @override
  void initState() {
    super.initState();
    final now = _today;
    _anchorMonth = DateTime(now.year, now.month, 1);
    _visibleMonth = _anchorMonth;
    _pageController = PageController(initialPage: _basePage);
    WidgetsBinding.instance.addObserver(this);
    widget.adminMode.addListener(_onAdminModeChanged);
    // U-29: the profile's "Ver o tour de novo" and "Rever os primeiros
    // passos" ping this — the State lives on in the tab stack, so nothing
    // else runs when the user lands back.
    widget.onboarding?.addListener(_onOnboardingPing);
    // F-59: the strip follows the push state — enabling it on Notificações
    // (the State lives on in the tab stack) takes it away here too.
    widget.push?.addListener(_onPushChanged);
    handoffReminderSignal.addListener(_onHandoffReminderSignal);
    _wasOffline = widget.connectivity?.offline ?? false;
    widget.connectivity?.addListener(_onConnectivityChanged);
    // T-18: a boot that already knows there is no network paints the device's
    // copy at once, instead of a skeleton for the ~7 s postgrest spends
    // retrying. T-112: online too — the server's answer is a waterfall of
    // round trips to us-west-2, and on a cold connection the reader stared at
    // a skeleton for seconds while the device held this month. The load runs
    // alongside and wins the moment the server answers; until then a tap on a
    // day waits for it ([_awaitServerGrid]). Android only: the web keeps no
    // copy, and there `read()` answers null.
    unawaited(_adoptCopyOf(_visibleMonth));
    _load();
    _loadHorizonInputs();
    _watch();
    _schedulePoll();
    widget.planRequest?.addListener(_onPlanRequest);
    // The branch may be built by the very navigation that carries the request.
    if (widget.planRequest?.value != null) _onPlanRequest();
    widget.dayRequest?.addListener(_onDayRequest);
    if (widget.dayRequest?.value != null) _onDayRequest();
    widget.dayAccountsRequest?.addListener(_onDayAccountsRequest);
    if (widget.dayAccountsRequest?.value != null) _onDayAccountsRequest();
    widget.previewRequest?.addListener(_onPreviewRequest);
    if (widget.previewRequest?.value != null) _onPreviewRequest();
  }

  /// F-35: the day a cited Conversa text asked for, held until a load that
  /// STARTED after the request has put its month on screen.
  DateTime? _pendingDay;

  /// Every [_load] takes the next number. A cited day opens only on a load
  /// numbered above [_pendingDayAfter]: the swap it names is usually minutes
  /// old, and a month read before it (or an older poll finishing late, for
  /// the previous month) would open the day as if nothing were pending —
  /// editable on the first tap, the owner's validation of 25/09/2026.
  int _loadSeq = 0;
  int _pendingDayAfter = 0;

  /// U-60: the queued day opens with the swap request armed (the ⋮ entry).
  bool _pendingAskSwap = false;

  /// U-74: the queued day opens scrolled to its relatos (a relato's notice).
  bool _pendingFocusAccounts = false;

  void _onDayRequest() {
    final day = widget.dayRequest?.value;
    if (day == null) return;
    widget.dayRequest!.value = null;
    // F-115: a cited day opens on the real plan.
    _exitPreview();
    _queueDay(day);
  }

  void _onDayAccountsRequest() {
    final day = widget.dayAccountsRequest?.value;
    if (day == null) return;
    widget.dayAccountsRequest!.value = null;
    _exitPreview();
    _queueDay(day, focusAccounts: true);
  }

  /// Puts [day]'s month on screen and opens the day once a load that started
  /// after this call has read it — the cited day's path (F-35), and since
  /// U-60 the ⋮ "Pedir troca de um dia".
  void _queueDay(DateTime day,
      {bool askSwap = false, bool focusAccounts = false}) {
    _pendingDay = DateTime(day.year, day.month, day.day);
    _pendingAskSwap = askSwap;
    _pendingFocusAccounts = focusAccounts;
    _pendingDayAfter = _loadSeq;
    final month = DateTime(day.year, day.month);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if ((month.year != _visibleMonth.year ||
              month.month != _visibleMonth.month) &&
          _pageController.hasClients) {
        // The page change loads the cited month itself.
        _pageController.jumpToPage(_pageForMonth(month));
      } else {
        _load(silent: true);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _openPendingDay(int completedLoad) {
    final day = _pendingDay;
    if (day == null || !mounted || completedLoad <= _pendingDayAfter) return;
    if (!_isOnScreen(DateTime(day.year, day.month))) return;
    _pendingDay = null;
    final askSwap = _pendingAskSwap;
    _pendingAskSwap = false;
    final focusAccounts = _pendingFocusAccounts;
    _pendingFocusAccounts = false;
    // The same action a tap on the cell takes: a day with a pending request
    // opens the approval panel, anything else the day sheet.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _openDayAsTapped(day, askSwap: askSwap, focusAccounts: focusAccounts);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// F-70: the family's last planned day, read with every load (best-effort).
  DateTime? _lastPlannedDay;

  /// F-55 on the grid (owner's validation, 25/09/2026): each day's live
  /// agenda items, in the day sheet's order, for the month on screen.
  Map<String, List<ChildEvent>> _agendaByIso = const {};

  /// F-07: the month's agenda items, every child — [_agendaByIso] is the
  /// lane's view of them ([_applyLaneView]).
  List<ChildEvent> _monthEvents = const [];
  void Function()? _unwatchAgenda;

  /// F-70: the day a plan-end notification asked the wizard to open on, held
  /// until the month has loaded — the wizard needs the members to offer.
  DateTime? _pendingPlanStart;

  void _onPlanRequest() {
    final start = widget.planRequest?.value;
    if (start == null) return;
    widget.planRequest!.value = null;
    // F-115: the wizard plans over the real plan, never over a proposal.
    _exitPreview();
    _pendingPlanStart = start;
    _openPendingPlan();
  }

  // ── F-115: "Como fica se aprovar" ──
  // The grid paints the plan with every open request applied, as S-25's
  // approval would write it ([PendingPreviewRules] — a mirror; it never
  // writes). The Hoje card stays on the real plan (owner, 05/12/2026).

  /// The preview is on.
  bool _preview = false;

  /// The family's open requests (any month), read as the preview opens and
  /// after every reload while it is on, as the simulation reads them —
  /// reverts with their plan. (U-73: the strip that counted them is gone;
  /// the entry's snack counts what it read.)
  List<PreviewRequest> _previewRequests = const [];

  /// The open requests the preview applies — the icon's tooltip and
  /// semantics say how many (U-73, second round: no snack).
  int _previewOpenCount = 0;

  /// Each month's eve (its previous month's last day, every lane), by
  /// [_monthKey]: day 1 is a transition or not depending on it.
  final Map<int, List<CareSchedule>> _previewEdges = {};

  /// Moves with every change of the preview's inputs, so a cached
  /// neighbour's view is derived again.
  int _previewStamp = 0;
  bool _previewBusy = false;

  /// The entry shows to a carer while the month on screen has an open
  /// request — and, once on, stays to take the reader back out.
  bool get _previewOffered =>
      _preview ||
      PendingPreviewRules.entryVisible(
          openRequestsInMonth: _monthFrozen.length, isViewer: _iAmViewer);

  void _onPreviewRequest() {
    final from = widget.previewRequest?.value;
    if (from == null) return;
    widget.previewRequest!.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_enterPreview(from, land: true));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// The open requests and, for each open revert, the plan its snapshot
  /// gives — the same plan the revert's approval restores.
  Future<({List<SwapRequest> open, List<PreviewRequest> requests})>
      _readPreviewInputs() async {
    final ds = widget.dataSource;
    final open = await ds.fetchOpenRequests();
    return (open: open, requests: await PendingPreviewReader.read(ds, open));
  }

  /// Reads [month]'s eve once. Best-effort: without it day 1 reads as a
  /// transition, which shows at most a time the server would park.
  Future<void> _readPreviewEdge(DateTime month) async {
    final key = _monthKey(month);
    if (_previewEdges.containsKey(key)) return;
    try {
      _previewEdges[key] = await widget.dataSource
          .fetchUpcoming(DateTime(month.year, month.month, 0), 0);
    } catch (_) {}
  }

  /// A swipe in the preview: the new month's eve, then the grid again.
  Future<void> _previewEdgeArrived(DateTime month) async {
    await _readPreviewEdge(month);
    if (!mounted || !_preview) return;
    setState(() {
      _previewStamp++;
      _applyLaneView();
    });
  }

  Future<void> _enterPreview(String from, {bool land = false}) async {
    if (_previewBusy || _iAmViewer) return;
    _previewBusy = true;
    try {
      // F-119: the address opens only what the icon would.
      if (await _previewLockedNow() || !mounted) return;
      final read = await _readPreviewInputs();
      if (!mounted) return;
      // Answered in the meantime: nothing to show, the calendar is the plan.
      if (read.open.isEmpty) return;
      if (_isSelectionMode) _cancelSelection();
      final target = land
          ? PendingPreviewRules.landingMonth(
              [for (final r in read.open) r.scheduleDate], _today)
          : _visibleMonth;
      await _readPreviewEdge(target);
      if (!mounted) return;
      setState(() {
        _previewRequests = read.requests;
        _previewOpenCount = read.open.length;
        _preview = true;
        _previewStamp++;
        _applyLaneView();
      });
      final analytics = widget.analytics;
      if (analytics != null) {
        unawaited(analytics.trackEvent(AnalyticsEvents.calendarPreviewOpen,
            props: {
              ...analyticsFunnelProps(channel: analytics.channel),
              'from': PendingPreviewRules.fromToken(from),
            }));
      }
      final elsewhere = target.year != _visibleMonth.year ||
          target.month != _visibleMonth.month;
      if (elsewhere && _pageController.hasClients) {
        // The page change reads the month and its eve.
        _pageController.jumpToPage(_pageForMonth(target));
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(context, AppL10n.of(context).l[KApp.previewFailed],
            type: AppSnackType.error);
      }
    } finally {
      _previewBusy = false;
    }
  }

  void _exitPreview() {
    if (!_preview) return;
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    setState(() {
      _preview = false;
      _previewRequests = const [];
      _previewOpenCount = 0;
      _previewEdges.clear();
      _previewStamp++;
      _applyLaneView();
    });
  }

  /// After a reload: the requests again (one may have been answered, a new
  /// one sent) — none left ends the preview. A failed read keeps the one on
  /// screen.
  Future<void> _refreshPreview() async {
    try {
      final read = await _readPreviewInputs();
      if (!mounted || !_preview) return;
      if (read.open.isEmpty) {
        _exitPreview();
        return;
      }
      // The reload may have changed an eve too.
      _previewEdges.clear();
      await _readPreviewEdge(_visibleMonth);
      if (!mounted || !_preview) return;
      setState(() {
        _previewRequests = read.requests;
        _previewOpenCount = read.open.length;
        _previewStamp++;
        _applyLaneView();
      });
    } catch (_) {}
  }

  /// [rows] (one month, every lane) as the approvals would leave them; a day
  /// a revert deletes leaves the list.
  List<CareSchedule> _previewed(List<CareSchedule> rows, DateTime month) {
    if (_previewRequests.isEmpty) return rows;
    final eve = DateTime(month.year, month.month, 0);
    final edge = _previewEdges[_monthKey(month)] ??
        [
          for (final r in _monthCache[_monthKey(eve)]?.rows ??
              const <CareSchedule>[])
            if (dateOnly(r.scheduleDate) == eve) r,
        ];
    PreviewRow toRow(CareSchedule d) => PreviewRow(
          id: d.id,
          date: d.scheduleDate,
          lane: d.childId,
          scheduledParentId: d.scheduledParentId,
          actualParentId: d.actualParentId,
          handoffTime: d.handoffTime,
          handoffTimeBackup: d.handoffTimeBackup,
        );
    final result = PendingPreviewRules.apply(
      rows: [for (final d in edge) toRow(d), for (final d in rows) toRow(d)],
      requests: _previewRequests,
    );
    return [
      for (final d in rows)
        if (result[d.id] case final p?)
          d.copyWith(
            scheduledParentId: p.scheduledParentId,
            actualParentId: p.actualParentId,
            handoffTime: p.handoffTime,
          ),
    ];
  }

  /// A tap in the preview: a day with a request opens its panel (the
  /// request is the point); any other day says why nothing opens.
  void _onPreviewTap(DateTime date) {
    final request = _frozenByIso[CareSchedule.isoDate(date)];
    if (request != null) {
      _openFrozenDay(request);
      return;
    }
    final l = AppL10n.of(context).l;
    showAppSnack(context, l[KApp.previewTapHint],
        type: AppSnackType.info,
        actionLabel: l[KApp.previewExit],
        onAction: _exitPreview);
  }

  void _openPendingPlan() {
    final start = _pendingPlanStart;
    if (start == null || _loading || !mounted) return;
    if (_iAmViewer) {
      _pendingPlanStart = null;
      return;
    }
    _pendingPlanStart = null;
    // A notifier write schedules no frame by itself, so ask for one — or the
    // callback waits for the next unrelated repaint.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openWizard(start: start);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Whether the screen is visible and wants fresh data — separate from
  /// [_pollTimer], which is null ALSO when the healthy poll is off (T-83): a
  /// socket that drops must still bring the degraded poll back.
  bool _polling = false;

  void _schedulePoll() {
    _polling = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    final ms = pollIntervalMs(
        socketConnected: _socketConnected, settings: _settings);
    if (ms == null) return; // T-83: healthy socket, poll turned off
    _pollTimer = Timer(Duration(milliseconds: ms), () {
      if (mounted) _load(silent: true);
      _schedulePoll();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Mirror of OnVisibilityChanged: no polling on a hidden app; a fresh
    // load + a new timer on return.
    if (state == AppLifecycleState.resumed) {
      _load(silent: true);
      _loadHorizonInputs();
      _schedulePoll();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _polling = false;
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  void _onAdminModeChanged() {
    if (mounted) setState(() {});
  }

  bool get _offline => widget.connectivity?.offline ?? false;

  bool _isOnScreen(DateTime month) =>
      _loadedMonth != null &&
      _loadedMonth!.year == month.year &&
      _loadedMonth!.month == month.month;

  /// T-18 — fills whatever is still empty from the device's copy. Only the
  /// month the copy is FOR fills the grid, and only while nothing real holds
  /// it: the read is async, and a copy arriving after the server answered
  /// must lose. The members, the profile and the upcoming window fill the
  /// legend and the today card whatever month is on screen — at the turn of
  /// the month the card is the whole point.
  ///
  /// Returns whether [month] is on screen afterwards.
  Future<bool> _adoptCopyOf(DateTime month) async {
    final snap = await widget.offlineCache?.read();
    if (!mounted) return false;
    if (snap == null || _isOnScreen(month)) return _isOnScreen(month);
    final fillsGrid = snap.isFor(month) && month == _visibleMonth;
    setState(() {
      if (_members.isEmpty) _members = snap.members;
      if (_roles.isEmpty) _roles = snap.roles;
      _ownProfile ??= snap.ownProfile;
      if (_upcomingRows.isEmpty) _upcomingRows = snap.upcoming;
      if (fillsGrid) {
        _gridFromCopy = true;
        _monthRows = snap.days;
        _monthFrozen = snap.frozen;
        _loadedMonth = month;
        _loading = false;
        _monthLoading = false;
        _loadError = null;
      }
      _applyLaneView();
    });
    // U-28: the account button in every tab's app bar wears the profile — from
    // the copy too, or an offline boot shows a "?" where the reader's initial
    // belongs (T-18 device measurement, 14/09/2026).
    final own = _ownProfile;
    if (own != null) {
      AccountScope.identityOf(context)
          ?.adopt(fullName: own.fullName, colorSlot: own.colorSlot);
    }
    // The strip dates what is on screen: the copy, unless a newer real read is
    // already there.
    if (widget.connectivity?.value.dataAsOf == null || fillsGrid) {
      widget.connectivity?.loadedData(snap.savedAt);
    }
    return fillsGrid;
  }

  /// T-112 — whether the grid on screen is still the device's copy, painted
  /// while the server's first answer is on its way.
  bool _gridFromCopy = false;
  Completer<void>? _serverGrid;

  void _serverGridArrived() {
    _gridFromCopy = false;
    _settleServerGridWait();
  }

  /// Wakes a tap waiting in [_awaitServerGrid] — also when the read FAILED: the
  /// tap then opens on what is there, and offline the sheets lose their
  /// actions exactly as T-18 decided.
  void _settleServerGridWait() {
    final waiting = _serverGrid;
    _serverGrid = null;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
  }

  /// T-112 — a day opened from the copy would offer actions on a plan that may
  /// have changed on another phone since it was saved. Online, the tap waits
  /// for the server's grid (normally a second or two); offline it opens at
  /// once, read-only, as before. Past [_serverGridPatience] it opens anyway:
  /// every write is the server's to accept, and a tap must not be eaten.
  static const _serverGridPatience = Duration(seconds: 8);

  Future<bool> _awaitServerGrid() async {
    if (!_gridFromCopy || _offline) return true;
    final wait = _serverGrid ??= Completer<void>();
    await wait.future.timeout(_serverGridPatience, onTimeout: () {});
    return mounted;
  }

  /// T-18 — refresh on reconnect. Any response from the server (another tab's
  /// read, the badge, a push registration) ends the offline state, and the plan
  /// on screen is the first thing that should stop being old.
  void _onConnectivityChanged() {
    final offline = widget.connectivity!.offline;
    final reconnected = _wasOffline && !offline;
    _wasOffline = offline;
    if (reconnected && mounted) _load(silent: true);
  }

  /// Whether [_settings] holds a real read. The seeded fallbacks keep every
  /// `feature.*` flag OFF, so a read that failed at start-up — the first one
  /// of a cold start races the session refresh — hid the agenda for the whole
  /// session: this used to run once, from initState (validation, 25/09/2026).
  bool _settingsRead = false;
  bool _horizonInFlight = false;

  /// A read asked for while one was in flight — it runs when that one ends.
  bool _horizonAgain = false;

  /// The retry of a failed settings read, on its own clock. Owner's second
  /// validation round, 25/09/2026: retrying only from [_load] was not enough —
  /// with a healthy socket and the healthy poll off (T-83) the next load may
  /// never come, and a retry asked for while the first read still hung was
  /// dropped. The agenda stayed off until the app restarted, again.
  Timer? _settingsRetry;
  int _settingsAttempt = 0;
  static const List<int> _settingsBackoffSeconds = [2, 5, 10, 30, 60];

  void _scheduleSettingsRetry() {
    if (_settingsRead || _settingsRetry != null || !mounted) return;
    final i = _settingsAttempt < _settingsBackoffSeconds.length
        ? _settingsAttempt
        : _settingsBackoffSeconds.length - 1;
    _settingsAttempt++;
    _settingsRetry = Timer(Duration(seconds: _settingsBackoffSeconds[i]), () {
      _settingsRetry = null;
      if (mounted && !_settingsRead) _loadHorizonInputs();
    });
  }

  /// Defensive like the web: neither read may break the calendar — entitlement
  /// falls to premium, settings to the seeded fallbacks (no wrongful block).
  /// A failed settings read retries by itself (2, 5, 10, 30 s, then every
  /// minute) until it lands; every [_load] and every resume read again too (an
  /// operator's kill switch reaches an open app).
  Future<void> _loadHorizonInputs() async {
    if (_horizonInFlight) {
      _horizonAgain = true;
      return;
    }
    _horizonInFlight = true;
    try {
      // T-112: both reads leave together — they were one round trip after
      // the other, and on a cold connection each one costs seconds.
      // The settings failure is caught where the read starts: it lands while
      // the family read is still being awaited.
      final familyF = widget.dataSource.fetchOwnFamily();
      final valuesF = widget.dataSource.fetchPublicSettings().then(
          (v) => v,
          // Seeded fallbacks, retried by the next load.
          onError: (Object _) => const <String, String>{});
      Family? family;
      var failed = false;
      try {
        family = await familyF;
      } catch (_) {
        failed = true;
      }
      PublicSettings? settings;
      final values = await valuesF;
      // An empty answer is RLS saying "no session yet", not a table with no
      // rows — it is a failed read, and it keeps the last good one.
      if (values.isNotEmpty) settings = PublicSettings(values);
      if (!mounted) return;
      // The month's agenda marks wait on this flag: a first read that lands
      // after the first load reloads once, so the marks do not wait a poll.
      final agendaTurnedOn = settings != null &&
          settings.childAgendaEnabled &&
          !_settings.childAgendaEnabled;
      // F-07: a switch of the plan's mode (here or on another device) needs
      // the children and the lanes — the next load reads them.
      final modeChanged = !failed &&
          (family?.isPerChild ?? false) != (_family?.isPerChild ?? false);
      setState(() {
        if (!failed || _family == null) {
          _family = family;
          _entitlementFailed = failed;
        }
        if (settings != null) {
          _settings = settings;
          _settingsRead = true;
        }
      });
      // T-106: the load reads every month half the moment it starts, so one
      // already started read without the flag even when it has not landed —
      // the old `_loadedMonth != null` guard only held while the reads ran
      // one after another and reached the agenda after this answer.
      if (agendaTurnedOn || modeChanged) _load(silent: true);
    } finally {
      _horizonInFlight = false;
      if (mounted) {
        if (_settingsRead) {
          _settingsAttempt = 0;
          _settingsRetry?.cancel();
          _settingsRetry = null;
        }
        if (_horizonAgain) {
          _horizonAgain = false;
          unawaited(_loadHorizonInputs());
        } else {
          _scheduleSettingsRetry();
        }
      }
    }
  }

  /// The month's live items per day, in the day sheet's order — the first
  /// one is the one the cell draws.
  static Map<String, List<ChildEvent>> _groupAgenda(List<ChildEvent> events) {
    final byIso = <String, List<ChildEvent>>{};
    for (final e in events) {
      if (e.isDeleted) continue;
      (byIso[CareSchedule.isoDate(e.eventDate)] ??= []).add(e);
    }
    return {
      for (final entry in byIso.entries)
        entry.key: AgendaRules.timeline(
          entry.value,
          (e) => AgendaEntry(
            id: e.id,
            kind: AgendaKind.parse(e.kind) ?? AgendaKind.other,
            start: e.startTime,
            end: e.endTime,
            createdAt: e.createdAt,
          ),
        ),
    };
  }

  Future<void> _watch() async {
    // Native Realtime — the whole reason F-29's JS bridge retires. Any change
    // another member saves shows up here without polling. The socket's health
    // drives the F-23 poll cadence.
    _unwatch = await widget.dataSource.watchChanges(
      () {
        // F-51: a range operation is ONE statement on the server but N
        // Realtime events on every device — one per row, in a burst, and
        // `_load` has no in-flight guard. The bulk paths already produced
        // such bursts (one event per day saved); a year's re-plan makes it
        // ~730. Coalesce the burst into one reload after it goes quiet.
        _changeDebounce?.cancel();
        _changeDebounce = Timer(_changeDebounceWindow, () {
          if (mounted) _load(silent: true);
        });
      },
      onStatus: (connected) {
        if (!mounted) return;
        // T-18: the socket coming back while the app is offline is the first
        // sign of the network — try the plan now instead of at the next poll.
        if (connected && (widget.connectivity?.offline ?? false)) {
          _load(silent: true);
        }
        if (connected != _socketConnected) {
          _socketConnected = connected;
          if (_polling) _schedulePoll();
        }
      },
    );
    // F-55: an agenda item written on another device marks its day here.
    try {
      _unwatchAgenda = await widget.dataSource.watchAgendaChanges(() {
        _changeDebounce?.cancel();
        _changeDebounce = Timer(_changeDebounceWindow, () {
          if (mounted) _load(silent: true);
        });
      });
    } catch (_) {/* the poll and the next load still read it */}
    // Lote 3: the workflow channel — a request opened/resolved by the other
    // member repaints the frozen days without a manual refresh.
    _unwatchWorkflow = await widget.dataSource.watchWorkflowChanges(() {
      if (mounted) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _settleServerGridWait();
    WidgetsBinding.instance.removeObserver(this);
    widget.adminMode.removeListener(_onAdminModeChanged);
    widget.onboarding?.removeListener(_onOnboardingPing);
    widget.push?.removeListener(_onPushChanged);
    handoffReminderSignal.removeListener(_onHandoffReminderSignal);
    widget.connectivity?.removeListener(_onConnectivityChanged);
    widget.planRequest?.removeListener(_onPlanRequest);
    widget.dayRequest?.removeListener(_onDayRequest);
    widget.dayAccountsRequest?.removeListener(_onDayAccountsRequest);
    widget.previewRequest?.removeListener(_onPreviewRequest);
    _unwatch?.call();
    _unwatchWorkflow?.call();
    _unwatchAgenda?.call();
    _pollTimer?.cancel();
    _changeDebounce?.cancel();
    _settingsRetry?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  DateTime _monthForPage(int page) =>
      DateTime(_anchorMonth.year, _anchorMonth.month + (page - _basePage), 1);

  // ── T-106: the month half and the context half of a load ────────────────
  //
  // A swipe used to run every read the screen has, one after another, each a
  // round trip through the gateway — 10 to 14 of them, 2–3 s, when only the
  // three month reads change with the month. Now a swipe reads the month
  // alone (cached months paint at once and are re-read in silence), every
  // other reload reads both halves, and inside each half the reads run side
  // by side. The context (members, today, the strips) stays fresh through
  // Realtime, resume, the poll, every write and pull-to-refresh (owner,
  // 09/10/2026).

  /// The months read so far, by [_monthKey] — memory only: the device copy
  /// stays T-18's, the current month in the cache directory.
  final Map<int, _MonthData> _monthCache = {};

  /// Months whose prefetch is in flight.
  final Set<int> _prefetching = {};

  /// A read numbered below this started before the last full reload and may
  /// predate a change that reload was asked for: it does not enter the cache.
  int _cacheFloor = 0;

  /// The number of the load whose month rows are on screen, and of the load
  /// whose context is — a load older than either writes nothing over it.
  int _shownSeq = 0;
  int _contextSeq = 0;

  /// The visible month's rows are still being read (a swipe to a month not
  /// in the cache). Only the grid waits on it; the strips do not blink.
  bool _monthLoading = false;

  static int _monthKey(DateTime month) => month.year * 12 + month.month - 1;

  /// A best-effort read: its failure keeps [fallback] and never fails the
  /// load around it.
  static Future<T> _orKeep<T>(Future<T> Function() read, T fallback) async {
    try {
      return await read();
    } catch (_) {
      return fallback;
    }
  }

  /// The three reads that change with the month, side by side.
  Future<_MonthData> _readMonth(DateTime month) async {
    final ds = widget.dataSource;
    final rowsF = ds.fetchMonth(month.year, month.month);
    final frozenF = ds.fetchFrozenRequestsForMonth(month.year, month.month);
    // F-55: the month's agenda marks. Best-effort like the avisos, and asked
    // only while the module is on for this family.
    final keep = _monthCache[_monthKey(month)]?.events ??
        (_isOnScreen(month) ? _monthEvents : const <ChildEvent>[]);
    final eventsF = _settings.childAgendaEnabled
        ? _orKeep(
            () => ds.fetchChildEvents(DateTime(month.year, month.month, 1),
                DateTime(month.year, month.month + 1, 0)),
            keep)
        : Future.value(const <ChildEvent>[]);
    await Future.wait([rowsF, frozenF, eventsF]);
    return _MonthData(
        rows: await rowsF, frozen: await frozenF, events: await eventsF);
  }

  /// Everything the screen reads that does not depend on the month, in two
  /// waves: the invite nudge and the pending list need the members and the
  /// reader's profile first.
  Future<_ContextData> _readContext() async {
    final ds = widget.dataSource;
    final membersF = ds.fetchMembers();
    final ownProfileF = ds.fetchOwnProfile();
    final upcomingF = ds.fetchUpcoming(_today, nextHandoffWindowDays + 1);
    // Best-effort: a family whose roles fail to load still gets its
    // calendar, just without the "(Mãe)" suffix.
    final rolesF = _orKeep(ds.fetchRoles, _roles);
    // F-70: the plan-end strip's one fact. Best-effort like the avisos: a
    // calendar must not fail to draw because the strip could not decide.
    final lastPlannedDayF = _orKeep(ds.fetchLastPlannedDay, _lastPlannedDay);
    // F-07: the children name the lanes; read for a per-child plan — and,
    // since U-61, whenever the module is on: with exactly one child the
    // calendar says the name where it said "a criança" (`_singleChildName`).
    // Best-effort like the avisos.
    final perChild = _family?.isPerChild ?? false;
    final childrenF = perChild || _settings.childAgendaEnabled
        ? _orKeep(ds.fetchChildren, _children)
        : Future.value(const <Child>[]);
    final yesterday = DateTime(_today.year, _today.month, _today.day - 1);
    final yesterdayRowsF = perChild
        ? _orKeep(() => ds.fetchUpcoming(yesterday, 0), _yesterdayRows)
        : Future.value(const <CareSchedule>[]);
    // F-52: today's avisos, and yesterday's row — the second end of a
    // handover happening today. `_upcoming` starts at today, so yesterday is
    // in `_daysByIso` on most days and MISSING on the 1st of a month; a
    // carer whose eligibility depends on it would silently lose the action
    // once a month, which is exactly the kind of defect nobody reports.
    // Both reads are best-effort: a calendar must not fail to draw because
    // an aviso could not be counted.
    final todayNoticesF =
        _orKeep(() => ds.fetchDayNotices(_today), _todayNotices);
    final yesterdayRowF = _orKeep(() => ds.fetchDay(yesterday), _yesterdayRow);
    await Future.wait([
      membersF,
      ownProfileF,
      upcomingF,
      rolesF,
      lastPlannedDayF,
      childrenF,
      yesterdayRowsF,
      todayNoticesF,
      yesterdayRowF,
    ]);
    final members = await membersF;
    final ownProfile = await ownProfileF;

    // T-76: the nudge's own fact, asked only when the nudge could show at
    // all — a family whose second seat is filled never pays for the read.
    // It rides INSIDE the load for the same reason the rule refuses to run
    // while loading: an answer that arrives after the frame is a prompt
    // that blinks.
    final nudgeApplies = inviteNudgeApplies(
      isLoading: false,
      isAdmin: ownProfile?.isAdmin ?? false,
      activeMemberCount: members.where((m) => !m.hasLeft).length,
    );
    // Best-effort, and it fails towards SHOWING: the growth loop's only
    // prompt must not disappear because one bounded read did. The worst case
    // is an admin told to invite somebody they already invited.
    final openInvitationF = nudgeApplies
        ? _orKeep(ds.hasOpenInvitation, false)
        : Future.value(false);
    // U-60: best-effort like the avisos — the strip may wait for the next
    // load, the calendar may not.
    final pendingForMeF = ownProfile != null && !ownProfile.isViewer
        ? _orKeep(() => ds.fetchPendingForMe(ownProfile.id), _pendingForMe)
        : Future.value(const <SwapRequest>[]);
    // F-117: best-effort too — the line is an offer, never a reason for
    // the calendar not to draw.
    final mySentF = ownProfile != null &&
            !ownProfile.isViewer &&
            widget.pendingSummary != null
        ? _orKeep(() => ds.fetchSentRequests(ownProfile.id), _mySent)
        : Future.value(const <SwapRequest>[]);
    await Future.wait([openInvitationF, pendingForMeF, mySentF]);

    return _ContextData(
      members: members,
      roles: await rolesF,
      ownProfile: ownProfile,
      upcoming: await upcomingF,
      openInvitation: await openInvitationF,
      lastPlannedDay: await lastPlannedDayF,
      children: await childrenF,
      yesterdayRows: await yesterdayRowsF,
      pendingForMe: await pendingForMeF,
      mySent: await mySentF,
      todayNotices: await todayNoticesF,
      yesterdayRow: await yesterdayRowF,
    );
  }

  /// Keeps [data] for [month] unless a newer read of it is already kept, or
  /// the read started before the last full reload.
  void _storeMonth(DateTime month, _MonthData data, int seq) {
    if (seq < _cacheFloor) return;
    final key = _monthKey(month);
    final kept = _monthCache[key];
    if (kept != null && kept.seq > seq) return;
    _monthCache[key] = data..seq = seq;
  }

  /// Whether a read of [month] numbered [seq] may replace the rows on screen:
  /// the month is still the visible one and nothing newer is shown.
  bool _mayShow(DateTime month, int seq) =>
      month.year == _visibleMonth.year &&
      month.month == _visibleMonth.month &&
      seq > _shownSeq;

  /// Puts [data] on screen as [month]'s rows. Call inside setState.
  void _showMonthData(DateTime month, _MonthData data, int seq) {
    _serverGridArrived();
    _monthRows = data.rows;
    _monthFrozen = data.frozen;
    _monthEvents = data.events;
    _loadedMonth = month;
    _shownSeq = seq;
    _monthLoading = false;
  }

  /// The full reload: both halves, side by side. Every caller but the swipe.
  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    final seq = ++_loadSeq;
    // Captured once: a swipe during the load must not date one month's rows
    // as another's.
    final month = _visibleMonth;
    if (!_settingsRead) unawaited(_loadHorizonInputs());
    // T-106: whatever asked for this reload (a write, a Realtime event, the
    // poll) may have changed any month — the others are read again, never
    // served from before it.
    _cacheFloor = seq;
    _monthCache.removeWhere((key, _) => key != _monthKey(month));
    try {
      final monthF = _readMonth(month);
      final contextF = _readContext();
      await Future.wait([monthF, contextF]);
      final data = await monthF;
      final ctx = await contextF;
      if (!mounted) return;
      _storeMonth(month, data, seq);
      final showMonth = _mayShow(month, seq);
      final showContext = seq > _contextSeq;
      if (!showMonth && !showContext) return;
      if (showContext) _contextSeq = seq;
      setState(() {
        if (showContext) {
          _members = ctx.members;
          _roles = ctx.roles;
          _children = ctx.children;
          _yesterdayRows = ctx.yesterdayRows;
          if (_lane != null && !ctx.children.any((c) => c.id == _lane)) {
            _lane = null;
          }
          _ownProfile = ctx.ownProfile;
          _upcomingRows = ctx.upcoming;
          _todayNotices = ctx.todayNotices;
          _pendingForMe = [
            for (final r in ctx.pendingForMe)
              if (!dateOnly(r.scheduleDate).isBefore(dateOnly(_today))) r
          ]..sort((a, b) => a.scheduleDate.compareTo(b.scheduleDate));
          _mySent = ctx.mySent;
          _yesterdayRow = ctx.yesterdayRow;
          _lastPlannedDay = ctx.lastPlannedDay;
          _openInvitation = ctx.openInvitation;
        }
        if (showMonth) _showMonthData(month, data, seq);
        _applyLaneView();
        _loading = false;
        _loadError = null;
      });
      _openPendingPlan();
      if (showMonth) {
        _openPendingDay(seq);
        _afterMonthRead(month);
      }
      // F-115: whatever asked for this reload may have answered a request.
      if (_preview) unawaited(_refreshPreview());
      if (!showContext) return;
      final ownProfile = ctx.ownProfile;
      // U-28: the account button in every tab's app bar wears this.
      AccountScope.identityOf(context)?.adopt(
          fullName: ownProfile?.fullName, colorSlot: ownProfile?.colorSlot);
      unawaited(_refreshOnboarding(ownProfile, ctx.members));
      if (ownProfile != null) unawaited(_loadPushReach(ownProfile.id));
      unawaited(_loadHandoffReminder());
      // T-76 — the impression the Flutter port lost: `invite_nudge_shown` fed
      // Umami until the 23/08/2026 cutover and then simply stopped, leaving
      // the one loop that brings a new adult into the product unmeasured.
      // Fired where the answer is KNOWN (never from `build`) and once per app
      // session, the scope the pre-cutover series was counted in.
      // U-61: the plan nudge stands in front of it while the first run is on,
      // and that is only known once the onboarding signals have landed — so
      // with a service in play [_refreshOnboarding] fires it, after them.
      if (widget.onboarding == null || _onboardingSignals != null) {
        _trackInviteNudgeShown();
      }
    } catch (e) {
      if (!mounted) return;
      // T-106: a failure is news only for the month still on screen, and
      // only while nothing newer has answered for it.
      if (!_mayShow(month, seq)) return;
      await _loadFailed(e, month);
    }
  }

  /// The swipe's load: the month alone. A cached month is on screen in the
  /// same frame and re-read in silence (owner, 09/10/2026); any other waits
  /// one parallel round trip under the grid's skeleton.
  Future<void> _loadMonth(DateTime month) async {
    final seq = ++_loadSeq;
    final cached = _monthCache[_monthKey(month)];
    setState(() {
      if (cached != null) {
        _showMonthData(month, cached, cached.seq);
        _applyLaneView();
        _loadError = null;
      } else {
        // Nothing of this month is on screen yet: any read of it may show.
        _shownSeq = 0;
        _monthLoading = true;
      }
    });
    try {
      final data = await _readMonth(month);
      if (!mounted) return;
      _storeMonth(month, data, seq);
      if (!_mayShow(month, seq)) return;
      setState(() {
        _showMonthData(month, data, seq);
        _applyLaneView();
        _loadError = null;
      });
      _openPendingDay(seq);
      _afterMonthRead(month);
    } catch (e) {
      if (!mounted || !_mayShow(month, seq)) return;
      await _loadFailed(e, month);
    }
  }

  /// What every successful read of the month on screen does after painting
  /// it: date the strip, keep T-18's device copy, read the neighbours.
  void _afterMonthRead(DateTime month) {
    final readAt = DateTime.now();
    widget.connectivity?.loadedData(readAt);
    // T-18: only the CURRENT month is worth a device copy — the door-of-the-
    // school moment is today and this week, and one month keeps the copy
    // small and its purpose obvious.
    if (isCurrentMonth(month, _today) && _isOnScreen(month)) {
      unawaited(widget.offlineCache?.save(OfflineCalendarSnapshot(
        savedAt: readAt,
        month: month,
        members: _members,
        roles: _roles,
        days: _monthRows,
        frozen: _monthFrozen,
        ownProfile: _ownProfile,
        upcoming: _upcomingRows,
      )));
    }
    _prefetchAround(month);
  }

  /// T-106: the months either side of [month], read ahead so the next swipe
  /// paints at once — never past the F-39 horizon, never twice at a time.
  void _prefetchAround(DateTime month) {
    for (final step in const [-1, 1]) {
      final next = DateTime(month.year, month.month + step);
      final key = _monthKey(next);
      if (_monthCache.containsKey(key) || _prefetching.contains(key)) continue;
      if (!canPageToMonth(next, _horizonDate)) continue;
      unawaited(_prefetch(next));
    }
  }

  Future<void> _prefetch(DateTime month) async {
    final key = _monthKey(month);
    _prefetching.add(key);
    final seq = ++_loadSeq;
    try {
      final data = await _readMonth(month);
      if (!mounted) return;
      _storeMonth(month, data, seq);
      // The neighbour page paints from the cache while the finger drags it
      // in — and a swipe that landed on this month before its own read
      // answered gets these rows in the meantime.
      setState(() {
        if (_mayShow(month, seq)) {
          _showMonthData(month, data, seq);
          _applyLaneView();
        }
      });
    } catch (_) {
      // A prefetch is a guess: the swipe reads the month for itself.
    } finally {
      _prefetching.remove(key);
    }
  }

  /// A load that failed for [month]. T-18: offline, the month keeps what is
  /// on screen (the strip dates it) or the device's copy; anything else says
  /// so.
  Future<void> _loadFailed(Object e, DateTime month) async {
    _settleServerGridWait();
    final l = AppL10n.of(context).l;
    final raw = e.toString();
    final offline = isNetworkFailure(raw);
    var monthOnScreen = _isOnScreen(month);
    if (offline && !monthOnScreen) {
      monthOnScreen = await _adoptCopyOf(month);
      if (!mounted) return;
    }
    setState(() {
      _loading = false;
      // T-18: before, the F-23 poll's first failure with no signal replaced
      // a perfectly good month with an error banner — the calendar went
      // blank at the exact moment the reader needed it. What was read stays;
      // the shell's strip says how old it is.
      if (offline && monthOnScreen) {
        _monthLoading = false;
        _loadError = null;
        return;
      }
      _monthLoading = false;
      _loadError = isSessionExpired(raw)
          ? sessionExpiredMessage(l)
          : offline
              ? l[KApp.offlineMonthNotLoaded]
              : l[KApp.errCalendarLoad];
    });
  }

  // ── U-23: first-run onboarding ──────────────────────────────────────────

  /// The checklist's own signal for "days are planned" costs a query; the
  /// month already in hand answers it for free whenever it is not empty
  /// (the web ORs exactly the same way).
  OnboardingSignals? get _effectiveSignals => _onboardingSignals?.copyWith(
      hasAnyPlannedDay:
          _onboardingSignals!.hasAnyPlannedDay || _daysByIso.isNotEmpty);

  /// Owner's QA of 3.1.10 (06/10/2026) — ONE system strip at a time over the
  /// calendar. On a first opening the notifications offer, the checklist, the
  /// handoff nudge and the shell's "Abrir no app" all stood above the grid
  /// and left it a single week. The order is the owner's: notifications, then
  /// the first steps, then the rest; the next one shows once the one before
  /// is answered or sent away. The day's own strips (a request, an aviso) are
  /// not in this queue — they are about today.
  _SystemStrip? get _systemStrip {
    if (_showPushToday) return _SystemStrip.pushToday;
    if (_showChecklist) return _SystemStrip.checklist;
    if (_showHandoffNudge) return _SystemStrip.handoffNudge;
    // U-76: a hole in the middle of the plan. Before the plan's end: it has
    // a ✕ (U-54's rhythm), and the plan-end strip has none.
    if (_planHole != null) return _SystemStrip.planHole;
    // F-122: an offer, so after everything that says something is missing.
    if (_showHandoffOffer) return _SystemStrip.handoffOffer;
    // U-62: the plan's end is a STATE, but it is also a push + in-app notice
    // (F-70, D-30/D-7/ended), so it takes its turn in the one slot rather
    // than a second row over the month. LAST: it has no ✕ and stays until the
    // family plans further, so anything ahead of it would never show.
    if (_planEndKind != null) return _SystemStrip.planEnd;
    return null;
  }

  /// Tells the shell, after the frame, whether a system strip is on screen.
  void _reportSystemStrip(bool showing) {
    final notifier = widget.systemStripShowing;
    if (notifier == null || notifier.value == showing) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) notifier.value = showing;
    });
  }

  bool get _showChecklist {
    final signals = _effectiveSignals;
    if (signals == null || _loading || _iAmViewer) return false;
    return OnboardingSteps.shouldShowChecklist(signals,
        reopened: widget.onboarding?.checklistReopened ?? false);
  }

  Future<void> _refreshOnboarding(Member? me, List<Member> members) async {
    final onboarding = widget.onboarding;
    if (onboarding == null || me == null) return;
    final signals =
        await onboarding.loadSignals(me: me, members: members);
    if (!mounted) return;
    setState(() => _onboardingSignals = signals);
    _trackInviteNudgeShown();

    // U-58: the invitee's welcome comes FIRST, only in the session where the
    // invitation was claimed (taken once), and the tour follows it. While it
    // is open a poll's refresh must not start the tour over it.
    final welcome = onboarding.takeInviteeWelcome();
    if (welcome != null) {
      _welcomeOpen = true;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final analytics = widget.analytics;
      if (analytics != null) {
        unawaited(analytics.trackEventOnce(AnalyticsEvents.inviteeWelcomeView,
            props: {
              'channel': analytics.channel,
              'member': InviteeWelcomeRules.memberProp(viewer: me.isViewer),
            }));
      }
      await showInviteeWelcomeSheet(context,
          welcome: welcome, viewer: me.isViewer);
      _welcomeOpen = false;
      if (!mounted) return;
    }

    // U-61 (owner, 07/10/2026): ONE first run per role. The invitee's is the
    // welcome above — what they see, what the others see, what the record
    // holds — and the Hoje card names the request waiting for them; the
    // founder's tour ("é por aqui que se sai de um calendário vazio") and
    // checklist are not theirs. The tour stays one tap away on the profile,
    // so the stamp is written as if it had been offered — which it was.
    if (me.joinedViaInvite) {
      if (!_tourShown && me.onboardingTourSeenAt == null) {
        _tourShown = true;
        await onboarding.markTourSeen();
      }
      return;
    }

    // The tour runs ONCE, on the first authenticated session, and hands over
    // to the checklist when it ends — the web's FinishTour does the same.
    // (Explicit replays arrive through [_onTourReplayRequested] now.)
    if (!_tourShown &&
        !_welcomeOpen &&
        widget.tourKeys != null &&
        me.onboardingTourSeenAt == null) {
      _tourShown = true;
      // U-29: the launcher banner the setState above may have inserted shifts
      // the whole column AFTER the spotlight would measure its targets — let
      // the frame settle first, or the holes light where things WERE.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      await _runTour();
      await onboarding.markTourSeen();
      if (mounted && _showChecklist) await _openChecklist();
    }
  }

  /// The tour, counted: finished or skipped (U-61).
  Future<void> _runTour() async {
    final finished = await showGuidedTour(
        context: context, keys: widget.tourKeys!, childName: _singleChildName);
    final analytics = widget.analytics;
    if (analytics != null) {
      unawaited(analytics.trackEvent(AnalyticsEvents.tourEnded,
          props: {'outcome': finished ? 'finished' : 'skipped'}));
    }
  }

  /// U-61 — the F-31 impression, from the state the card is drawn from, once
  /// per session (`trackEventOnce`). The plan nudge in front of it is part of
  /// that state, so a founder who sees "Planejar" is not counted as having
  /// seen "Convidar".
  void _trackInviteNudgeShown() {
    final analytics = widget.analytics;
    if (analytics == null || !_inviteNudgeShowing) return;
    unawaited(analytics.trackEventOnce(AnalyticsEvents.inviteNudgeShown,
        props: analyticsFunnelProps(channel: analytics.channel)));
  }

  /// U-61: the founder is still inside the first run (core rule) — the
  /// push strip and the invite nudge wait behind the plan. Never a viewer's.
  bool get _firstRunActive {
    final signals = _effectiveSignals;
    return signals != null &&
        !_iAmViewer &&
        OnboardingSteps.firstRunActive(signals);
  }

  bool get _planNudgeShowing => showPlanNudge(
        isLoading: _loading,
        firstRunActive: _firstRunActive,
        // No signals yet reads as "planned": the nudge waits for the facts
        // rather than flashing over a family that has a plan.
        hasAnyPlannedDay: _effectiveSignals?.hasAnyPlannedDay ?? true,
        isViewer: _iAmViewer,
      );

  bool get _inviteNudgeShowing =>
      !_planNudgeShowing &&
      showInviteNudge(
        isLoading: _loading,
        isAdmin: _ownProfile?.isAdmin ?? false,
        // F-56: a pending member counts — the nudge is "reach out", and a
        // caregiver already on the calendar was reached.
        activeMemberCount: _assignableMembers.length,
        // T-76: so was somebody with an invitation still in their inbox.
        hasOpenInvitation: _openInvitation,
      );

  /// U-61 — the Hoje card's "Planejar": the wizard, counted apart from the
  /// menu's and the empty-month strip's door (`plan-nudge-click`).
  void _onPlanNudgeTap() {
    final analytics = widget.analytics;
    if (analytics != null) {
      unawaited(analytics.trackEvent(AnalyticsEvents.planNudgeClick,
          props: analyticsFunnelProps(channel: analytics.channel)));
    }
    unawaited(_openWizard());
  }

  /// One listener, two requests — each guarded by its own flag, so a ping for
  /// one never runs the other by accident.
  void _onOnboardingPing() {
    unawaited(_onTourReplayRequested());
    unawaited(_onChecklistReopenRequested());
  }

  /// U-29 (owner-reported, round 3) — the deterministic reopen path. The
  /// profile's "Rever os primeiros passos" raised the session flag and
  /// cleared the stored dismissal, but nothing told this State — alive in
  /// the shell's IndexedStack — to look again, so the banner only appeared
  /// when a background reload happened to coincide. The service notifies
  /// now, and this reloads the signals so [_showChecklist] flips at once.
  Future<void> _onChecklistReopenRequested() async {
    final onboarding = widget.onboarding;
    final me = _ownProfile;
    if (onboarding == null || me == null || !onboarding.checklistReopened) {
      return;
    }
    // Consumed up front: a second ping mid-flight must not open two sheets.
    final openSheet = onboarding.checklistOpenRequested;
    onboarding.checklistOpenRequested = false;
    final signals = await onboarding.loadSignals(me: me, members: _members);
    if (!mounted) return;
    setState(() => _onboardingSignals = signals);
    if (!openSheet) return;
    // U-29 round 5 (owner): the profile button promises the first steps, not
    // a launcher to tap — land with the checklist sheet OPEN; the banner
    // stays behind as the way back in.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _openChecklist();
  }

  /// U-29 — the deterministic replay path. Before, the flag was only read
  /// inside `_load`, which does not run when the user navigates back from the
  /// profile (this State stays alive in the shell's IndexedStack), so "Ver o
  /// tour de novo" waited for a background refresh — and a second replay in
  /// the same session was blocked by `_tourShown` outright.
  Future<void> _onTourReplayRequested() async {
    final onboarding = widget.onboarding;
    if (onboarding == null ||
        !onboarding.tourReplayRequested ||
        widget.tourKeys == null) {
      return;
    }
    onboarding.tourReplayRequested = false;
    _tourShown = true;
    // Let the navigation back to this tab land before measuring targets.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _runTour();
    await onboarding.markTourSeen();
  }

  Future<void> _openChecklist() async {
    final signals = _effectiveSignals;
    if (signals == null) return;
    final action =
        await showOnboardingChecklist(context: context, signals: signals);
    if (!mounted || action == null) return;
    // U-61: which step the first run is actually taken through.
    final analytics = widget.analytics;
    if (analytics != null) {
      unawaited(analytics.trackEvent(AnalyticsEvents.checklistAction, props: {
        'step': switch (action) {
          OnboardingAction.invite => 'invite',
          OnboardingAction.plan => 'plan',
          OnboardingAction.explainSwaps => 'swaps',
          OnboardingAction.replayTour => 'tour',
        },
      }));
    }
    switch (action) {
      case OnboardingAction.invite:
        widget.onOpenFamily?.call();
      case OnboardingAction.plan:
        await _openWizard();
      case OnboardingAction.explainSwaps:
        await _explainSwaps();
      case OnboardingAction.replayTour:
        if (widget.tourKeys == null) return;
        await _runTour();
    }
  }

  /// Opening the explanation IS completing the step — stamped BEFORE the sheet
  /// renders, so a reader who closes it immediately still gets the credit.
  Future<void> _explainSwaps() async {
    await widget.onboarding?.markSwapExplanationSeen();
    if (!mounted) return;
    setState(() => _onboardingSignals =
        _onboardingSignals?.copyWith(hasOpenedSwapExplanation: true));
    await showHowSwapsWork(context);
  }

  Future<void> _dismissChecklist() async {
    // U-29 (owner-reported bug): the reopen flag is what keeps a reopened
    // checklist visible past `allDone`, and nothing ever cleared it — so the
    // ✕ stamped the dismissal and the banner came straight back, for the
    // rest of the session. Dismissing answers the reopen too.
    widget.onboarding?.checklistReopened = false;
    await widget.onboarding?.markChecklistDismissed();
    if (!mounted) return;
    setState(() => _onboardingSignals =
        _onboardingSignals?.copyWith(checklistDismissed: true));
  }

  int _pageForMonth(DateTime month) =>
      _basePage +
      (month.year * 12 + month.month) -
      (_anchorMonth.year * 12 + _anchorMonth.month);

  void _bounceBack() {
    _pageController.animateToPage(_pageForMonth(_visibleMonth),
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Future<void> _onPageChanged(int page) async {
    final month = _monthForPage(page);
    // The bounce-back below re-fires with the month already shown — no-op.
    if (month.year == _visibleMonth.year && month.month == _visibleMonth.month) {
      return;
    }
    // F-39 mirror of the web's NextMonth: paging stops at the family's
    // planning horizon with the tier message instead of advancing. The
    // horizon check comes BEFORE the guard, same order as NextMonth.
    if (!canPageToMonth(month, _horizonDate)) {
      showAppSnack(context, _horizonSentence(AppL10n.of(context).l));
      _bounceBack();
      return;
    }
    // F-100: a selection SURVIVES the month change — a school vacation runs
    // from December into January. The month being left is remembered, so
    // the sheets still know its days.
    if (_isSelectionMode) {
      _selectionDays.addAll(_daysByIso);
      _selectionFrozen.addAll(_frozenByIso);
    }
    setState(() => _visibleMonth = month);
    _loadMonth(month);
    if (_preview) unawaited(_previewEdgeArrived(month));
  }

  /// The F-39 tier message — the paging bounce's snack, and the sentence the
  /// U-40 strip prints when the month on screen fell beyond the horizon.
  String _horizonSentence(Localization l) => _isPremiumForPaging
      ? l.format(K.horizonPremium, [_settings.calendarMonthsPremium])
      : l.format(K.horizonFree, [
          _settings.calendarMonthsFree,
          _settings.calendarMonthsPremium,
        ]);

  /// U-40: what the visible month says under its grid. Decided in core;
  /// the load error branch never reaches the grid, so it is not an input.
  EmptyMonthPrompt get _emptyPrompt => emptyMonthPrompt(
        visibleMonth: _visibleMonth,
        today: _today,
        horizonDate: _horizonDate,
        hasPlannedDays: _daysByIso.isNotEmpty,
        loading: _loading || _monthLoading,
      );

  List<MemberView> get _memberViews =>
      _members.map((m) => m.toView()).toList(growable: false);

  /// F-56: who a day can be planned for — active members AND pending ones
  /// (invited, not yet joined). Only the S-11 tombstone is left out. The
  /// swap workflow is a different question, answered per day by the sheet.
  List<Member> get _assignableMembers =>
      _members.where((m) => !m.hasLeft && !m.isViewer).toList();

  /// F-137: one caregiver with an account — no request to send, answer or
  /// undo, so the doors to the workflow stay out of the screen.
  bool get _soloFamily => isSoloFamily(_memberViews);

  /// F-50: I am a Visualizador — the calendar reads, and offers nothing to
  /// write (the server refuses it anyway).
  bool get _iAmViewer => _ownProfile?.isViewer == true;

  /// U-61 (owner, 07/10/2026): the child's name where the screen said "a
  /// criança" — only with EXACTLY one child (`ChildRules.singleName`), and
  /// only while the module is on; otherwise null, and the generic word stays.
  String? get _singleChildName => _settings.childAgendaEnabled
      ? ChildRules.singleName([for (final c in _children) c.firstName])
      : null;

  /// Owner's QA of 3.1.10: in selection mode a tap marks or unmarks ONE day —
  /// so alternate days are three taps. A run of days is a drag
  /// ([_onDragSelect]); on the web, Shift+click also closes a run from the
  /// last day clicked.
  void _toggleDaySelection(DateTime date) {
    final d = dateOnly(date);
    final from = _lastPicked;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    setState(() {
      // A tap means no press is under way — even one whose grid was rebuilt
      // before the finger lifted, so its end never arrived.
      _barAtPress = null;
      _lastPicked = d;
      if (shift && from != null && from != d) {
        _selectedDays.addAll(selectionRange(from, d, horizon: _horizonDate));
        return;
      }
      if (!_selectedDays.remove(d)) _selectedDays.add(d);
      if (_selectedDays.isEmpty) _forgetSelectionMonths();
    });
  }

  /// Owner's QA of 3.1.10 — press and DRAG: the day the press started on, and
  /// the selection as it was before it (so dragging back takes days out
  /// again). Both null when no drag is under way.
  DateTime? _dragAnchor;
  Set<DateTime>? _dragBase;

  /// Owner's QA of 3.1.14: a press that STARTS on a day already selected
  /// takes days out — the press alone unmarks it, and the drag unmarks the
  /// run — the same gesture as adding, in reverse.
  bool _dragRemoves = false;

  /// The last day picked by a tap or a press — where a Shift+click run
  /// starts.
  DateTime? _lastPicked;

  /// Owner's report (21/10/2026): whether the action bar was up when the
  /// press began, held until the finger lifts. The bar takes height from the
  /// grid, which sizes its cells to what is left (U-28) — so a bar that
  /// mounted on the press shrank every row under a finger that had not
  /// moved, and the next move event read a day further down: a press on the
  /// 22nd, held still, selected the 22nd to the 29th. Null when no press is
  /// under way, and then the bar follows the selection.
  bool? _barAtPress;

  bool get _showSelectionBar => _barAtPress ?? _isSelectionMode;

  /// The finger is over [date] while pressing: the selection is what it was
  /// before the press plus every day from the press to here. It stops at the
  /// month's edge (the grid maps no further) and at the planning horizon.
  void _onDragSelect(DateTime date) {
    final anchor = _dragAnchor;
    final base = _dragBase;
    if (anchor == null || base == null) return;
    final run = selectionRange(anchor, date, horizon: _horizonDate);
    final next = _dragRemoves ? base.difference(run.toSet()) : {...base, ...run};
    if (next.length == _selectedDays.length && next.containsAll(_selectedDays)) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _selectedDays
        ..clear()
        ..addAll(next);
      _lastPicked = dateOnly(date);
    });
  }

  void _onDragEnd() {
    // The finger is up: the bar may now take its height from the grid.
    final barHeld = _barAtPress != null;
    _barAtPress = null;
    _dragAnchor = null;
    _dragBase = null;
    _dragRemoves = false;
    if (_selectedDays.isEmpty) _forgetSelectionMonths();
    if (barHeld && mounted) setState(() {});
  }

  /// F-100: the days and open requests of the months the selection already
  /// crossed — the sheets read a selection that spans months from these plus
  /// the month on screen.
  final Map<String, CareSchedule> _selectionDays = {};
  final Map<String, SwapRequest> _selectionFrozen = {};

  Map<String, CareSchedule> get _selDaysByIso =>
      {..._selectionDays, ..._daysByIso};
  Map<String, SwapRequest> get _selFrozenByIso =>
      {..._selectionFrozen, ..._frozenByIso};

  void _forgetSelectionMonths() {
    _dragAnchor = null;
    _dragBase = null;
    _barAtPress = null;
    _lastPicked = null;
    _selectionDays.clear();
    _selectionFrozen.clear();
  }

  /// F-07 (owner's QA, 29/09/2026) — *Todas* reads, a child's lane writes.
  /// A write started in *Todas* says to pick the child above, and returns
  /// true when it did (the caller stops).
  bool _refuseWriteInTodas() {
    if (!_perChild || _lane != null) return false;
    showAppSnack(context, AppL10n.of(context).l[KApp.calLanePickFirst]);
    return true;
  }

  void _selectLane(int? lane) {
    if (lane == _lane) return;
    setState(() {
      _lane = lane;
      // A selection belongs to the lane it was made in.
      _selectedDays.clear();
      _forgetSelectionMonths();
      _applyLaneView();
    });
  }

  /// Mirror of LongPressDay: a press ADDS the day — unless it is already
  /// selected, and then it takes it out (owner's QA of 3.1.14).
  Future<void> _onDayLongPress(DateTime date) async {
    // F-115: the preview selects nothing — it is a picture of a proposal.
    if (_iAmViewer || _preview) return;
    if (_refuseWriteInTodas()) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _barAtPress = _showSelectionBar;
      // Owner's QA of 3.1.10: the press may become a drag — remember where
      // it started and what was selected before it.
      final d = dateOnly(date);
      _dragBase = {..._selectedDays};
      _dragAnchor = d;
      _lastPicked = d;
      _dragRemoves = _selectedDays.contains(d);
      if (_dragRemoves) {
        _selectedDays.remove(d);
      } else {
        _selectedDays.add(d);
      }
    });
  }

  void _onDayTap(DateTime date) {
    if (_preview) {
      _onPreviewTap(date);
      return;
    }
    if (_isSelectionMode) {
      HapticFeedback.selectionClick();
      _toggleDaySelection(date);
      return;
    }
    _openDayAsTapped(date);
  }

  /// What a tap on [date]'s cell opens — also a day cited in the Conversa.
  Future<void> _openDayAsTapped(DateTime date,
      {bool askSwap = false, bool focusAccounts = false}) async {
    if (!await _awaitServerGrid()) return;
    // F-07: in *Todas* the day is every child's — read it whole.
    if (_perChild && _lane == null) {
      await _openAllChildrenDay(date, focusAccounts: focusAccounts);
      return;
    }
    // Web parity (HandleDayClick): a day with a pending request opens the
    // frozen panel instead of the editor — for everyone, admins included.
    final frozen = _frozenByIso[CareSchedule.isoDate(date)];
    if (frozen != null) {
      _openFrozenDay(frozen);
      return;
    }
    _openDay(date, askSwap: askSwap, focusAccounts: focusAccounts);
  }

  /// U-60: "Pedir troca de um dia" — which day, then that day's sheet with
  /// the request armed: the SAME sheet and field a tap on the cell opens.
  /// F-08: "Exportar para outro calendário" — the period the reader is
  /// looking at, and the family the screen already holds.
  Future<void> _openExport() async {
    final family = _family;
    if (family == null) return;
    await showCalendarExportSheet(
      context,
      dataSource: widget.dataSource,
      family: family,
      members: _members,
      children: _children,
      me: _ownProfile,
      allowed: !_settings.calendarExportPremiumOnly ||
          Family.isPremiumFamily(family, DateTime.now().toUtc()),
      agendaEnabled: _settings.childAgendaEnabled,
      visibleMonth: _visibleMonth,
      onOpenPlan: widget.onOpenPlanForExport,
    );
  }

  Future<void> _askSwapFromMenu() async {
    if (_refuseWriteOffline() || _refuseWriteInTodas()) return;
    final l = AppL10n.of(context).l;
    final today = dateOnly(_today);
    final picked = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: today,
      lastDate: DateTime(today.year + 2, 12, 31),
      helpText: l[KApp.calAskSwapPick],
    );
    if (picked == null || !mounted) return;
    _queueDay(picked, askSwap: true);
  }

  Future<void> _openFrozenDay(SwapRequest request) async {
    HapticFeedback.selectionClick();
    final iso = CareSchedule.isoDate(request.scheduleDate);
    final outcome = await showFrozenDaySheet(
      context: context,
      request: request,
      allProfiles: _members,
      ownProfileId: _ownProfile?.id,
      dataSource: widget.dataSource,
      offline: _offline,
      // F-95: the frozen day's own content, read-only (the sheet knows the
      // day is frozen and offers no plan write; a past day keeps its relato).
      // Only for a day this screen holds (a request from another month,
      // reached from the Hoje strip, would open an empty day).
      // F-115: not from the preview — the day on screen is the proposal.
      onViewDay: !_preview && _daysByIso.containsKey(iso)
          ? () => _openDay(request.scheduleDate)
          : null,
      childName: _perChild ? _childName(request.childId) : null,
      // F-07 (PR 4b): the other children's requests of this day, from the
      // same requester to the same approver — approved together.
      siblings: _perChild
          ? [
              for (final r in _monthFrozen)
                if (r.id != request.id &&
                    r.status == request.status &&
                    r.requestingProfileId == request.requestingProfileId &&
                    r.targetProfileId == request.targetProfileId &&
                    CareSchedule.isoDate(r.scheduleDate) == iso)
                  r,
            ]
          : const [],
    );
    if (outcome != null) {
      _load(silent: true);
      if (mounted) {
        showAppSnack(
            context, AppL10n.of(context).l[frozenOutcomeToastKey(outcome)]);
      }
    }
  }

  void _cancelSelection() {
    setState(() {
      _selectedDays.clear();
      _selectionArmed = false;
      _forgetSelectionMonths();
    });
  }

  /// T-18 — the writes that start from the calendar itself do not start
  /// offline. The day and frozen sheets still OPEN (reading a day is the whole
  /// point of this item) and lose their actions instead; these three have
  /// nothing to show but a form, so they say why and stay shut.
  bool _refuseWriteOffline() {
    if (!_offline) return false;
    showAppSnack(context, AppL10n.of(context).l[KApp.offlineWriteBlocked]);
    return true;
  }

  Future<void> _openBulkSheet() async {
    if (_refuseWriteOffline()) return;
    final summary = await showBulkSheet(
      context: context,
      selectedDays: Set.of(_selectedDays),
      daysByIso: _selDaysByIso,
      activeMembers: _assignableMembers,
      today: _today,
      dataSource: widget.dataSource,
      adminBypass: _adminBypass,
      adminOffer: _adminOfferer,
      isPremium: _isPremiumForGate,
      settings: _settings,
      frozenDates: [for (final r in _selFrozenByIso.values) r.scheduleDate],
      myProfile: _ownProfile,
      allProfiles: _members,
      childId: _lane,
    );
    if (summary != null) {
      // Mirror of FinishBulkSave: the selection clears (armed state stays),
      // the month reloads and the summary is the toast.
      setState(() {
        _selectedDays.clear();
        _forgetSelectionMonths();
      });
      _load(silent: true);
      if (mounted) showAppSnack(context, summary);
    }
  }

  /// Mirror of `WorkflowActionableCount`: how many selected days carry an
  /// action for the resolve sheet (awaiting me + sent by me + revertable).
  int get _workflowActionableCount {
    final views = [for (final r in _selFrozenByIso.values) r.toView()];
    final frozenDates = [for (final r in _selFrozenByIso.values) r.scheduleDate];
    var revertable = 0;
    for (final d in _selectedDays) {
      final row = _selDaysByIso[CareSchedule.isoDate(d)];
      if (row != null &&
          !_soloFamily &&
          isRevertCandidate(
            scheduleDate: row.scheduleDate,
            scheduledParentId: row.scheduledParentId,
            actualParentId: row.actualParentId,
            today: _today,
            frozenDates: frozenDates,
            requesterId: _ownProfile?.id,
          )) {
        revertable++;
      }
    }
    return selectedPendingForMe(
                openRequests: views,
                selectedDates: _selectedDays,
                myProfileId: _ownProfile?.id)
            .length +
        selectedSentByMe(
                openRequests: views,
                selectedDates: _selectedDays,
                myProfileId: _ownProfile?.id)
            .length +
        revertable;
  }

  /// F-65: the quick swap the current selection allows, or null when the
  /// bar must not offer it (core decides — two planned parents, equal counts,
  /// every day clean, the requester one of the two). Never non-null together
  /// with [_workflowActionableCount] > 0: that count needs a frozen or an
  /// already-swapped day, and either hides the plan.
  QuickSwapPlan? get _quickSwapPlan => quickSwapPlan(
        selected: [
          for (final d in _selectedDays)
            () {
              final row = _selDaysByIso[CareSchedule.isoDate(d)];
              return QuickSwapDay(
                date: d,
                scheduledParentId: row?.scheduledParentId ?? 0,
                actualParentId: row?.actualParentId,
              );
            }(),
        ],
        requesterId: _ownProfile?.id,
        today: _today,
        frozenDates: [for (final r in _selFrozenByIso.values) r.scheduleDate],
        members: _memberViews,
      );

  Future<void> _openQuickSwap(QuickSwapPlan plan) async {
    if (_refuseWriteOffline()) return;
    final my = _ownProfile;
    if (my == null) return;
    final summary = await showQuickSwapSheet(
      context: context,
      plan: plan,
      daysByIso: _selDaysByIso,
      dataSource: widget.dataSource,
      myProfile: my,
      allProfiles: _members,
      childId: _lane,
    );
    if (summary != null) {
      // Same exit as the bulk sheet: selection clears, month reloads, the
      // summary is the toast.
      setState(() {
        _selectedDays.clear();
        _forgetSelectionMonths();
      });
      _load(silent: true);
      if (mounted) showAppSnack(context, summary);
    }
  }

  Future<void> _openResolveSheet() async {
    if (_refuseWriteOffline()) return;
    final summary = await showResolveSheet(
      context: context,
      selectedDays: Set.of(_selectedDays),
      openRequests: _selFrozenByIso.values.toList(),
      daysByIso: _selDaysByIso,
      today: _today,
      ownProfileId: _ownProfile?.id,
      myProfile: _ownProfile,
      allProfiles: _members,
      dataSource: widget.dataSource,
    );
    if (summary != null) {
      // Mirror of RunBulkWorkflowAsync's close: selection clears, month
      // reloads, the summary is the toast.
      setState(() {
        _selectedDays.clear();
        _forgetSelectionMonths();
      });
      _load(silent: true);
      if (mounted) showAppSnack(context, summary);
    }
  }

  /// [start] is the U-40 strip's: the first day the empty month can still be
  /// planned for. The ⋮ menu and the checklist pass nothing (today).
  // ── U-55: a plan born without a handoff time ────────────────────────────

  /// The strip's rule (`showHandoffNudge`, core) over the window the load
  /// already holds — `[today, today + 91]` plus yesterday — so it costs no
  /// query of its own.
  bool get _showHandoffNudge {
    final me = _ownProfile;
    final familyId = me?.familyId;
    if (me == null || familyId == null || _loading) return false;
    HandoffNudgeDay view(CareSchedule d) => HandoffNudgeDay(
        date: d.scheduleDate,
        effectiveParentId: d.actualParentId ?? d.scheduledParentId,
        hasTime: d.handoffTime != null);
    final yesterday = _yesterdayRow;
    return showHandoffNudge(
      isAdmin: me.isAdmin,
      dismissed: _handoffNudgeDismissed ||
          (widget.handoffNudgePrefs?.isDismissed(familyId) ?? false),
      upcoming: [for (final d in _upcoming) view(d)],
      yesterday: yesterday == null ? null : view(yesterday),
    );
  }

  void _dismissHandoffNudge() {
    final familyId = _ownProfile?.familyId;
    setState(() => _handoffNudgeDismissed = true);
    if (familyId != null) {
      unawaited(widget.handoffNudgePrefs?.dismiss(familyId));
    }
  }

  /// Admin-only by DB rule and by the strip's own rule, and — owner, U-55 —
  /// WITHOUT the admin mode: a handoff time is not a protected field.
  Future<void> _openHandoffRange() async {
    if (_refuseWriteOffline()) return;
    if (_refuseWriteInTodas()) return;
    final summary = await showHandoffRangeSheet(
      context: context,
      dataSource: widget.dataSource,
      today: _today,
      childId: _perChild ? _lane : null,
    );
    if (summary == null || !mounted) return;
    showAppSnack(context, summary);
    _load(silent: true);
  }

  // ── U-76: a hole in the middle of the plan ───────────────────────────────

  /// The nearest hole (`PlanHoleRules.first`, core) over what the load already
  /// holds — `[today, today + 91]` in every lane plus yesterday — so it costs
  /// no query. Every caregiver sees it (any member may plan an empty day, as
  /// with F-70's strip); never a viewer. Quiet on U-54's rhythm once the
  /// reader sent it away (owner, 16/12/2026).
  PlanHole? get _planHole {
    final familyId = _ownProfile?.familyId;
    if (familyId == null || _loading || _iAmViewer || _planHoleDismissed) {
      return null;
    }
    final prefs = widget.planHolePrefs;
    if (prefs != null &&
        InstallHintRules.isQuiet(prefs.read(familyId), DateTime.now())) {
      return null;
    }
    final perChild = _perChild;
    final yesterday = perChild
        ? _yesterdayRows
        : [?_yesterdayRow];
    return PlanHoleRules.first(
      planned: [
        for (final d in [...yesterday, ..._upcomingRows])
          PlanHoleDay(date: d.scheduleDate, childId: d.childId),
      ],
      lanes: perChild ? [for (final c in _children) c.id] : const [null],
      today: _today,
      knownUntil: DateTime(
          _today.year, _today.month, _today.day + nextHandoffWindowDays + 1),
    );
  }

  Widget _planHoleStrip(Localization l, PlanHole hole) {
    final sentence = hole.days == 1
        ? l.format(KApp.calPlanHoleOne, [l.formatDateShort(hole.from)])
        : l.format(KApp.calPlanHoleMany, [
            '${hole.days}',
            l.formatDateShort(hole.from),
            l.formatDateShort(hole.to),
          ]);
    final child = _perChild ? _childName(hole.childId) : null;
    return _oneRowStrip(
      key: CalendarScreen.planHoleStripKey,
      icon: Icons.event_busy_outlined,
      message: child == null
          ? sentence
          : l.format(KApp.calPlanHoleChild, [child, sentence]),
      actionLabel: l[KApp.calPlanEndAction],
      onAction: () => _openPlanHole(hole),
      onDismiss: _dismissPlanHole,
      dismissTooltip: l[KApp.calPlanHoleDismiss],
    );
  }

  void _dismissPlanHole() {
    final familyId = _ownProfile?.familyId;
    setState(() => _planHoleDismissed = true);
    if (familyId != null) {
      unawaited(widget.planHolePrefs?.dismiss(familyId, DateTime.now()));
    }
  }

  /// Owner, 16/12/2026: the bulk editor with the hole's days already chosen
  /// — whoever covers them is picked once, and the rhythm of the plan around
  /// the hole is never touched (the wizard would plan months from there).
  /// Every day of a hole is empty, so the editor writes them directly; in a
  /// per-child plan the hole's lane is put on screen first.
  Future<void> _openPlanHole(PlanHole hole) async {
    if (_refuseWriteOffline()) return;
    if (_perChild && hole.childId != _lane) _selectLane(hole.childId);
    final summary = await showBulkSheet(
      context: context,
      selectedDays: hole.dates.toSet(),
      daysByIso: const {},
      activeMembers: _assignableMembers,
      today: _today,
      dataSource: widget.dataSource,
      adminBypass: _adminBypass,
      adminOffer: _adminOfferer,
      isPremium: _isPremiumForGate,
      settings: _settings,
      myProfile: _ownProfile,
      allProfiles: _members,
      childId: _perChild ? hole.childId : null,
    );
    if (summary == null || !mounted) return;
    _load(silent: true);
    showAppSnack(context, summary);
  }

  // ── F-122: the handoff reminder, offered ─────────────────────────────────

  /// Where the offer could stand at all, before anybody is asked: this phone
  /// rings, the reader is one of those who hand over, and "Agora não" is not
  /// still fresh (U-54's rhythm).
  bool get _mayOfferHandoff {
    if (_ownProfile == null || _iAmViewer || _handoffOfferDismissed) {
      return false;
    }
    if (widget.push?.state != PushState.on) return false;
    final prefs = widget.handoffOfferPrefs;
    return prefs == null ||
        !InstallHintRules.isQuiet(prefs.read(), DateTime.now());
  }

  /// Fire-and-forget, and only where the strip could show: every other reader
  /// costs no query.
  Future<void> _loadHandoffReminder() async {
    if (!_mayOfferHandoff) return;
    try {
      final moment = await widget.dataSource.fetchHandoffMoment();
      if (mounted) setState(() => _handoffReminderOff = moment == null);
    } catch (_) {/* no answer: no offer */}
  }

  /// Answered on another tab: what was saved replaces what this screen read,
  /// and a decline is in the prefs already — the repaint reads it.
  void _onHandoffReminderSignal() {
    if (!mounted) return;
    setState(() {
      if (handoffReminderSignal.saved case final saved?) {
        _handoffReminderOff = saved.moment == null;
      }
    });
  }

  bool get _showHandoffOffer {
    if (!_handoffReminderOff || _loading || _firstRunActive) return false;
    if (!_mayOfferHandoff) return false;
    final yesterday = _perChild ? _yesterdayRows : [?_yesterdayRow];
    return HandoffReminderRules.hasOwnHandoff(
      me: _ownProfile!.id,
      days: handoffReminderDays([...yesterday, ..._upcomingRows]),
      today: _today,
    );
  }

  Widget _handoffOfferStrip(Localization l) => _oneRowStrip(
        key: CalendarScreen.handoffOfferKey,
        icon: Icons.alarm,
        message: l[KApp.handoffReminderStrip],
        actionLabel: l[KApp.handoffReminderStripAction],
        onAction: _openHandoffOffer,
        onDismiss: _dismissHandoffOffer,
        dismissTooltip: l[KApp.handoffReminderLater],
      );

  void _dismissHandoffOffer() {
    setState(() => _handoffOfferDismissed = true);
    unawaited(widget.handoffOfferPrefs?.dismiss(DateTime.now()));
  }

  Future<void> _openHandoffOffer() async {
    if (_refuseWriteOffline()) return;
    final choice = await showHandoffReminderSheet(
      context: context,
      dataSource: widget.dataSource,
      current: null,
      offer: true,
      analytics: widget.analytics,
    );
    if (!mounted) return;
    if (choice == null) {
      _dismissHandoffOffer();
    } else {
      setState(() => _handoffReminderOff = false);
    }
  }

  // ── F-59: a device without push, now that most notices left e-mail ────────

  PushNudgeStep get _pushStep => PushNudgeRules.step(
      state: widget.push?.state ?? PushState.unsupported,
      facts: widget.installFacts);

  void _onPushChanged() {
    if (!mounted) return;
    setState(() {});
    unawaited(_loadHandoffReminder());
  }

  /// Fire-and-forget, and only when the strip could show at all: a device
  /// whose push is on, or that cannot have it, costs no query.
  Future<void> _loadPushReach(int profileId) async {
    if (!_pushStep.isActionable) return;
    try {
      final reach = await widget.dataSource.fetchPushReach(profileId);
      if (mounted) setState(() => _pushReach = reach);
    } catch (_) {/* no answer: the rhythm alone decides */}
  }

  bool get _showPushToday {
    if (_loading || _ownProfile == null) return false;
    final now = DateTime.now();
    var dismissals =
        widget.pushTodayPrefs?.read() ?? InstallHintDismissals.none;
    // This session's dismissal, until the prefs have it (or with no prefs at
    // all). The stored time is in milliseconds, hence the tolerance.
    final session = _pushTodayDismissedAt;
    final stored = dismissals.last;
    if (session != null &&
        (stored == null ||
            session.difference(stored) > const Duration(seconds: 1))) {
      dismissals = dismissals.next(session);
    }
    return PushTodayRules.show(
      step: _pushStep,
      dismissals: dismissals,
      now: now,
      // Unknown reads as "has push": a failed read never chases the reader.
      accountHasPush: _pushReach?.accountHasPush ?? true,
      newestUnreadAt: _pushReach?.newestUnreadAt,
      // U-61: not in the first seconds of a founder's first run.
      firstRunActive: _firstRunActive,
    );
  }

  void _dismissPushToday() {
    final now = DateTime.now();
    setState(() => _pushTodayDismissedAt = now);
    unawaited(widget.pushTodayPrefs?.dismiss(now));
  }

  /// A STATE line like F-70's, not an alert (03/10/2026): as an AppBanner it
  /// took 146 dp between the Hoje card and the month on a Pixel 6 — the
  /// month kept 228 dp of 729, and with the editor's keyboard up the column
  /// overflowed (the Android E2E lane, run 37124944050). One tinted row: the
  /// mark, a short sentence, a one-word action and the ✕ at its full 48 dp
  /// target, which is also the row's height.
  Widget _pushToday(Localization l) {
    final tone = context.tokens.info;
    return Padding(
      key: CalendarScreen.pushTodayKey,
      padding: const EdgeInsets.fromLTRB(
          Spacing.md, Spacing.xs, Spacing.md, Spacing.xs),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsetsDirectional.only(start: Spacing.sm),
        decoration: BoxDecoration(
          color: tone.container,
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Row(
          children: [
            Icon(Icons.notifications_outlined,
                size: 18, color: tone.onContainer),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                l[KApp.pushTodayMessage],
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: tone.onContainer),
              ),
            ),
            // F-09: Notificações is the ONE door to the OS dialog; this strip
            // only points to it.
            if (widget.onOpenNotifications != null)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: tone.onContainer,
                  padding:
                      const EdgeInsets.symmetric(horizontal: Spacing.sm),
                ),
                onPressed: widget.onOpenNotifications,
                child: Text(l[KApp.pushTodayAction]),
              ),
            IconButton(
              onPressed: _dismissPushToday,
              tooltip: l[KApp.pushTodayDismiss],
              color: tone.onContainer,
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
      ),
    );
  }

  // ── F-70: the plan is running out ─────────────────────────────────────────

  /// `ending` / `ended` / null (`PlanEndRules.stripKind`). Every member sees
  /// it — any member may plan an empty day — and it has no close: it is the
  /// calendar's STATE, and it goes away the moment the family plans further.
  /// It is also where a reader lands after the login an e-mail link passes
  /// through (T-64 keeps no destination), so the action has to live here too.
  String? get _planEndKind =>
      _loading ? null : PlanEndRules.stripKind(_lastPlannedDay, _today);

  Widget _planEndStrip(Localization l, String kind) {
    final last = _lastPlannedDay!;
    final tone = context.tokens.info;
    // Owner (29/09/2026): the AppBanner took ~90 dp between the Hoje card
    // and the month and pushed the grid down on a small phone. It is a
    // STATE line, not an alert: one tinted row — the mark, the date, a
    // one-word action at the end — no taller than the action's 48 dp.
    return Padding(
      key: CalendarScreen.planEndStripKey,
      padding: const EdgeInsets.fromLTRB(
          Spacing.md, Spacing.xs, Spacing.md, Spacing.xs),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsetsDirectional.only(start: Spacing.sm),
        decoration: BoxDecoration(
          color: tone.container,
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Row(
          children: [
            Icon(Icons.event_note_outlined, size: 18, color: tone.onContainer),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                l.format(kind == 'ended' ? K.calPlanEnded : K.calPlanEnding,
                    [l.formatDate(last)]),
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: tone.onContainer),
              ),
            ),
            if (!_iAmViewer)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: tone.onContainer,
                  padding:
                      const EdgeInsets.symmetric(horizontal: Spacing.sm),
                ),
                onPressed: () =>
                    _openWizard(start: PlanEndRules.startAfter(last, _today)),
                child: Text(l[KApp.calPlanEndAction]),
              )
            else
              const SizedBox(width: Spacing.sm),
          ],
        ),
      ),
    );
  }

  /// U-62: the one-row shape of the F-59 strip — the mark, the sentence, a
  /// short action and the ✕ at its 48 dp — instead of the AppBanner, which
  /// measured ~140 dp on a 360 dp phone and alone took two weeks off the
  /// month. Same key, same actions.
  Widget _handoffNudge(Localization l) => _oneRowStrip(
        key: const Key('handoff-nudge'),
        icon: Icons.schedule_outlined,
        message: l[K.handoffNudgeMessage],
        actionLabel: l[K.handoffNudgeAction],
        onAction: _openHandoffRange,
        onDismiss: _dismissHandoffNudge,
        dismissTooltip: l[K.handoffNudgeDismiss],
      );

  /// U-62: a viewer's standing note, one row, no button.
  Widget _viewerLine(Localization l) => _oneRowStrip(
        key: const ValueKey('viewer-read-only'),
        icon: Icons.visibility_outlined,
        message: l[KApp.viewerReadOnly],
      );

  /// The one-row tinted strip every system line over the month uses (F-59's
  /// `_pushToday` is its origin): no taller than its 48 dp action, and never
  /// an `AppBanner`, which is a page-level message (U-49) and costs the grid
  /// a week. [onDismiss] draws the ✕; [actionLabel] the short action.
  Widget _oneRowStrip({
    required Key key,
    required IconData icon,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
    VoidCallback? onDismiss,
    String? dismissTooltip,
  }) {
    final tone = context.tokens.info;
    return Padding(
      key: key,
      padding: const EdgeInsets.fromLTRB(
          Spacing.md, Spacing.xs, Spacing.md, Spacing.xs),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: EdgeInsetsDirectional.only(
            start: Spacing.sm, end: onDismiss == null ? Spacing.sm : 0),
        decoration: BoxDecoration(
          color: tone.container,
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: tone.onContainer),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: tone.onContainer),
              ),
            ),
            if (actionLabel != null && onAction != null)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: tone.onContainer,
                  padding:
                      const EdgeInsets.symmetric(horizontal: Spacing.sm),
                ),
                onPressed: onAction,
                child: Text(actionLabel),
              ),
            if (onDismiss != null)
              IconButton(
                onPressed: onDismiss,
                tooltip: dismissTooltip,
                color: tone.onContainer,
                icon: const Icon(Icons.close, size: 18),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openWizard({DateTime? start}) async {
    if (_refuseWriteOffline()) return;
    // F-07: a plan is one child's in a per-child family.
    if (_refuseWriteInTodas()) return;
    final generated = await showWizardSheet(
      context: context,
      activeMembers: _assignableMembers,
      today: _today,
      dataSource: widget.dataSource,
      initialStart: start,
      // F-39: the wizard clamps to the same horizon as the paging.
      maxScheduleDate: _horizonDate,
      isFreeTier: !_isPremiumForPaging,
      // F-51: the "substituir" checkbox is an admin-mode power, like every
      // other clear of a planned day.
      adminBypass: _adminBypass,
      solo: _soloAdmin,
      adminOffer: _adminOfferer,
      analytics: widget.analytics,
      childId: _lane,
    );
    if (generated == true) _load(silent: true);
  }

  /// F-51 "Limpar mês": ONE server-side statement over today → the end of
  /// the displayed month (`monthClearRange`), never the past. The
  /// confirmation spells the exact count and the exact range — the count is
  /// the displayed month's own rows, which is exact because the range never
  /// leaves that month — and says what is kept; the toast is the SERVER's
  /// count, by reason, because only the server saw which rows the trigger's
  /// rules spared. U-27: the confirming action first, the way out after it.
  Future<void> _clearMonth() async {
    if (_refuseWriteOffline()) return;
    if (_refuseWriteInTodas()) return;
    // F-67 Part B: offered to an admin with the mode off. Yes turns it on
    // and carries on into the month's own "apagar N dias?" — activating the
    // mode never deletes anything by itself.
    final offerer = _adminOfferer;
    if (!_adminBypass) {
      if (offerer == null) return;
      final yes =
          await showAdminModeOfferDialog(context, AdminModeAction.clearMonth);
      if (!yes) {
        offerer.decline(AdminModeAction.clearMonth);
        return;
      }
      offerer.accept(AdminModeAction.clearMonth);
      if (!mounted) return;
    }
    final l = AppL10n.of(context).l;
    final range = monthClearRange(visibleMonth: _visibleMonth, today: _today);
    if (range == null) return;
    final fromText = l.formatDate(range.from);
    final toText = l.formatDate(range.to);
    // Only what the server will actually delete: a frozen day (pending
    // request) and a day holding an approved swap are kept by the RPC's
    // WHERE, so they must not be counted as "serão apagados" here either.
    // F-07: the lane on screen — or, in *Todas*, every lane (one row each).
    final lane = _perChild ? _lane : null;
    bool frozenRow(CareSchedule d) => _monthFrozen.any((r) =>
        r.childId == d.childId &&
        CareSchedule.isoDate(r.scheduleDate) ==
            CareSchedule.isoDate(d.scheduleDate));
    final count = [
      for (final d in _monthRows)
        if ((lane == null || d.childId == lane) &&
            !frozenRow(d) &&
            (_soloAdmin ||
                d.actualParentId == null ||
                d.actualParentId == d.scheduledParentId) &&
            !d.scheduleDate.isBefore(range.from) &&
            !d.scheduleDate.isAfter(range.to))
          d,
    ].length;
    if (count == 0) {
      showAppSnack(
          context, l.format(K.calClearMonthNothing, [fromText, toText]));
      return;
    }
    final proceed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l[K.calClearMonthTitle]),
        content: Text(l.format(
            _soloAdmin
                ? (count == 1
                    ? KApp.soloClearMonthBodyOne
                    : KApp.soloClearMonthBodyMany)
                : (count == 1
                    ? K.calClearMonthBodyOne
                    : K.calClearMonthBodyMany),
            [count, fromText, toText])),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(
                  foregroundColor: context.tokens.danger.onContainer),
              child: Text(l[K.bulkYesDelete])),
          TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l[K.commonCancel])),
        ],
      ),
    );
    if (proceed != true || !mounted) return;
    try {
      final result =
          await widget.dataSource
              .clearScheduleRange(range.from, range.to, childId: lane);
      if (!mounted) return;
      _load(silent: true);
      showAppSnack(context, clearRangeSummary(l, result));
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      showAppSnack(
          context,
          isSessionExpired(raw)
              ? sessionExpiredMessage(l)
              : translateSaveError(raw, l[K.errSaveFailed], l));
    }
  }

  /// F-07 (PR 4b) — the other children whose [date] is in the SAME state as
  /// the lane on screen (same planned carer, same real carer, nothing
  /// pending): a swap asked for this child can be asked for them too.
  List<DaySheetSibling> _daySiblings(DateTime date) {
    if (!_perChild || _lane == null) return const [];
    final iso = CareSchedule.isoDate(date);
    final mine = _daysByIso[iso];
    if (mine == null) return const [];
    return [
      for (final c in _children)
        if (c.id != _lane)
          for (final d in _monthRows)
            if (d.childId == c.id &&
                CareSchedule.isoDate(d.scheduleDate) == iso &&
                d.scheduledParentId == mine.scheduledParentId &&
                d.actualParentId == mine.actualParentId &&
                !_monthFrozen.any((r) =>
                    r.childId == c.id &&
                    CareSchedule.isoDate(r.scheduleDate) == iso))
              DaySheetSibling(childId: c.id, childName: c.firstName, day: d),
    ];
  }

  /// F-07 (owner's QA, 29/09/2026) — *Todas*: the whole day, read-only. One
  /// block per child (who has them, the swap, the time, a pending request),
  /// every child's agenda and the day's relatos; "Editar o dia de `criança`"
  /// moves the calendar to that child and opens the day there.
  Future<void> _openAllChildrenDay(DateTime date,
      {bool focusAccounts = false}) async {
    HapticFeedback.selectionClick();
    final iso = CareSchedule.isoDate(date);
    final lanes = [
      for (final c in _children)
        DaySheetLane(
          childId: c.id,
          childName: c.firstName,
          initials: _childInitials[c.id] ?? '',
          day: _monthRows
              .where((d) =>
                  d.childId == c.id &&
                  CareSchedule.isoDate(d.scheduleDate) == iso)
              .firstOrNull,
          frozen: _monthFrozen.any((r) =>
              r.childId == c.id && CareSchedule.isoDate(r.scheduleDate) == iso),
        ),
    ];
    await showDaySheet(
      context: context,
      date: date,
      day: _daysByIso[iso],
      previousDay: null,
      members: _assignableMembers,
      memberViews: _memberViews,
      today: _today,
      dataSource: widget.dataSource,
      ownProfileId: _ownProfile?.id,
      isPremium: _isPremiumForGate,
      settings: _settings,
      myProfile: _ownProfile,
      allProfiles: _members,
      offline: _offline,
      childName: AppL10n.of(context).l[KApp.calLaneAll],
      allLanes: lanes,
      focusAccounts: focusAccounts,
      onEditLane: _iAmViewer
          ? null
          : (childId) {
              _selectLane(childId);
              _openDayAsTapped(date);
            },
    );
  }

  Future<void> _openDay(DateTime date,
      {bool askSwap = false, bool focusAccounts = false}) async {
    HapticFeedback.selectionClick();
    final iso = CareSchedule.isoDate(date);
    final previousIso =
        CareSchedule.isoDate(date.subtract(const Duration(days: 1)));
    final nextIso = CareSchedule.isoDate(
        DateTime(date.year, date.month, date.day + 1));
    final outcome = await showDaySheet(
      context: context,
      date: date,
      day: _daysByIso[iso],
      previousDay: _daysByIso[previousIso],
      nextDay: _daysByIso[nextIso],
      canonicalRoleOf: _canonicalRoleOf,
      daysInMonth: _carerDayCounts(),
      members: _assignableMembers,
      memberViews: _memberViews,
      today: _today,
      dataSource: widget.dataSource,
      adminBypass: _adminBypass,
      adminOffer: _adminOfferer,
      ownProfileId: _ownProfile?.id,
      // F-40 proactive gate wants the REAL entitlement (fail-closed mirror);
      // when the read failed it gets null and the gate steps aside — the
      // trigger's own refusal propagates instead of a wrongful client block.
      isPremium: _isPremiumForGate,
      settings: _settings,
      frozenDates: [for (final r in _frozenByIso.values) r.scheduleDate],
      myProfile: _ownProfile,
      allProfiles: _members,
      offline: _offline,
      onOpenPlan: widget.onOpenPlan,
      onOpenChildren: widget.onOpenChildren,
      childId: _perChild ? _lane : null,
      childName: _perChild ? _childName(_lane) : null,
      siblings: _daySiblings(date),
      askSwap: askSwap,
      focusAccounts: focusAccounts,
      onOpenHistory: widget.onOpenHistory,
      onCalendarStale: () => _load(silent: true),
      onSendNotice:
          dateOnly(date) == dateOnly(_today) && _canOfferNotice
              ? _openNoticeFromMenu
              : null,
      onOpenChat: widget.onOpenChat,
    );
    if (outcome != null) {
      _load(silent: true);
      if (mounted) {
        showAppSnack(
            context,
            AppL10n.of(context).l[switch (outcome) {
              DaySheetOutcome.saved => K.toastSaved,
              DaySheetOutcome.cleared => K.toastDayCleared,
              DaySheetOutcome.swapRequested => K.toastSwapRequested,
              DaySheetOutcome.revertRequested => K.toastRevertRequested,
            }]);
      }
    }
  }

  /// F-07 (PR 4b) — *Todas*, today, children with different carers: who has
  /// whom, in the family's order. Null everywhere else.
  String? _todayLaneSummary(Localization l) {
    if (!_perChild || _lane != null) return null;
    final todayIso = CareSchedule.isoDate(_today);
    final rows = [
      for (final c in _children)
        for (final d in _upcomingRows)
          if (d.childId == c.id && CareSchedule.isoDate(d.scheduleDate) == todayIso)
            d,
    ];
    if ({for (final r in rows) r.effectiveParentId}.length < 2) return null;
    return [
      for (final r in rows)
        l.format(KApp.calLaneWith, [
          _childName(r.childId) ?? '',
          _members
                  .where((m) => m.id == r.effectiveParentId)
                  .firstOrNull
                  ?.fullName ??
              '',
        ]),
    ].join('; ');
  }

  /// F-07 — whose plan is on screen: *Todas* or one child. The same chip as
  /// the carers' legend above (owner, 29/09/2026), each child with the
  /// neutral avatar the split day draws — this row is the children's key.
  Widget _laneChips(Localization l) {
    final tokens = context.tokens;
    final scheme = Theme.of(context).colorScheme;
    final initials = _childInitials;
    // Round 3 (owner, 29/09/2026): the carers' short-name rule — the first
    // word, "Ana C." on a clash — so "Filho Pródigo" does not spend the
    // width that would let every name show.
    final short =
        legendNames({for (final c in _children) c.id: c.firstName});
    final allLabel = l[KApp.calLaneAllShort];
    PersonChip chip(
            {required Key key,
            required String? label,
            required String spoken,
            required bool selected,
            required VoidCallback onTap,
            required Widget avatar}) =>
        PersonChip(
          key: key,
          label: label,
          semanticsLabel: spoken,
          selected: selected,
          onTap: onTap,
          background: selected
              ? scheme.primary.withValues(alpha: 0.12)
              : scheme.surface,
          border: selected ? scheme.primary : tokens.outline,
          ink: tokens.text,
          avatar: avatar,
        );
    return Padding(
      key: CalendarScreen.laneChipsKey,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
      child: LayoutBuilder(builder: (context, box) {
        // F-07 (owner's QA, 29/09/2026, round 3): every name while the row
        // fits one line. Past that, "Todas" is its icon and only the
        // SELECTED child keeps a name — the others are their avatars (the
        // name in the tooltip and the screen reader), so no name is ever
        // cut. Measured with every name, so a tap never flips the mode.
        final named = [
          PersonChip.widthOf(context, allLabel),
          for (final c in _children)
            PersonChip.widthOf(context, short[c.id] ?? c.firstName),
        ];
        final compact = named.fold<double>(0, (a, w) => a + w) +
                Spacing.sm * (named.length - 1) >
            box.maxWidth;
        final gap = compact
            ? Spacing.sm - (PersonChip.target - PersonChip.visual)
            : Spacing.sm;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                chip(
                  key: const ValueKey('lane-all'),
                  label: compact ? null : allLabel,
                  spoken: allLabel,
                  selected: _lane == null,
                  onTap: () => _selectLane(null),
                  avatar: Icon(Icons.groups_outlined,
                      size: PersonChip.avatarSize, color: tokens.textMuted),
                ),
                for (final c in _children) ...[
                  SizedBox(width: gap),
                  Padding(
                    // The named chip among compact ones gets the 4 dp each
                    // side their 40 dp targets already carry.
                    padding: EdgeInsets.symmetric(
                        horizontal: compact && _lane == c.id
                            ? (PersonChip.target - PersonChip.visual) / 2
                            : 0),
                    child: chip(
                      key: ValueKey('lane-${c.id}'),
                      label: compact && _lane != c.id
                          ? null
                          : short[c.id] ?? c.firstName,
                      spoken: c.firstName,
                      selected: _lane == c.id,
                      onTap: () => _selectLane(c.id),
                      avatar: _childAvatar(
                          initials[c.id] ?? '?', PersonChip.avatarSize),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }),
    );
  }

  /// F-07: the children's letters (`childInitials`, core).
  Map<int, String> get _childInitials =>
      childInitials({for (final c in _children) c.id: c.firstName});

  /// A child's NEUTRAL avatar — surface, ring, text ink.
  Widget _childAvatar(String letters, double diameter) {
    final tokens = context.tokens;
    return MiniAvatar(
      diameter: diameter,
      letters: letters,
      fill: Theme.of(context).colorScheme.surface,
      ink: tokens.text,
      ring: tokens.textMuted,
      letterScale: SplitCellFit.childLetter,
    );
  }

  /// Web: GoToToday — no-op when already on the current month (the card is
  /// not tappable then anyway).
  void _goToToday() {
    final now = _today;
    final delta = (now.year * 12 + now.month) -
        (_anchorMonth.year * 12 + _anchorMonth.month);
    _pageController.animateToPage(_basePage + delta,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  /// The Today card inputs, all from state the load already holds. The card
  /// itself is dumb — the rules live in core (today_rules).
  Widget _todayCard(BuildContext context) {
    final todayIso = CareSchedule.isoDate(_today);
    CareSchedule? todayRow;
    for (final d in _upcoming) {
      if (CareSchedule.isoDate(d.scheduleDate) == todayIso) {
        todayRow = d;
        break;
      }
    }
    final glance = todayGlance(
      userProfileId: _ownProfile?.id,
      scheduledParentId: todayRow?.scheduledParentId,
      actualParentId: todayRow?.actualParentId,
      handoffTime: todayRow?.handoffTime,
      members: _memberViews,
    );
    // Web: a no-schedule day nulls the handoff (the scan needs a "current"
    // parent to differ from).
    DateTime? nextHandoff;
    if (todayRow != null) {
      nextHandoff = nextHandoffDate(todayRow.effectiveParentId, [
        for (final d in _upcoming)
          if (CareSchedule.isoDate(d.scheduleDate) != todayIso)
            (
              date: d.scheduleDate,
              scheduledParentId: d.scheduledParentId,
              actualParentId: d.actualParentId,
            ),
      ]);
    }
    return TodayCard(
      glance: glance,
      userFullName: _ownProfile?.fullName ?? '',
      today: _today,
      nextHandoffDate: nextHandoff,
      viewingCurrentMonth: isCurrentMonth(_visibleMonth, _today),
      showInviteNudge: _inviteNudgeShowing,
      // U-61: plan first — the wizard where the invite used to be, while the
      // family has no day at all and the first run is on.
      showPlanNudge: _planNudgeShowing,
      responsibleRole: _roleLabelFor(
          todayRow?.effectiveParentId, AppL10n.of(context).l.current),
      onGoToToday: _goToToday,
      onInvite: _onInviteNudgeTap,
      onPlan: _onPlanNudgeTap,
      noticeStrip: _noticeStrip(context, todayRow, nextHandoff),
      requestStrip: _requestStrips(context),
      onSendNotice: _canOfferNotice ? _openNoticeFromMenu : null,
      sendNoticeKey: CalendarScreen.noticeQuickActionKey,
      laneSummary: _todayLaneSummary(AppL10n.of(context).l),
    );
  }

  /// F-94: today's request that I asked or must answer, still open — the
  /// day itself is here and nobody has said yes or no.
  SwapRequest? get _pendingToday {
    final me = _ownProfile?.id;
    if (me == null || !isCurrentMonth(_visibleMonth, _today)) return null;
    final todayIso = CareSchedule.isoDate(_today);
    for (final r in _monthFrozen) {
      if (CareSchedule.isoDate(r.scheduleDate) == todayIso &&
          (r.requestingProfileId == me || r.targetProfileId == me)) {
        return r;
      }
    }
    return null;
  }

  /// The Hoje card's request strip — ONE line (owner's QA of 3.1.10): today's
  /// open request when there is one (F-94), with the others waiting for my
  /// answer as a "+N" under it; otherwise the waiting ones (U-60). F-117's
  /// summary offer left the card for the app bar (U-73, third round).
  Widget? _requestStrips(BuildContext context) {
    final waiting = _waitingForMe;
    return _pendingTodayStrip(context, others: waiting.length) ??
        _requestStrip(context);
  }

  /// F-117 + U-73, third round (owner, 06/12/2026): the summary of what
  /// waits for someone else's answer is an app-bar icon with a count — the
  /// card's line held three lines above the month for as long as anything
  /// waited. Shown whenever my open requests wait for someone, the preview
  /// included (it covers nothing there); one person opens their sheet, two
  /// or more are asked to whom (the launcher's picker). Never for a viewer.
  Widget? _summaryEntry(BuildContext context) {
    final actions = widget.pendingSummary;
    final me = _ownProfile;
    if (_loading || actions == null || me == null || me.isViewer) return null;
    final entries = PendingSummaryLauncher.entries(_mySent, me.id, _members);
    if (entries.isEmpty) return null;
    final l = AppL10n.of(context).l;
    final t = context.tokens;
    final single = entries.length == 1 ? entries.single : null;
    final total = entries.fold<int>(0, (n, e) => n + e.count);
    final name = single?.firstName ?? '';
    final sentence = single == null || name.isEmpty
        ? l.format(KApp.pendingSummaryTodayManyPeople, [total])
        : single.count == 1
            ? l.format(KApp.pendingSummaryTodayOne, [name])
            : l.format(KApp.pendingSummaryTodayMany, [single.count, name]);
    // F-119: a free family sees the door with the Premium mark IN PLACE of
    // the count (owner, 06/12/2026); the tooltip keeps the sentence.
    if (_swapToolsLocked) {
      if (widget.onOpenPlanFor == null) return null;
      return IconButton(
        key: CalendarScreen.summaryEntryKey,
        tooltip: l.format(KApp.swapToolsLockedTooltip,
            [l.format(KApp.pendingSummaryBarTooltip, [sentence])]),
        icon: const ExcludeSemantics(
          child: PremiumBadge(child: Icon(Icons.forward_to_inbox_outlined)),
        ),
        onPressed: () => _openPlanFor(SwapToolsRules.summaryGate),
      );
    }
    return IconButton(
      key: CalendarScreen.summaryEntryKey,
      // The tooltip is the button's label: what it does, then the sentence
      // the card used to say — the count on the badge is never alone.
      tooltip: l.format(KApp.pendingSummaryBarTooltip, [sentence]),
      icon: ExcludeSemantics(
        child: Badge.count(
          count: total,
          backgroundColor: t.info.solid,
          textColor: t.info.onSolid,
          child: const Icon(Icons.forward_to_inbox_outlined),
        ),
      ),
      onPressed: () => _openSummary(PendingSummaryRules.fromBar,
          targetId: single?.targetId),
    );
  }

  /// F-119: the preview's icon for a free family — the Premium mark on it,
  /// the plan page behind it. Null when no host can open the plan.
  Widget? _lockedPreviewEntry(Localization l) => widget.onOpenPlanFor == null
      ? null
      : IconButton(
          key: CalendarScreen.previewEntryKey,
          tooltip:
              l.format(KApp.swapToolsLockedTooltip, [l[KApp.previewEnter]]),
          icon: const ExcludeSemantics(
              child: PremiumBadge(child: _PreviewToggleIcon(on: false))),
          onPressed: () => _openPlanFor(SwapToolsRules.previewGate),
        );

  void _openSummary(String from, {int? targetId}) {
    final actions = widget.pendingSummary;
    if (actions == null) return;
    PendingSummaryLauncher.open(
      context,
      dataSource: widget.dataSource,
      actions: actions,
      analytics: widget.analytics,
      from: from,
      targetId: targetId,
    );
  }

  /// The requests waiting for MY answer, today's own request left out (it has
  /// its own line).
  List<SwapRequest> get _waitingForMe {
    final today = _pendingToday;
    return [
      for (final r in _pendingForMe)
        if (today == null || r.id != today.id) r
    ];
  }

  /// F-94 (owner, 05/10/2026): on the day, while the request waits, both
  /// parties read who stays responsible until the answer — the target gets
  /// "Responder", the requester "Cancelar pedido" (the same panel, which
  /// holds both). No push on the morning of the day: the eve reminder was it.
  Widget? _pendingTodayStrip(BuildContext context, {int others = 0}) {
    final req = _pendingToday;
    final me = _ownProfile?.id;
    if (_loading || req == null || me == null) return null;
    final l = AppL10n.of(context).l;
    final todayIso = CareSchedule.isoDate(_today);
    final row = _monthRows
        .where((d) =>
            CareSchedule.isoDate(d.scheduleDate) == todayIso &&
            d.childId == req.childId)
        .firstOrNull;
    final carer = row?.effectiveParentId ??
        req.previousActualParentId ??
        req.targetProfileId;
    String first(int id) =>
        _members
            .where((m) => m.id == id)
            .firstOrNull
            ?.fullName
            .trim()
            .split(' ')
            .first ??
        '—';
    final iAnswer = req.targetProfileId == me;
    return AppStripLine(
      key: CalendarScreen.pendingTodayStripKey,
      tone: context.tokens.warning,
      icon: Icons.hourglass_top,
      message: l.format(KApp.cardPendingTodayLine, [
        pendingTodaySentence(
          l: l,
          me: me,
          carerId: carer,
          targetId: req.targetProfileId,
          firstName: first,
        ),
      ]),
      actionLabel:
          l[iAnswer ? KApp.cardRequestsAnswer : KApp.cardPendingTodayCancel],
      onAction: () => _openFrozenDay(req),
      extraLabel: others == 0
          ? null
          : l.format(
              others == 1 ? KApp.cardRequestsMoreOne : KApp.cardRequestsMore,
              [others]),
      onExtra: others == 0 ? null : widget.onOpenNotifications ?? () {},
    );
  }

  /// U-60: the requests waiting for MY answer, on the card about today —
  /// the soonest said in words, "Responder" opening its approval panel.
  /// Today's own request is the F-94 strip's, not this one's.
  Widget? _requestStrip(BuildContext context) {
    final waiting = _waitingForMe;
    if (_loading || waiting.isEmpty || _ownProfile == null) return null;
    final l = AppL10n.of(context).l;
    final first = waiting.first;
    final requester = _members
            .where((m) => m.id == first.requestingProfileId)
            .firstOrNull
            ?.fullName
            .trim()
            .split(' ')
            .first ??
        '—';
    final count = waiting.length;
    // Owner's QA of 3.1.10: one line. One request says itself and answers in
    // place; several say how many and open the list.
    return AppStripLine(
      key: CalendarScreen.requestStripKey,
      tone: context.tokens.info,
      icon: Icons.swap_horiz,
      message: count == 1
          ? swapRequestSentence(
              l: l,
              requesterName: requester,
              date: first.scheduleDate,
              isRevert: first.isRevertPending,
              requesterIsProposed:
                  first.proposedActualParentId == first.requestingProfileId,
              childName: _singleChildName,
            )
          : l.format(KApp.cardRequestsMany, [count]),
      actionLabel:
          l[count == 1 ? KApp.cardRequestsAnswer : KApp.cardRequestsSee],
      onAction: count == 1
          ? () => _openFrozenDay(first)
          : (widget.onOpenNotifications ?? () => _openFrozenDay(first)),
    );
  }

  // ── F-52 aviso de imprevisto ───────────────────────────────────────────────

  List<DayNotice> get _openNotices =>
      [for (final n in _todayNotices) if (n.isOpen) n];

  /// My own open aviso, or null. At most one matters: the strip offers to
  /// withdraw the one I am waiting on, and the cap keeps the number small.
  DayNotice? get _myOpenNotice {
    final me = _ownProfile?.id;
    if (me == null) return null;
    for (final n in _openNotices) {
      if (n.senderProfileId == me) return n;
    }
    return null;
  }

  /// Whether I am one of the day's two ends (`noticeSenderIds`). The server
  /// decides for real; this only chooses whether to OFFER the action, because
  /// an action that always ends in a refusal is worse than no action at all.
  bool _canSendNotice(CareSchedule? todayRow) {
    final me = _ownProfile?.id;
    if (me == null) return false;
    // F-07 (PR 5c): per child, the ends of the day in ANY lane — the server's
    // own rule since PR 5a.
    if (_perChild) return _laneNoticeSenders().contains(me);
    return noticeSenderIds(
      dayParentId: todayRow?.effectiveParentId,
      previousParentId: _yesterdayRow?.effectiveParentId,
    ).contains(me);
  }

  /// F-07 (PR 5c) — `noticeSenderIds` for every child's lane, united.
  Set<int> _laneNoticeSenders() {
    final todayIso = CareSchedule.isoDate(_today);
    final senders = <int>{};
    for (final c in _children) {
      final lane = [
        for (final d in _upcomingRows)
          if (d.childId == c.id) d,
      ]..sort((a, b) => a.scheduleDate.compareTo(b.scheduleDate));
      final today = lane
          .where((d) => CareSchedule.isoDate(d.scheduleDate) == todayIso)
          .firstOrNull;
      final yesterday =
          _yesterdayRows.where((d) => d.childId == c.id).firstOrNull;
      senders.addAll(noticeSenderIds(
        dayParentId: today?.effectiveParentId,
        previousParentId: yesterday?.effectiveParentId,
      ));
    }
    return senders;
  }

  /// The sentence a reader sees for an open aviso — the SAME one the
  /// notification carries, composed once in core. Two copies of it is how the
  /// strip says "30 min" while the notification says "sem previsão", both
  /// well-formed.
  String _noticeSentence(DayNotice notice, Localization l, {bool mine = false}) {
    final reason = NoticeReason.fromWire(notice.reason);
    final request = NoticeRequest.fromWire(notice.request);
    // A row we cannot read is a FUTURE writer's; saying nothing about it beats
    // inventing a reason it never gave.
    if (reason == null || request == null) return '';
    var senderName = l[K.notifRenderFbOtherCap];
    for (final m in _members) {
      if (m.id == notice.senderProfileId) {
        senderName = m.fullName;
        break;
      }
    }
    return noticeSentence(
      l: l,
      senderName: senderName,
      reason: reason,
      etaMinutes: notice.etaMinutes,
      request: request,
      note: notice.note,
      mine: mine,
      childName: _singleChildName,
    );
  }

  Widget? _noticeStrip(
      BuildContext context, CareSchedule? todayRow, DateTime? nextHandoff) {
    if (_loading || _ownProfile == null) return null;
    final l = AppL10n.of(context).l;
    final me = _ownProfile!.id;

    // F-98 (owner, 05/10/2026): the others' open avisos are shown WITH mine —
    // my own open "Só avisando" used to hide the other parent's "alguém pode
    // buscar?" all day — and the ones that ask for an answer come first. When
    // an aviso closes is still F-52's rule.
    final theirs = [
      for (final n in _openNotices)
        if (n.senderProfileId != me) n
    ];
    bool answerable(DayNotice n) =>
        NoticeRequest.fromWire(n.request) != null &&
        NoticeRequest.fromWire(n.request) != NoticeRequest.info &&
        !_iAmViewer;
    final ordered = [
      ...theirs.where(answerable),
      ...theirs.where((n) => !answerable(n)),
    ];
    final mine = _myOpenNotice;
    final strips = <Widget>[
      for (final n in ordered)
        // "Só avisando" asks for nothing, so its banner offers nothing: an
        // action on a notice that made no request is an invitation to answer
        // a question nobody asked.
        // Owner's QA of 3.1.10: one line each, like every strip on the card.
        AppStripLine(
          key: ValueKey('notice-strip-${n.id}'),
          tone: context.tokens.warning,
          icon: Icons.campaign_outlined,
          message: _noticeSentence(n, l),
          actionLabel: answerable(n) ? l[KApp.noticeAnswerTitle] : null,
          onAction: answerable(n) ? () => _answerNotice(n) : null,
        ),
      if (mine != null)
        AppStripLine(
          key: ValueKey('notice-strip-${mine.id}'),
          tone: context.tokens.warning,
          icon: Icons.campaign_outlined,
          // F-98: the author reads herself in the second person — which is
          // also what says it is hers, so the strip needs no title.
          message: _noticeSentence(mine, l, mine: true),
          actionLabel: l[KApp.noticeCancel],
          onAction: () => _confirmCancelNotice(mine),
        ),
    ];
    // Owner's QA of 3.1.10: "Avisar" is an icon in the card's header now
    // ([TodayCard.onSendNotice]) — a line of its own pushed the calendar down
    // for the one action of the day most people never need.
    if (strips.isEmpty) return null;
    if (strips.length == 1) return strips.single;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, w) in strips.indexed) ...[
          if (i > 0) const SizedBox(height: Spacing.sm),
          w,
        ],
      ],
    );
  }

  Future<void> _openNoticeSheet(int? dayParentId, int sentToday) async {
    if (_refuseWriteOffline()) return;
    final id = await showNoticeSheet(
      context: context,
      dataSource: widget.dataSource,
      myProfileId: _ownProfile!.id,
      dayParentId: dayParentId,
      sentToday: sentToday,
      dailyCap: _settings.dayNoticeDailyCap,
      childName: _singleChildName,
    );
    if (id == null || !mounted) return;
    _load(silent: true);
    showAppSnack(context, AppL10n.of(context).l[KApp.noticeSent]);
  }

  /// F-52 PR 2 — answering. The sheet pops the outcome that actually landed,
  /// because the two are not the same news: somebody who just took the day is
  /// told THAT, not "resposta enviada".
  Future<void> _answerNotice(DayNotice notice) async {
    if (_refuseWriteOffline()) return;
    final l = AppL10n.of(context).l;
    final outcome = await showAnswerNoticeSheet(
      context: context,
      dataSource: widget.dataSource,
      notice: notice,
      sentence: _noticeSentence(notice, l),
    );
    if (outcome == null || !mounted) return;
    _load(silent: true);
    showAppSnack(
        context,
        AppL10n.of(context).l[outcome == NoticeOutcome.keeping
            ? KApp.noticeAnsweredKeeping
            : KApp.noticeAnsweredHelping]);
  }

  /// U-38: the question a tap raised is answered where the finger is — the
  /// sheet's `confirmation:` IS the question, in the action row's own place.
  Future<void> _confirmCancelNotice(DayNotice notice) async {
    if (_refuseWriteOffline()) return;
    final l = AppL10n.of(context).l;
    final done = await showAppSheet<bool>(
      context: context,
      builder: (context) => CancelNoticeSheet(
        dataSource: widget.dataSource,
        notice: notice,
        sentence: _noticeSentence(notice, l),
      ),
    );
    if (done != true || !mounted) return;
    _load(silent: true);
    showAppSnack(context, AppL10n.of(context).l[KApp.noticeCancelled]);
  }

  /// T-76 — the other half of the F-31 measurement, under the name the Blazor
  /// client used (`invite_nudge_click`), so the series that stopped at the
  /// cutover continues instead of starting over. Fired before the navigation:
  /// the tap is the fact, and `/family` is what it leads to.
  void _onInviteNudgeTap() {
    final analytics = widget.analytics;
    if (analytics != null) {
      unawaited(analytics.trackEvent(AnalyticsEvents.inviteNudgeClick,
          props: analyticsFunnelProps(channel: analytics.channel)));
    }
    context.go('/family');
  }

  /// A heading starts with a capital; the date formatters lowercase because
  /// their output usually sits inside a sentence.
  String _capitalize(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  /// U-18 parity (QA round): the swap key appears only on a month that has a
  /// swapped day. The web hides it for exactly this reason — on a month with no
  /// swap it is a legend entry explaining something that is not on screen, and
  /// it costs the grid the width of its own label.
  bool get _visibleMonthHasSwap => _daysByIso.values.any((d) =>
      d.actualParentId != null && d.actualParentId != d.scheduledParentId);

  /// Owner's QA of 3.1.10 — how many days of the visible month each carer
  /// has (the swap entry's tie-break).
  Map<int, int> _carerDayCounts() {
    final counts = <int, int>{};
    for (final d in _daysByIso.values) {
      counts[d.effectiveParentId] = (counts[d.effectiveParentId] ?? 0) + 1;
    }
    return counts;
  }

  /// Owner's QA of 3.1.10 — a member's BUILT-IN role by its canonical name
  /// (`father`, `mother`, …), or null for none or a custom role.
  String? _canonicalRoleOf(int profileId) {
    final roleId =
        _members.where((m) => m.id == profileId).firstOrNull?.roleId;
    final role = _roles.where((r) => r.id == roleId).firstOrNull;
    return role == null ? null : RoleCatalog.find(role.roleName)?.canonicalName;
  }

  /// U-28 — how a member's role reads for this reader, or null when the family
  /// never set one. Built-ins translate, custom roles pass through — the
  /// composition lives in [Role.displayLabel], same as the family screen's.
  String? _roleLabelFor(int? memberId, AppLanguage language) {
    if (memberId == null) return null;
    for (final m in _members) {
      if (m.id != memberId) continue;
      for (final r in _roles) {
        if (r.id == m.roleId) {
          final label = r.displayLabel(language);
          return label.isEmpty ? null : label;
        }
      }
    }
    return null;
  }

  /// U-28 — the month, its two arrows and the calendar's own actions, sitting
  /// directly above the grid they act on.
  ///
  /// Two things were wrong before. The month name lived in the app bar, four
  /// icon buttons away from the calendar it names, and truncated to
  /// "agosto de…" whenever the admin shield made a fifth. And month navigation
  /// was swipe-ONLY — an improvement the owner asked for (18/08/2026), but one
  /// that silently removed the web's explicit `<` `>`, leaving no visible way
  /// to change month at all. The swipe stays; the arrows come back.
  Widget _monthBar(BuildContext context, Localization l) {
    // U-28 QA: `visualDensity.compact` on the arrows. A default IconButton is
    // 48 dp tall around a 24 dp glyph, and this row exists to name the month.
    //
    // The "today" chip sits INSIDE the centred group, never next to an arrow:
    // a chip that lands a thumb's width from "next month" is a mis-tap waiting
    // to happen, and the two do opposite things.
    final visible = _visibleMonth.year * 12 + _visibleMonth.month;
    final current = _today.year * 12 + _today.month;
    // U-48: with the month bar focused (either arrow, the today chip), ← and
    // → step the month — the keys a reader expects on the row that names it.
    // Scoped to the bar on purpose: over the grid the arrows keep Flutter's
    // own meaning, moving focus from cell to cell.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _stepMonth(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _stepMonth(1),
      },
      child: Row(
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: l[K.calPrevMonth],
          icon: const Icon(Icons.chevron_left),
          onPressed: () => _stepMonth(-1),
        ),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Viewing the FUTURE: today is behind the reader, so the chip
              // stands to the left of the month and its arrow points back.
              _todayChip(context, l,
                  visible: visible > current, forward: false),
              Flexible(child: _monthTitle(context, l)),
              // Viewing the PAST: today is ahead, so the chip stands to the
              // right and its arrow points forward.
              _todayChip(context, l,
                  visible: visible < current, forward: true),
            ],
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: l[K.calNextMonth],
          icon: const Icon(Icons.chevron_right),
          onPressed: () => _stepMonth(1),
        ),
      ],
      ),
    );
  }

  Widget _monthTitle(BuildContext context, Localization l) {
    // U-28 QA: "Agosto de 2026". The formatter lowercases because a month
    // reads that way INSIDE a sentence; this is a heading.
    final month =
        _capitalize(l.formatMonthYear(_visibleMonth.year, _visibleMonth.month));
    final style = Theme.of(context).textTheme.titleMedium;
    final title = Text(
      // U-73: "Prévia · Dezembro de 2026" in the info tone while the preview
      // is on — zero extra height, never colour alone (the TEXT changes), and
      // a screenshot of the month still says it is not the real plan.
      _preview ? l.format(KApp.previewTitle, [month]) : month,
      key: CalendarScreen.monthTitleKey,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _preview ? style?.copyWith(color: context.tokens.info.solid) : style,
    );
    // The prefix is longer than any month: at 1.3× beside the today chip it
    // shrinks to the U-48 floor before it ellipsizes.
    return _preview
        ? AppShrinkToFit(alignment: Alignment.center, child: title)
        : title;
  }

  /// F-52 — whether "Enviar um aviso" belongs in the ⋮ menu right now.
  ///
  /// **Why the menu and not the Hoje card.** The card is the one surface whose
  /// height the month grid pays for: an idle strip in it took the cells from
  /// 76 dp to 67.8 at 360x740, measured — U-28 already paid for that lesson,
  /// and U-48's rule is that an addition must not change what the majority
  /// sees at 1.0×. The month bar was the next candidate and is worse: its
  /// arrows are 40 dp and pass the U-32 gate only because they touch the
  /// screen edge, so a fourth button there un-exempts "Próximo mês" and turns
  /// the gate red on a defect this item did not cause. The ⋮ is free, and it
  /// is where U-47 puts everything that is not a card's one primary action.
  /// The Hoje card keeps the half the strip is FOR: an aviso that is open.
  bool get _canOfferNotice {
    if (_loading || _ownProfile == null) return false;
    if (!isCurrentMonth(_visibleMonth, _today)) return false;
    // An aviso already open is withdrawn on the card's strip, not sent twice.
    if (_myOpenNotice != null) return false;
    final todayRow = _rowForToday();
    return _canSendNotice(todayRow);
  }

  void _openNoticeFromMenu() {
    final todayRow = _rowForToday();
    final me = _ownProfile!.id;
    final sentToday = [
      for (final n in _todayNotices)
        if (n.senderProfileId == me) n
    ].length;
    // F-07 (PR 5c): per child, I may offer the day when I hold it in ANY
    // lane — taking it moves every lane that is mine (server, PR 5a).
    final todayIso = CareSchedule.isoDate(_today);
    final holdsAnyLane = _perChild &&
        _upcomingRows.any((d) =>
            d.childId != null &&
            CareSchedule.isoDate(d.scheduleDate) == todayIso &&
            d.effectiveParentId == me);
    unawaited(_openNoticeSheet(
        holdsAnyLane ? me : todayRow?.effectiveParentId, sentToday));
  }

  /// Today's row out of [_upcoming], which the load fetches starting today.
  CareSchedule? _rowForToday() {
    final todayIso = CareSchedule.isoDate(_today);
    for (final d in _upcoming) {
      if (CareSchedule.isoDate(d.scheduleDate) == todayIso) return d;
    }
    return null;
  }

  /// U-28 QA — the way back to today, as a chip that says which WAY it goes.
  ///
  /// It used to be a line of link text under the greeting, where it read as an
  /// orphan sentence in the middle of a coloured band. Going back to today is
  /// navigation, so it belongs in the row that navigates — and the arrow points
  /// the direction the calendar will actually travel, from the reader's own
  /// position: forward when they are looking at the past, back when they are
  /// looking at the future.
  ///
  /// Both sides are always built and collapse to nothing when they do not
  /// apply, so the month name never jumps sideways as the chip swaps ends.
  Widget _todayChip(BuildContext context, Localization l,
      {required bool visible, required bool forward}) {
    final tokens = context.tokens;
    return AnimatedSize(
      duration: Motion.micro,
      curve: Motion.microCurve,
      child: !visible
          ? const SizedBox(height: 32)
          : Padding(
              padding: EdgeInsets.only(
                left: forward ? Spacing.sm : 0,
                right: forward ? 0 : Spacing.sm,
              ),
              child: ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: Icon(
                    forward ? Icons.arrow_forward : Icons.arrow_back,
                    size: TypeScale.subtitle,
                    color: tokens.accent.onContainer),
                label: Text(l[K.calToday]),
                labelStyle: Theme.of(context)
                    .textTheme
                    .labelSmall
                    ?.copyWith(color: tokens.accent.onContainer),
                backgroundColor: tokens.accent.container,
                side: BorderSide(color: tokens.accent.border),
                onPressed: _goToToday,
              ),
            ),
    );
  }

  /// The calendar's OWN actions. They live in the app bar and not in the month
  /// bar: sharing that row with the month name is what truncated it to
  /// "agosto de 20…", and the app bar has room now that language and sign-out
  /// moved into the account menu.
  ///
  /// U-36: two of them — the wizard and "select several days" — used to be
  /// unlabelled icons (`event_repeat` says "wizard" to nobody, and a tooltip
  /// on Android is a long-press nobody performs). They are items of ONE ⋮
  /// menu now, each with its text, which is also where F-51's "Limpar mês"
  /// enters without pushing a fifth icon into the bar. The admin shield stays
  /// an icon: it is a MODE, its state is the glyph, and the shell banner names
  /// it. Order: shield, then the menu, then the account button the caller adds.
  List<Widget> _calendarActions(BuildContext context, Localization l) => [
        // F-14: the explicit admin-mode toggle — mirror of the web's NavMenu
        // button. Only a real admin sees it; the shell shows the persistent
        // banner while it is on. It stays with the calendar and not in the
        // account menu because what it unlocks is a day on THIS grid — and it
        // stays through selection mode (owner, 15/09/2026): an admin who
        // selected past days and needs the mode to edit them would otherwise
        // have to cancel the whole selection to reach it.
        if (_showAdminMode)
          IconButton(
            tooltip:
                l[widget.adminMode.isActive ? K.navAdminExit : K.navAdminEnter],
            icon: Icon(
              widget.adminMode.isActive ? Icons.shield : Icons.shield_outlined,
              color:
                  widget.adminMode.isActive ? context.tokens.dangerBar : null,
            ),
            onPressed: widget.adminMode.toggle,
          ),
        if (!_isSelectionMode) ?_summaryEntry(context),
        // F-115 (owner, 05/12/2026): "Ver como fica se aprovar" — only while
        // the month on screen has an open request, and the same button
        // leaves the preview.
        // F-119: a free family sees the icon with the Premium mark; the tap
        // opens the plan page. Never while the preview is on (it cannot be).
        if (!_isSelectionMode && _previewOffered && !_preview && _swapToolsLocked)
          ?_lockedPreviewEntry(l)
        else if (!_isSelectionMode && _previewOffered)
          IconButton(
            key: CalendarScreen.previewEntryKey,
            // U-73, second round (owner, 06/12/2026): no snack — it sat over
            // the last week of every screenshot. While on, the tooltip says
            // how many requests are applied and the way out.
            tooltip: !_preview
                ? l[KApp.previewEnter]
                : _previewOpenCount == 1
                    ? l[KApp.previewExitAppliedOne]
                    : l.format(
                        KApp.previewExitAppliedMany, [_previewOpenCount]),
            isSelected: _preview,
            // U-73: outlined → filled, animated both ways; while on, the
            // button sits on an info-tone disc with its ring, like a switch
            // that is on — visible in a screenshot, which says the month is
            // not the real plan, and covering nothing.
            style: _preview
                ? IconButton.styleFrom(
                    backgroundColor: context.tokens.info.container,
                    foregroundColor: context.tokens.info.onContainer,
                    side: BorderSide(
                        color: context.tokens.info.border, width: 1.5),
                  )
                : null,
            icon: _PreviewToggleIcon(on: _preview),
            onPressed: _preview
                ? _exitPreview
                : () => _enterPreview(PendingPreviewRules.fromCalendar),
          ),
        if (!_isSelectionMode)
          PopupMenuButton<_CalendarAction>(
            // The tour's third stop spotlights this button and its copy names
            // the item to pick, so the spotlight still has something to point
            // at now that the wizard has no icon of its own.
            key: widget.tourKeys?.keyFor(TourTarget.actionsMenu),
            tooltip: l[K.calActionsMenu],
            icon: const Icon(Icons.more_vert),
            onSelected: (action) => switch (action) {
              _CalendarAction.wizard => _openWizard(),
              // The accessible entry point to bulk selection (mirrors the
              // long-press). Once armed, tapping a day toggles its selection.
              _CalendarAction.selectDays =>
                setState(() => _selectionArmed = true),
              _CalendarAction.askSwap => _askSwapFromMenu(),
              _CalendarAction.notice => _openNoticeFromMenu(),
              _CalendarAction.clearMonth => _clearMonth(),
              _CalendarAction.adminMode => widget.adminMode.toggle(),
              _CalendarAction.exportCalendar => _openExport(),
            },
            itemBuilder: (context) => [
              // F-50: a viewer plans nothing and selects nothing. F-115: the
              // preview plans, selects and clears nothing either.
              if (!_iAmViewer && !_preview)
              PopupMenuItem(
                value: _CalendarAction.wizard,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_repeat),
                  title: Text(l[K.calWizard]),
                ),
              ),
              if (!_iAmViewer && !_preview)
              PopupMenuItem(
                value: _CalendarAction.selectDays,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.check_box_outlined),
                  title: Text(l[K.calSelectDays]),
                ),
              ),
              // U-60: the explicit way to ask — it lands on the day sheet's
              // own request, never around it.
              if (!_iAmViewer &&
                  !_preview &&
                  !_soloFamily &&
                  _assignableMembers.length > 1)
                PopupMenuItem(
                  key: CalendarScreen.askSwapMenuKey,
                  value: _CalendarAction.askSwap,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.swap_horiz),
                    title: Text(l[KApp.calAskSwap]),
                  ),
                ),
              // F-52: offered only to one of the day's three ends, and only
              // on the month today is in — an action about today offered from
              // December reads as a bug.
              if (_canOfferNotice)
                PopupMenuItem(
                  value: _CalendarAction.notice,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.campaign_outlined),
                    title: Text(l[KApp.noticeAction]),
                  ),
                ),
              // F-08: reading the plan out is open to everyone, the
              // Visualizador included; the Premium gate is the sheet's.
              if (_family != null)
                PopupMenuItem(
                  key: CalendarScreen.exportMenuKey,
                  value: _CalendarAction.exportCalendar,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_available_outlined),
                    title: Text(l[KApp.calExportAction]),
                  ),
                ),
              // F-51 "Limpar mês": the third item, after a divider —
              // destructive, so last and set apart, in the danger tone. Only
              // under the admin bypass (clearing a planned day is an admin
              // power, and the shield is this product's override gesture —
              // the same gate as "Limpar dia" and "Apagar dias"), and only
              // while the displayed month still has days ahead: the past is
              // never offered, not even to an admin.
              // F-67 Part B (owner, 21/09/2026): the shield's own words. The
              // icon stays — it is a mode and its glyph is the state — but a
              // tooltip is a long-press nobody performs (U-36), so the menu
              // carries the same toggle with its text.
              if (_showAdminMode)
                PopupMenuItem(
                  value: _CalendarAction.adminMode,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(widget.adminMode.isActive
                        ? Icons.shield
                        : Icons.shield_outlined),
                    title: Text(l[widget.adminMode.isActive
                        ? K.navAdminExit
                        : K.navAdminEnter]),
                  ),
                ),
              // F-67 Part B: an admin with the mode off sees it too, and is
              // asked to turn the mode on when picking it.
              if (_ownProfile?.isAdmin == true &&
                  !_preview &&
                  monthClearRange(
                          visibleMonth: _visibleMonth, today: _today) !=
                      null) ...[
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: _CalendarAction.clearMonth,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_sweep_outlined,
                        color: context.tokens.danger.onContainer),
                    title: Text(l[K.calClearMonth],
                        style: TextStyle(
                            color: context.tokens.danger.onContainer)),
                  ),
                ),
              ],
            ],
          ),
      ];

  /// One month forward or back, on the same controller the swipe drives — so
  /// the arrows and the gesture cannot disagree about where the calendar is.
  void _stepMonth(int delta) {
    final page = (_pageController.page ?? _basePage.toDouble()).round() + delta;
    _pageController.animateToPage(page,
        duration: Motion.sheet, curve: Motion.sheetCurve);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppL10n.of(context);
    final l = app.l;
    final views = _memberViews;
    final quickSwap = _isSelectionMode ? _quickSwapPlan : null;
    final strip = _systemStrip;
    _reportSystemStrip(strip != null);
    return Scaffold(
      // U-28: the app bar names the TAB, like the other three do. The month
      // moved down to sit against the grid it labels — up here, competing with
      // five icon buttons, it truncated to "agosto de…" for any admin.
      // U-36: while days are being selected the app bar is CONTEXTUAL —
      // Material's contextual action bar: ✕ on the left, the count as the
      // title, the mode's own actions on the right. Before, entering selection
      // changed only the strip at the bottom while the top kept saying
      // "Calendário", so the state of the screen was announced at the far end
      // from where the eye is. The two labelled actions stay in the bottom
      // strip (owner, 15/09/2026): at 360 dp the count and both labels do not
      // fit one bar, and turning them into icons would undo this very item.
      appBar: _isSelectionMode
          ? AppBar(
              toolbarHeight: 48,
              leading: IconButton(
                tooltip: l[K.selectionCancel],
                icon: const Icon(Icons.close),
                onPressed: _cancelSelection,
              ),
              // Armed with nothing picked yet, the title says what to do; the
              // same two keys the month-paging guard uses, so the count reads
              // the same sentence in both places.
              title: Text(
                  switch (_selectedDays.length) {
                    0 => l[K.calSelectDays],
                    1 => l.format(K.navGuardSelectedOne, [1]),
                    final n => l.format(K.navGuardSelectedMany, [n]),
                  },
                  style: Theme.of(context).textTheme.titleMedium),
              actions: _calendarActions(context, l),
            )
          : AppBar(
              // U-28 QA: 48 instead of 56, and the title one step down the
              // scale. The calendar is the one screen whose content is a fixed
              // grid — every point spent on chrome is a point the month does
              // not get, and the grid was scrolling.
              toolbarHeight: 48,
              title: Text(l[K.navCalendar],
                  style: Theme.of(context).textTheme.titleMedium),
              actions: [
                ..._calendarActions(context, l),
                const AppAccountButton(),
              ],
            ),
      // U-48: PageUp / PageDown change the month from ANYWHERE on the
      // calendar, and the screen takes keyboard focus as it mounts so the
      // keys work before the reader tabs to anything (the node is skipped by
      // Tab, so it never costs a stop). Above the body, not inside a cell:
      // key events bubble UP from the focused node, so the shortcuts have to
      // be an ancestor of whatever holds focus.
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.pageUp): () =>
              _stepMonth(-1),
          const SingleActivator(LogicalKeyboardKey.pageDown): () =>
              _stepMonth(1),
        },
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          child: Column(
        children: [
          if (strip == _SystemStrip.checklist)
            OnboardingLauncher(
              signals: _effectiveSignals!,
              onOpen: _openChecklist,
              onDismiss: _dismissChecklist,
            ),
          // U-28: the skeleton covers the WHOLE screen it stands in for. Before,
          // only the grid had one — the today card and the legend simply did
          // not exist until data arrived, so the calendar loaded as a bare grid
          // and then shoved itself down by two blocks when the load returned.
          if (_ownProfile == null && _loading)
            const _TodayCardSkeleton()
          else if (_ownProfile != null)
            KeyedSubtree(
                key: widget.tourKeys?.keyFor(TourTarget.todayCard),
                child: _todayCard(context)),
          if (strip == _SystemStrip.pushToday) _pushToday(l),
          if (strip == _SystemStrip.handoffNudge) _handoffNudge(l),
          if (strip == _SystemStrip.planEnd) _planEndStrip(l, _planEndKind!),
          if (strip == _SystemStrip.planHole) _planHoleStrip(l, _planHole!),
          if (strip == _SystemStrip.handoffOffer) _handoffOfferStrip(l),
          // U-62: a viewer's standing note is ONE tinted row (the F-59 strip's
          // shape, no button) — the AppBanner took ~70 dp of a 360 dp phone
          // for a sentence the reader sees on every opening.
          if (_iAmViewer) _viewerLine(l),
          _monthBar(context, l),
          if (_members.isEmpty && _loading)
            const _LegendSkeleton()
          else
            KeyedSubtree(
              key: widget.tourKeys?.keyFor(TourTarget.calendarLegend),
              child: _Legend(
                members: _members,
                views: views,
                showSwapKey: _visibleMonthHasSwap,
                onOpen: widget.onOpenMember == null || _ownProfile == null
                    ? null
                    : (m) => widget.onOpenMember!(
                        memberLinkTarget(
                            isOwn: m.id == _ownProfile!.id,
                            iAmAdmin: _ownProfile!.isAdmin),
                        m.id),
              ),
            ),
          const Divider(height: 1),
          if (_perChild) _laneChips(l),
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              onPageChanged: _onPageChanged,
              itemBuilder: (context, page) {
                final month = _monthForPage(page);
                final isVisible = month.year == _visibleMonth.year &&
                    month.month == _visibleMonth.month;
                // T-106: a neighbour page paints the month the cache holds
                // for it — the drag shows the plan, not an empty grid.
                final neighbour =
                    isVisible ? _MonthView.empty : _neighbourView(month);
                return LayoutBuilder(builder: (context, box) {
                  return RefreshIndicator(
                  onRefresh: _load,
                  // U-29: the load error as the same danger banner the reports
                  // tabs use, WITH a visible way to retry — pull-to-refresh
                  // still works, but it is not a discoverable recovery.
                  child: _loadError != null && isVisible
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
                                  onPressed: _load,
                                  child: Text(l[K.layoutErrorReload])),
                            ]),
                          )
                        ])
                      : _MonthGrid(
                          month: month,
                          daysByIso: isVisible ? _daysByIso : neighbour.days,
                          divergentByIso: isVisible
                              ? _divergentByIso
                              : neighbour.divergent,
                          laneNames: {
                            for (final c in _children) c.id: c.firstName
                          },
                          laneInitials: _childInitials,
                          frozenByIso:
                              isVisible ? _frozenByIso : neighbour.frozen,
                          agendaByIso:
                              isVisible ? _agendaByIso : neighbour.agenda,
                          ownProfileId: _ownProfile?.id,
                          views: views,
                          today: _today,
                          loading: (_loading || _monthLoading) && isVisible,
                          selectedIso: {
                            for (final d in _selectedDays)
                              CareSchedule.isoDate(d)
                          },
                          onDayTap: _onDayTap,
                          onDayLongPress: _onDayLongPress,
                          onDragSelect: _onDragSelect,
                          onDragEnd: _onDragEnd,
                          // U-28 QA: the height the grid may actually spend.
                          availableHeight: box.maxHeight,
                          // U-40: only the month whose rows are in hand can
                          // say it is empty — a neighbour page gets nothing.
                          preview: _preview,
                          emptyPrompt: isVisible && !_iAmViewer && !_preview
                              ? _emptyPrompt
                              : EmptyMonthPrompt.none,
                          horizonNote: _horizonSentence(l),
                          onPlanMonth: () => _openWizard(
                              start: emptyMonthPlanStart(
                                  visibleMonth: month, today: _today)),
                        ),
                );
                });
              },
            ),
          ),
          if (_showSelectionBar)
            Material(
              elevation: 8,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _selectedDays.isEmpty
                              ? null
                              : _openBulkSheet,
                          icon: const Icon(Icons.edit_outlined),
                          label: Text(l.format(
                              K.selectionEdit, [_selectedDays.length])),
                        ),
                      ),
                      // Resolver — only when the selection carries open
                      // requests / revertable days (WorkflowActionableCount).
                      if (_workflowActionableCount > 0) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _openResolveSheet,
                            icon: const Icon(Icons.pending_actions),
                            label: Text(l.format(K.selectionResolve,
                                [_workflowActionableCount])),
                          ),
                        ),
                      ],
                      // F-65: Trocar — only when the selection is a pair
                      // of planned parents with equal days, all clean. It
                      // and Resolver never show together (see the getter),
                      // so the bar holds at most two labelled actions.
                      if (quickSwap != null) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _openQuickSwap(quickSwap),
                            icon: const Icon(Icons.swap_horiz),
                            label: Text(l.format(
                                K.selectionSwap, [quickSwap.dayCount])),
                          ),
                        ),
                      ],
                      // U-36: the ✕ moved to the contextual app bar — one
                      // place to leave the mode, where Material puts it.
                    ],
                  ),
                ),
              ),
            ),
        ],
          ),
        ),
      ),
    );
  }
}

/// U-36 — the items of the calendar's ⋮ menu. F-51 adds `clearMonth` here.
enum _CalendarAction {
  wizard,
  selectDays,
  askSwap,
  notice,
  adminMode,
  exportCalendar,
  clearMonth,
}

/// The today card's outline while it loads — the same card, the same two
/// bands, the same heights, so nothing moves when the real one arrives.
class _TodayCardSkeleton extends StatelessWidget {
  const _TodayCardSkeleton();

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppSkeleton(width: 180, height: 18),
              const SizedBox(height: Spacing.xs),
              const AppSkeleton(width: 130, height: 12),
              const Divider(height: Spacing.lg),
              Row(
                children: [
                  const AppSkeleton.circle(size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        AppSkeleton(width: 90, height: 10),
                        SizedBox(height: Spacing.xs),
                        AppSkeleton(width: 150, height: 16),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const AppSkeleton(width: 70, height: 32),
                ],
              ),
            ],
          ),
        ),
      );
}

/// The legend's outline: one line of pills, the height the real one keeps.
class _LegendSkeleton extends StatelessWidget {
  const _LegendSkeleton();

  @override
  Widget build(BuildContext context) => SizedBox(
        height: _Legend.rowHeight + Spacing.xs,
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm, vertical: Spacing.xs),
          children: const [
            AppSkeleton(width: 88, height: 14, radius: Radii.sm),
            SizedBox(width: Spacing.md),
            AppSkeleton(width: 100, height: 14, radius: Radii.sm),
          ],
        ),
      );
}

/// U-28 — the legend: compact pill keys that WRAP when the family grows.
///
/// (U-29 doc fix: this comment used to carry the two superseded versions —
/// "scrolls sideways" and "one line only" — alongside the shipped one; the
/// build method below is the authority and this now says what it does.)
///
/// The QA rounds settled three things. Every carer's key carries the NAME AND
/// ROLE in the carer's own colour (the port had reduced it to unexplained
/// swatches); no `Chip` chrome — a bordered 32 dp chip row cost the grid
/// height it did not have, so the key is a bare `labelSmall` pill; and the
/// "Trocado" key appears only on a month that actually contains a swapped day
/// (the web's **U-18**). A four-carer family wraps onto a second row — the
/// rows appear only when the family has grown enough to need them, and a
/// horizontal scroll would hide the fourth carer behind a gesture nobody
/// knows is there.
class _Legend extends StatelessWidget {
  final List<Member> members;
  final List<MemberView> views;

  /// U-18 parity: whether the month on screen has any swapped day at all.
  final bool showSwapKey;

  /// F-07 (owner's QA, 29/09/2026): a carer's chip leads to the person.
  final void Function(Member member)? onOpen;

  const _Legend({
    required this.members,
    required this.views,
    required this.showSwapKey,
    this.onOpen,
  });

  /// One row of keys (the skeleton's height).
  static const rowHeight = PersonChip.target;

  @override
  Widget build(BuildContext context) {
    // F-27/S-11: colors are per member still IN the family (persistent
    // color_slot). F-56: a pending member has a colour and a place in the key,
    // marked so the legend does not claim someone who has not joined.
    // F-50: a viewer has no colour and is never on a day — no key for it.
    final active = members.where((m) => !m.hasLeft && !m.isViewer).toList()
      ..sort((a, b) => (a.colorSlot ?? 9).compareTo(b.colorSlot ?? 9));
    // U-28 QA: it WRAPS, it does not scroll.
    //
    // The arithmetic does not leave a choice. "Fernanda (Mãe)" is about 100 dp
    // with its swatch; four of those plus "Trocado" is roughly 490 dp against a
    // 360 dp phone. One line was never going to hold a four-carer family, and a
    // horizontal scroll hides the fourth carer behind a gesture nobody knows is
    // there. Two rows show everyone, and the rows only appear when the family
    // has grown enough to need them — a two-carer family still gets one.
    // F-07 (owner's QA, 29/09/2026): an avatar and the short name — the role
    // left the key, the chip leads to the person instead, and the children's
    // lane chips wear the same shape.
    final names = legendNames({for (final m in active) m.id: m.fullName});
    final l = AppL10n.of(context).l;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Spacing.sm, 0, Spacing.sm, 0),
      child: LayoutBuilder(builder: (context, box) {
        // F-07 (owner's QA, 29/09/2026, round 3): the names while the whole
        // key fits ONE line; past that, every carer is the avatar alone (the
        // name goes to the screen reader and a long-press tooltip) — four
        // carers and "Trocado" on an iPhone SE, where two rows of names took
        // the grid's height.
        final swapLabel = l[K.calSwapped];
        final named = [
          for (final m in active) PersonChip.widthOf(context, names[m.id]),
          if (showSwapKey) _swapKeyWidth(context, swapLabel),
        ];
        final compact = named.fold<double>(0, (a, w) => a + w) +
                Spacing.sm * (named.length - 1) >
            box.maxWidth;
        return Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          // The compact chip's 40 dp target already holds 8 dp around its
          // 32 dp circle: no extra gap, or the key spreads.
          spacing: compact
              ? Spacing.sm - (PersonChip.target - PersonChip.visual)
              : Spacing.sm,
          children: [
            for (final m in active)
              Builder(builder: (context) {
                final slot =
                    context.tokens.slot(profileSlotIndex(m.id, views));
                final base = names[m.id] ?? m.fullName;
                // The pending mark is the hollow avatar, never "(pendente)"
                // on the chip — the words stay for the screen reader.
                final pending = m.isPendingMember;
                return PersonChip(
                  key: ValueKey('legend-member-${m.id}'),
                  label: compact ? null : base,
                  semanticsLabel:
                      pending ? '$base ${l[KApp.calMemberPending]}' : base,
                  background: slot.tone.container,
                  border: slot.tone.border,
                  ink: slot.tone.onContainer,
                  onTap: onOpen == null ? null : () => onOpen!(m),
                  avatar: MiniAvatar(
                    key: ValueKey('legend-avatar-${m.id}'),
                    diameter: PersonChip.avatarSize,
                    letters: displayInitials(m.id, views),
                    fill: pending
                        ? Theme.of(context).colorScheme.surface
                        : slot.tone.solid,
                    ink: pending ? slot.tone.onContainer : slot.tone.onSolid,
                    dashedRing: pending ? slot.tone.onContainer : null,
                  ),
                );
              }),
            if (showSwapKey)
              // U-72: a NEUTRAL key — the swap has no colour of its own; the
              // cell keeps the carer's and wears the dashed border and ⇄.
              _key(context,
                  key: const ValueKey('legend-swap-key'),
                  slot: context.tokens.swapKey,
                  label: swapLabel,
                  dashed: true,
                  icon: Icons.swap_horiz),
          ],
        );
      }),
    );
  }

  /// The swap key's width — the [SlotPill] with [Spacing.sm] each side, and
  /// (U-72) its swap icon plus the gap after it.
  static double _swapKeyWidth(BuildContext context, String label) {
    final style = Theme.of(context).textTheme.labelSmall;
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final icon = (style?.fontSize ?? 12) + 2 + Spacing.xs;
    final width = painter.width + icon + 2 * Spacing.sm + 2;
    painter.dispose();
    return width.ceilToDouble();
  }

  /// One key, as the web draws it: a pill in the carer's own colour with their
  /// name in it.
  ///
  /// U-28 QA replaced a swatch-plus-label pair with this. The pill IS the
  /// colour, so carrying a separate swatch beside it said the same thing twice
  /// and spent width the legend cannot spare. The swapped key (neutral since
  /// U-72) keeps its dashed outline — that border is the signal, not the fill. U-25 moved the pill to
  /// [SlotPill], so the day sheet's chips are the same shape.
  Widget _key(BuildContext context,
          {Key? key,
          required SlotColors slot,
          required String label,
          bool dashed = false,
          IconData? icon}) =>
      SlotPill(
          key: key,
          slot: slot,
          label: label,
          height: 22,
          dashed: dashed,
          icon: icon);
}

class _MonthGrid extends StatelessWidget {
  final DateTime month;
  final Map<String, CareSchedule> daysByIso;

  /// F-07: *Todas* — the dates whose children are with different carers.
  final Map<String, List<CareSchedule>> divergentByIso;

  /// F-07: child id → first name, for the split cell's spoken label.
  final Map<int, String> laneNames;

  /// F-07: child id → avatar letters (`childInitials`).
  final Map<int, String> laneInitials;
  final Map<String, SwapRequest> frozenByIso;
  final Map<String, List<ChildEvent>> agendaByIso;
  final int? ownProfileId;
  final List<MemberView> views;
  final DateTime today;
  final bool loading;
  final Set<String> selectedIso;
  final void Function(DateTime) onDayTap;
  final void Function(DateTime) onDayLongPress;

  /// Owner's QA of 3.1.10: the finger moved while still pressing — over
  /// [onDragSelect]'s day — and was lifted ([onDragEnd]).
  final void Function(DateTime) onDragSelect;
  final VoidCallback onDragEnd;

  /// What the PageView's box gives this month, in logical pixels. The cell
  /// height is derived from it and the number of weeks the month really has.
  final double availableHeight;

  /// U-40: the sentence under an empty month (`emptyMonthPrompt`, core), the
  /// F-39 sentence for the beyond-horizon case, and the wizard door.
  final EmptyMonthPrompt emptyPrompt;
  final String horizonNote;
  final VoidCallback onPlanMonth;

  /// F-115: the grid shows the plan with the open requests applied.
  final bool preview;

  const _MonthGrid({
    required this.month,
    required this.daysByIso,
    this.divergentByIso = const {},
    this.laneNames = const {},
    this.laneInitials = const {},
    required this.frozenByIso,
    this.agendaByIso = const {},
    required this.ownProfileId,
    required this.views,
    required this.today,
    required this.loading,
    required this.selectedIso,
    required this.onDayTap,
    required this.onDayLongPress,
    required this.onDragSelect,
    required this.onDragEnd,
    required this.availableHeight,
    required this.emptyPrompt,
    required this.horizonNote,
    required this.onPlanMonth,
    this.preview = false,
  });

  /// The F-12 cell badge — mirror of Home.razor's day-frozen markup: a bell
  /// when the request awaits MY response (overdue gets the red variant), an
  /// hourglass when it awaits someone else; the semantics label carries the web's title text.
  _FrozenMark? _markFor(SwapRequest? frozen, Localization l) {
    if (frozen == null) return null;
    final awaitingMe = frozen.targetProfileId == ownProfileId;
    final overdue =
        frozen.toView().priorityTag(FamilyTime.now()) == SwapPriorityTag.overdue;
    if (awaitingMe) {
      return _FrozenMark(
        badge: Icons.notifications_active,
        overdue: overdue,
        // U-63: a day with no handoff time is not "late" at 00:01.
        label: l[!overdue
            ? K.calAwaitingYou
            : frozen.toView().dayStartedWithoutTime(FamilyTime.now())
                ? KApp.calDayStartedAwaitingYou
                : K.calOverdueAwaitingYou],
      );
    }
    String? targetName;
    for (final v in views) {
      if (v.id == frozen.targetProfileId) {
        targetName = v.fullName;
        break;
      }
    }
    return _FrozenMark(
      badge: Icons.hourglass_top,
      overdue: false,
      label: l
          .format(K.calAwaitingFrom, [targetName ?? l[K.calOtherCaregiver]]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    // Sunday-first: DateTime.weekday has Mon=1..Sun=7, so %7 puts Sunday at 0
    // — same blank count as the web's (int)firstDayOfMonth.DayOfWeek.
    final blanksBefore = DateTime(month.year, month.month, 1).weekday % 7;
    final todayIso = CareSchedule.isoDate(today);
    // Sunday-first initials per language — the catalog carries the row
    // (K.calWeekdayInitials: "D,S,T,Q,Q,S,S" · "S,M,T,W,T,F,S").
    final weekdayInitials =
        AppL10n.of(context).l[K.calWeekdayInitials].split(',');

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      children: [
        Row(
          children: [
            for (final w in weekdayInitials)
              Expanded(
                child: Center(
                  child: Text(w,
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        // U-28: the cell is sized by its CONTENT, not by the accident of being
        // square. `GridView.count` defaults to `childAspectRatio: 1`, which on a
        // phone gives a ~43 dp cell for the ~50 dp the day number, the avatar
        // and the handoff mark need — every assigned day rendered
        // `BOTTOM OVERFLOWED`. The height is fixed and the ratio derives from
        // the real width, so the same cell holds on any screen.
        LayoutBuilder(builder: (context, constraints) {
          final cellWidth = (constraints.maxWidth - 6 * 4) / 7;
          // Weeks this month actually needs — a February that starts on Sunday
          // is four rows, most months are five, and only a 31-day month
          // starting on Saturday is six.
          final rows = ((blanksBefore + daysInMonth) / 7).ceil();
          // What is left after the weekday initials, the list's bottom padding
          // and the gaps between rows.
          const chrome = 20.0 + 2 + 8;
          // U-40: the strip is part of what has to fit under the initials.
          final strip =
              emptyPrompt == EmptyMonthPrompt.none ? 0.0 : _emptyStripHeight;
          final free =
              availableHeight - chrome - strip - (rows - 1) * _daySpacing;
          final cellHeight = (free / rows)
              .clamp(_dayCellMinHeight, _dayCellMaxHeight);
          final ratio = cellWidth / cellHeight;
          if (loading) {
            // U-27: the grid's own shape, at its own aspect ratio — the month
            // does not jump into place when the days land.
            return AppSkeletonCalendar(childAspectRatio: ratio);
          }
          // U-39: one typographic step for the whole month, chosen from the
          // cell this range produced, at the READER's scale (the factor at
          // the cell's own type size — exact for the number, within a hair
          // for the 9–11 px lines), and with the time's width MEASURED in
          // the reader's language rather than counted.
          final scale = MediaQuery.textScalerOf(context).scale(TypeScale.label) /
              TypeScale.label;
          final type = DayCellType.resolve(
              width: cellWidth,
              height: cellHeight,
              scale: scale,
              timeWidth: (fontSize) => _widestTime(context, fontSize));
          return _grid(
              context, ratio, type, daysInMonth, blanksBefore, todayIso);
        }),
        // U-40: thirty grey dots look like a plan; the sentence says there is
        // none, and what to do — under the grid it describes, in the list, so
        // it travels with the month.
        if (emptyPrompt != EmptyMonthPrompt.none)
          EmptyMonthStrip(
            month: month,
            prompt: emptyPrompt,
            horizonNote: horizonNote,
            onPlan: onPlanMonth,
          ),
      ],
    );
  }

  /// The width of the widest handoff time the reader's language prints, at
  /// [fontSize] (already scaled), in the style the cell paints it with. Two
  /// probes cover both catalogs: "10:00" / "10:00 AM" and "12:00" /
  /// "12:00 PM" — the 12-hour clock adds a period, and the digits differ.
  double _widestTime(BuildContext context, double fontSize) {
    final l = AppL10n.of(context).l;
    final style =
        DefaultTextStyle.of(context).style.copyWith(fontSize: fontSize, height: 1);
    var widest = 0.0;
    for (final probe in const ['10:00', '12:00']) {
      final painter = TextPainter(
        text: TextSpan(text: l.formatTimeString(probe), style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    return widest;
  }

  /// Owner's QA of 3.1.10 — the day under [position] in a grid of [size]:
  /// seven columns 4 dp apart, rows [_daySpacing] apart. Off the grid it is
  /// null — unless [clamp], for a drag, which stops at the month's first and
  /// last day instead of leaving it.
  DateTime? _dayAt(Offset position, Size size, double ratio, int blanksBefore,
      int daysInMonth,
      {bool clamp = false}) {
    const gap = 4.0;
    final cellWidth = (size.width - gap * 6) / 7;
    final cellHeight = cellWidth / ratio;
    var col = (position.dx / (cellWidth + gap)).floor();
    final row = (position.dy / (cellHeight + _daySpacing)).floor();
    if (!clamp && (col < 0 || col > 6 || row < 0)) return null;
    col = col.clamp(0, 6);
    var day = math.max(row, 0) * 7 + col - blanksBefore + 1;
    if (day < 1 || day > daysInMonth) {
      if (!clamp) return null;
      day = day.clamp(1, daysInMonth);
    }
    return DateTime(month.year, month.month, day);
  }

  Widget _grid(BuildContext context, double ratio, DayCellType type,
          int daysInMonth, int blanksBefore, String todayIso) =>
      // Owner's QA of 3.1.10: the long press belongs to the GRID, not to a
      // cell — a cell's own press could not follow the finger into the next
      // one. Press and drag paints the run; press alone picks the day. The
      // cell keeps its semantic long press for screen readers.
      Builder(
        builder: (gridContext) {
          Size size() => (gridContext.findRenderObject()! as RenderBox).size;
          return GestureDetector(
            // Each cell already says "double-tap and hold to select" (U-32);
            // the grid's own press is for fingers, and as a node of its own
            // it would read as an unlabelled button the size of the month.
            excludeFromSemantics: true,
            onLongPressStart: (d) {
              final day = _dayAt(
                  d.localPosition, size(), ratio, blanksBefore, daysInMonth);
              if (day != null) onDayLongPress(day);
            },
            onLongPressMoveUpdate: (d) {
              final day = _dayAt(
                  d.localPosition, size(), ratio, blanksBefore, daysInMonth,
                  clamp: true);
              if (day != null) onDragSelect(day);
            },
            onLongPressEnd: (_) => onDragEnd(),
            onLongPressCancel: onDragEnd,
            child: GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            // 3 dp, not 4: five gaps in a six-week month, and the month has to
            // clear the admin strip on a 700 dp phone.
            mainAxisSpacing: _daySpacing,
            crossAxisSpacing: 4,
            childAspectRatio: ratio,
            children: [
              for (var i = 0; i < blanksBefore; i++) const SizedBox.shrink(),
              for (var day = 1; day <= daysInMonth; day++)
                _DayCell(
                  date: DateTime(month.year, month.month, day),
                  day: daysByIso[CareSchedule.isoDate(
                      DateTime(month.year, month.month, day))],
                  lanes: divergentByIso[CareSchedule.isoDate(
                          DateTime(month.year, month.month, day))] ??
                      const [],
                  laneNames: laneNames,
                  laneInitials: laneInitials,
                  frozenMark: _markFor(
                      frozenByIso[CareSchedule.isoDate(
                          DateTime(month.year, month.month, day))],
                      AppL10n.of(context).l),
                  views: views,
                  agenda: agendaByIso[CareSchedule.isoDate(
                          DateTime(month.year, month.month, day))] ??
                      const [],
                  isToday: CareSchedule.isoDate(
                          DateTime(month.year, month.month, day)) ==
                      todayIso,
                  isSelected: selectedIso.contains(CareSchedule.isoDate(
                      DateTime(month.year, month.month, day))),
                  preview: preview,
                  type: type,
                  onTap: onDayTap,
                  // The screen reader's press has no finger to lift, so it
                  // ends where it starts.
                  onLongPress: (d) {
                    onDayLongPress(d);
                    onDragEnd();
                  },
                ),
            ],
          ),
          );
        },
      );
}

/// U-40 — the sentence under an empty month. Two shapes, both decided in
/// core (`emptyMonthPrompt`): the month named plus *Gerar plano*, or the F-39
/// sentence alone when the wizard could not write a single day of this month.
/// Discreet on purpose — muted body text and a text button, never a banner:
/// an empty future month is a normal state, not a warning. Public so the
/// tests can find its door by key.
class EmptyMonthStrip extends StatelessWidget {
  final DateTime month;
  final EmptyMonthPrompt prompt;
  final String horizonNote;
  final VoidCallback onPlan;

  /// The *Gerar plano* button.
  static const Key planKey = Key('empty-month-plan');

  const EmptyMonthStrip({
    super.key,
    required this.month,
    required this.prompt,
    required this.horizonNote,
    required this.onPlan,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final style = Theme.of(context)
        .textTheme
        .bodySmall
        ?.copyWith(color: context.tokens.textMuted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, Spacing.sm, 4, 0),
      child: prompt == EmptyMonthPrompt.beyondHorizon
          ? Text(horizonNote, style: style, textAlign: TextAlign.center)
          : Row(
              children: [
                Expanded(
                  child: Text(
                    l.format(K.calEmptyMonth, [l.monthName(month.month)]),
                    style: style,
                  ),
                ),
                // U-61: the full 48 dp target (U-32) — a first run's only
                // door to the wizard measured 40 dp under the compact density.
                TextButton(
                  key: planKey,
                  onPressed: onPlan,
                  child: Text(l[K.calEmptyMonthPlan]),
                ),
              ],
            ),
    );
  }
}

/// The carer's disc in a day cell — a circle that takes its new radius on
/// the SAME frame the cell does.
///
/// It was a `CircleAvatar`, which is an `AnimatedContainer` inside: when the
/// U-39 step drops from comfortable to compact (the selection bar appearing
/// takes the cell from 61 dp to its 50 dp floor), the avatar kept animating
/// from radius 12 to 9 for 200 ms while the cell had already shrunk, and for
/// those frames 14 + 2 + 24 + 2 + 11 = 51 dp of content sat in a 46 dp
/// column — `RenderFlex overflowed by 5 pixels`, found by U-40's strip, which
/// is what first pushed a month with marks to the floor in a test. A cell's
/// geometry is decided once per layout; nothing inside it may tween.
class DayCellAvatar extends StatelessWidget {
  final double radius;
  final Color color;
  final Widget child;

  const DayCellAvatar({
    super.key,
    required this.radius,
    required this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          child: Center(child: child),
        ),
      );
}

/// What a frozen day paints on its cell (computed in [_MonthGrid._markFor]).
class _FrozenMark {
  final IconData badge; // bell (mine) · hourglass (theirs)
  final bool overdue;
  final String label; // semantics — the web's badge title
  const _FrozenMark(
      {required this.badge, required this.overdue, required this.label});
}

class _DayCell extends StatelessWidget {
  final DateTime date;
  final CareSchedule? day;

  /// F-07: on a divergent date of *Todas*, every child's row — the fill is
  /// split between their carers' tones and the cell says who has whom.
  final List<CareSchedule> lanes;
  final Map<int, String> laneNames;
  final Map<int, String> laneInitials;
  final _FrozenMark? frozenMark;
  final List<MemberView> views;

  /// F-55: the day's live agenda items, first one first.
  final List<ChildEvent> agenda;
  final bool isToday;
  final bool isSelected;

  /// F-115: a day with a request says what it WOULD be.
  final bool preview;

  /// U-39 — the typographic step [_MonthGrid] resolved for this month,
  /// text-scale cap included (see [DayCellType.resolve]).
  final DayCellType type;
  final void Function(DateTime) onTap;
  final void Function(DateTime) onLongPress;

  const _DayCell({
    required this.date,
    required this.day,
    this.lanes = const [],
    this.laneNames = const {},
    this.laneInitials = const {},
    required this.frozenMark,
    required this.views,
    this.agenda = const [],
    required this.isToday,
    required this.isSelected,
    this.preview = false,
    required this.type,
    required this.onTap,
    required this.onLongPress,
  });

  /// "Agenda: Escola 10:30" / "Agenda: Escola 10:30 e mais 2".
  String _agendaAloud(Localization l) {
    final first = agenda.first;
    final kind = AgendaKind.parse(first.kind) ?? AgendaKind.other;
    final what = [
      l[kind.labelKey],
      if (first.startTime != null) l.formatTimeString(first.startTime!),
    ].join(' ');
    return agenda.length == 1
        ? l.format(KApp.agendaCellAria, [what])
        : l.format(KApp.agendaCellAriaMore, [what, agenda.length - 1]);
  }

  /// The day number — and, on a day with agenda items, the first item's icon
  /// beside it, with a small "+" on its shoulder when more follow (owner's
  /// validation, 25/09/2026). The first line, because the third is the
  /// handoff time or the frozen mark and was already the tightest (U-39).
  ///
  /// The icon holds the step's size while the number follows the reader's
  /// scale: at 1.3× a scaled icon plus a "+" beside it overflowed the 360 dp
  /// cell by 8 px (the worst-case test). The "+" sits inside a box reserved
  /// for it, never beside the icon; the rare line that still does not fit
  /// shrinks as a whole, never below the product's floor (U-48).
  Widget _numberLine(BuildContext context, AppTokens tokens, Color? ink) {
    final number = Text('${date.day}',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontSize: type.number, height: 1, color: ink));
    if (agenda.isEmpty) return number;
    final size = type.number;
    final color = ink ?? tokens.textMuted;
    final kind = AgendaKind.parse(agenda.first.kind) ?? AgendaKind.other;
    final icon = Icon(agendaKindIcon(kind), size: size, color: color);
    return AppShrinkToFit(
      alignment: Alignment.center,
      child: Row(
        key: ValueKey('cell-agenda-${date.day}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          number,
          SizedBox(width: size * 0.15),
          if (agenda.length == 1)
            icon
          else
            SizedBox(
              width: size * 1.4,
              height: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  PositionedDirectional(start: 0, top: 0, child: icon),
                  PositionedDirectional(
                    end: 0,
                    top: -size * 0.2,
                    child: Icon(Icons.add,
                        key: ValueKey('cell-agenda-more-${date.day}'),
                        size: size * 0.6,
                        color: color),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final assignment = day == null
        ? null
        : DayAssignment(
            scheduledParentId: day!.scheduledParentId,
            actualParentId: day!.actualParentId,
          );
    final paint = dayPaint(assignment, views);
    final slot = _slotOf(context, paint);
    final split = lanes.length > 1;
    // F-07 (owner's QA, 29/09/2026): one COLUMN per distinct carer, in the
    // children's order — the carer's avatar on top, the children's (neutral)
    // below, so who has whom reads without a tap. `fitSplitCell` (core)
    // sizes it all. Round 3: each column stands on its carer's light tone
    // (a white cell read as "not planned"), under a neutral border.
    final carers = <int, List<int?>>{};
    for (final r in lanes) {
      (carers[r.effectiveParentId] ??= []).add(r.childId);
    }
    LinearGradient? bands;
    if (split) {
      final tones = [
        for (final id in carers.keys)
          context.tokens.slot(profileSlotIndex(id, views)).tone.container,
      ];
      final n = tones.length;
      // Hard stops: flat bands, not a blend.
      bands = LinearGradient(
        colors: [for (final t in tones) ...[t, t]],
        stops: [
          for (var i = 0; i < n; i++) ...[i / n, (i + 1) / n],
        ],
      );
    }
    final initial = parentInitial(assignment, views);
    final assigned = paint is! DayUnassigned;
    // U-72: the swap is a MARK on the real carer's colour — a dashed border
    // instead of the slot's solid one, and the swap icon on the avatar's corner.
    // A split day (F-07) is swapped when any of its lanes is.
    final swapMark = (paint is DaySlot && paint.swapped) ||
        (split &&
            lanes.any((r) => isSwapped(DayAssignment(
                scheduledParentId: r.scheduledParentId,
                actualParentId: r.actualParentId))));

    final primary = Theme.of(context).colorScheme.primary;
    final tokens = context.tokens;
    // The marks' ink: the carer's strong shade on a one-carer cell; a split
    // cell stands on several tones, so its border is the text ink (textMuted
    // measured 2.87:1 on the orange band — under 1.4.11's 3:1).
    final swapInk = split ? tokens.text : AppTokens.swapInk(slot.tone);
    final l = AppL10n.of(context).l;

    // U-29 — the cell says to a screen reader what it paints for everyone
    // else. Colour was never the only vector VISUALLY (texture, initial), but
    // the grid was mute: a blind reader heard bare day numbers, and who is
    // responsible, the swap and the handoff time are the whole calendar.
    String? responsibleName;
    final effectiveId = assignment?.effectiveParentId;
    if (split) {
      // F-07: "Lia com Ana; Theo com Bruno" — the split said aloud.
      String nameOf(int id) =>
          views.where((v) => v.id == id).firstOrNull?.fullName ?? '';
      responsibleName = [
        for (final r in lanes)
          l.format(KApp.calLaneWith,
              [laneNames[r.childId] ?? '', nameOf(r.effectiveParentId)]),
      ].join('; ');
    } else if (effectiveId != null) {
      for (final v in views) {
        if (v.id == effectiveId) {
          responsibleName = v.fullName;
          break;
        }
      }
    }
    // U-32: a day with nobody says so — U-11's own phrase, idle in the
    // catalog since the port. Before, a blind reader heard bare numbers for
    // every unplanned day and could not tell "not loaded" from "nobody".
    final semanticsLabel = [
      '${date.day}',
      if (isToday) l[K.calToday],
      if (responsibleName != null)
        responsibleName
      else if (!assigned)
        l[K.calAriaNoResponsible],
      if (swapMark) l[K.calSwapped],
      if (frozenMark != null && preview)
        responsibleName == null
            ? l[KApp.previewCellRemovedAria]
            : l.format(KApp.previewCellAria, [responsibleName])
      else if (frozenMark != null)
        frozenMark!.label
      else if (day?.handoffTime != null)
        '${l[K.editorHandoffTime]} '
            '${l.formatTimeString(day!.handoffTime!)}',
      // The agenda mark is drawn for the eye; this is the same fact aloud.
      if (agenda.isNotEmpty) _agendaAloud(l),
    ].join(', ');

    return Semantics(
      button: true,
      selected: isSelected,
      label: semanticsLabel,
      // One node per cell: the inner texts (number, initial, time) would read
      // as loose fragments, and the composed label already carries them all.
      excludeSemantics: true,
      onTap: () => onTap(date),
      onLongPress: () => onLongPress(date),
      // U-32: the long press is the only way into bulk selection on Android
      // and nothing announced it — TalkBack reads these as "double-tap to
      // open the day; double-tap and hold to select several days".
      onTapHint: l[K.calAriaTapHint],
      onLongPressHint: l[K.calAriaLongPressHint],
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.md),
              color: isSelected
                  ? primary.withValues(alpha: 0.12)
                  : split
                      ? null
                      : assigned
                          ? slot.tone.container
                          : null,
              gradient: isSelected ? null : bands,
            ),
            // U-48: the border is a FOREGROUND decoration, so the ink below
            // fills the whole cell (a `decoration` border insets the child by
            // its width, and the U-28/U-39 suites measure the InkWell as the
            // cell) and the ring draws over hover and ripple, never under.
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.md),
              // U-28: "today" was a 2 px indigo hairline that vanished into a
              // tinted cell. It is the mark a reader looks for FIRST, so it
              // takes the text colour and real weight — the web's black ring.
              border: isSelected
                  ? Border.all(color: primary, width: 2)
                  : isToday
                      ? Border.all(color: tokens.text, width: 2.5)
                      : Border.all(
                          color: assigned && !swapMark && !split
                              ? slot.tone.border
                              : tokens.outline),
            ),
            // U-48: the ink lives INSIDE the tinted box. An `InkWell` paints
            // its hover and ripple on the nearest `Material` — the
            // Scaffold's, UNDER this opaque container — so on the web a
            // pointer over an assigned day showed nothing (and a tap rippled
            // under the fill). A transparent `Material` between the fill and
            // the ink puts the state layer over the tint, at Material 3's
            // 8 % of the slot's own colour (the card's 4 % vanished on a
            // tinted container). The pointer cursor is the InkWell's own.
            child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(Radii.md),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onTap(date),
                // U-11: the mobile entry point to bulk selection lives on the
                // GRID since the owner's QA of 3.1.10 (press and drag); the
                // semantic long press above stays for screen readers.
                hoverColor: (assigned ? slot.tone.solid : tokens.text)
                    .withValues(alpha: _hoverAlpha),
                child: CustomPaint(
              painter: assigned && !split
                  ? SlotPatternPainter(slot.pattern, slot.tone.border)
                  : null,
              // U-39: one clamp over the cell's texts, a no-op wherever the
              // step fits at the reader's scale (DayCellType.textScaleCap).
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: type.textScaleCap,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _numberLine(context, tokens,
                        assigned ? slot.tone.onContainer : null),
                    const SizedBox(height: DayCellType.gap),
                    // F-07: the split day draws its columns in the avatar's
                    // place — number and columns centred as one group, as
                    // every other cell centres number and avatar (round 3).
                    if (split)
                      _SplitColumns(
                        key: ValueKey('cell-split-${date.day}'),
                        carers: carers,
                        views: views,
                        laneInitials: laneInitials,
                        avatarDiameter: type.avatarRadius * 2,
                      )
                    else
                      _SwapBadged(
                        swapped: swapMark,
                        avatarRadius: type.avatarRadius,
                        colors: tokens.swapBadge(slot.tone),
                        badgeKey: ValueKey('cell-swap-${date.day}'),
                        child: DayCellAvatar(
                          radius: type.avatarRadius,
                          color:
                              assigned ? slot.tone.solid : Colors.transparent,
                          child: Text(initial,
                              style: TextStyle(
                                  fontSize: type.initial,
                                  height: 1,
                                  color: assigned
                                      ? slot.tone.onSolid
                                      : Theme.of(context).hintColor)),
                        ),
                      ),
                    // U-29 round 4 (owner): the same breath the date already
                    // gets above the avatar — without it the time sat glued to
                    // the initial. Gated, so a badge-less cell stays centred.
                    if (!split &&
                        (frozenMark != null || day?.handoffTime != null))
                      const SizedBox(height: DayCellType.gap),
                    // Web parity: the frozen badge REPLACES the handoff badge.
                    // (U-29: its label rides the CELL's semantics node now.)
                    // F-07: the split day has no room for a mark or a time
                    // (they may differ per child); the tap shows both.
                    if (split)
                      const SizedBox.shrink()
                    else if (frozenMark != null)
                      Container(
                        padding: frozenMark!.overdue
                            ? const EdgeInsets.symmetric(horizontal: 3)
                            : EdgeInsets.zero,
                        decoration: frozenMark!.overdue
                            ? BoxDecoration(
                                color: tokens.danger.container,
                                borderRadius: BorderRadius.circular(6),
                              )
                            : null,
                        child: Icon(frozenMark!.badge,
                            size: type.mark,
                            color: frozenMark!.overdue
                                ? tokens.danger.onContainer
                                : frozenMark!.badge ==
                                        Icons.notifications_active
                                    ? tokens.warning.solid
                                    : tokens.textMuted),
                      )
                    else if (day?.handoffTime != null)
                      // U-28: the TIME, not an anonymous swap arrow. The web
                      // prints "18:00" on every handoff day and the port replaced
                      // it with an icon that says a handoff exists but not when —
                      // which is the only thing a parent reads a handoff day for.
                      // (It is also what the square cell had no room for: the
                      // overflow the review caught was this line being clipped.)
                      Text(
                        AppL10n.of(context)
                            .l
                            .formatTimeString(day!.handoffTime!),
                        // One line, always: the step and the cap were chosen
                        // so it fits; below the design size (which U-28
                        // measured to fit) a clip beats a second line that
                        // would push the avatar out of the cell.
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: TextStyle(
                            fontSize: type.time,
                            height: 1,
                            color: assigned
                                ? slot.tone.onContainer
                                : Theme.of(context).hintColor),
                      ),
                  ],
                ),
              ),
                ),
              ),
            ),
          ),
          // Drawn over the fill. The selected/today ring outranks it (both
          // sit on the cell's edge); U-72's swap icon on the avatar's corner is
          // what keeps the swap readable on those two cells.
          if (swapMark && !isSelected && !isToday)
            CustomPaint(
              key: ValueKey('cell-swap-border-${date.day}'),
              painter: DashedBorderPainter(
                  color: swapInk,
                  radius: Radii.md,
                  strokeWidth: _swapBorderWidth),
            ),
          // The web's corner mark on selected cells.
          if (isSelected)
            Positioned(
              top: 2,
              right: 2,
              child: Icon(Icons.check, size: 12, color: primary),
            ),
        ],
      ),
    );
  }

  /// Material 3's hover state layer: 8 % of the content colour.
  static const double _hoverAlpha = 0.08;

  /// U-72: the swap's dashed border — the "today" ring's weight, so the mark
  /// reads at a glance on a tinted cell (it was 2 dp in the slot's pale
  /// border tone, under 3:1 everywhere).
  static const double _swapBorderWidth = DayCellType.ring;
}

/// U-72 — the swap icon (⇄) on the avatar's TOP-START corner, centred on the
/// circle's 45° point so it reads as a badge of the avatar (owner's preview,
/// 05/12/2026: moved there from the end side and made a little smaller).
/// The corners of the CELL belong to the selection check and the agenda mark,
/// the bottom line to the handoff time or the frozen mark; the avatar's own
/// corner collides with none of them, and the icon survives the today and
/// selected rings that cover the dashed border.
///
/// The avatar keeps its own size: the badge overflows the avatar's box
/// sideways and, at most by [DayCellType.gap], upwards — no layout change,
/// so the U-28/U-39 height budget is untouched and the day number above is
/// never touched. The disc's colours and its thin ring are the tokens'
/// ([AppTokens.swapBadge]): they differ by theme, by the owner's preview.
class _SwapBadged extends StatelessWidget {
  final bool swapped;
  final double avatarRadius;
  final SwapBadgeColors colors;
  final Key badgeKey;
  final Widget child;

  const _SwapBadged({
    required this.swapped,
    required this.avatarRadius,
    required this.colors,
    required this.badgeKey,
    required this.child,
  });

  /// The disc's diameter for an avatar of [radius]: about 8.5 dp on the
  /// compact 18 dp avatar, 11.4 dp on the comfortable 24 dp one. A mark, not
  /// text — fixed dp, never scaled with the reader's font.
  static double diameterFor(double radius) => radius * 0.95;

  /// The circle's 45° point, measured from the avatar box's corner.
  static double _cornerInset(double radius) => radius * (1 - math.sqrt1_2);

  @override
  Widget build(BuildContext context) {
    if (!swapped) return child;
    final d = diameterFor(avatarRadius);
    final side = avatarRadius * 2;
    return SizedBox(
      width: side,
      height: side,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: child),
          PositionedDirectional(
            // Centred on the top-start 45° point of the circle; never higher
            // than the gap under the day number.
            start: _cornerInset(avatarRadius) - d / 2,
            top: math.max(
                _cornerInset(avatarRadius) - d / 2, -DayCellType.gap),
            child: Container(
              key: badgeKey,
              width: d,
              height: d,
              decoration: BoxDecoration(
                color: colors.fill,
                shape: BoxShape.circle,
                border: Border.all(
                    color: colors.ring, width: AppTokens.swapBadgeRing),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.swap_horiz, size: d * 0.9, color: colors.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// F-07 (owner's QA, 29/09/2026) — the split day's columns: one per carer,
/// the carer's avatar on top and the children's below (a "+N" when they do
/// not fit). Sized by `fitSplitCell` (core), whose floors are exception D
/// of `no_tiny_text_test` — the letters here are under the U-48 floor on
/// purpose, by the owner's decision, and ONLY here.
class _SplitColumns extends StatelessWidget {
  final Map<int, List<int?>> carers;
  final List<MemberView> views;
  final Map<int, String> laneInitials;
  final double avatarDiameter;

  const _SplitColumns({
    super.key,
    required this.carers,
    required this.views,
    required this.laneInitials,
    required this.avatarDiameter,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final surface = Theme.of(context).colorScheme.surface;
    return LayoutBuilder(builder: (context, box) {
      final entries = carers.entries.toList();
      final width = box.maxWidth;
      final fit = fitSplitCell(
        width: width,
        avatarDiameter: avatarDiameter,
        childrenPerColumn: [for (final e in entries) e.value.length],
      );
      Widget child(String letters) => MiniAvatar(
            diameter: fit.childDiameter,
            letters: letters,
            fill: surface,
            ink: tokens.text,
            ring: tokens.textMuted,
            letterScale: SplitCellFit.childLetter,
          );
      // Each column is centred on its band. Round 3 (owner, iPhone SE with
      // four carers): the carers' floor (14 dp) is wider than a quarter of a
      // 46 dp cell, so they OVERLAP there, ringed in the surface colour so
      // each circle stays whole — instead of the fourth falling off the edge.
      final column = width / entries.length;
      final overlapping = fit.carerDiameter > column;
      final step = fit.childDiameter * (1 - SplitCellFit.overlap);
      double left(double centre, double size) =>
          (centre - size / 2).clamp(0.0, math.max(0.0, width - size));
      return SizedBox(
          width: width,
          height: fit.carerDiameter + 2 + fit.childDiameter,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final (i, e) in entries.indexed) ...() {
                final centre = column * (i + 0.5);
                final slot = tokens.slot(profileSlotIndex(e.key, views));
                final count = fit.shown[i] + (fit.more[i] > 0 ? 1 : 0);
                final start = left(
                    centre, fit.childDiameter + (count - 1) * step);
                return [
                  Positioned(
                    left: left(centre, fit.carerDiameter),
                    top: 0,
                    child: MiniAvatar(
                      diameter: fit.carerDiameter,
                      letters: displayInitials(e.key, views),
                      fill: slot.tone.solid,
                      ink: slot.tone.onSolid,
                      ring: overlapping ? surface : null,
                      letterScale: SplitCellFit.carerLetter,
                    ),
                  ),
                  for (var k = 0; k < fit.shown[i]; k++)
                    Positioned(
                      left: start + k * step,
                      top: fit.carerDiameter + 2,
                      child: child(laneInitials[e.value[k]] ?? '?'),
                    ),
                  if (fit.more[i] > 0)
                    Positioned(
                      left: start + fit.shown[i] * step,
                      top: fit.carerDiameter + 2,
                      child: child('+${fit.more[i]}'),
                    ),
                ];
              }(),
            ],
          ),
      );
    });
  }
}

/// Owner's QA of 3.1.10 — the system strips the calendar queues, in order.
enum _SystemStrip {
  pushToday,
  checklist,
  planEnd,
  handoffNudge,
  planHole,
  handoffOffer,
}

/// T-106: one month's own reads, as the cache keeps them.
class _MonthData {
  _MonthData({required this.rows, required this.frozen, required this.events});

  final List<CareSchedule> rows;
  final List<SwapRequest> frozen;
  final List<ChildEvent> events;

  /// The number of the load that read it — a newer read always wins.
  int seq = 0;

  /// The lane view last derived from it, and the lane it was derived for.
  _MonthView? view;
  String? viewKey;
}

/// T-106: the grid's four maps for one month in one lane.
class _MonthView {
  const _MonthView({
    required this.days,
    required this.divergent,
    required this.agenda,
    required this.frozen,
  });

  static const empty =
      _MonthView(days: {}, divergent: {}, agenda: {}, frozen: {});

  final Map<String, CareSchedule> days;
  final Map<String, List<CareSchedule>> divergent;
  final Map<String, List<ChildEvent>> agenda;
  final Map<String, SwapRequest> frozen;
}

/// T-106: everything a full load reads that does not change with the month.
class _ContextData {
  const _ContextData({
    required this.members,
    required this.roles,
    required this.ownProfile,
    required this.upcoming,
    required this.openInvitation,
    required this.lastPlannedDay,
    required this.children,
    required this.yesterdayRows,
    required this.pendingForMe,
    required this.mySent,
    required this.todayNotices,
    required this.yesterdayRow,
  });

  final List<Member> members;
  final List<Role> roles;
  final Member? ownProfile;
  final List<CareSchedule> upcoming;
  final bool openInvitation;
  final DateTime? lastPlannedDay;
  final List<Child> children;
  final List<CareSchedule> yesterdayRows;
  final List<SwapRequest> pendingForMe;
  final List<SwapRequest> mySent;
  final List<DayNotice> todayNotices;
  final CareSchedule? yesterdayRow;
}

/// U-73 (owner, 05/12/2026): the preview's icon in the app bar — outlined
/// while off, FILLED while on (the shape says the state, never colour alone,
/// U-32). The switch animates both ways: the filled glyph enters with a small
/// pop (0.6 → 1.15 → 1) and a fade; leaving, the outlined one comes back with
/// the plain scale, no pop. Under "reduce motion" the swap is instant and the
/// end state identical.
class _PreviewToggleIcon extends StatelessWidget {
  final bool on;
  const _PreviewToggleIcon({required this.on});

  static const _duration = Duration(milliseconds: 250);

  static final _pop = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.6, end: 1.15), weight: 60),
    TweenSequenceItem(tween: Tween(begin: 1.15, end: 1.0), weight: 40),
  ]);
  static final _plain = Tween<double>(begin: 0.6, end: 1.0);

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedSwitcher(
      duration: still ? Duration.zero : _duration,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        // Only the filled glyph ENTERING pops; the one leaving (either way)
        // and the outlined one returning scale plainly.
        final popping = on && child.key == const ValueKey(true);
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: (popping ? _pop : _plain).animate(animation),
            child: child,
          ),
        );
      },
      child: Icon(on ? Icons.preview : Icons.preview_outlined,
          key: ValueKey(on)),
    );
  }
}
