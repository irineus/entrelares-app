import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'app_l10n.dart';
import 'swap_badged.dart';
import 'ui/ui.dart';

/// Today at a Glance — port of `TodayCard.razor`. A dumb presentational
/// widget: every rule arrives computed ([TodayGlance] and the pure helpers in
/// core); the card only renders. The bottom half is a 3-way branch in the
/// web's precedence order: invite nudge (F-31) > today's responsible >
/// no-responsible hint.
///
/// U-28 rebuilt the look, not the rules. Three things were wrong:
///
/// * **Colour had been demoted to a 4 px stripe.** The web tints the whole
///   responsible band, which is what makes "who has the child today" readable
///   from across the room; the port left the band neutral with a hairline of
///   colour on its left edge. The band is filled again — `tone.container` with
///   `tone.onContainer` text, so it stays a token decision and stays legible in
///   both themes.
/// * **The role and the handoff time were gone.** "Fernanda Daroit" says less
///   than "Fernanda Daroit · Mãe · 19:00", and the web showed all three.
/// * **The greeting used the full legal name** and wrapped onto three lines on
///   a phone. It greets by FIRST name now; the full name is one tap away in the
///   account menu, and a greeting that wraps is not a greeting.
class TodayCard extends StatelessWidget {
  final TodayGlance glance;
  final String userFullName;

  /// The responsible's role as this reader's language spells it ("Mãe"), or
  /// null when the family has not set one. Resolved by the screen, which is
  /// where the roles are loaded.
  final String? responsibleRole;
  final DateTime today;
  final DateTime? nextHandoffDate;
  final bool viewingCurrentMonth;
  final bool showInviteNudge;

  /// U-61: the family has no plan at all and the founder's first run is on —
  /// the card offers the wizard where the F-31 invite nudge would stand
  /// (`showPlanNudge`, core). Plan first, then invite: the founder's order.
  final bool showPlanNudge;
  final VoidCallback onGoToToday;
  final VoidCallback onInvite;
  final VoidCallback? onPlan;

  /// F-52: the aviso strip — the open notice, or the way to send one. It sits
  /// INSIDE the card because an aviso is about today, and today is what this
  /// card is; a banner floating under it would read as a page-level message.
  ///
  /// It is drawn only while [viewingCurrentMonth] is true, and that is not a
  /// detail: the card carries an `onTap` on every OTHER month, and U-47 forbids
  /// a button inside a tappable tile — one mis-tap would scroll the calendar
  /// instead of opening the sheet. On the current month the card's own tap is
  /// already null, so the strip is the only target in it.
  final Widget? noticeStrip;

  /// U-60: the swap requests waiting for the reader's answer — same place and
  /// same rule as [noticeStrip] (drawn only on the current month, where the
  /// card itself has no tap).
  final Widget? requestStrip;

  /// Owner's QA of 3.1.10: "Avisar", as an icon in the header — null when
  /// the reader may not send an aviso today. It was a line of its own under
  /// the responsible row, and the calendar paid for it on every opening.
  /// Drawn only on the current month, for [noticeStrip]'s reason.
  final VoidCallback? onSendNotice;
  final Key? sendNoticeKey;

  /// F-07 (PR 4b): in a per-child plan's *Todas*, when the children are with
  /// different carers today — "Lia com Ana; Theo com Bruno" in place of the
  /// one responsible name.
  final String? laneSummary;

  const TodayCard({
    super.key,
    required this.glance,
    required this.userFullName,
    this.responsibleRole,
    this.laneSummary,
    required this.today,
    required this.nextHandoffDate,
    required this.viewingCurrentMonth,
    required this.showInviteNudge,
    this.showPlanNudge = false,
    required this.onGoToToday,
    required this.onInvite,
    this.onPlan,
    this.noticeStrip,
    this.requestStrip,
    this.onSendNotice,
    this.sendNoticeKey,
  });

  /// A heading starts with a capital; the date formatters lowercase because
  /// their output usually sits inside a sentence.
  String _capitalize(String text) =>
      text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

  /// The greeting's name. The web prints the full legal name; on a phone that
  /// is three lines of card spent on something the reader already knows.
  /// U-48: the most of the greeting line the date may claim. 0.7 holds
  /// "Quarta-feira, 19 de agosto" whole at 1.3× on a 360 dp phone and still
  /// leaves "Olá, Ana" its room; past that the date shrinks to its floor and
  /// then ellipsizes, never the reader's font setting.
  static const double _dateShare = 0.7;

  bool get _sendsNotice => viewingCurrentMonth && onSendNotice != null;

  String get _firstName {
    final parts = userFullName.trim().split(' ');
    return parts.isEmpty ? userFullName : parts.first;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final responsible = context.tokens.slot(glance.responsibleSlot);

    final user = context.tokens.slot(glance.userSlot);
    // U-28 QA: the card carries TWO identities, as the web's does. The top band
    // is the reader's own colour ("this is you asking") and the band under it is
    // whoever has the child today. The first version tinted only the second, so
    // the card said who is responsible but never said who is looking — and on a
    // day the reader IS responsible, the two bands agreeing is itself the
    // answer. Between them runs a short gradient: a hard seam between two
    // saturated tints reads as two stacked cards, not as one.
    final bandsDiffer = glance.hasSchedule &&
        !showInviteNudge &&
        glance.userSlot != glance.responsibleSlot;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // Web: the card is clickable only when NOT viewing the current month.
        onTap: viewingCurrentMonth ? null : onGoToToday,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: user.tone.container,
              padding: EdgeInsets.fromLTRB(12, _sendsNotice ? 0 : 4,
                  _sendsNotice ? 0 : 12, _sendsNotice ? 0 : 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // U-28 QA: one line, greeting left and date right. The web
                  // puts them on one line too but lets the name wrap; the first
                  // name plus an ellipsis keeps the promise the layout makes.
                  // `spaceBetween` is what actually pushes the date right, and
                  // the third attempt at it. A `Flexible` greeting takes LESS
                  // than the space the flex algorithm allots it, and a Row
                  // hands that leftover to the END of the line — so the date's
                  // box started right after the name no matter what alignment
                  // lived inside it. With the leftover placed BETWEEN the two,
                  // the greeting keeps the left edge and the date the right.
                  //
                  // U-48: the date gets FIRST claim on the line — up to
                  // [_dateShare] of it, its natural width within that — and
                  // the greeting takes what is left. Two equal `Flexible`s
                  // gave each half, so at 1.3× the date shrank to 0.75× while
                  // half the line sat empty beside a four-letter name.
                  LayoutBuilder(
                    builder: (context, box) => Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            l.format(K.cardGreeting, [_firstName]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(color: user.tone.onContainer),
                          ),
                        ),
                        // U-28 QA: the date must arrive WHOLE — "quinta-feira,
                        // 20 de ag…" is worse than no date at all. It is not
                        // rigid either, or a long month name would overflow
                        // the row on a narrow phone: the shrink gives up a
                        // couple of percent of type size instead of the last
                        // five letters. U-48: a couple of percent is now a
                        // FLOOR of 15 % ([AppShrinkToFit]); at a scale where
                        // even that does not hold, the ellipsis returns rather
                        // than the reader's font setting being undone.
                        //
                        // The alignment is not decoration. A shrinking box
                        // reports the size its CHILD needs, so an alignment
                        // inside it would have nothing to align against; the
                        // box takes its whole share and puts the date at the
                        // end of it, which is what "right-aligned" means.
                        // Owner's QA of 3.1.10: the date and the aviso icon
                        // are ONE group at the right edge — three children
                        // under `spaceBetween` put the date in the middle.
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                  maxWidth: box.maxWidth * _dateShare),
                              child: Padding(
                                padding: const EdgeInsets.only(left: Spacing.sm),
                                child: AppShrinkToFit(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    _capitalize(l.formatTodayHeading(today)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: user.tone.onContainer),
                                  ),
                                ),
                              ),
                            ),
                            if (_sendsNotice)
                              IconButton(
                                key: sendNoticeKey,
                                onPressed: onSendNotice,
                                tooltip: l[KApp.noticeQuickAction],
                                color: user.tone.onContainer,
                                icon: const Icon(Icons.campaign_outlined,
                                    size: 20),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  // U-28 QA: "Voltar para hoje" used to sit here as a line of
                  // link text and read as an orphan sentence inside a coloured
                  // band. It is a chip in the month bar now, beside the month
                  // it takes you away from. The card itself stays tappable.
                ],
              ),
            ),
            // The transition zone. Only drawn when the two bands are actually
            // different colours — between two identical tints it would be a
            // gradient from a colour to itself, i.e. eight wasted pixels.
            if (bandsDiffer)
              Container(
                height: 8,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [user.tone.container, responsible.tone.container],
                  ),
                ),
              ),
            if (showPlanNudge)
              Container(
                color: user.tone.container,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: _planNudge(context, l),
              )
            else if (showInviteNudge || !glance.hasSchedule)
              Container(
                color: user.tone.container,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: showInviteNudge
                    ? _inviteNudge(context, l)
                    : _noResponsibleRow(context, l),
              )
            else
              // The one place in the app where a reader answers "who has the
              // child today" without reading a word.
              Container(
                color: responsible.tone.container,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                child: _responsibleRow(context, l, responsible),
              ),
            if (viewingCurrentMonth && noticeStrip != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: noticeStrip,
              ),
            if (viewingCurrentMonth && requestStrip != null)
              Padding(
                padding: EdgeInsets.fromLTRB(
                    12, noticeStrip == null ? 8 : 0, 12, 8),
                child: requestStrip,
              ),
          ],
        ),
      ),
    );
  }

  /// U-61 — "Nenhum dia planejado ainda · Planejar": the wizard is the way
  /// out of an empty calendar, and this card is the first thing the founder
  /// reads. The key is the test's and the tour's handle.
  Widget _planNudge(BuildContext context, Localization l) => Row(
        key: planNudgeKey,
        children: [
          Icon(Icons.auto_awesome_outlined,
              size: 24, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l[KApp.cardPlanTitle],
                    style: Theme.of(context).textTheme.titleSmall),
                Text(l[KApp.cardPlanHint],
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
              onPressed: onPlan, child: Text(l[KApp.cardPlanAction])),
        ],
      );

  /// The responsible's avatar radius.
  static const double _avatarRadius = 18;

  /// The swap mark on the responsible's avatar, for tests.
  static const swappedKey = ValueKey('today-swapped');

  /// The role pill, today's handoff time under the avatar, and the handoff
  /// box's two values, for the layout tests.
  static const roleKey = ValueKey('today-role');
  static const timeKey = ValueKey('today-time');
  static const handoffDateKey = ValueKey('today-handoff-date');
  static const handoffCountdownKey = ValueKey('today-handoff-countdown');

  /// The plan nudge's row, for tests.
  static const planNudgeKey = Key('today-plan-nudge');

  Widget _inviteNudge(BuildContext context, Localization l) => Row(
        children: [
          Icon(Icons.person_add_alt_1_outlined,
              size: 24, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l[K.cardInviteTitle],
                    style: Theme.of(context).textTheme.titleSmall),
                Text(l[K.cardInviteHint],
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
              onPressed: onInvite, child: Text(l[K.cardInviteAction])),
        ],
      );

  Widget _responsibleRow(
      BuildContext context, Localization l, SlotColors responsible) {
    final textTheme = Theme.of(context).textTheme;
    final on = responsible.tone.onContainer;
    final role = responsibleRole;
    final time = glance.handoffTime == null
        ? null
        : l.formatTimeString(glance.handoffTime!);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Owner's QA, 18/12/2026: the avatar column is a day cell in small —
        // the swap mark (⇄) on the avatar's corner and today's handoff time
        // under it, exactly where the calendar grid right below draws both,
        // and the legend under this card explains the mark. They used to be
        // two pills beside the role, and on a phone the three pills wrapped
        // the band to four lines while the avatar and the handoff box
        // floated beside a tall column. Now the role line has the whole
        // column, so the common roles ("Madrasta", "Grandmother") arrive
        // whole in both languages.
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // U-32: the letter is decoration; the name follows it. The swap
            // mark is not: it carries the "Trocado" the pill used to say.
            Semantics(
              container: true,
              label: glance.isSwapped ? l[K.cardSwappedBadge] : null,
              child: ExcludeSemantics(
                child: SwapBadged(
                  swapped: glance.isSwapped,
                  avatarRadius: _avatarRadius,
                  colors: context.tokens.swapBadge(responsible.tone),
                  badgeKey: swappedKey,
                  child: CircleAvatar(
                    radius: _avatarRadius,
                    backgroundColor: responsible.tone.solid,
                    child: Text(glance.avatarLetter,
                        style: TextStyle(color: responsible.tone.onSolid)),
                  ),
                ),
              ),
            ),
            if (time != null)
              Padding(
                padding: const EdgeInsets.only(top: Spacing.xs / 2),
                child: Text(time,
                    key: timeKey,
                    maxLines: 1,
                    style: textTheme.labelSmall?.copyWith(
                        color: on, fontWeight: FontWeight.w600)),
              ),
          ],
        ),
        const SizedBox(width: Spacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l[K.cardResponsibleToday],
                  style: textTheme.labelSmall?.copyWith(color: on)),
              // U-28 QA: one line at `titleSmall`. At `titleMedium` over two
              // lines this single field was costing the grid a whole week.
              Text(
                  laneSummary ??
                      glance.responsibleName ??
                      l[K.homeNotDefined],
                  key: laneSummary == null
                      ? null
                      : const ValueKey('today-lane-summary'),
                  style: textTheme.titleSmall?.copyWith(color: on),
                  maxLines: laneSummary == null ? 1 : 2,
                  overflow: TextOverflow.ellipsis),
              // The role is the family's own label, of any length ("Pai",
              // "Avó materna", something they typed): it has the line to
              // itself and ellipsizes past it, never wrapping the band.
              if (role != null)
                Padding(
                  padding: const EdgeInsets.only(top: Spacing.xs / 2),
                  child: Row(
                    children: [
                      Flexible(
                          child: _pill(context, role, responsible, key: roleKey)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (nextHandoffDate != null) _handoffBlock(context, l),
      ],
    );
  }

  /// A pill ON the tinted band. It cannot be [AppBadge]: that one paints the
  /// tone's own container, which here would be the same colour as the band it
  /// sits on. This one uses the solid at low opacity, so it reads as raised out
  /// of the band rather than as a hole in it.
  Widget _pill(BuildContext context, String text, SlotColors slot,
          {Key? key}) =>
      Container(
        key: key,
        padding: const EdgeInsets.symmetric(
            horizontal: Spacing.sm, vertical: Spacing.xs / 2),
        decoration: BoxDecoration(
          color: slot.tone.solid.withValues(alpha: 0.14),
          border: Border.all(color: slot.tone.border),
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Text(text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: slot.tone.onContainer)),
      );

  Widget _noResponsibleRow(BuildContext context, Localization l) => Row(
        children: [
          Icon(Icons.event_busy_outlined,
              size: 24, color: context.tokens.textMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l[K.cardNoResponsibleTitle],
                    style: Theme.of(context).textTheme.titleSmall),
                Text(l[K.cardNoResponsibleHint],
                    style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          // Parity: the web repeats the handoff block in this branch too (in
          // practice Home nulls the date on no-schedule days — kept identical).
          if (nextHandoffDate != null) _handoffBlock(context, l),
        ],
      );

  Widget _handoffBlock(BuildContext context, Localization l) {
    final date = nextHandoffDate!;
    final urgencyColor = switch (handoffUrgency(date, today)) {
      HandoffUrgency.urgent => Theme.of(context).colorScheme.error,
      HandoffUrgency.soon => context.tokens.warning.onContainer,
      HandoffUrgency.near => context.tokens.warning.solid,
      HandoffUrgency.none => Theme.of(context).hintColor,
    };
    // U-28 QA: its own box, as the web has it. Loose on the tinted band the
    // three lines read as a continuation of the responsible's name; framed,
    // they read as what they are — a different fact, about a different day.
    // U-28 QA: the box belongs to the responsible's card, so it wears the
    // responsible's colour — one shade STRONGER than the band, the way the web
    // draws it. White made it read as a hole punched in the card.
    final slot = context.tokens.slot(glance.responsibleSlot);
    return Container(
      margin: const EdgeInsets.only(left: Spacing.sm),
      padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm, vertical: Spacing.xs),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
            slot.tone.solid.withValues(alpha: 0.18), slot.tone.container),
        border: Border.all(color: slot.tone.border),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l[K.cardNextHandoff],
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: slot.tone.onContainer)),
          // Owner's QA, 18/12/2026: the date and the countdown are stacked
          // again. U-62 put them on one line to save the band a line, but
          // the band is three lines tall on the LEFT anyway (label, name,
          // pills), and the wide one-line box was what squeezed that column
          // until each pill wrapped onto a line of its own. Three lines here
          // match the three there, and the box gives the width back.
          Text(formatHandoffDate(date, l),
              key: handoffDateKey,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: slot.tone.onContainer, fontWeight: FontWeight.w600)),
          Text(daysUntilLabel(date, today, l),
              key: handoffCountdownKey,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: urgencyColor, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
