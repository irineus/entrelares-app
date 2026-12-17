import 'dart:async';

import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';
import '../widgets/ui/ui.dart';
import 'package:flutter/services.dart';

import 'package:entrelares_db_contracts/models/care_schedule.dart';
import 'package:entrelares_db_contracts/models/member.dart';
import '../services/admin_mode.dart';
import '../services/analytics_service.dart';
import '../services/custody_data_source.dart';
import '../theme/tokens.dart';
import '../widgets/admin_mode_offer.dart';
import '../widgets/app_l10n.dart';
import '../widgets/cycle_strip.dart';

/// The Rotation Wizard — mirror of `ScheduleWizard.razor` over the pure rules
/// in `entrelares_core/wizard_rules.dart`: presets, cycle blocks, start date
/// and duration, one handoff time landing only on transitions, the F-39
/// horizon clamp, and the insert-only bulk write that PRESERVES existing days
/// ("criados X, mantidos Y"). Pops with `true` after a successful generation
/// (the caller reloads; the success text is shown inside the sheet, mirror of
/// the web's `isCompleted` view).
///
/// F-51: under the admin bypass the sheet offers "substituir os dias já
/// planejados" — the wizard then clears EXACTLY the range it is about to
/// generate and inserts the plan in ONE server-side transaction
/// (`replaceScheduleRange`), after the same S-09 confirmation the bulk edit
/// asks before rewriting planned days. Without it, re-planning over an old
/// plan answered "0 dias criados" and read as a bug.
Future<bool?> showWizardSheet({
  required BuildContext context,
  required List<Member> activeMembers,
  required DateTime today,
  required CustodyDataSource dataSource,
  DateTime? maxScheduleDate,
  required bool isFreeTier,
  bool adminBypass = false,
  bool solo = false,
  AdminModeOfferer? adminOffer,
  AnalyticsService? analytics,
  DateTime? initialStart,
  int? childId,
}) {
  return showAppSheet<bool>(
    context: context,
    builder: (context) => _WizardSheet(
      activeMembers: activeMembers,
      today: today,
      dataSource: dataSource,
      maxScheduleDate: maxScheduleDate,
      isFreeTier: isFreeTier,
      adminBypass: adminBypass,
      solo: solo,
      adminOffer: adminOffer,
      analytics: analytics,
      initialStart: initialStart,
      childId: childId,
    ),
  );
}

class _WizardSheet extends StatefulWidget {
  final List<Member> activeMembers;
  final DateTime today;
  final CustodyDataSource dataSource;
  final DateTime? maxScheduleDate;
  final bool isFreeTier;

  /// F-51: admin mode on AND a real admin — the only state that may offer
  /// the replace. The database enforces it regardless (the RPC refuses a
  /// non-admin); this only decides whether to ASK.
  final bool adminBypass;

  /// F-137: one caregiver with an account — a replace spares no swapped day,
  /// and the sheet says and counts it that way.
  final bool solo;

  /// F-67 Part B: non-null only for an admin — the replace is then SHOWN with
  /// the mode off, and ticking it asks to turn the mode on.
  final AdminModeOfferer? adminOffer;

  /// T-37 — optional: the activation signal never gates the generation.
  final AnalyticsService? analytics;

  /// U-40: the day the start-date field opens on — the empty month's strip
  /// passes the 1st of that month (or today, in the current month). Null is
  /// today. Never before today: the picker's own floor is today, so a start
  /// behind it would be a value the field could show but never pick.
  final DateTime? initialStart;

  /// F-07: the lane this plan is for — null in a single-plan family, the
  /// child the calendar is showing in a per-child one. Every generated day
  /// carries it, and a replace clears only that lane.
  final int? childId;

  const _WizardSheet({
    required this.activeMembers,
    required this.today,
    required this.dataSource,
    required this.maxScheduleDate,
    required this.isFreeTier,
    required this.adminBypass,
    required this.solo,
    this.adminOffer,
    this.analytics,
    this.initialStart,
    this.childId,
  });

  @override
  State<_WizardSheet> createState() => _WizardSheetState();
}

class _MutableBlock {
  int profileId;
  int days;

  /// Owner's QA of 3.1.10: the row's fields are keyed by THIS, never by their
  /// position — a field keyed by index kept showing the previous model's
  /// numbers (7 and 7 under "Fins de semana alternados") while the plan was
  /// generated from the new ones (3 and 11).
  final int uid = _nextUid++;
  static int _nextUid = 0;

  _MutableBlock(this.profileId, this.days);
}

class _WizardSheetState extends State<_WizardSheet> {
  String _preset = wizardDefaultPreset;
  List<_MutableBlock> _blocks = [];

  /// Owner's QA of 3.1.10: the two people a quick model alternates, once the
  /// user picked them ([_renameInPreset]) — so re-applying the model (a new
  /// start, a new D-1) keeps them. Null: the roster's first two.
  List<int>? _presetPeople;
  late DateTime _startDate;

  /// Owner's QA of 3.1.14: the day the reader ASKED for (today, the month's
  /// 1st, or a day picked on the calendar). An anchored model moves the start
  /// from here to its weekday; a free one gives this day back — opening on
  /// the alternating weekends and switching to 7/7 used to leave the start on
  /// the Friday for no reason.
  late DateTime _requestedStart;
  int _durationMonths = 3;
  /// U-37: one value, picked by the platform; null is "no handoff time".
  TimeOfDay? _handoff;

  /// U-55: null alone is no longer an answer — the reader either picks a
  /// time or says there is none, and until then "Gerar" refuses on the field.
  bool _noFixedTime = false;
  String? _handoffError;
  final _handoffFieldKey = GlobalKey();
  bool _generating = false;
  bool _completed = false;
  String? _successMessage;
  String? _errorMessage;
  double _progress = 0;

  /// F-51: the replace checkbox and its S-09 confirmation. The count is the
  /// planned days the range holds NOW (one read, before the confirmation);
  /// `_replaceConfirmed` is consumed by the generation that follows the yes.
  bool _replaceExisting = false;

  /// F-14 bypass as THIS sheet sees it — turned true by the F-67 offer, so
  /// the cycle already typed survives the answer.
  late bool _bypass = widget.adminBypass;
  bool _offering = false;
  bool _showReplaceConfirm = false;
  bool _replaceConfirmed = false;
  int _replaceCount = 0;

  /// The replace is one server round trip with no progress to report — the
  /// bar runs indeterminate while it lasts.
  bool _indeterminate = false;

  /// F-97: D-1's effective carer — the plan this one continues. Null while
  /// unread, or when the day before the start has nothing planned.
  int? _prevParent;
  DateTime? _prevDate;

  /// F-97: the start was moved to the cycle's anchor weekday — the sheet
  /// says so, next to the date.
  bool _startSnapped = false;

  /// Owner's QA of 3.1.14: the wizard was opened to CONTINUE a plan or fill a
  /// month ([_WizardSheet.initialStart]) — an anchored model then starts on
  /// that very day, in step ([phaseAnchoredCycle]), instead of jumping to its
  /// weekday and leaving the days in between empty. Picking a date by hand
  /// is a fresh start again (snapped).
  late bool _continuing;
  bool _startPhased = false;

  /// F-97: planned days the range already holds (null = not read yet). The
  /// "substituir" box has nothing to replace on an empty range and hides.
  int? _plannedInRange;

  List<int> get _profileIds =>
      [for (final m in widget.activeMembers) m.id];

  /// U-41: the strip paints with the grid's own rules (slot, initials), which
  /// read the core's `MemberView` slice.
  List<MemberView> get _views =>
      [for (final m in widget.activeMembers) m.toView()];

  ({int hour, int minute})? get _handoffTime =>
      _handoff == null ? null : (hour: _handoff!.hour, minute: _handoff!.minute);

  WizardHandoffAnswer get _handoffAnswer => wizardHandoffAnswer(
      hasTime: _handoff != null, declaredNone: _noFixedTime);

  @override
  void initState() {
    super.initState();
    // T-78: pairs with `wizard_completed` — the drop between them is the
    // wizard's own funnel.
    unawaited(widget.analytics?.trackEvent(AnalyticsEvents.wizardStarted) ??
        Future<void>.value());
    final floor = dateOnly(widget.today);
    final wanted = widget.initialStart;
    _requestedStart =
        wanted == null || wanted.isBefore(floor) ? floor : dateOnly(wanted);
    _continuing = wanted != null;
    _startDate = _requestedStart;
    _applyPreset(wizardDefaultPreset);
    unawaited(_readContext());
  }

  /// F-97: a preset's blocks, its anchor weekday applied to the start and —
  /// when the start follows planned days — turned so the cycle continues.
  void _applyPreset(String preset) {
    final anchor = wizardPresetAnchor(preset);
    final base = wizardPresetBlocks(preset, _presetPeople ?? _profileIds);
    _startPhased = false;
    if (anchor != null && _continuing) {
      _startSnapped = false;
      _startDate = _requestedStart;
      _startPhased = _startDate.weekday != anchor;
      final phased = phaseAnchoredCycle(base,
          start: _startDate,
          anchorWeekday: anchor,
          previousParentId: _prevParent);
      _blocks = [for (final b in phased) _MutableBlock(b.profileId, b.days)];
      return;
    }
    if (anchor != null) {
      final snapped = snapToWeekday(_requestedStart, anchor);
      _startSnapped = snapped != _requestedStart;
      _startDate = snapped;
    } else {
      _startSnapped = false;
      _startDate = _requestedStart;
    }
    final blocks = continueCycle(base,
        previousParentId: _prevParent, anchored: anchor != null);
    _blocks = [for (final b in blocks) _MutableBlock(b.profileId, b.days)];
  }

  static String _presetLabel(String id) => switch (id) {
        '3-11' => KApp.wizPreset311,
        '3-2-1-6-1-1' => KApp.wizPreset321611,
        '7-7' => K.wizPreset77,
        '14-14' => K.wizPreset1414,
        '1-1' => K.wizPreset11,
        '5-2-2-5' => K.wizPreset5225,
        '2-2-3' => K.wizPreset223,
        _ => K.wizPresetCustom,
      };

  /// F-97: D-1's carer by first name ("—" for one the roster no longer has).
  String get _prevName =>
      widget.activeMembers
          .where((m) => m.id == _prevParent)
          .firstOrNull
          ?.fullName
          .split(' ')
          .first ??
      '—';

  /// F-97: what the start and the range already hold — D-1 (to continue the
  /// plan and give its first day the handoff) and the planned days the
  /// "substituir" box would rewrite. Best-effort: a failed read leaves the
  /// sheet as it was before this item.
  Future<void> _readContext() async {
    final start = _startDate;
    final before = DateTime(start.year, start.month, start.day - 1);
    int? prev;
    try {
      final day =
          await widget.dataSource.fetchDay(before, childId: widget.childId);
      final p = day?.effectiveParentId;
      prev = (p == null || p == 0) ? null : p;
    } catch (_) {
      prev = null;
    }
    int? planned;
    if (_bypass || widget.adminOffer != null) {
      try {
        final end = addMonthsClamped(start, _durationMonths);
        final rows = await widget.dataSource
            .fetchUpcoming(start, end.difference(start).inDays);
        planned = rows
            .where((d) => d.childId == widget.childId && d.scheduledParentId != 0)
            .length;
      } catch (_) {
        planned = null;
      }
    }
    if (!mounted || start != _startDate) return;
    setState(() {
      final changed = prev != _prevParent;
      _prevParent = prev;
      _prevDate = prev == null ? null : before;
      _plannedInRange = planned;
      if (changed && _preset.isNotEmpty) _applyPreset(_preset);
    });
  }

  /// Owner's QA of 3.1.10: changing WHO is in a block does not turn a quick
  /// model into "Personalizado" — the pattern is the model, the names are the
  /// family's. In a model the person is renamed in every block of theirs (and
  /// two people trade places when one is picked over the other), so the
  /// pattern stays the model's. Days, added and removed blocks still make it
  /// custom; so does clearing a block's person.
  void _setBlockPerson(_MutableBlock block, int person) {
    final old = block.profileId;
    if (_preset.isEmpty || person == 0 || old == 0) {
      block.profileId = person;
      if (person == 0) _preset = '';
      return;
    }
    int swap(int id) => id == old ? person : (id == person ? old : id);
    for (final b in _blocks) {
      b.profileId = swap(b.profileId);
    }
    _presetPeople = [for (final id in _presetPeople ?? _profileIds) swap(id)];
  }

  List<CycleBlock> get _cycleBlocks =>
      [for (final b in _blocks) CycleBlock(b.profileId, b.days)];

  WizardValidationError? get _validation => validateWizard(
        blocks: _cycleBlocks,
        start: _startDate,
        today: widget.today,
        maxScheduleDate: widget.maxScheduleDate,
        handoff: _handoffAnswer,
      );

  /// The banner text of a sheet-level failure. The U-55 one is not here:
  /// it is drawn on the handoff field (see [_generate]).
  String? _validationText(Localization l, WizardValidationError? error) {
    return switch (error) {
      null || WizardValidationError.handoffUnanswered => null,
      WizardValidationError.tooFewBlocks => l[KApp.wizErrTooFewBlocks],
      WizardValidationError.blockWithoutParent =>
        l[K.wizErrPickParentPerBlock],
      WizardValidationError.blockWithoutDays => l[KApp.wizErrBlockDays],
      WizardValidationError.startInPast => l[K.wizErrStartInPast],
      WizardValidationError.startBeyondHorizon => widget.isFreeTier
          ? l[K.wizErrStartBeyondFree]
          : l[K.wizErrStartBeyondMax],
    };
  }

  Future<void> _generate() async {
    if (_generating) return;
    final l = AppL10n.of(context).l;
    final error = _validation;
    if (error == WizardValidationError.handoffUnanswered) {
      // The field sits mid-form and "Gerar" is pinned below it: a message
      // on a field scrolled out of sight is the U-38 trap, so bring it in.
      setState(() {
        _errorMessage = null;
        _handoffError = l[K.wizHandoffRequired];
      });
      final fieldContext = _handoffFieldKey.currentContext;
      if (fieldContext != null) {
        await Scrollable.ensureVisible(fieldContext,
            duration: const Duration(milliseconds: 200),
            alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
            alignment: 0.2);
      }
      return;
    }
    final validation = _validationText(l, error);
    if (validation != null) {
      setState(() => _errorMessage = validation);
      return;
    }
    setState(() {
      _generating = true;
      _errorMessage = null;
      _progress = 0;
      _indeterminate = false;
    });
    try {
      // F-39: clamp the generated range to the family's planning horizon.
      final clampResult = clampScheduleEnd(
          addMonthsClamped(_startDate, _durationMonths),
          widget.maxScheduleDate);
      final generated = generateRotation(
        start: _startDate,
        end: clampResult.end,
        blocks: _cycleBlocks,
        handoffTime: _handoffTime,
        previousParentId: _prevParent,
      );
      final rows = [
        for (final g in generated)
          CareSchedule(
            id: 0,
            scheduleDate: g.date,
            scheduledParentId: g.scheduledParentId,
            handoffTime: g.handoffTime == null
                ? null
                : '${g.handoffTime!.hour.toString().padLeft(2, '0')}:'
                    '${g.handoffTime!.minute.toString().padLeft(2, '0')}:00',
            childId: widget.childId,
          ),
      ];

      final replaceRange = _bypass && _replaceExisting
          ? wizardReplaceRange(start: _startDate, end: clampResult.end)
          : null;

      String message;
      int created;
      if (replaceRange != null) {
        // F-51: the S-09 question, asked once, with the count of planned days
        // the range holds — the same warning the bulk edit shows before it
        // rewrites a planned parent. Nothing to overwrite → nothing to ask.
        if (!_replaceConfirmed) {
          final existing = await widget.dataSource.fetchUpcoming(
              replaceRange.from,
              replaceRange.to.difference(replaceRange.from).inDays);
          // A day holding an approved swap is kept by the server, so it is
          // not a day this call will rewrite. Frozen days are kept too, but
          // the sheet has no frozen list for a range beyond the displayed
          // month — the question may over-count by those, never under.
          final count = plannedDaysInRange([
            for (final d in existing)
              // F-07: only this plan's lane is rewritten.
              if (d.childId == widget.childId &&
                  (widget.solo ||
                      d.actualParentId == null ||
                      d.actualParentId == d.scheduledParentId))
                d.scheduleDate,
          ], replaceRange);
          if (count > 0) {
            if (!mounted) return;
            setState(() {
              _generating = false;
              _replaceCount = count;
              _showReplaceConfirm = true;
            });
            return;
          }
        }
        _replaceConfirmed = false;
        setState(() => _indeterminate = true);
        final result = await widget.dataSource.replaceScheduleRange(
            replaceRange.from, replaceRange.to, rows,
            childId: widget.childId);
        created = result.inserted;
        message = wizardReplaceSummary(l, result);
      } else {
        created = await widget.dataSource.bulkInsertNewDays(rows,
            onProgress: (percent) =>
                setState(() => _progress = percent / 100));
        final kept = rows.length - created;
        message = l.format(K.wizDoneCreated, [created]);
        if (kept > 0) message += l.format(K.wizDoneKept, [kept]);
      }
      if (clampResult.clamped) {
        message += l[
            widget.isFreeTier ? K.wizDoneClampedFree : K.wizDoneClampedMax];
      }
      // T-37: the key activation moment — a family generated its base plan.
      widget.analytics?.trackEvent(AnalyticsEvents.wizardCompleted, props: {
        'created': created > 0 ? 'yes' : 'none',
        'replaced': replaceRange != null ? 'yes' : 'no',
        // U-55: whether the plan was born with a handoff time.
        'handoff': _handoff != null ? 'yes' : 'none',
      });
      setState(() {
        _generating = false;
        _completed = true;
        _successMessage = message;
      });
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      setState(() {
        _generating = false;
        _errorMessage = isSessionExpired(raw)
            ? sessionExpiredMessage(l)
            : l.format(K.wizErrGenerate,
                [translateSaveError(raw, l[K.errSaveFailed], l)]);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    // U-28 QA: the wizard was the worst offender — full screen, nothing to tap
    // to dismiss, and "Gerar"/"Cancelar" below the fold at the end of a long
    // form. The frame pins them, and `showAppSheet` keeps a strip of calendar
    // visible above.
    return AppSheetFrame(
      title: l[K.wizTitle],
      subtitle: l[K.wizSubtitle],
      error: _errorMessage,
      // F-51: while the S-09 question is on screen it owns the action row —
      // since U-38 literally, in the row's own place, where "Gerar" was
      // tapped. It used to open at the TOP of the form, out of sight of
      // anyone who had scrolled down to the options.
      confirmation: _offering
          ? AdminModeOfferConfirmation(
              action: AdminModeAction.wizardReplace,
              onActivate: () {
                widget.adminOffer?.accept(AdminModeAction.wizardReplace);
                setState(() {
                  _offering = false;
                  _bypass = true;
                  _replaceExisting = true;
                });
              },
              onCancel: () {
                widget.adminOffer?.decline(AdminModeAction.wizardReplace);
                setState(() => _offering = false);
              },
            )
          : _showReplaceConfirm
              ? _replaceConfirmation(l)
              : null,
      primaryLabel: _completed ? l[K.wizClose] : l[K.wizGenerate],
      onPrimary: _completed
          ? () => Navigator.of(context).pop(true)
          : (_generating ? null : _generate),
      secondaryLabel: _completed ? null : l[K.commonCancel],
      onSecondary: () => Navigator.of(context).pop(),
      busy: _generating,
      children: _completed ? _successView(l) : _form(l),
    );
  }

  /// F-51: the S-09 warning, the bulk sheet's own question (U-38: the shared
  /// [AppSheetConfirmation]).
  Widget _replaceConfirmation(Localization l) =>
      AppSheetConfirmation.destructive(
        message: l.format(
            _replaceCount == 1
                ? K.bulkOverwriteWarningOne
                : K.bulkOverwriteWarningMany,
            [_replaceCount]),
        yesLabel: l[K.editorYesChange],
        busy: _generating,
        onYes: () {
          setState(() {
            _showReplaceConfirm = false;
            _replaceConfirmed = true;
          });
          _generate();
        },
        noLabel: l[K.editorNoGoBack],
        onNo: () => setState(() => _showReplaceConfirm = false),
      );

  List<Widget> _successView(Localization l) => [
        Row(
          children: [
            Icon(Icons.check_circle_outline,
                size: 24, color: context.tokens.success.solid),
            const SizedBox(width: 8),
            Expanded(child: Text(_successMessage ?? '')),
          ],
        ),
      ];

  List<Widget> _form(Localization l) {
    final summary = wizardCycleSummary(
      blocks: _cycleBlocks,
      start: _startDate,
      durationMonths: _durationMonths,
    );
    // U-41: the strip is the plan's own first days — the same expansion the
    // generation runs, cut to two cycles — so what is previewed is what is
    // written. It follows every setState the form already does.
    final stripLength = cycleStripLength(summary.cycleDays);
    final stripDays = [
      // F-97: the day the plan continues from, painted first.
      if (_prevParent != null && _prevDate != null)
        GeneratedDay(_prevDate!, _prevParent!, null),
      ...generateRotation(
        start: _startDate,
        end: DateTime(
            _startDate.year, _startDate.month, _startDate.day + stripLength),
        blocks: _cycleBlocks,
        handoffTime: _handoffTime,
        previousParentId: _prevParent,
      ),
    ];
    return [
      // ── Preset shortcuts (the VALUES are pattern ids, never localized) ──
      //
      // U-28 QA: every control on this sheet was a bare `DropdownButton` — an
      // underline where the rest of the app has a bordered field with the label
      // folded into it. `DropdownButtonFormField` is the same control wearing
      // the app's own decoration, which is what the owner asked for: use the
      // integrated label wherever it is possible.
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
      DropdownButtonFormField<String>(
        key: const Key('wizPreset'),
        isExpanded: true,
        // Owner's QA of 3.1.14: the chosen model's NAME is the point of the
        // field — "Fins de semana alternados (sex–dom)" was cut to "Fins de
        // semana" by an "opcional" suffix (the "— Personalizado —" item says
        // the model is optional), and it may take two lines when closed.
        decoration: InputDecoration(labelText: l[K.wizPreset]),
        itemHeight: null,
        isDense: false,
        selectedItemBuilder: (context) => [
          Text(l[K.wizPresetCustom], maxLines: 2),
          for (final id in wizardPresetIds)
            Text(l[_presetLabel(id)],
                maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
        initialValue: _preset,
        // The menu follows [wizardPresetIds] — one order, in core.
        items: [
          DropdownMenuItem(value: '', child: Text(l[K.wizPresetCustom])),
          for (final id in wizardPresetIds)
            DropdownMenuItem(value: id, child: Text(l[_presetLabel(id)])),
        ],
        onChanged: _generating
            ? null
            : (v) {
                final before = _startDate;
                setState(() {
                  _preset = v ?? '';
                  if (_preset.isNotEmpty) _applyPreset(_preset);
                });
                // A model with another anchor moved the start: D-1 and the
                // planned days are read again for the new one.
                if (_startDate != before) unawaited(_readContext());
              },
      ),
          ],
        ),
      ),
      const SizedBox(height: Spacing.sm),

      // ── Cycle blocks ──
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
      AppFieldLabel(l[K.wizCycleBlocks]),
      // U-64 (T-103 audit): the number, the "×" and the bin sat on hand-tuned
      // top paddings (20, 20, 12) that matched neither field — rows 1 and 2
      // read misaligned. Everything is centred on the row now, and the rows
      // are spaced alike.
      for (final (index, block) in _blocks.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: Spacing.xs),
          child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: Spacing.sm),
              child: Text('${index + 1}.'),
            ),
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey('wizBlockParent${block.uid}'),
                isExpanded: true,
                decoration:
                    InputDecoration(labelText: l[K.wizBlockParentLabel]),
                initialValue: block.profileId,
                items: [
                  DropdownMenuItem(
                      value: 0, child: Text(l[K.wizBlockParent])),
                  for (final m in widget.activeMembers)
                    DropdownMenuItem(
                        value: m.id,
                        child: Text(m.fullName.split(' ').first)),
                ],
                onChanged: _generating
                    ? null
                    : (v) => setState(() => _setBlockPerson(block, v ?? 0)),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: Spacing.xs),
              child: Text('×'),
            ),
            SizedBox(
              width: 88,
              child: TextFormField(
                key: ValueKey('wizBlockDays${block.uid}'),
                initialValue: '${block.days}',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textAlign: TextAlign.center,
                enabled: !_generating,
                decoration: InputDecoration(labelText: l[K.wizDays]),
                onChanged: (v) => setState(() {
                  block.days = clampBlockDays(int.tryParse(v) ?? 1);
                  _preset = '';
                }),
              ),
            ),
            // F-28: any non-empty cycle is valid — only the last block stays.
            if (_blocks.length > 1)
              IconButton(
                tooltip: l[K.wizRemoveBlock],
                icon: const Icon(Icons.delete_outline, size: 18),
                onPressed: _generating
                    ? null
                    : () => setState(() => _blocks.removeAt(index)),
              ),
          ],
          ),
        ),
      const SizedBox(height: Spacing.xs),
      // U-28 QA: a full-width outlined action, as the web draws it. A bare
      // TextButton read as a caption under the last row rather than as the way
      // to add another one.
      OutlinedButton.icon(
        onPressed: _generating
            ? null
            : () => setState(() {
                  final ids = _profileIds;
                  _blocks.add(_MutableBlock(
                      ids.isEmpty ? 0 : ids[_blocks.length % ids.length], 1));
                  _preset = '';
                }),
        icon: const Icon(Icons.add),
        label: Text(l[K.wizAddBlock]),
      ),
          ],
        ),
      ),
      const SizedBox(height: Spacing.sm),

      // ── Start date and duration ──
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
      AppFieldLabel(l[K.wizStartDate]),
      OutlinedButton.icon(
        key: const Key('wizStartDate'),
        icon: const Icon(Icons.event_outlined),
        label: Text(l.formatDate(_startDate)),
        onPressed: _generating
            ? null
            : () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _startDate,
                  firstDate: dateOnly(widget.today),
                  lastDate: DateTime(widget.today.year + 3),
                );
                if (picked != null) {
                  setState(() {
                    _requestedStart = dateOnly(picked);
                    _continuing = false;
                    _startPhased = false;
                    _startDate = _requestedStart;
                    _startSnapped = false;
                    // F-97: an anchored cycle keeps its weekday.
                    final anchor = wizardPresetAnchor(_preset);
                    if (anchor != null) {
                      final snapped = snapToWeekday(_startDate, anchor);
                      _startSnapped = snapped != _startDate;
                      _startDate = snapped;
                    }
                  });
                  unawaited(_readContext());
                }
              },
      ),
      if (_startPhased)
        Padding(
          padding: const EdgeInsets.only(top: Spacing.xs),
          child: Text(
            l.format(KApp.wizPhasedStart, [formatHandoffDate(_startDate, l)]),
            key: const Key('wizPhasedStart'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      if (_startSnapped)
        Padding(
          padding: const EdgeInsets.only(top: Spacing.xs),
          child: Text(
            l.format(KApp.wizAnchoredStart, [formatHandoffDate(_startDate, l)]),
            key: const Key('wizAnchoredStart'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      if (_prevParent != null)
        Padding(
          padding: const EdgeInsets.only(top: Spacing.xs),
          child: Text(
            l.format(KApp.wizContinues, [_prevName]),
            key: const Key('wizContinues'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      const SizedBox(height: Spacing.md),
      DropdownButtonFormField<int>(
        key: const Key('wizDuration'),
        isExpanded: true,
        decoration: InputDecoration(labelText: l[K.wizDuration]),
        initialValue: _durationMonths,
        items: [
          for (final months in const [1, 2, 3, 6, 12])
            DropdownMenuItem(
                value: months,
                child: Text(l.format(
                    months == 1 ? K.wizMonthsOne : K.wizMonthsMany,
                    [months]))),
        ],
        onChanged: _generating
            ? null
            : (v) {
                setState(() => _durationMonths = v ?? 3);
                unawaited(_readContext());
              },
      ),
      const SizedBox(height: Spacing.md),

      // ── Handoff time (transitions only — T-27) ──
      //
      // U-37: one field, the platform's picker, instead of the hour + minute
      // dropdown pair.
      //
      // U-55: no longer optional. A time, or the explicit chip below — the
      // two exclude each other, and neither is pre-selected.
      AppTimeField(
        key: _handoffFieldKey,
        fieldKey: const Key('wizHandoff'),
        label: l[K.wizHandoffTime],
        info: l[K.wizHandoffHint],
        value: _handoff,
        enabled: !_generating,
        emptyText:
            _noFixedTime ? l[K.editorHandoffEmpty] : l[K.wizHandoffPick],
        clearLabel: l[K.editorHandoffClear],
        errorText: _handoffError,
        formatValue: (t) => l.formatTime(DateTime(2000, 1, 1, t.hour, t.minute)),
        onChanged: (t) => setState(() {
          _handoff = t;
          if (t != null) {
            _noFixedTime = false;
            _handoffError = null;
          }
        }),
      ),
      const SizedBox(height: Spacing.sm),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilterChip(
          key: const Key('wizHandoffNone'),
          label: Text(l[K.wizHandoffNone]),
          selected: _noFixedTime,
          onSelected: _generating
              ? null
              : (v) => setState(() {
                    _noFixedTime = v;
                    if (v) {
                      _handoff = null;
                      _handoffError = null;
                    }
                  }),
        ),
      ),
          ],
        ),
      ),
      const SizedBox(height: Spacing.sm),

      // ── F-51: replace the days already planned (admin mode only) ──
      //
      // The bulk sheet's own checkbox shape (label + hint), so the two places
      // that rewrite planned days look like one feature. The hint says what
      // is kept, because the server keeps it whatever the box says.
      // F-67 Part B: an admin with the mode off sees it too — ticking it asks.
      // F-97: nothing planned in the range → nothing to replace, no box.
      if ((_bypass || widget.adminOffer != null) && _plannedInRange != 0) ...[
        AppCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                key: const Key('wizReplaceExisting'),
                // U-32: the label is a sibling text, so the box names itself.
                semanticLabel: l[K.wizReplaceExisting],
                value: _replaceExisting,
                onChanged: _generating
                    ? null
                    : (v) => v == true && !_bypass
                        ? setState(() {
                            _errorMessage = null;
                            _offering = true;
                          })
                        : setState(() => _replaceExisting = v ?? false),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(l[K.wizReplaceExisting]),
                    ),
                    const SizedBox(height: Spacing.xs),
                    Text(
                        l[widget.solo
                            ? KApp.soloWizReplaceHint
                            : K.wizReplaceHint],
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.sm),
      ],

      // ── Preview ──
      //
      // U-28 QA: the cycle summary is the sheet's answer to "what will this
      // actually do", and it was a loose grey sentence at the end of the form.
      //
      // U-41: the strip first — the calendar about to be born, in the grid's
      // own language — and the arithmetic sentence under it.
      AppCard(
        title: l[K.wizCyclePreview],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stripDays.isNotEmpty) ...[
              CycleStrip(days: stripDays, views: _views),
              const SizedBox(height: Spacing.sm),
            ],
            Text(
              l.format(K.wizCycleSummary,
                  [summary.cycleDays, summary.repetitions, summary.totalDays]),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),

      if (_generating) ...[
        const SizedBox(height: Spacing.sm),
        LinearProgressIndicator(value: _indeterminate ? null : _progress),
      ],
    ];
  }
}
