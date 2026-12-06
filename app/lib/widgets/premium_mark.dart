import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'app_l10n.dart';

/// F-119 — the Premium mark on a door a free family can SEE but not use: the
/// F-114 conveniences (the preview, the summary, "Aprovar os N pedidos").
/// The sparkle is the one every Premium CTA already carries (`auto_awesome`,
/// accent tone), so the door and the plan page it opens speak one language.

/// An app-bar icon with the mark in the corner — in place of any count
/// (owner, 06/12/2026: one badge per 48 dp icon). The button's tooltip says
/// the rest, so the mark itself is not read out.
class PremiumBadge extends StatelessWidget {
  final Widget child;

  const PremiumBadge({super.key, required this.child});

  static const Key markKey = Key('premium-badge-mark');

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Badge(
      backgroundColor: t.accent.solid,
      padding: const EdgeInsets.all(2),
      label: Icon(Icons.auto_awesome,
          key: markKey, size: 10, color: t.accent.onSolid),
      child: child,
    );
  }
}

/// The leading icon of a button door: the sparkle in place of the door's own
/// icon, named for a screen reader ("Recurso Premium" before the label).
class PremiumLeadingIcon extends StatelessWidget {
  const PremiumLeadingIcon({super.key});

  static const Key iconKey = Key('premium-leading-icon');

  @override
  Widget build(BuildContext context) => Icon(
        Icons.auto_awesome,
        key: iconKey,
        color: context.tokens.accent.solid,
        semanticLabel: AppL10n.of(context).l[KApp.swapToolsPremiumMark],
      );
}
