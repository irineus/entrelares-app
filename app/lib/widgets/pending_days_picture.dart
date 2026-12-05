import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/slot_pattern.dart';
import '../theme/tokens.dart';
import 'app_l10n.dart';
import 'slot_pill.dart';

/// F-117 — the picture of the weeks a summary is about, AS THEY WOULD BE if
/// the person approved the requests in it: the weeks that hold a pending day,
/// Sunday-first like the month (U-41), each day in the colour of whoever
/// would have it (F-115's mirror, applied to THIS summary's requests only —
/// owner, 05/12/2026), a swap wearing U-72's dashed border and ⇄, a pending
/// day F-12's hourglass. One strip per child in a per-child family (F-07).
///
/// Like U-70's picture it is drawn once, as the sheet's thumbnail, and the
/// sheet captures that very render to PNG — so what is seen is what is sent.
/// It always paints in the LIGHT theme: it lands in someone else's chat.
/// Nothing but first names, colours and dates leaves (the U-69 field set).
///
/// It only paints: the cells are [PendingSummaryRules.pictureLanes].
class PendingDaysPicture extends StatelessWidget {
  final List<PictureLane> lanes;

  /// The family's assignable members, by FIRST name — colour and initial.
  final List<MemberView> views;

  /// Pending days beyond the last week drawn ([PendingSummaryRules]'s cap).
  final int moreDays;

  /// How many requests the picture is about — the title's number.
  final int requestCount;

  /// What a screen reader hears for the whole picture: the days, in words.
  final String semanticsLabel;

  const PendingDaysPicture({
    super.key,
    required this.lanes,
    required this.views,
    required this.moreDays,
    required this.requestCount,
    required this.semanticsLabel,
  });

  static Key cellKey(int lane, int week, int day) =>
      ValueKey('pending-days-cell-$lane-$week-$day');
  static const Key legendKey = ValueKey('pending-days-legend');

  /// The cell's side: seven of them and six gaps fit a 360 dp sheet, with
  /// the day number at the U-48 floor (11) and the initial under it.
  static const double _cell = 36;
  static const double _gap = 4;

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;

    final carers = <int>[];
    var anySwap = false, anyPending = false, anyUnplanned = false;
    for (final lane in lanes) {
      for (final week in lane.weeks) {
        for (final c in week) {
          final id = c.carerId;
          if (id == null) {
            anyUnplanned = true;
          } else if (!carers.contains(id)) {
            carers.add(id);
          }
          anySwap |= c.swapped;
          anyPending |= c.pending;
        }
      }
    }
    final weeks = lanes.isEmpty ? const <List<PictureCell>>[] : lanes.first.weeks;
    final first = weeks.isEmpty ? null : weeks.first.first.date;
    final last = weeks.isEmpty ? null : weeks.last.last.date;

    String nameOf(int id) =>
        views.where((v) => v.id == id).firstOrNull?.fullName ?? '';

    Widget swatch(int id) {
      final slot = tokens.slot(profileSlotIndex(id, views));
      return Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: slot.tone.solid,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        child: Text(displayInitials(id, views),
            style: text.labelSmall?.copyWith(
                fontWeight: FontWeight.bold,
                height: 1,
                color: slot.tone.onSolid)),
      );
    }

    final header = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 7; i++) ...[
          if (i > 0) const SizedBox(width: _gap),
          SizedBox(
            width: _cell,
            child: Text(
              // Sunday first, like the month (U-41): DateTime weekday 7, 1…6.
              l.weekdayAbbrev(i == 0 ? 7 : i),
              textAlign: TextAlign.center,
              style: text.labelSmall?.copyWith(color: tokens.textMuted),
            ),
          ),
        ],
      ],
    );

    return Semantics(
      label: semanticsLabel,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(Spacing.md),
        decoration: BoxDecoration(
          color: tokens.surface,
          border: Border.all(color: tokens.outline),
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l[requestCount == 1
                  ? KApp.pendingSummaryImageTitleOne
                  : KApp.pendingSummaryImageTitle],
              style: text.titleSmall?.copyWith(color: tokens.text),
            ),
            if (first != null && last != null)
              Text(
                l.format(KApp.inviteHelpImageRange,
                    [l.formatDateShort(first), l.formatDateShort(last)]),
                style: text.bodySmall?.copyWith(color: tokens.textMuted),
              ),
            const SizedBox(height: Spacing.sm),
            for (final (li, lane) in lanes.indexed) ...[
              if (lanes.length > 1 && lane.childName != null)
                Padding(
                  padding: const EdgeInsets.only(
                      top: Spacing.xs, bottom: Spacing.xs),
                  child: Text(
                      l.format(KApp.invitePreviewStripChild, [lane.childName!]),
                      style: text.labelLarge?.copyWith(color: tokens.text)),
                ),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    header,
                    for (final (wi, week) in lane.weeks.indexed) ...[
                      // Weeks that do not follow each other (the pending days
                      // can be months apart) are kept apart by a gap mark.
                      if (wi > 0 &&
                          !PendingSummaryRules.consecutiveWeeks(
                              lane.weeks[wi - 1].first.date,
                              week.first.date))
                        Padding(
                          padding:
                              const EdgeInsets.symmetric(vertical: Spacing.xs),
                          child: Text('· · ·',
                              style: text.labelSmall
                                  ?.copyWith(color: tokens.textMuted)),
                        ),
                      const SizedBox(height: _gap),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final (di, cell) in week.indexed) ...[
                            if (di > 0) const SizedBox(width: _gap),
                            _Cell(
                              key: cellKey(li, wi, di),
                              cell: cell,
                              views: views,
                              size: _cell,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: Spacing.sm),
            Wrap(
              key: legendKey,
              spacing: Spacing.md,
              runSpacing: Spacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final id in carers)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    swatch(id),
                    const SizedBox(width: Spacing.xs),
                    Text(nameOf(id),
                        style: text.bodySmall?.copyWith(color: tokens.text)),
                  ]),
                if (anySwap)
                  SlotPill(
                      slot: tokens.swapKey,
                      label: l[K.calSwapped],
                      dashed: true,
                      icon: Icons.swap_horiz),
                if (anyPending)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.hourglass_top, size: 16, color: tokens.textMuted),
                    const SizedBox(width: Spacing.xs),
                    Text(l[KApp.pendingSummaryImagePending],
                        style: text.bodySmall?.copyWith(color: tokens.text)),
                  ]),
                if (anyUnplanned)
                  Text('— ${l[KApp.inviteHelpImageUnplanned]}',
                      style: text.bodySmall?.copyWith(color: tokens.text)),
              ],
            ),
            if (moreDays > 0) ...[
              const SizedBox(height: Spacing.xs),
              Text(
                moreDays == 1
                    ? l[KApp.pendingSummaryImageMoreOne]
                    : l.format(KApp.pendingSummaryImageMoreMany, [moreDays]),
                style: text.bodySmall?.copyWith(color: tokens.text),
              ),
            ],
            const SizedBox(height: Spacing.sm),
            Text(l[KApp.inviteHelpImageFooter],
                style: text.labelSmall?.copyWith(color: tokens.textMuted)),
          ],
        ),
      ),
    );
  }
}

/// One day: the day number, the carer's initial on the carer's light tone,
/// U-72's dashed border and ⇄ on a swap, F-12's hourglass on a pending day.
/// A day nobody planned is an outlined cell with its number only.
class _Cell extends StatelessWidget {
  final PictureCell cell;
  final List<MemberView> views;
  final double size;

  const _Cell({
    super.key,
    required this.cell,
    required this.views,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final id = cell.carerId;
    final slot = id == null ? null : tokens.slot(profileSlotIndex(id, views));
    final ink = slot == null ? tokens.textMuted : AppTokens.swapInk(slot.tone);
    // A mark, not text: fixed sizes, never scaled with the reader's font —
    // the cell must stay a square inside a picture that is sent as is.
    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: slot?.tone.container,
                  borderRadius: BorderRadius.circular(Radii.sm),
                  border: cell.swapped
                      ? null
                      : Border.all(color: slot?.tone.border ?? tokens.outline),
                ),
              ),
            ),
            if (cell.swapped)
              Positioned.fill(
                child: CustomPaint(
                  painter: DashedBorderPainter(
                      color: ink, radius: Radii.sm, strokeWidth: 2),
                ),
              ),
            PositionedDirectional(
              start: 4,
              top: 2,
              child: Text('${cell.date.day}',
                  style: TextStyle(fontSize: 11, height: 1, color: ink)),
            ),
            if (id != null)
              Align(
                alignment: const Alignment(0, 0.6),
                child: Text(displayInitials(id, views),
                    style: TextStyle(
                        fontSize: 13,
                        height: 1,
                        fontWeight: FontWeight.bold,
                        color: slot!.tone.onContainer)),
              ),
            if (cell.swapped)
              PositionedDirectional(
                end: 2,
                top: 1,
                child: Icon(Icons.swap_horiz, size: 11, color: ink),
              ),
            if (cell.pending)
              PositionedDirectional(
                end: 1,
                bottom: 1,
                child:
                    Icon(Icons.hourglass_top, size: 11, color: tokens.textMuted),
              ),
          ],
        ),
      ),
    );
  }
}
