import 'dart:async';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import '../widgets/day_agenda.dart';
import '../widgets/ui/ui.dart';
import '../theme/tokens.dart';

import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/day_account.dart';
import 'package:entrelares_db_contracts/models/day_account_reply.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import 'package:entrelares_db_contracts/models/swap_request.dart';
import '../services/admin_mode.dart';
import '../services/custody_data_source.dart';
import '../widgets/admin_mode_offer.dart';
import '../widgets/app_l10n.dart';
import '../widgets/person_chip.dart';
import '../widgets/app_snack.dart';
import '../widgets/slot_pill.dart';

/// What the sheet did — the caller picks the toast, mirroring the web's four
/// success paths (`toastSaved` · `toastDayCleared` · `toastSwapRequested` ·
/// `toastRevertRequested`).
enum DaySheetOutcome { saved, cleared, swapRequested, revertRequested }

/// U-25: the pencil that turns the summary into the editor — keyed so a flow
/// test reaches it without a localized finder. Since U-56 it exists only on a
/// PAST day under the admin mode: every other day the reader can change opens
/// in the editor.
const daySheetEditKey = Key('day-sheet-edit');

/// F-67 Part B: "Corrigir o planejamento" on a past day, for an admin with the
/// mode off — the door the mode used to hide behind an unlabelled shield.
const daySheetCorrectPlanKey = Key('day-sheet-correct-plan');

/// U-60: the explicit way into a swap request — "Pedir para outra pessoa
/// ficar com este dia". It only pre-selects the other carer in *Responsável
/// real*: the request is still the one that field opens (§2: no shortcut
/// around the workflow).
const daySheetAskSwapKey = Key('day-sheet-ask-swap');

/// F-137: "Marcar como dia trocado" — the solo family keeps the plan and
/// marks the day, instead of rewriting the plan (the default).
const daySheetMarkSwappedKey = Key('day-sheet-mark-swapped');

/// F-67 Part A: the relato's text field, and the "Corrigir" of one relato
/// (suffixed with its id).
const daySheetReportFieldKey = Key('day-sheet-report-field');
String daySheetCorrectAccountKey(int id) => 'day-sheet-correct-account-$id';

/// F-75: the reply's text field, "Responder" under one relato and the
/// "Corrigir" of one reply (both suffixed with their ids).
const daySheetReplyFieldKey = Key('day-sheet-reply-field');
String daySheetReplyKey(int accountId) => 'day-sheet-reply-$accountId';
String daySheetCorrectReplyKey(int id) => 'day-sheet-correct-reply-$id';

/// The day sheet — a native modal bottom sheet (owner directive: use the
/// platform where it improves on the web's inline panel). Since lote 2 this is
/// the FULL editor of `Home.razor`: planned parent (S-09 locked on assigned
/// days), day note, handoff time (T-27 transition-only), clear day
/// (admin-only) and the F-12/F-13/F-14 guard mirrors, including the F-40
/// tier-aware retroactive reach shown proactively (decision 19/08/2026).
///
/// Since lote 3 the save mirrors `SaveChanges`' full routing: an actual-parent
/// change on today/future opens a SWAP REQUEST (F-28 gate via the field's own
/// filter), undoing an approved swap opens a REVERT (with the F-47 observation
/// question when the answer changes something) — the direct write only happens
/// when no workflow applies. The database enforces all of it regardless.
///
/// U-25 (closed alpha, 12/08/2026: *"essa lista suspensa está muito poluído…
/// falta um botão voltar"*): an assigned day opens as a SUMMARY — who has the
/// child, the swap and the handoff as one row of pills, and the day's note —
/// with the editor one pencil away and a ✕ that is always there. An empty day
/// has nothing to summarize and opens straight in the editor. No rule moved:
/// the same form, the same save routing, one tap deeper.
///
/// U-56 (owner, 23/09/2026: *"a maioria das pessoas acaba clicando sempre
/// duas vezes"*): that tap deeper was paid by almost every reader, so a day
/// the reader can change, today or ahead, opens in the EDITOR again
/// ([daySheetOpening]). The clutter U-25 hid is removed instead: the summary's
/// pills sit on top of the form as the day's current state, the planned-parent
/// field leaves when the reader cannot change it (S-09), and "Salvar" lights
/// only when the draft differs from the stored day ([dayDraftChanged]). The
/// summary stays for the days nothing can be saved on, and for a past day,
/// whose primary is the relato (F-67).
/// F-07 (owner's QA, 29/09/2026) — one child's day in the read-only *Todas*
/// view: whose day it is, the child's row (null = not planned) and whether a
/// request freezes it.
class DaySheetLane {
  final int childId;
  final String childName;

  /// The child's avatar letters (`childInitials`) — the same avatar the
  /// calendar's chips and the split day draw.
  final String initials;
  final CareSchedule? day;
  final bool frozen;

  const DaySheetLane({
    required this.childId,
    required this.childName,
    this.initials = '',
    required this.day,
    this.frozen = false,
  });
}

/// F-07 (PR 4b) — another child's row on the same date, in the SAME state
/// (same planned carer, same real carer, no request open): a swap asked for
/// this day can be asked for that child too, as its own request.
class DaySheetSibling {
  final int childId;
  final String childName;
  final CareSchedule day;

  const DaySheetSibling(
      {required this.childId, required this.childName, required this.day});
}

Future<DaySheetOutcome?> showDaySheet({
  required BuildContext context,
  required DateTime date,
  required CareSchedule? day,
  required CareSchedule? previousDay,
  CareSchedule? nextDay,
  String? Function(int profileId)? canonicalRoleOf,
  Map<int, int> daysInMonth = const {},
  required List<Member> members,
  required List<MemberView> memberViews,
  required DateTime today,
  required CustodyDataSource dataSource,
  bool adminBypass = false,
  AdminModeOfferer? adminOffer,
  int? ownProfileId,
  Member? myProfile,
  List<Member> allProfiles = const [],
  bool? isPremium,
  PublicSettings settings = PublicSettings.unloaded,
  Iterable<DateTime> frozenDates = const [],
  bool offline = false,
  VoidCallback? onOpenPlan,
  VoidCallback? onOpenChildren,
  int? childId,
  String? childName,
  List<DaySheetSibling> siblings = const [],
  List<DaySheetLane> allLanes = const [],
  void Function(int childId)? onEditLane,
  bool askSwap = false,
  bool focusAccounts = false,
  VoidCallback? onOpenHistory,
  VoidCallback? onCalendarStale,
  VoidCallback? onSendNotice,
  VoidCallback? onOpenChat,
}) {
  return showAppSheet<DaySheetOutcome>(
    context: context,
    builder: (context) => _DaySheet(
      date: date,
      day: day,
      previousDay: previousDay,
      nextDay: nextDay,
      canonicalRoleOf: canonicalRoleOf,
      daysInMonth: daysInMonth,
      members: members,
      memberViews: memberViews,
      today: today,
      dataSource: dataSource,
      adminBypass: adminBypass,
      adminOffer: adminOffer,
      ownProfileId: ownProfileId,
      myProfile: myProfile,
      allProfiles: allProfiles,
      isPremium: isPremium,
      settings: settings,
      frozenDates: frozenDates,
      offline: offline,
      onOpenPlan: onOpenPlan,
      onOpenChildren: onOpenChildren,
      childId: childId,
      childName: childName,
      siblings: siblings,
      allLanes: allLanes,
      onEditLane: onEditLane,
      askSwap: askSwap,
      focusAccounts: focusAccounts,
      onOpenHistory: onOpenHistory,
      onCalendarStale: onCalendarStale,
      onSendNotice: onSendNotice,
      onOpenChat: onOpenChat,
    ),
  );
}

class _DaySheet extends StatefulWidget {
  final DateTime date;
  final CareSchedule? day;
  final CareSchedule? previousDay;

  /// Owner's QA of 3.1.10: the day after and the month around it, for who the
  /// swap entry pre-selects ([suggestSwapCandidate]).
  final CareSchedule? nextDay;
  final String? Function(int profileId)? canonicalRoleOf;
  final Map<int, int> daysInMonth;
  final List<Member> members;
  final List<MemberView> memberViews;
  final DateTime today;
  final CustodyDataSource dataSource;
  final bool adminBypass;

  /// F-67 Part B: non-null only when the reader is an admin — the sheet then
  /// ASKS where it would otherwise hide or refuse (see [AdminModeAction]).
  final AdminModeOfferer? adminOffer;
  final int? ownProfileId;

  /// The signed-in member and the FULL profile roster (inactive included) —
  /// the workflow mutations need them for requester identity and the U-13
  /// notification composition.
  final Member? myProfile;
  final List<Member> allProfiles;

  /// null = entitlement unknown (read failed): the proactive F-40 gate is
  /// skipped and the trigger's own refusal propagates — never a wrongful
  /// client-side block.
  final bool? isPremium;
  final PublicSettings settings;
  final Iterable<DateTime> frozenDates;

  /// T-18: the app had no connection when the day was opened. The sheet is
  /// the read-only one — nothing typed here could be saved, and every rule
  /// that would judge it (the T-35 token, a freeze, the horizon) lives on the
  /// server, so no write is attempted or parked for later.
  final bool offline;

  /// F-55: where the agenda's Premium CTA lands (`/family/plan`).
  final VoidCallback? onOpenPlan;

  /// Where the agenda's "add the child" door lands (`/family/children`).
  final VoidCallback? onOpenChildren;

  /// F-07: the lane this day belongs to — null in a single-plan family, the
  /// child in a per-child one. Every read and write of the day stays in it;
  /// [childName] heads the sheet so nobody edits one child's day for another.
  final int? childId;
  final String? childName;

  /// F-07 (PR 4b): the other children the same swap can be asked for.
  final List<DaySheetSibling> siblings;

  /// F-07 (owner's QA, 29/09/2026): non-empty = the read-only *Todas* day of
  /// a per-child plan — one block per child, every child's agenda, the
  /// relatos, and nothing that writes. [onEditLane] (null for a viewer) is
  /// the way to edit one child's day: it moves the calendar to that child.
  final List<DaySheetLane> allLanes;
  final void Function(int childId)? onEditLane;

  /// U-60: opened from the calendar's ⋮ "Pedir troca de um dia" — the sheet
  /// arrives with the request already armed, as if [daySheetAskSwapKey] had
  /// been tapped.
  final bool askSwap;

  /// U-74: opened from a relato's notice — once the relatos have loaded, the
  /// sheet scrolls to them. Nothing else changes: the same summary, the same
  /// doors.
  final bool focusAccounts;

  /// F-95: Relatórios → Histórico, where a swap's whole record lives.
  final VoidCallback? onOpenHistory;

  /// Owner's QA of 3.1.10: under a read-only handoff time, the way out — the
  /// aviso (null unless the day is TODAY and the reader may send one) and the
  /// Conversa (null when it is off).
  final VoidCallback? onSendNotice;
  final VoidCallback? onOpenChat;

  /// F-95: the calendar re-reads the month — after a conflict or a request
  /// opened meanwhile, so what the sheet says ("o calendário foi atualizado")
  /// is true.
  final VoidCallback? onCalendarStale;

  const _DaySheet({
    required this.date,
    required this.day,
    required this.previousDay,
    this.nextDay,
    this.canonicalRoleOf,
    this.daysInMonth = const {},
    required this.members,
    required this.memberViews,
    required this.today,
    required this.dataSource,
    required this.adminBypass,
    this.adminOffer,
    required this.ownProfileId,
    required this.myProfile,
    required this.allProfiles,
    required this.isPremium,
    required this.settings,
    required this.frozenDates,
    this.offline = false,
    this.onOpenPlan,
    this.onOpenChildren,
    this.childId,
    this.childName,
    this.siblings = const [],
    this.allLanes = const [],
    this.onEditLane,
    this.askSwap = false,
    this.focusAccounts = false,
    this.onOpenHistory,
    this.onSendNotice,
    this.onOpenChat,
    this.onCalendarStale,
  });

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  /// F-95: the day as last read — the one the sheet opened with, until a T-33
  /// conflict re-reads it IN PLACE (the next save then carries the winner's
  /// revision instead of failing forever on the old one).
  CareSchedule? _freshDay;
  CareSchedule? get _day => _freshDay ?? widget.day;

  /// F-95: the approved request behind a swapped day (null while loading or
  /// when there is none) — its story goes under the pills.
  SwapRequest? _origin;

  int? _scheduledParentId;
  int _actualParentId = 0; // 0 = same as planned (web sentinel)
  late final TextEditingController _notes;
  late final TextEditingController _swapMessage; // F-44

  /// F-07 (PR 4b): the other children this swap is also asked for.
  final Set<int> _alsoFor = {};
  /// U-37: one value, picked by the platform; null is "no handoff time".
  TimeOfDay? _handoff;
  bool _saving = false;
  bool _deleting = false;
  String? _error;
  bool _showAdminConfirm = false;
  bool _adminConfirmed = false;

  /// F-137: the solo caregiver asked for the swap mark instead of a new plan.
  bool _markSwapped = false;

  /// U-60 (T-103 D10): "Limpar dia" asks first — it deleted at once.
  bool _confirmingClear = false;

  /// F-14 bypass as THIS sheet sees it: the calendar's answer when the sheet
  /// opened, turned true when the admin accepts the F-67 offer here — the
  /// sheet stays open and carries the action through instead of making the
  /// reader close it, find the shield and come back.
  ///
  /// F-137: a solo family has no mode to switch on. From today on it is
  /// simply allowed; a past day opens in its summary, and "Corrigir o
  /// planejamento" lets it through within the F-40 window.
  late bool _bypass = _soloDay ? !_isPast : widget.adminBypass;

  /// F-67 Part B: the question on screen, and what to do on "Ativar".
  AdminModeAction? _offering;
  VoidCallback? _afterOffer;

  // ── F-67 Part A: the relatos of a past day ──
  /// Null while loading (or when the day is not past), then the day's list.
  List<DayAccount>? _accounts;
  bool _accountsFailed = false;

  /// The relato editor is on screen — a third mode beside the summary and the
  /// plan editor, and never at the same time as either.
  bool _reporting = false;

  /// The relato being corrected, or null for a first account.
  DayAccount? _correcting;
  late final TextEditingController _accountBody;
  bool _savingAccount = false;

  /// Relatos this author wrote today (the RPC's cap counts these) — null
  /// until read; a failed read just skips the "N left" line.
  int? _writtenToday;

  // ── F-75: the replies to the day's relatos ──
  List<DayAccountReply> _replies = const [];

  /// The relato being answered — the reply editor is on screen, a fourth
  /// mode, never at the same time as the others.
  DayAccount? _replyingTo;

  /// The reply being corrected, or null for the reply itself.
  DayAccountReply? _correctingReply;
  late final TextEditingController _replyBody;
  bool _savingReply = false;

  /// U-56: how the day tap opened this sheet — decides the first mode and is
  /// the `mode` of `day-sheet-closed`.
  late final DaySheetOpening _opening;

  /// U-56: how the sheet ended, reported when it goes away. Stays [none]
  /// when the reader only looked.
  DaySheetResult _result = DaySheetResult.none;

  /// U-56: what the last build painted for "Salvar", so typing in the note
  /// rebuilds only when the answer flips.
  bool _paintedDraftChanged = false;

  /// U-25: the editor is on screen. Since U-56 it starts true wherever a save
  /// is possible, except on a past assigned day (the relato's summary).
  late bool _editing;

  /// Where "Cancelar" goes: back to the summary the editor was opened from,
  /// or — an empty day has no summary — out of the sheet.
  late final bool _startedInSummary;

  // F-47: the observation question. The answer belongs to ONE save attempt;
  // dismissing is not an answer — the next attempt asks again.
  bool _showRevertConfirm = false;
  bool? _revertNotesChoice;
  String? _revertSnapshotText;
  String? _revertCurrentText;

  /// T-27: the previous day's effective responsible. Resolved from the loaded
  /// month; on the 1st the previous month's last day is fetched (mirror of
  /// the web's GetEffectiveParentForDateAsync).
  late Future<int?> _prevEffective;

  bool get _isPast => isDayInPast(widget.date, widget.today);

  /// S-26: picking "Sem troca" on this day would open a revert the reader is
  /// not a party to — a third caregiver on someone else's approved swap.
  bool get _noSwapIsForeignRevert {
    final day = _day;
    if (day == null || _isPast) return false;
    final actual = day.actualParentId;
    if (actual == null || actual == day.scheduledParentId) return false;
    return !mayRequestRevert(
        requesterId: widget.ownProfileId,
        scheduledParentId: day.scheduledParentId,
        actualParentId: actual);
  }

  /// F-67: an active member with an account, a day inside D-1 … D-30, and a
  /// connection. The RPC is the enforcement.
  bool get _canWriteAccount {
    final me = widget.myProfile;
    return !_allChildren &&
        me != null &&
        !me.isViewer &&
        !widget.offline &&
        canWriteDayAccount(
          hasAccount: (me.userId ?? '').isNotEmpty,
          hasLeft: me.hasLeft,
          date: widget.date,
          today: widget.today,
          maxDaysBack: widget.settings.dayAccountMaxDaysBack,
        );
  }

  /// The day is past but outside the window, for someone who could otherwise
  /// write — the one case the sheet explains instead of offering.
  bool get _accountWindowClosed {
    final me = widget.myProfile;
    return _isPast &&
        me != null &&
        (me.userId ?? '').isNotEmpty &&
        !me.hasLeft &&
        !me.isViewer &&
        !isDayAccountDate(
            widget.date, widget.today, widget.settings.dayAccountMaxDaysBack);
  }

  List<DayAccountEntry> get _entries => [
        for (final a in _accounts ?? const <DayAccount>[])
          (
            id: a.id,
            authorId: a.authorProfileId,
            correctsId: a.correctsId,
            createdAt: a.createdAt,
          ),
      ];

  int get _capLeft => widget.settings.dayAccountDailyCap - (_writtenToday ?? 0);

  /// Nothing planned: no row, or a row that names nobody.
  bool get _isEmptyDay {
    final day = _day;
    return day == null ||
        (day.scheduledParentId == 0 && day.actualParentId == null);
  }

  /// Past without the admin bypass, frozen, or offline: nothing can be saved,
  /// so there is no editor to reach.
  /// F-50: a Visualizador reads every day and edits none.
  /// F-07: the read-only *Todas* day of a per-child plan.
  bool get _allChildren => widget.allLanes.isNotEmpty;

  bool get _readOnly =>
      _allChildren ||
      _saveBlocked ||
      widget.offline ||
      widget.myProfile?.isViewer == true;
  bool get _isFrozen => isDayFrozen(widget.date, widget.frozenDates);

  DayAssignment? get _assignment {
    final day = _day;
    return day == null
        ? null
        : DayAssignment(
            scheduledParentId: day.scheduledParentId,
            actualParentId: day.actualParentId,
          );
  }

  bool get _saveBlocked => isSaveDayBlocked(
      adminBypass: _bypass, isPast: _isPast, isFrozen: _isFrozen);

  /// F-40 proactive mirror: the admin override cannot reach this far back.
  bool get _beyondRetroReach =>
      _bypass &&
      _isPast &&
      widget.isPremium != null &&
      !isWithinAdminRetroactiveReach(
        date: widget.date,
        today: widget.today,
        isPremium: widget.isPremium!,
        overrideFreeDays: widget.settings.overrideFreeDays,
        overridePremiumMonths: widget.settings.overridePremiumMonths,
      );

  /// S-09: the planned parent of an assigned day is locked for non-admins.
  bool get _scheduledLocked =>
      _day != null && _day!.scheduledParentId != 0 &&
      !_bypass;

  /// F-137: I am the family's only caregiver with an account — who has a day
  /// is one direct question, with no request and no admin mode. The database
  /// decides the same way at write time.
  bool get _soloDay =>
      widget.myProfile?.isAdmin == true &&
      widget.myProfile?.isViewer != true &&
      isSoloFamily(widget.memberViews);

  /// F-137: the one carer the solo question shows as chosen.
  int? get _soloCarer =>
      _actualParentId != 0 ? _actualParentId : _scheduledParentId;

  bool get _canMarkSwapped => canMarkSoloSwap(
      storedScheduledParentId: _day?.scheduledParentId, carerId: _soloCarer);

  /// F-137: the draft's two ids out of the one answer and the mark.
  void _answerSolo({int? carerId, bool? markSwapped}) {
    final carer = carerId ?? _soloCarer;
    if (carer == null) return;
    setState(() {
      _markSwapped = markSwapped ?? _markSwapped;
      final write = soloDayAssignment(
        storedScheduledParentId: _day?.scheduledParentId,
        carerId: carer,
        markSwapped: _markSwapped,
      );
      _scheduledParentId = write.scheduledParentId;
      _actualParentId = write.actualParentId ?? 0;
    });
  }

  /// F-44: mirrors the save's workflow detection so the message field only
  /// appears when saving will open a swap or revert request (mirror of
  /// `EditorWillOpenWorkflow`).
  bool get _willOpenWorkflow {
    final scheduled = _scheduledParentId;
    if (scheduled == null || scheduled == 0 || _saveBlocked) return false;
    if (_soloDay) return false; // F-137: nobody to ask
    // F-56: no counterpart, no workflow — the actual-parent controls are not
    // even rendered on that day.
    if (_swapUnavailableForPending) return false;
    final currentActual = _day?.actualParentId;
    final proposed = _actualParentId == 0 ? null : _actualParentId;
    if (shouldRequestRevert(
      scheduleDate: widget.date,
      currentActualParentId: currentActual,
      newActualParentId: proposed,
      scheduledParentId: scheduled,
      today: widget.today,
    )) {
      return true;
    }
    return proposed != null &&
        shouldTriggerWorkflow(
          scheduleDate: widget.date,
          currentActualParentId: currentActual,
          scheduledParentId: scheduled,
          proposedActualParentId: proposed,
          today: widget.today,
        );
  }

  @override
  void initState() {
    super.initState();
    _notes = TextEditingController();
    _swapMessage = TextEditingController();
    _accountBody = TextEditingController();
    _replyBody = TextEditingController();
    _resetDraft();
    _notes.addListener(_onNotesChanged);
    if (_isPast) _loadAccounts();
    _loadOrigin();
    _opening = daySheetOpening(
        canSave: !_readOnly, isEmptyDay: _isEmptyDay, isPast: _isPast);
    _editing = _opening.opensEditor;
    _startedInSummary = !_editing;
    if (widget.askSwap && _editing && _canAskSwap) {
      _actualParentId = _askSwapCandidate!;
    }
    final previous = widget.previousDay;
    if (previous != null) {
      _prevEffective = Future.value(previous.effectiveParentId);
    } else if (widget.date.day == 1) {
      // The previous month is not loaded — ask the server, best-effort (a
      // failed read behaves like "no previous day": transition, T-27 keeps
      // the time and the T-45 DB rule remains the enforcement).
      _prevEffective = widget.dataSource
          .fetchDay(widget.date.subtract(const Duration(days: 1)),
              childId: widget.childId)
          .then((s) => s?.effectiveParentId)
          .catchError((_) => null);
    } else {
      _prevEffective = Future.value(null);
    }
  }

  /// F-95: a swapped day tells who asked and who approved, without a trip to
  /// Relatórios. Best-effort: no story is better than a sheet that fails.
  Future<void> _loadOrigin() async {
    final day = _day;
    if (day == null ||
        day.actualParentId == null ||
        day.actualParentId == day.scheduledParentId) {
      return;
    }
    try {
      final origin = await widget.dataSource
          .fetchDaySwapOrigin(widget.date, childId: widget.childId);
      if (mounted && origin != null) setState(() => _origin = origin);
    } catch (_) {/* the pills still say Trocado */}
  }

  /// The editor's fields as the stored day has them — on open, and again when
  /// "Cancelar" returns to the summary, so a draft never survives a cancel.
  void _resetDraft() {
    final day = _day;
    _scheduledParentId =
        (day != null && day.scheduledParentId != 0) ? day.scheduledParentId : null;
    _actualParentId = day?.actualParentId ?? 0;
    _markSwapped = isApprovedSwapDay(_assignment);
    _notes.text = day?.notes ?? '';
    _swapMessage.clear();
    final handoff = parseTimeOfDay(day?.handoffTime);
    _handoff = handoff == null
        ? null
        : TimeOfDay(hour: handoff.hour, minute: handoff.minute);
    _error = null;
    _showAdminConfirm = false;
    _adminConfirmed = false;
    _confirmingClear = false;
    _showRevertConfirm = false;
    _revertNotesChoice = null;
    _revertSnapshotText = null;
    _revertCurrentText = null;
  }

  /// U-56: the draft differs from the stored day — the only time "Salvar"
  /// has something to write.
  bool get _draftChanged {
    final day = _day;
    final handoff = _handoff;
    return dayDraftChanged(
      storedScheduledParentId: day?.scheduledParentId,
      storedActualParentId: day?.actualParentId,
      storedNotes: day?.notes,
      storedHandoffTime: day?.handoffTime,
      draftScheduledParentId: _scheduledParentId,
      draftActualParentId: _actualParentId,
      draftNotes: _notes.text,
      draftHandoff: handoff == null
          ? null
          : (hour: handoff.hour, minute: handoff.minute),
    );
  }

  void _onNotesChanged() {
    if (mounted && _draftChanged != _paintedDraftChanged) setState(() {});
  }

  /// U-56: the sheet closes on a write — the outcome goes to the caller for
  /// its toast and to `day-sheet-closed` for the count.
  void _finish(DaySheetOutcome outcome) {
    _result = switch (outcome) {
      DaySheetOutcome.saved => DaySheetResult.saved,
      DaySheetOutcome.cleared => DaySheetResult.cleared,
      DaySheetOutcome.swapRequested => DaySheetResult.swap,
      DaySheetOutcome.revertRequested => DaySheetResult.revert,
    };
    Navigator.of(context).pop(outcome);
  }

  /// U-56: the planned-parent field is a question only for whoever can answer
  /// it — an empty day, the admin mode, or an admin who will be offered the
  /// mode on the tap. For everyone else it was a row of locked chips (S-09)
  /// repeating the pill on top.
  bool get _showPlannedField =>
      !_scheduledLocked || _canOffer(AdminModeAction.changePlannedParent);

  /// F-67 Part B: what an admin with the mode off is offered for [action]
  /// here. [AdminModeOfferKind.none] for everyone else — including every
  /// non-admin, who has no offerer at all.
  AdminModeOfferKind _offerKind(AdminModeAction action,
          {Iterable<DateTime> dates = const []}) =>
      widget.adminOffer == null || widget.offline
          ? AdminModeOfferKind.none
          : adminModeOfferFor(
              action: action,
              isAdmin: true,
              adminModeActive: _bypass,
              today: widget.today,
              isPremium: widget.isPremium,
              overrideFreeDays: widget.settings.overrideFreeDays,
              overridePremiumMonths: widget.settings.overridePremiumMonths,
              dates: dates,
            );

  bool _canOffer(AdminModeAction action) =>
      _offerKind(action) == AdminModeOfferKind.offer;

  /// The past day's own answer: offer, gate or the limit sentence.
  AdminModeOfferKind get _pastDayOffer => _isPast
      ? _offerKind(AdminModeAction.editPastDay, dates: [widget.date])
      : AdminModeOfferKind.none;

  void _ask(AdminModeAction action, VoidCallback resume) => setState(() {
        _error = null;
        _offering = action;
        _afterOffer = resume;
      });

  void _acceptOffer() {
    final action = _offering;
    final resume = _afterOffer;
    if (action == null) return;
    widget.adminOffer?.accept(action);
    setState(() {
      _bypass = true;
      _offering = null;
      _afterOffer = null;
    });
    resume?.call();
  }

  void _declineOffer() {
    final action = _offering;
    if (action != null) widget.adminOffer?.decline(action);
    setState(() {
      _offering = null;
      _afterOffer = null;
    });
  }

  void _openPlan() {
    Navigator.of(context).pop();
    widget.adminOffer?.openPlan();
  }

  // ── F-67 Part A ──

  Future<void> _loadAccounts() async {
    try {
      final rows =
          await widget.dataSource.fetchDayAccounts(widget.date, widget.date);
      // F-75: the replies ride along, best-effort — a relato without its
      // replies is still the relato.
      var replies = const <DayAccountReply>[];
      try {
        replies = await widget.dataSource
            .fetchDayAccountReplies([for (final a in rows) a.id]);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _accounts = rows;
        _replies = replies;
        _accountsFailed = false;
      });
      _focusAccountsOnce();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _accounts = const [];
        _accountsFailed = true;
      });
    }
  }

  /// U-74: the relatos' header, which a relato's notice scrolls to.
  final _accountsHeaderKey = GlobalKey();
  bool _accountsFocused = false;

  /// U-74: scrolls the sheet to the relatos the first time they are on
  /// screen — and only then: a reload after writing one must not move the
  /// reader again.
  void _focusAccountsOnce() {
    if (!widget.focusAccounts || _accountsFocused) return;
    _accountsFocused = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _accountsHeaderKey.currentContext;
      if (!mounted || target == null) return;
      unawaited(Scrollable.ensureVisible(target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut));
    });
  }

  Future<void> _startReport({DayAccount? correcting}) async {
    setState(() {
      _error = null;
      _reporting = true;
      _correcting = correcting;
      _accountBody.text = correcting?.body ?? '';
    });
    final me = widget.myProfile;
    if (me == null) return;
    try {
      final n = await widget.dataSource.countDayAccountsWrittenToday(me.id);
      if (mounted) setState(() => _writtenToday = n);
    } catch (_) {
      // The line is a courtesy; the RPC still says no at the cap.
    }
  }

  void _cancelReport() => setState(() {
        _reporting = false;
        _correcting = null;
        _error = null;
        _accountBody.clear();
      });

  Future<void> _saveAccount() async {
    if (_savingAccount) return;
    final l = AppL10n.of(context).l;
    final maxChars = widget.settings.dayAccountMaxChars;
    final errorKey = dayAccountBodyErrorKey(_accountBody.text, maxChars);
    if (errorKey != null) {
      setState(() => _error = l.format(errorKey, [maxChars]));
      return;
    }
    setState(() {
      _savingAccount = true;
      _error = null;
    });
    try {
      await widget.dataSource.addDayAccount(
        date: widget.date,
        body: normalizeDayAccountBody(_accountBody.text),
        correctsId: _correcting?.id,
      );
      if (!mounted) return;
      setState(() {
        _savingAccount = false;
        _reporting = false;
        _correcting = null;
        _accountBody.clear();
        _writtenToday = (_writtenToday ?? 0) + 1;
        _result = DaySheetResult.report;
      });
      showAppSnack(context, l[KApp.dayAccountSaved]);
      await _loadAccounts();
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      setState(() {
        _savingAccount = false;
        _error = isSessionExpired(raw)
            ? sessionExpiredMessage(l)
            : translateSaveError(raw, l[KApp.dayAccountErrSave], l);
      });
    }
  }

  // ── F-75 ──

  List<DayAccountReplyEntry> get _replyEntries => [
        for (final r in _replies)
          (
            id: r.id,
            accountId: r.accountId,
            authorId: r.authorProfileId,
            correctsId: r.correctsId,
            createdAt: r.createdAt,
          ),
      ];

  bool _canReplyTo(DayAccount a) {
    final me = widget.myProfile;
    if (me == null || widget.offline) return false;
    return canReplyToDayAccount(
      enabled: widget.settings.dayAccountRepliesEnabled,
      isViewer: me.isViewer,
      hasAccount: (me.userId ?? '').isNotEmpty,
      hasLeft: me.hasLeft,
      myProfileId: me.id,
      accountId: a.id,
      accountAuthorId: a.authorProfileId,
      accountCreatedAt: a.createdAt,
      now: DateTime.now().toUtc(),
      windowDays: widget.settings.dayAccountReplyWindowDays,
      replies: _replyEntries,
    );
  }

  /// The reader could still write under [a] — the flag, the seat, the
  /// window — which is what a correction of their reply also needs.
  bool _replyWindowOpen(DayAccount a) {
    final me = widget.myProfile;
    return me != null &&
        !widget.offline &&
        !me.isViewer &&
        !me.hasLeft &&
        (me.userId ?? '').isNotEmpty &&
        widget.settings.dayAccountRepliesEnabled &&
        isInDayAccountReplyWindow(
            accountCreatedAt: a.createdAt,
            now: DateTime.now().toUtc(),
            windowDays: widget.settings.dayAccountReplyWindowDays);
  }

  void _startReply(DayAccount a, {DayAccountReply? correcting}) =>
      setState(() {
        _error = null;
        _replyingTo = a;
        _correctingReply = correcting;
        _replyBody.text = correcting?.body ?? '';
      });

  void _cancelReply() => setState(() {
        _replyingTo = null;
        _correctingReply = null;
        _error = null;
        _replyBody.clear();
      });

  Future<void> _saveReply() async {
    final account = _replyingTo;
    if (_savingReply || account == null) return;
    final l = AppL10n.of(context).l;
    final maxChars = widget.settings.dayAccountReplyMaxChars;
    final errorKey = dayAccountReplyBodyErrorKey(_replyBody.text, maxChars);
    if (errorKey != null) {
      setState(() => _error = l.format(errorKey, [maxChars]));
      return;
    }
    setState(() {
      _savingReply = true;
      _error = null;
    });
    try {
      await widget.dataSource.addDayAccountReply(
        accountId: account.id,
        body: _replyBody.text.trim(),
        correctsId: _correctingReply?.id,
      );
      if (!mounted) return;
      setState(() {
        _savingReply = false;
        _replyingTo = null;
        _correctingReply = null;
        _replyBody.clear();
        _result = DaySheetResult.report;
      });
      showAppSnack(context, l[KApp.dayAccountReplySaved]);
      await _loadAccounts();
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      setState(() {
        _savingReply = false;
        _error = isSessionExpired(raw)
            ? sessionExpiredMessage(l)
            : translateSaveError(raw, l[KApp.dayAccountReplyErrSave], l);
      });
    }
  }

  void _cancelEdit() {
    if (!_startedInSummary) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _resetDraft();
      _editing = false;
    });
  }

  /// Owner's QA of 3.1.10 — the line under a time the reader may not change:
  /// whose time it is, then the way out with its one word as the link. TODAY
  /// it is the aviso, for whoever may send one; another day it is the
  /// Conversa. With no way out (an aviso they may not send, the Conversa off)
  /// the line stops at whose time it is.
  late final TapGestureRecognizer _handoffLinkTap = TapGestureRecognizer()
    ..onTap = _followHandoffLink;

  bool get _isToday => dateOnly(widget.date) == dateOnly(widget.today);

  VoidCallback? get _handoffLinkAction => _isToday
      ? widget.onSendNotice
      : (widget.settings.chatEnabled ? widget.onOpenChat : null);

  void _followHandoffLink() {
    final action = _handoffLinkAction;
    if (action == null) return;
    // The sheet closes first: the aviso is a sheet of its own, the Conversa
    // another tab.
    Navigator.of(context).pop();
    action();
  }

  Widget _handoffPartyLine(BuildContext context, Localization l) {
    final style = Theme.of(context).textTheme.bodySmall;
    final whose = l[KApp.noticeHandoffPartyOnly];
    if (_handoffLinkAction == null) return Text(whose, style: style);
    const marker = '\u0000';
    final sentence = l.format(
        _isToday ? KApp.noticeHandoffPartySend : KApp.noticeHandoffPartyChat,
        [marker]);
    final cut = sentence.indexOf(marker);
    final link = l[_isToday ? KApp.noticeHandoffPartySendLink : KApp.chatTabChat];
    return Text.rich(
      TextSpan(style: style, children: [
        TextSpan(text: '$whose ${sentence.substring(0, cut)}'),
        TextSpan(
          text: link,
          recognizer: _handoffLinkTap,
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
          ),
        ),
        TextSpan(text: sentence.substring(cut + marker.length)),
      ]),
    );
  }

  @override
  void dispose() {
    _handoffLinkTap.dispose();
    // U-56: one event per sheet, fired where the answer is known — never from
    // build (T-76).
    unawaited(widget.dataSource.analytics?.trackEvent(
            AnalyticsEvents.daySheetClosed,
            props: {'mode': _opening.wire, 'outcome': _result.wire}) ??
        Future<void>.value());
    _notes.removeListener(_onNotesChanged);
    _notes.dispose();
    _swapMessage.dispose();
    _accountBody.dispose();
    _replyBody.dispose();
    super.dispose();
  }

  int get _effectiveBeingSaved =>
      _actualParentId != 0 ? _actualParentId : (_scheduledParentId ?? 0);

  Future<void> _save() async {
    final scheduled = _scheduledParentId;
    if (scheduled == null || _saving || _deleting) return;
    final l = AppL10n.of(context).l;
    if (_saveBlocked) {
      // Defensive mirror of SaveChanges — the button is disabled anyway.
      setState(() =>
          _error = l[_isPast ? K.errPastDay : K.errFrozenDay]);
      return;
    }

    // S-09: rewriting the planned parent of an assigned day asks first —
    // except in a solo family (F-137), where only a deletion does.
    final solo = _soloDay;
    if (!solo && needsAdminScheduleChangeConfirm(
      existingScheduledParentId: _day?.scheduledParentId,
      editingScheduledParentId: scheduled,
      alreadyConfirmed: _adminConfirmed,
    )) {
      setState(() => _showAdminConfirm = true);
      return;
    }
    _adminConfirmed = false;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      // T-27: a handoff time on a non-transition day is meaningless — clear it
      // (the editor showed the hint upfront). T-45 made this a DB rule too;
      // clearing here keeps the saved value equal to what the user was warned
      // about, instead of letting the server silently rewrite it.
      String? handoffWire;
      final handoff = _handoff;
      if (handoff != null) {
        final prev = await _prevEffective;
        if (isTransitionDay(prev, _effectiveBeingSaved)) {
          handoffWire =
              '${handoff.hour.toString().padLeft(2, '0')}:'
              '${handoff.minute.toString().padLeft(2, '0')}:00';
        }
      }

      final notesText = _notes.text.trim();
      final existing = _day;
      final currentActual = existing?.actualParentId;
      final proposed = _actualParentId == 0 ? null : _actualParentId;

      // ── Revert branch: undoing an approved swap goes through approval ──
      // F-137: neither branch exists in a solo family; both write directly.
      if (!solo && shouldRequestRevert(
        scheduleDate: widget.date,
        currentActualParentId: currentActual,
        newActualParentId: proposed,
        scheduledParentId: scheduled,
        today: widget.today,
      )) {
        // F-47: the restore replays the pre-swap snapshot, observation
        // included. Ask before sending — but only when the answer would
        // change something, and only once per save attempt.
        if (_revertNotesChoice == null && await _shouldAskRevertNotes()) {
          if (mounted) {
            setState(() {
              _saving = false;
              _showRevertConfirm = true;
            });
          }
          return;
        }
        await widget.dataSource.requestRevert(
          scheduleDate: widget.date,
          currentActualProfileId: currentActual!,
          scheduledParentId: scheduled,
          requestMessage: _swapMessage.text,
          restoreNotes: _revertNotesChoice ?? false,
          myProfile: _requireMyProfile(),
          allProfiles: widget.allProfiles,
          childId: widget.childId,
          scheduleId: _day?.id,
        );
        if (mounted) _finish(DaySheetOutcome.revertRequested);
        return;
      }

      // ── Swap branch: an actual-parent change that needs approval ──
      if (!solo &&
          proposed != null &&
          shouldTriggerWorkflow(
            scheduleDate: widget.date,
            currentActualParentId: currentActual,
            scheduledParentId: scheduled,
            proposedActualParentId: proposed,
            today: widget.today,
          )) {
        // Ensure the base row exists BEFORE the request — scheduled parent +
        // note only; the actual change waits for the approval (web parity).
        final base = CareSchedule(
          id: existing?.id ?? 0,
          scheduleDate: widget.date,
          handoffTime: existing?.handoffTime,
          scheduledParentId: scheduled,
          actualParentId: existing?.actualParentId,
          notes: notesText.isEmpty ? null : notesText,
          revision: existing?.revision ?? 0,
          revisionToken: existing?.revisionToken ?? '',
          childId: widget.childId,
        );
        if (existing == null) {
          await widget.dataSource.insertDay(base);
        } else {
          await widget.dataSource.updateDay(base);
        }
        _trackNote(existing?.notes, notesText);
        // Reload to get the id (and fresh tokens) if it was just inserted.
        final refreshed = await widget.dataSource
            .fetchDay(widget.date, childId: widget.childId);
        await widget.dataSource.createSwapRequest(
          schedule: refreshed ?? base,
          proposedActualParentId: proposed,
          proposedHandoffTime: handoffWire,
          requestMessage: _swapMessage.text,
          myProfile: _requireMyProfile(),
          allProfiles: widget.allProfiles,
        );
        // F-07 (PR 4b): one request per child — each lane keeps its own
        // two-party workflow, and the approver sees them together.
        for (final sibling in widget.siblings) {
          if (!_alsoFor.contains(sibling.childId)) continue;
          // F-85: the SAME base write the main lane does, unchanged. The
          // request's `pre_edit_log_id` is the newest log of the lane, and
          // without this write that was whatever last touched the sibling's
          // day — for a wizard day never edited, the INSERT, whose old_data is
          // null — so the revert read "no snapshot" and deleted the day.
          try {
            await widget.dataSource.updateDay(sibling.day);
            final siblingDay = await widget.dataSource
                .fetchDay(widget.date, childId: sibling.childId);
            await widget.dataSource.createSwapRequest(
              schedule: siblingDay ?? sibling.day,
              proposedActualParentId: proposed,
              proposedHandoffTime: handoffWire,
              requestMessage: _swapMessage.text,
              myProfile: _requireMyProfile(),
              allProfiles: widget.allProfiles,
            );
          } catch (e) {
            // S-25: a sibling whose request is already open (a re-run after
            // a partial failure) is done, not failed — the rest goes on.
            final raw = e.toString();
            if (!isFrozenDayRefusal(raw) &&
                !raw.contains('swap_requests_one_pending_per_date')) {
              rethrow;
            }
          }
        }
        if (mounted) _finish(DaySheetOutcome.swapRequested);
        return;
      }

      // ── Standard save ──
      final row = CareSchedule(
        id: existing?.id ?? 0,
        scheduleDate: widget.date,
        handoffTime: handoffWire,
        scheduledParentId: scheduled,
        actualParentId: proposed,
        notes: notesText.isEmpty ? null : notesText,
        revision: existing?.revision ?? 0,
        revisionToken: existing?.revisionToken ?? '',
        childId: widget.childId,
      );
      if (existing == null) {
        await widget.dataSource.insertDay(row);
      } else {
        // Full-row update carrying the T-33/T-35 echo (see CareSchedule).
        await widget.dataSource.updateDay(row);
      }
      _trackNote(existing?.notes, notesText);
      if (mounted) _finish(DaySheetOutcome.saved);
    } catch (e) {
      _fail(e.toString(), l[KApp.errDaySave]);
    }
  }

  /// T-78: `day-note-saved` when a save CHANGED the Observação — written or
  /// cleared; a save that only moved the carer or the time is not a note.
  void _trackNote(String? before, String after) {
    if ((before ?? '').trim() == after) return;
    unawaited(widget.dataSource.analytics?.trackEvent(
            AnalyticsEvents.dayNoteSaved,
            props: {'state': after.isEmpty ? 'cleared' : 'set'}) ??
        Future<void>.value());
  }

  /// Web parity: `GetCurrentProfileAsync` throws when the profile is missing —
  /// the message propagates to the error banner like any server text.
  Member _requireMyProfile() {
    final my = widget.myProfile;
    if (my == null) throw StateError('Perfil do utilizador não encontrado.');
    return my;
  }

  /// F-47: true only when there IS a snapshot to restore from and its
  /// observation differs from the one on the day today (the STORED text, not
  /// the editor's — a revert does not save the editor's fields).
  Future<bool> _shouldAskRevertNotes() async {
    // F-55: with the agenda on the observation is read-only and the revert
    // moves no text (the server ignores the choice too).
    if (_agendaOn) return false;
    final snapshot =
        await widget.dataSource
            .fetchPreEditNotes(widget.date, childId: widget.childId);
    if (snapshot == null) return false;
    final current = _day?.notes;
    if (!notesDifferForRevert(current, snapshot.notes)) return false;
    _revertSnapshotText = snapshot.notes;
    _revertCurrentText = current;
    return true;
  }

  void _askClear() => setState(() {
        _confirmingClear = true;
        _error = null;
      });

  Future<void> _clearDay() async {
    final existing = _day;
    if (existing == null ||
        isClearDayBlocked(adminBypass: _bypass) ||
        _saving ||
        _deleting) {
      return;
    }
    final l = AppL10n.of(context).l;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.dataSource.deleteDay(existing.id);
      if (mounted) _finish(DaySheetOutcome.cleared);
    } catch (e) {
      _fail(e.toString(), l[K.errDeleteFailed]);
    }
  }

  void _fail(String raw, String fallback) {
    if (!mounted) return;
    final l = AppL10n.of(context).l;
    if (!isStaleClientBuild(raw) && isDayConflict(raw)) {
      _reloadAfterConflict();
      return;
    }
    // A request opened on this day meanwhile: the message says the calendar
    // was updated — F-95 makes that true.
    if (translateSaveError(raw, fallback, l) == l[KApp.errSwapPendingExists]) {
      widget.onCalendarStale?.call();
    }
    setState(() {
      _saving = false;
      _deleting = false;
      _confirmingClear = false;
      // T-35 first — reloading the month cannot fix a stale build (web order).
      _error = isStaleClientBuild(raw)
          ? l[K.errStaleClient]
          : isSessionExpired(raw)
              ? sessionExpiredMessage(l)
              : isDayConflict(raw)
                  ? l[KApp.errConcurrentSaveRetry]
                  : translateSaveError(raw, fallback, l);
    });
  }

  /// F-95: someone saved this day first (T-33). Re-read it here, keep the
  /// reader's draft, and say so — the old revision made every retry fail.
  Future<void> _reloadAfterConflict() async {
    final l = AppL10n.of(context).l;
    CareSchedule? fresh;
    try {
      fresh = await widget.dataSource
          .fetchDay(widget.date, childId: widget.childId);
    } catch (_) {
      fresh = null;
    }
    widget.onCalendarStale?.call();
    if (!mounted) return;
    setState(() {
      if (fresh != null) _freshDay = fresh;
      _saving = false;
      _deleting = false;
      _confirmingClear = false;
      _error = fresh == null
          ? l[KApp.errConcurrentSaveRetry]
          : l[KApp.errConflictReloaded];
    });
  }

  MemberView? _inactiveViewFor(int? profileId) {
    if (profileId == null || profileId <= 0) return null;
    for (final v in widget.memberViews) {
      // F-56: a pending member is NOT a ghost — it is in `members`, with a
      // colour of its own. Only the S-11 tombstone renders as one.
      if (v.id == profileId && !v.isAssignable) return v;
    }
    return null;
  }

  /// U-60: who "Pedir para outra pessoa ficar com este dia" pre-selects,
  /// among the carers the *Responsável real* field itself would offer (F-28's
  /// filter) who are not the day's planned one — father and mother between
  /// themselves, otherwise whoever has the child around the day (owner's QA
  /// of 3.1.10, [suggestSwapCandidate]).
  int? get _askSwapCandidate {
    final scheduled = _scheduledParentId;
    if (scheduled == null) return null;
    final candidates = [
      for (final m in widget.members)
        if (m.id != scheduled &&
            canOfferAsActual(
              candidateId: m.id,
              userProfileId: widget.ownProfileId,
              editingScheduledParentId: scheduled,
              existingActualParentId: _day?.actualParentId,
            ))
          m.id
    ];
    return suggestSwapCandidate(
      scheduledParentId: scheduled,
      candidates: candidates,
      canonicalRoleOf: widget.canonicalRoleOf ?? (_) => null,
      previousCarerId: widget.previousDay?.effectiveParentId,
      nextCarerId: widget.nextDay?.effectiveParentId,
      daysInMonth: widget.daysInMonth,
    );
  }

  /// U-60: the explicit entry is offered where a NEW swap request is what
  /// saving would open — an assigned day, today or ahead, not frozen, not
  /// already swapped, with a counterpart who has an account.
  bool get _canAskSwap =>
      !_readOnly &&
      !_soloDay && // F-137: nobody to ask
      !_isPast &&
      !_isFrozen &&
      _scheduledParentId != null &&
      _day != null &&
      _day!.scheduledParentId != 0 &&
      _day!.actualParentId == null &&
      _actualParentId == 0 &&
      !_swapUnavailableForPending &&
      _askSwapCandidate != null;

  /// F-56: the planned parent of the day being edited has no account yet, so
  /// the "real responsible" question has no counterpart to answer it. The
  /// sheet says so instead of offering a swap the database would refuse.
  bool get _swapUnavailableForPending =>
      !swapAvailableForScheduled(_scheduledParentId, widget.memberViews);

  String _chipLabel(Member m, Localization l) {
    final first = m.fullName.split(' ').first;
    return m.isPendingMember ? '$first ${l[KApp.calMemberPending]}' : first;
  }

  Widget _memberChip(int id, String label, {required bool selected,
      required ValueChanged<int>? onSelected}) {
    final slot =
        context.tokens.slot(profileSlotIndex(id, widget.memberViews));
    final key = ValueKey('member-chip:$label');
    final avatar = AppAvatar(
      initials: displayInitials(id, widget.memberViews),
      slot: slot,
      radius: 14,
    );
    // U-60 (owner, 05/10/2026): every choice wears the NAME — initial and
    // first name. The 25/09 rule (only the chosen chip named, the others an
    // initial) left "A" and "B" to decode, ambiguous with Ana/André or four
    // caregivers; the Wrap takes a second line where a row of four does not
    // fit.
    return ChoiceChip(
      key: key,
      // The carer wears the same identity here as on the grid — same fill, so
      // the chip and the day they own are recognisably the same person.
      avatar: avatar,
      // U-29: the check REPLACED the avatar on the selected chip — the one
      // chip whose identity matters most lost its initial and colour. The
      // fill already says "selected" (the same reason AppSegmented turned
      // its icon off).
      showCheckmark: false,
      label: Text(label),
      selected: selected,
      onSelected: onSelected == null ? null : (_) => onSelected(id),
    );
  }

  /// U-29: the shared [AppBanner] — this sheet carried a private copy of it,
  /// which is exactly the drift U-27 argued a component exists to prevent.
  Widget _banner(String text, {required IconData icon, ToneColors? tone}) =>
      AppBanner(
          tone: tone ?? context.tokens.warning, icon: icon, message: text);

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final day = _day;
    final assignment = _assignment;

    // F-67: the guards are about the PLAN; while a relato is being written
    // "Dia passado — apenas visualização" would contradict the field under it.
    final replying = _replyingTo != null;
    final banners = _reporting || replying
        ? const <Widget>[]
        : _guardBanners(l, assignment);
    // U-28 QA: the day is READ-ONLY here, and the owner's review said the
    // stripped-down version of this sheet was the best thing on the screen.
    // U-25 made that version the DEFAULT: every assigned day opens as it, and
    // the form is one pencil away wherever a save is possible.
    final readOnly = _readOnly;
    final editing = _editing && !readOnly && !_reporting && !replying;
    final reporting = _reporting;
    // F-67: on a past day inside the window the summary's primary is the
    // relato — the one door every active member has; "Corrigir o
    // planejamento" (Part B) stays the secondary, admin-only one.
    final offerReport =
        !editing && !reporting && !replying && _isPast && _canWriteAccount;
    final draftChanged = _paintedDraftChanged = _draftChanged;
    return AppSheetFrame(
      title: _capitalize('${formatHandoffDate(widget.date, l)} · '
          '${daysUntilLabel(widget.date, widget.today, l)}'),
      // F-07: in a per-child plan the sheet names whose day it is.
      subtitle: widget.childName,
      // U-25: the visible way out, in both modes.
      onClose: () => Navigator.of(context).pop(),
      closeLabel: l[K.commonClose],
      headerActions: [
        if (!readOnly && !editing && !reporting && !replying)
          IconButton(
            key: daySheetEditKey,
            icon: const Icon(Icons.edit_outlined),
            tooltip: l[K.editorAriaLabel],
            color: context.tokens.textMuted,
            onPressed: () => setState(() => _editing = true),
          ),
      ],
      // A guard is the reason the sheet looks the way it does; it must not be
      // something the reader can scroll past.
      pinnedNotice: banners.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final b in banners)
                  Padding(
                      padding: const EdgeInsets.only(bottom: Spacing.xs),
                      child: b),
              ],
            ),
      // U-38: a failure is pinned under the title, and a question the save
      // raised takes the action row's place — both where the reader can see
      // them from the pinned "Salvar" they just tapped.
      error: _error,
      confirmation: _offering != null
          ? AdminModeOfferConfirmation(
              action: _offering!,
              onActivate: _acceptOffer,
              onCancel: _declineOffer,
            )
          : _confirmingClear && editing
              ? AppSheetConfirmation.destructive(
                  key: const ValueKey('day-sheet-clear-confirm'),
                  message: l[KApp.editorClearDayConfirm],
                  yesLabel: l[K.editorClearDay],
                  onYes: _clearDay,
                  noLabel: l[K.commonCancel],
                  onNo: () => setState(() => _confirmingClear = false),
                  busy: _deleting,
                )
              : editing
                  ? _confirmation(l)
                  : null,
      primaryLabel: replying
          ? l[KApp.dayAccountReplySave]
          : reporting
          ? l[KApp.dayAccountSave]
          : offerReport
              ? l[KApp.dayAccountAction]
              : !editing
                  ? null
                  // U-60: the button says what it does — it SENDS a request
                  // the other carer must answer, it does not save the day.
                  : _willOpenWorkflow
                      ? l[KApp.editorSendRequest]
                      : l[K.commonSave],
      onPrimary: replying
          ? _saveReply
          : reporting
          ? (_writtenToday != null && _capLeft <= 0 ? null : _saveAccount)
          : offerReport
              ? () => _startReport()
              : _scheduledParentId == null ||
                      !draftChanged ||
                      _deleting ||
                      _beyondRetroReach
                  ? null
                  : _save,
      secondaryLabel: reporting || replying
          ? l[K.commonCancel]
          : !editing
              ? null
              : l[K.commonCancel],
      onSecondary: replying
          ? (_savingReply ? null : _cancelReply)
          : reporting
          ? (_savingAccount ? null : _cancelReport)
          : _deleting
              ? null
              : _cancelEdit,
      busy: _saving || _savingAccount || _savingReply,
      extraAction: reporting || replying
          ? null
          : !editing
          ? (_allChildren ? null : _correctPlanAction(l))
          : _day == null ||
                  (isClearDayBlocked(adminBypass: _bypass) &&
                      !_canOffer(AdminModeAction.clearDay))
              ? null
              : AppSheetDangerAction(
                  label: l[K.editorClearDay],
                  busy: _deleting,
                  onPressed: _saving
                      ? null
                      : isClearDayBlocked(adminBypass: _bypass)
                          ? () => _ask(AdminModeAction.clearDay, _askClear)
                          : _askClear,
                ),
      children: [
        if (replying)
          ..._replyForm(l)
        else if (reporting)
          ..._reportForm(l)
        else if (!editing) ...[
          if (_allChildren)
            _lanesSummary(l)
          else
            _summary(l, day, assignment),
          if (_agendaOn) _agenda(),
          ..._accountsSection(l),
        ],
        if (editing) ...[
          // U-56: the summary's pills lead the form — the day as it IS, above
          // the controls that change it. An empty day has no state to show.
          if (!_isEmptyDay && day != null && assignment != null) ...[
            _statePills(l, day, assignment),
            const SizedBox(height: Spacing.md),
          ],
          ..._form(l),
          if (_agendaOn) _agenda(),
        ],
      ],
    );
  }

  /// F-55: the agenda is on for this family's build (`feature.child_agenda`).
  bool get _agendaOn => widget.settings.childAgendaEnabled;

  Widget _agenda() => DayAgendaSection(
        date: widget.date,
        today: widget.today,
        dataSource: widget.dataSource,
        settings: widget.settings,
        isPremium: widget.isPremium,
        me: widget.myProfile,
        allProfiles: widget.allProfiles,
        offline: widget.offline,
        onOpenPlan: widget.onOpenPlan == null
            ? null
            : () {
                Navigator.of(context).pop();
                widget.onOpenPlan!();
              },
        onOpenChildren: widget.onOpenChildren,
        laneChildId: widget.childId,
        readOnly: _allChildren,
      );

  /// F-67: the day's relatos under the summary, in the order they were
  /// written; a corrected one stays, in the undone style, with the instant
  /// of its correction. Read by everyone who can open the day.
  List<Widget> _accountsSection(Localization l) {
    if (!_isPast) return const [];
    final accounts = _accounts;
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final entries = _entries;
    final superseded = supersededDayAccountIds(entries);
    final ordered =
        dayAccountsInOrder(accounts ?? const <DayAccount>[], (a) => a.createdAt);
    return [
      if (accounts != null && (accounts.isNotEmpty || _accountsFailed)) ...[
        const SizedBox(height: Spacing.md),
        Text(l[KApp.dayAccountSection],
            key: _accountsHeaderKey,
            style: textTheme.labelMedium?.copyWith(color: tokens.textMuted)),
        const SizedBox(height: Spacing.xs),
      ],
      if (_accountsFailed)
        Text(l[KApp.dayAccountErrLoad],
            style: textTheme.bodySmall?.copyWith(color: tokens.textMuted)),
      for (final a in ordered)
        _accountTile(l, a, entries, superseded.contains(a.id)),
      if (_accountWindowClosed) ...[
        const SizedBox(height: Spacing.sm),
        Text(
            l.format(KApp.dayAccountOutOfWindow,
                [widget.settings.dayAccountMaxDaysBack]),
            style: textTheme.bodySmall?.copyWith(color: tokens.textMuted)),
      ],
    ];
  }

  Widget _accountTile(Localization l, DayAccount a,
      List<DayAccountEntry> entries, bool isSuperseded) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final entry = entries.firstWhere((e) => e.id == a.id);
    final correction = correctionOf(a.id, entries);
    final canCorrect = canCorrectDayAccount(
      entry: entry,
      sameDay: entries,
      myProfileId: widget.myProfile?.id,
      canWrite: _canWriteAccount,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // What colour alone would say (U-32): a corrected text is struck
            // AND says so in words, on the line under it.
            Text(a.body,
                style: isSuperseded
                    ? textTheme.bodyMedium?.copyWith(
                        color: tokens.textMuted,
                        decoration: TextDecoration.lineThrough)
                    : textTheme.bodyMedium),
            const SizedBox(height: Spacing.xs),
            Text(
                dayAccountByline(l,
                    authorName: _nameOf(a.authorProfileId),
                    writtenAt: a.createdAt),
                style: textTheme.bodySmall?.copyWith(color: tokens.textMuted)),
            if (correction != null)
              Text(dayAccountCorrectedLine(l, correctedAt: correction.createdAt),
                  style:
                      textTheme.bodySmall?.copyWith(color: tokens.textMuted)),
            if (canCorrect)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: Key(daySheetCorrectAccountKey(a.id)),
                  onPressed: () => _startReport(correcting: a),
                  child: Text(l[KApp.dayAccountCorrect]),
                ),
              ),
            // F-75: the second voice, under the relato it answers.
            ..._repliesOf(l, a),
            if (_canReplyTo(a))
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: Key(daySheetReplyKey(a.id)),
                  onPressed: () => _startReply(a),
                  child: Text(l[KApp.dayAccountReplyAction]),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// F-75: the replies to [a], in the order they were written — a corrected
  /// one stays, struck, with the instant of its correction, like a relato.
  List<Widget> _repliesOf(Localization l, DayAccount a) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final entries = _replyEntries;
    final mine = repliesToDayAccount(a.id, entries);
    if (mine.isEmpty) return const [];
    final byId = {for (final r in _replies) r.id: r};
    final canWrite = _replyWindowOpen(a);
    return [
      for (final e in mine)
        Padding(
          padding: const EdgeInsets.only(top: Spacing.sm),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: tokens.outline, width: 3)),
            ),
            child: Padding(
              padding: const EdgeInsets.only(left: Spacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(byId[e.id]!.body,
                      style: correctionOfReply(e.id, entries) != null
                          ? textTheme.bodyMedium?.copyWith(
                              color: tokens.textMuted,
                              decoration: TextDecoration.lineThrough)
                          : textTheme.bodyMedium),
                  const SizedBox(height: Spacing.xs),
                  Text(
                      dayAccountReplyByline(l,
                          authorName: _nameOf(e.authorId),
                          writtenAt: e.createdAt),
                      style: textTheme.bodySmall
                          ?.copyWith(color: tokens.textMuted)),
                  if (correctionOfReply(e.id, entries) case final fix?)
                    Text(dayAccountCorrectedLine(l, correctedAt: fix.createdAt),
                        style: textTheme.bodySmall
                            ?.copyWith(color: tokens.textMuted)),
                  if (canCorrectDayAccountReply(
                      entry: e,
                      replies: entries,
                      myProfileId: widget.myProfile?.id ?? -1,
                      canWrite: canWrite))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: Key(daySheetCorrectReplyKey(e.id)),
                        onPressed: () => _startReply(a, correcting: byId[e.id]),
                        child: Text(l[KApp.dayAccountCorrect]),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  /// F-75: the reply editor — the relato being answered on top, one field,
  /// and the sentence that says what cannot be undone BEFORE the tap.
  List<Widget> _replyForm(Localization l) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final account = _replyingTo!;
    final correcting = _correctingReply;
    return [
      Text(
          dayAccountByline(l,
              authorName: _nameOf(account.authorProfileId),
              writtenAt: account.createdAt),
          style: textTheme.labelMedium?.copyWith(color: tokens.textMuted)),
      const SizedBox(height: Spacing.xs),
      Text(account.body, style: textTheme.bodyMedium),
      const SizedBox(height: Spacing.md),
      if (correcting != null) ...[
        Text(
            l.format(KApp.dayAccountReplyCorrecting,
                [l.formatDateTime(correcting.createdAt.toLocal())]),
            style: textTheme.labelMedium?.copyWith(color: tokens.textMuted)),
        const SizedBox(height: Spacing.sm),
      ],
      AppTextField(
        key: daySheetReplyFieldKey,
        label: l[KApp.dayAccountReplyFieldLabel],
        hint: l[KApp.dayAccountReplyFieldHint],
        controller: _replyBody,
        maxLines: 6,
        maxLength: widget.settings.dayAccountReplyMaxChars,
        keyboardType: TextInputType.multiline,
        autofocus: true,
      ),
      const SizedBox(height: Spacing.sm),
      Text(l[KApp.dayAccountReplyAppendOnly],
          style: textTheme.bodySmall?.copyWith(color: tokens.textMuted)),
    ];
  }

  /// F-67: the relato editor — one field, and the sentence that says what
  /// cannot be undone BEFORE the tap, not after it.
  List<Widget> _reportForm(Localization l) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final correcting = _correcting;
    final capLeft = _capLeft;
    return [
      if (correcting != null) ...[
        Text(
            l.format(KApp.dayAccountCorrecting,
                [l.formatDateTime(correcting.createdAt.toLocal())]),
            style: textTheme.labelMedium?.copyWith(color: tokens.textMuted)),
        const SizedBox(height: Spacing.sm),
      ],
      AppTextField(
        key: daySheetReportFieldKey,
        label: l[KApp.dayAccountFieldLabel],
        hint: l[KApp.dayAccountFieldHint],
        controller: _accountBody,
        maxLines: 6,
        maxLength: widget.settings.dayAccountMaxChars,
        keyboardType: TextInputType.multiline,
        autofocus: true,
      ),
      const SizedBox(height: Spacing.sm),
      Text(l[KApp.dayAccountAppendOnly],
          style: textTheme.bodySmall?.copyWith(color: tokens.textMuted)),
      // Said before it blocks (the F-52 shape): the last three are counted
      // out loud, and the cap itself replaces the save.
      if (_writtenToday != null && capLeft <= 3) ...[
        const SizedBox(height: Spacing.sm),
        Text(
            capLeft <= 0
                ? l.format(KApp.dayAccountCapReached,
                    [widget.settings.dayAccountDailyCap])
                : capLeft == 1
                    ? l[KApp.dayAccountCapLeftOne]
                    : l.format(KApp.dayAccountCapLeftMany, [capLeft]),
            style: textTheme.bodySmall?.copyWith(color: tokens.textMuted)),
      ],
    ];
  }

  /// F-67 Part B: the past day's door for an admin with the mode off. The
  /// SECONDARY look on purpose: when the relato (Part A) lands beside it, the
  /// primary belongs to "Relatar o que aconteceu", and a correction of the
  /// plan must not read as the way to tell what happened.
  Widget? _correctPlanAction(Localization l) {
    if (!_readOnly || _pastDayOffer != AdminModeOfferKind.offer) return null;
    return OutlinedButton.icon(
      key: daySheetCorrectPlanKey,
      icon: Icon(_soloDay ? Icons.edit_outlined : Icons.shield_outlined),
      label: Text(l[KApp.adminOfferCorrectPlan]),
      onPressed: _soloDay
          ? () => setState(() {
                _bypass = true;
                _editing = true;
              })
          : () => _ask(AdminModeAction.editPastDay,
              () => setState(() => _editing = true)),
    );
  }

  /// The sheet's title starts a sentence, so it starts with a capital: the
  /// formatter returns "sáb, 22/08" because that is how a date reads INSIDE a
  /// sentence, and this is not inside one.
  String _capitalize(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  /// U-25: the day in one glance — the pills say what the grid cell says, in
  /// words, and the lines under them say what the cell CANNOT: whom the day
  /// was planned for, and the note.
  /// F-07 (owner's QA, 29/09/2026) — *Todas*: one block per child, in the
  /// family's order — the same pills a child's day shows, and the door to
  /// edit that child's day.
  Widget _lanesSummary(Localization l) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.tokens;
    return Column(
      key: const ValueKey('day-lanes'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final lane in widget.allLanes) ...[
          Row(
            key: ValueKey('day-lane-${lane.childId}'),
            children: [
              MiniAvatar(
                diameter: 24,
                letters: lane.initials.isEmpty ? '?' : lane.initials,
                fill: Theme.of(context).colorScheme.surface,
                ink: tokens.text,
                ring: tokens.textMuted,
                letterScale: 0.5,
              ),
              const SizedBox(width: Spacing.sm),
              Text(lane.childName, style: textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: Spacing.xs),
          if (lane.day == null)
            Text(l[KApp.sheetNoResponsible], style: textTheme.bodyMedium)
          else
            _statePills(
                l,
                lane.day!,
                DayAssignment(
                  scheduledParentId: lane.day!.scheduledParentId,
                  actualParentId: lane.day!.actualParentId,
                )),
          if (lane.frozen)
            Padding(
              padding: const EdgeInsets.only(top: Spacing.xs),
              child: Text(l[KApp.calLanePending],
                  style: textTheme.bodySmall
                      ?.copyWith(color: tokens.textMuted)),
            ),
          if (widget.onEditLane != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: ValueKey('day-lane-edit-${lane.childId}'),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onEditLane!(lane.childId);
                },
                child: Text(l.format(KApp.calLaneEditDay, [lane.childName])),
              ),
            ),
          const SizedBox(height: Spacing.sm),
        ],
      ],
    );
  }

  Widget _summary(
      Localization l, CareSchedule? day, DayAssignment? assignment) {
    if (day == null || assignment == null || _isEmptyDay) {
      return Text(l[KApp.sheetNoResponsible]);
    }
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final notes = day.notes?.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _statePills(l, day, assignment),
        if (notes.isNotEmpty && !_agendaOn) ...[
          const SizedBox(height: Spacing.md),
          Text(l[K.editorDayNote],
              style: textTheme.labelMedium?.copyWith(color: tokens.textMuted)),
          const SizedBox(height: 2),
          Text(notes, style: textTheme.bodyMedium),
        ],
      ],
    );
  }

  /// U-25's pills — the real carer, *Trocado*, the handoff time — and, on a
  /// swapped day, whom it was planned for. U-56 puts the same block on top of
  /// the editor, so the form and the summary say the day's state one way.
  Widget _statePills(
      Localization l, CareSchedule day, DayAssignment assignment) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final swapped = isSwapped(assignment);
    final effective = assignment.effectiveParentId;
    const pillHeight = 28.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.xs,
          children: [
            // U-28 QA defect: this once printed the INITIAL ("Responsável: I").
            // An initial is what a 40 dp cell can afford; a sheet has room for
            // the name, and the name is what the reader came for.
            SlotPill(
              key: const ValueKey('day-summary-responsible'),
              slot: tokens.slot(profileSlotIndex(effective, widget.memberViews)),
              label: _summaryName(effective, l),
              height: pillHeight,
              patterned: true,
              maxWidth: 220,
            ),
            if (swapped)
              // U-72: neutral, dashed, with the swap icon — the colour is
              // the carer's, on the pill before this one.
              SlotPill(
                key: const ValueKey('day-summary-swapped'),
                slot: tokens.swapKey,
                label: l[K.calSwapped],
                height: pillHeight,
                dashed: true,
                icon: Icons.swap_horiz,
              ),
            // T-27/T-45: the database keeps a time only on a transition day,
            // so a stored time IS the transition — no previous day to fetch.
            if (day.handoffTime != null)
              SlotPill(
                key: const ValueKey('day-summary-handoff'),
                slot: SlotColors(
                    tone: tokens.neutral, pattern: SlotPattern.none),
                icon: Icons.schedule,
                // U-24: the wire's HH:mm:ss renders per language
                // (14:30 · 2:30 PM) — never a raw substring.
                label: l.format(KApp.sheetHandoffAt,
                    [l.formatTimeString(day.handoffTime!)]),
                height: pillHeight,
              ),
          ],
        ),
        if (swapped)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xs),
            child: Text(
              l.format(KApp.sheetPlanned,
                  [_summaryName(day.scheduledParentId, l)]),
              style: textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
          ),
        // F-95: the swap's story — who asked, who approved, when, the note —
        // where the dispute starts ("eu nunca concordei com esse sábado").
        if (swapped && _origin != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xs),
            child: Text(
              _storyLine(l, _origin!),
              key: const ValueKey('day-swap-story'),
              style: textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
          ),
          if (widget.onOpenHistory != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey('day-swap-history'),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onOpenHistory!();
                },
                child: Text(l[KApp.swapStorySeeHistory]),
              ),
            ),
        ],
      ],
    );
  }

  String _storyLine(Localization l, SwapRequest r) {
    final note = (r.approvalNote ?? '').trim().isNotEmpty
        ? r.approvalNote
        : r.requestMessage;
    return swapStorySentence(
      l: l,
      requesterName: _nameOf(r.requestingProfileId),
      askedAtLocal:
          r.createdAt == null ? null : DateTime.tryParse(r.createdAt!)?.toLocal(),
      approverName: _nameOf(r.targetProfileId),
      approvedAtLocal: r.resolvedAtLocal,
      automatic: r.resolvedBy == 'system',
      note: note,
    );
  }

  /// The name with the member's state beside it: F-56's "(pendente)" for a
  /// carer with no account yet, S-11's "(saiu)" for one who left — the grid
  /// paints both, and the summary must not drop what it paints.
  String _summaryName(int? id, Localization l) {
    final name = _nameOf(id);
    for (final v in widget.memberViews) {
      if (v.id != id) continue;
      if (v.isPendingMember) return '$name ${l[KApp.calMemberPending]}';
      if (!v.isAssignable) return '$name ${l[K.calMemberLeft]}';
    }
    return name;
  }

  /// The carer's name, or their initial as the last resort — a member the
  /// client does not know (an old row, a departed profile) must not render an
  /// empty label.
  String _nameOf(int? id) {
    for (final v in widget.memberViews) {
      if (v.id == id) return v.fullName;
    }
    return id == null ? '' : displayInitials(id, widget.memberViews);
  }

  List<Widget> _guardBanners(Localization l, DayAssignment? assignment) {
    final widgets = <Widget>[];
    if (widget.offline) {
      widgets.add(_banner(l[KApp.offlineWriteBlocked],
          icon: Icons.cloud_off_outlined));
    }
    if (_bypass && _soloDay) {
      // F-137: no mode was switched on, so there is none to announce.
    } else if (_bypass && (_isPast || isApprovedSwapDay(assignment))) {
      widgets.add(_banner(l[K.editorAdminOverride],
          icon: Icons.shield_outlined, tone: context.tokens.danger));
      if (_beyondRetroReach) {
        widgets.add(_banner(
            widget.isPremium!
                ? l.format(KApp.editorRetroBeyondPremium,
                    [widget.settings.overridePremiumMonths])
                : l.format(KApp.editorRetroBeyondFree, [
                    widget.settings.overrideFreeDays,
                    widget.settings.overridePremiumMonths,
                  ]),
            icon: Icons.error_outline,
            tone: context.tokens.danger));
      }
    } else if (_isPast) {
      widgets.add(
          _banner(l[K.editorPastReadonly], icon: Icons.lock_outline));
      // F-67 Part B: an admin whose mode would NOT reach this day is told
      // why instead of being asked — Premium would (the U-49 gate, with its
      // CTA), or nothing would (the F-40 limit sentence).
      final canOpenPlan = widget.adminOffer?.onOpenPlan != null;
      switch (_pastDayOffer) {
        case AdminModeOfferKind.gate:
          widgets.add(AppBanner(
            tone: context.tokens.info,
            icon: Icons.lock_outline,
            message: l.format(KApp.editorRetroBeyondFree, [
              widget.settings.overrideFreeDays,
              widget.settings.overridePremiumMonths,
            ]),
            actionLabel: canOpenPlan ? l[K.famSeePremium] : null,
            actionIcon: canOpenPlan ? Icons.auto_awesome : null,
            onAction: canOpenPlan ? _openPlan : null,
          ));
        case AdminModeOfferKind.outOfWindow:
          widgets.add(_banner(
              l.format(KApp.editorRetroBeyondPremium,
                  [widget.settings.overridePremiumMonths]),
              icon: Icons.error_outline));
        case AdminModeOfferKind.none || AdminModeOfferKind.offer:
          break;
      }
    } else if (_isFrozen) {
      widgets.add(
          _banner(l[K.editorFrozenReadonly], icon: Icons.lock_outline));
    }
    return widgets;
  }

  List<Widget> _form(Localization l) {
    final scheduledGhost = _inactiveViewFor(_scheduledParentId);
    final actualGhost = _inactiveViewFor(
        _actualParentId == 0 ? null : _actualParentId);
    return [
      // ── Planned parent (S-09: locked on assigned days for non-admins) ──
      //
      // U-28 QA: each block of this form is a card now. Loose on the sheet they
      // read as one long list of controls with no idea where one question ended
      // and the next began. U-56: a card nobody here can answer is not shown —
      // the pill on top already names the carer.
      //
      // Owner's validation, 25/09/2026: the cards became the input's frame,
      // title on the border — the same question in less than half the height,
      // so the agenda under the form starts on the first screen.
      if (_soloDay) ..._soloCarerField(l) else ...[
      if (_showPlannedField) ...[
      AppFieldGroup(
        // U-29: the "(Planejado)" explainer left the label for the ⓘ, as the
        // English catalog had already done. The S-09 lock hint outranks it.
        label: l[K.editorScheduledParent],
        info: _scheduledLocked
            ? l[K.editorLockedHint]
            : l[K.editorScheduledParentHint],
        child: Wrap(
        spacing: 8,
        children: [
          // S-11 QA: a departed assignee still shows by name (consult).
          if (scheduledGhost != null)
            _memberChip(scheduledGhost.id,
                '${scheduledGhost.fullName.split(' ').first} ${l[K.calMemberLeft]}',
                selected: true, onSelected: null),
          for (final m in widget.members)
            _memberChip(m.id, _chipLabel(m, l),
                selected: _scheduledParentId == m.id,
                onSelected: _scheduledLocked
                    ? (_canOffer(AdminModeAction.changePlannedParent)
                        ? (id) => _ask(AdminModeAction.changePlannedParent,
                            () => setState(() => _scheduledParentId = id))
                        : null)
                    : (id) => setState(() => _scheduledParentId = id)),
        ],
      ),
      ),
      const SizedBox(height: Spacing.md),
      ],

      // ── Actual parent — general since lote 3: changing it on today/future
      //    opens a swap request; the direct write survives only where the DB
      //    allows it (admin past-day correction, no-workflow saves) ──
      // F-56: on a pending member's day there is nobody to approve, so the
      // question is replaced by the reason (the DB refuses the swap anyway).
      // U-60: the explicit way in. It only pre-selects the other carer in the
      // field below — the same request, the same field, nothing around it.
      if (_canAskSwap) ...[
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: daySheetAskSwapKey,
            icon: const Icon(Icons.swap_horiz),
            label: Text(l[KApp.editorAskSwap]),
            onPressed: () =>
                setState(() => _actualParentId = _askSwapCandidate!),
          ),
        ),
        const SizedBox(height: Spacing.sm),
      ],
      if (_swapUnavailableForPending)
        _banner(
            l.format(KApp.sheetSwapUnavailablePending, [
              _nameOf(_scheduledParentId),
            ]),
            icon: Icons.person_off_outlined)
      else
      // U-28 QA put the "Trocado" fact on this label as a badge, because the
      // form had lost every line that said it. U-56: the pills lead the form
      // again and the dashed "Trocado" pill says it right above — a badge here
      // said it twice.
      AppFieldGroup(
        label: l[K.editorActualParent],
        info: l[K.editorActualParentHint],
        child: Wrap(
        spacing: 8,
        children: [
          // S-26: on a swapped day, "Sem troca" IS the revert — offered
          // only to the day's planned or actual carer.
          if (!_noSwapIsForeignRevert)
          ChoiceChip(
            key: const ValueKey('actual-no-swap'),
            // The frame already asks "Responsável real": "Sem troca" is the
            // whole answer (was "Mesmo que o planejado (Sem troca)").
            label: Text(l[KApp.editorNoSwap]),
            selected: _actualParentId == 0,
            onSelected: (_) => setState(() => _actualParentId = 0),
          ),
          if (actualGhost != null)
            _memberChip(actualGhost.id,
                '${actualGhost.fullName.split(' ').first} ${l[K.calMemberLeft]}',
                selected: true, onSelected: null),
          for (final m in widget.members)
            // F-28 scenario gate — same filter as the web's select.
            if (canOfferAsActual(
              candidateId: m.id,
              userProfileId: widget.ownProfileId,
              editingScheduledParentId: _scheduledParentId ?? 0,
              existingActualParentId: _day?.actualParentId,
            ))
              _memberChip(m.id, m.fullName.split(' ').first,
                  selected: _actualParentId == m.id,
                  onSelected: (id) => setState(() => _actualParentId = id)),
        ],
      ),
      ),
      ],
      const SizedBox(height: Spacing.md),

      // ── Day note ──
      //
      // U-28 QA: the explanation left the helper line for an ⓘ on the label.
      // `AppTextField` keeps the integrated label, which the owner named as the
      // best thing the port brought — so it stays a field, with a tip beside it.
      // F-55: with the agenda on, the observation IS the agenda's Nota — the
      // field leaves, and the section under the form takes its place.
      if (!_agendaOn) ...[
        Row(
          children: [
            Expanded(
              child: AppTextField(
                label: l[K.editorDayNote],
                hint: l[K.editorDayNotePlaceholder],
                controller: _notes,
                maxLength: 100,
              ),
            ),
            AppInfoTip(message: l[K.editorDayNoteHint]),
          ],
        ),
        const SizedBox(height: Spacing.md),
      ],

      // ── Handoff time (T-27: transition days only) ──
      //
      // U-37: one field, the platform's picker. The hour + minute dropdown
      // pair was the Blazor `<select>` pair ported literally — on a phone the
      // minute list was a three-screen scroll to reach "30".
      // F-99 (owner, 05/10/2026): the time is the two ends' — the day's carer
      // and whoever hands the child over (D-1) — or an admin's. Everyone else
      // reads it, and is pointed at the aviso. The database refuses the rest.
      FutureBuilder<int?>(
        future: _prevEffective,
        builder: (context, snapshot) {
          final day = _day;
          final mayChange = day == null ||
              day.scheduledParentId == 0 ||
              mayChangeHandoff(
                me: widget.ownProfileId,
                isAdmin: widget.myProfile?.isAdmin == true,
                scheduledParentId: day.scheduledParentId,
                actualParentId: day.actualParentId,
                previousEffectiveParentId: snapshot.data,
              );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTimeField(
                fieldKey: const Key('handoff'),
                labelOnFrame: true,
                label: l[K.editorHandoffTime],
                info: l[K.editorHandoffHint],
                optionalLabel: l[K.commonOptional],
                value: _handoff,
                enabled: mayChange,
                emptyText: l[K.editorHandoffEmpty],
                clearLabel: l[K.editorHandoffClear],
                formatValue: (t) =>
                    l.formatTime(DateTime(2000, 1, 1, t.hour, t.minute)),
                onChanged: (t) => setState(() => _handoff = t),
              ),
              if (!mayChange)
                Padding(
                  key: const ValueKey('handoff-party-only'),
                  padding: const EdgeInsets.only(top: Spacing.xs),
                  child: _handoffPartyLine(context, l),
                ),
            ],
          );
        },
      ),
      if (_handoff != null && _scheduledParentId != null)
        FutureBuilder<int?>(
          future: _prevEffective,
          builder: (context, snapshot) =>
              snapshot.connectionState == ConnectionState.done &&
                      !isTransitionDay(snapshot.data, _effectiveBeingSaved)
                  ? Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline,
                              size: 16, color: context.tokens.textMuted),
                          const SizedBox(width: Spacing.xs),
                          Expanded(
                            child: Text(l[K.editorNoTransitionHint],
                                style: Theme.of(context).textTheme.bodySmall),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
        ),

      // ── F-44: only shown when saving will actually open a swap/revert
      //    request — keeps it apart from the day-scoped "Observação do dia" ──
      if (_willOpenWorkflow) ...[
        const SizedBox(height: Spacing.sm),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppFieldLabel(l[K.editorMessageLabel],
                  info: l[K.editorWorkflowHint],
                  optionalLabel: l[K.commonOptional]),
              AppTextField(
                label: l[K.editorMessageLabel],
                hint: l[K.editorMessagePlaceholder],
                controller: _swapMessage,
                maxLength: 200,
              ),
              // F-07 (PR 4b): the same swap for the other children whose day
              // is in the same state — never for a revert, which undoes one
              // child's approved swap.
              if (widget.siblings.isNotEmpty &&
                  _day?.actualParentId == null) ...[
                const SizedBox(height: Spacing.sm),
                AppFieldLabel(l[KApp.editorAlsoFor]),
                Wrap(
                  key: const ValueKey('day-also-for'),
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final sibling in widget.siblings)
                      FilterChip(
                        key: ValueKey('day-also-for-${sibling.childId}'),
                        label: Text(sibling.childName),
                        selected: _alsoFor.contains(sibling.childId),
                        onSelected: _saving
                            ? null
                            : (on) => setState(() => on
                                ? _alsoFor.add(sibling.childId)
                                : _alsoFor.remove(sibling.childId)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],

    ];
  }

  /// F-137: a solo family answers ONE question about a day, and the answer
  /// rewrites the plan. The mark appears only where there is a plan to keep.
  List<Widget> _soloCarerField(Localization l) {
    final ghost = _inactiveViewFor(_soloCarer);
    return [
      AppFieldGroup(
        label: l[KApp.soloCarerLabel],
        info: l[KApp.soloCarerHint],
        child: Wrap(
          key: const ValueKey('solo-carer'),
          spacing: 8,
          children: [
            if (ghost != null)
              _memberChip(ghost.id,
                  '${ghost.fullName.split(' ').first} ${l[K.calMemberLeft]}',
                  selected: true, onSelected: null),
            for (final m in widget.members)
              _memberChip(m.id, _chipLabel(m, l),
                  selected: _soloCarer == m.id,
                  onSelected: (id) => _answerSolo(carerId: id)),
          ],
        ),
      ),
      if (_canMarkSwapped)
        CheckboxListTile(
          key: daySheetMarkSwappedKey,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _markSwapped,
          title: Text(l[KApp.soloMarkSwapped]),
          subtitle: Text(l.format(
              KApp.soloMarkSwappedHint, [_nameOf(_day?.scheduledParentId)])),
          onChanged: _saving
              ? null
              : (v) => _answerSolo(markSwapped: v ?? false),
        ),
    ];
  }

  /// U-38: the two questions a save can raise. They used to render at the END
  /// of the form while the frame's action row disappeared — so the reader
  /// tapped the pinned "Salvar", the button vanished and the question was born
  /// below the fold. The frame now puts them where the button was.
  Widget? _confirmation(Localization l) {
    if (_showAdminConfirm) {
      return AppSheetConfirmation.destructive(
        message: l[K.editorAdminChangeWarning],
        yesLabel: l[K.editorYesChange],
        busy: _saving,
        onYes: () {
          setState(() {
            _showAdminConfirm = false;
            _adminConfirmed = true;
          });
          _save();
        },
        noLabel: l[K.editorNoGoBack],
        onNo: () => setState(() => _showAdminConfirm = false),
      );
    }
    if (_showRevertConfirm) {
      // F-47: reverting undoes the swap and replays the day's pre-swap state
      // — but the observation may have been rewritten since. Only asked when
      // the two texts differ.
      final textTheme = Theme.of(context).textTheme;
      final ink = context.tokens.warning.onContainer;
      return AppSheetConfirmation(
        tone: context.tokens.warning,
        icon: Icons.edit_note,
        message: l[K.editorRevertNotesQuestion],
        details: [
          for (final (labelKey, value) in [
            (K.editorRevertNotesCurrent, _revertCurrentText),
            (K.editorRevertNotesBefore, _revertSnapshotText),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: Spacing.xs),
              child: Text.rich(TextSpan(children: [
                TextSpan(
                    text: '${l[labelKey]} ',
                    style: textTheme.bodySmall?.copyWith(
                        color: ink, fontWeight: FontWeight.w600)),
                TextSpan(
                    text: (value == null || value.trim().isEmpty)
                        ? l[K.editorNoNote]
                        : value,
                    style: textTheme.bodySmall?.copyWith(color: ink)),
              ])),
            ),
        ],
        actions: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.xs,
              children: [
                FilledButton(
                  onPressed: _saving
                      ? null
                      : () {
                          setState(() {
                            _showRevertConfirm = false;
                            _revertNotesChoice = false;
                          });
                          _save();
                        },
                  child: Text(l[K.editorKeepCurrent]),
                ),
                OutlinedButton(
                  onPressed: _saving
                      ? null
                      : () {
                          setState(() {
                            _showRevertConfirm = false;
                            _revertNotesChoice = true;
                          });
                          _save();
                        },
                  child: Text(l[K.editorRestorePrevious]),
                ),
              ],
            ),
            // Dismissing is not an answer: nothing is sent and the next
            // attempt asks again from the fail-safe default.
            TextButton(
              onPressed: _saving
                  ? null
                  : () => setState(() {
                        _showRevertConfirm = false;
                        _revertNotesChoice = null;
                        _revertSnapshotText = null;
                        _revertCurrentText = null;
                      }),
              child: Text(l[K.commonCancel]),
            ),
          ],
        ),
      );
    }
    return null;
  }
}
