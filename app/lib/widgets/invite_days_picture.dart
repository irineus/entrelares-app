import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'app_l10n.dart';
import 'cycle_strip.dart';

/// U-70 — the picture of the next days a founder may send with the
/// invitation message: the same strips the U-69 page paints for the invitee
/// ([InvitePreviewRules.strips], the same window), with a legend of FIRST
/// names and colours and a one-line footer. Nothing else leaves — no note, no
/// aviso, no relato, no surname (the U-69 field set).
///
/// It is drawn once, as the sheet's thumbnail, and the sheet captures that
/// very render to PNG — so what the founder sees is exactly what is sent. It
/// always paints in the LIGHT theme: a picture lands in someone else's chat,
/// whose background we do not know, and a white card reads on both.
class InviteDaysPicture extends StatelessWidget {
  /// One strip per lane of the current mode (F-07), as the U-69 page.
  final List<PreviewStrip> strips;

  /// The family's assignable members — colour, initial and legend name.
  final List<MemberView> views;

  /// The children's names, joined — the title says whose days these are.
  final String? childNames;

  const InviteDaysPicture({
    super.key,
    required this.strips,
    required this.views,
    required this.childNames,
  });

  static Key stripKey(int index) => ValueKey('invite-days-strip-$index');
  static const Key legendKey = ValueKey('invite-days-legend');

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final tokens = context.tokens;
    final text = Theme.of(context).textTheme;
    final children = childNames;

    // Who appears in the window, in the strips' own order; a day nobody
    // planned gets its own legend entry ("?"), never a guessed carer.
    final carers = <int>[];
    var anyUnplanned = false;
    for (final s in strips) {
      for (final c in s.carers) {
        if (c == null) {
          anyUnplanned = true;
        } else if (!carers.contains(c)) {
          carers.add(c);
        }
      }
    }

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
        child: Text(
          id < 0 ? '?' : displayInitials(id, views),
          style: text.labelSmall?.copyWith(
              fontWeight: FontWeight.bold, height: 1, color: slot.tone.onSolid),
        ),
      );
    }

    String nameOf(int id) =>
        views.where((v) => v.id == id).firstOrNull?.fullName ?? '';

    return Container(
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
            children == null
                ? l[KApp.inviteHelpImageTitleNoChild]
                : l.format(KApp.inviteHelpImageTitle, [children]),
            style: text.titleSmall?.copyWith(color: tokens.text),
          ),
          // The window as dates, in the reader's format: a picture lands in a
          // chat days later, and weekday letters alone do not say which week.
          if (strips.isNotEmpty)
            Text(
              l.format(KApp.inviteHelpImageRange, [
                l.formatDateShort(strips.first.start),
                l.formatDateShort(strips.first.start
                    .add(Duration(days: strips.first.carers.length - 1))),
              ]),
              style: text.bodySmall?.copyWith(color: tokens.textMuted),
            ),
          for (final (i, s) in strips.indexed) ...[
            const SizedBox(height: Spacing.sm),
            if (strips.length > 1 && s.childName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.xs),
                child: Text(
                    l.format(KApp.invitePreviewStripChild, [s.childName!]),
                    style: text.labelLarge?.copyWith(color: tokens.text)),
              ),
            CycleStrip(
              key: stripKey(i),
              views: views,
              days: [
                for (final (offset, carer) in s.carers.indexed)
                  GeneratedDay(
                      s.start.add(Duration(days: offset)), carer ?? -1, null),
              ],
            ),
          ],
          const SizedBox(height: Spacing.sm),
          // The strip's own semantics already reads the runs by name; the
          // legend repeats them for the eye and stays out of the tree.
          ExcludeSemantics(
            child: Wrap(
              key: legendKey,
              spacing: Spacing.md,
              runSpacing: Spacing.xs,
              children: [
                for (final id in carers)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    swatch(id),
                    const SizedBox(width: Spacing.xs),
                    Text(nameOf(id),
                        style: text.bodySmall?.copyWith(color: tokens.text)),
                  ]),
                if (anyUnplanned)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    swatch(-1),
                    const SizedBox(width: Spacing.xs),
                    Text(l[KApp.inviteHelpImageUnplanned],
                        style: text.bodySmall?.copyWith(color: tokens.text)),
                  ]),
              ],
            ),
          ),
          const SizedBox(height: Spacing.sm),
          Text(l[KApp.inviteHelpImageFooter],
              style: text.labelSmall?.copyWith(color: tokens.textMuted)),
        ],
      ),
    );
  }
}
