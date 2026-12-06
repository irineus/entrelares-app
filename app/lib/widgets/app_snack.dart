import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// The web's three toast types (`ToastService`), same visual language.
enum AppSnackType { success, error, info }

/// The Flutter face of the web's toast: one at a time (a new call replaces the
/// current one, as `ToastService.Show` overwrites), duration scaling with the
/// reading load ([snackDismissDelayMs]), and tappable to dismiss — a user who
/// already read a long summary doesn't have to wait it out.
///
/// [message] must come from the catalog (`l[K.x]`), never a literal — the
/// `no_literal_snack_test` gate scans call sites, as the web's
/// `NoToast_CarriesALiteralString` does.
///
/// F-115: an optional [actionLabel] (catalog text too) with [onAction] — the
/// preview's "Sair da prévia" from the hint a tap on a plain day gets. An
/// action does not keep the snack on screen (U-73): it leaves on the timer.
void showAppSnack(BuildContext context, String message,
    {AppSnackType type = AppSnackType.success,
    String? actionLabel,
    VoidCallback? onAction}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();

  // The web palette (MainLayout.razor.css .toast-*), now as U-27 tones — same
  // light values, and a dark set that exists because the tokens carry one.
  final t = context.tokens;
  final (tone, icon) = switch (type) {
    AppSnackType.success => (t.success, Icons.check_circle_outline),
    AppSnackType.error => (t.danger, Icons.error_outline),
    AppSnackType.info => (t.info, Icons.info_outline),
  };

  messenger.showSnackBar(SnackBar(
    duration: Duration(milliseconds: snackDismissDelayMs(message.length)),
    // U-73, second round (06/12/2026): a SnackBar with an action PERSISTS
    // by default (`persist ?? action != null`) — the preview's hint sat over
    // the month until tapped, and into every screenshot. Every snack here
    // leaves on its own timer, action or not.
    persist: false,
    behavior: SnackBarBehavior.floating,
    backgroundColor: tone.container,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.md),
      side: BorderSide(color: tone.border),
    ),
    action: actionLabel == null || onAction == null
        ? null
        : SnackBarAction(
            label: actionLabel,
            textColor: tone.onContainer,
            onPressed: onAction,
          ),
    content: GestureDetector(
      onTap: messenger.hideCurrentSnackBar,
      // QA (July 2026, inherited): the message never truncates — it wraps,
      // and the timer scales instead.
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: tone.onContainer),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                  color: tone.onContainer,
                  fontSize: TypeScale.bodySmall,
                  fontWeight: FontWeight.w500,
                  height: 1.45),
            ),
          ),
        ],
      ),
    ),
  ));
}
