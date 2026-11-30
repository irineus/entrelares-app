import 'package:entrelares_core/entrelares_core.dart';
import 'package:material_ui/material_ui.dart';

import 'app_l10n.dart';
import 'ui/ui.dart';

/// F-112 — "Ajudar a entender o convite": ready-made messages the founder can
/// send to the invited person, each with "Enviar pelo WhatsApp" and "Copiar".
///
/// Opened by the gentle nudge (kinds `not_opened` / `opened`) and by the
/// invitation card's ⋮. Every message is always offered; the [focus] only
/// decides which section comes first ("Como entrar" once the link was
/// opened). The sheet never says whether the link was opened — the owner
/// kept that off the card (30/11/2026).
///
/// It only presents: the order, the texts and the WhatsApp link are
/// [InviteHelpRules] (core), and the two actions are callbacks so the page
/// owns launching, the clipboard and the analytics.
class InviteHelpSheet extends StatelessWidget {
  /// The invitation's link, appended to every message on its own line.
  final String link;
  final InviteHelpFocus focus;

  /// "Enviar pelo WhatsApp": the full message (sentence + link).
  final void Function(InviteHelpMessage message, String text) onWhatsApp;

  /// "Copiar": the full message (sentence + link).
  final void Function(InviteHelpMessage message, String text) onCopy;

  const InviteHelpSheet({
    super.key,
    required this.link,
    required this.focus,
    required this.onWhatsApp,
    required this.onCopy,
  });

  static Key messageKey(String id) => ValueKey('invite-help-msg-$id');
  static Key whatsAppKey(String id) => ValueKey('invite-help-whatsapp-$id');
  static Key copyKey(String id) => ValueKey('invite-help-copy-$id');

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final theme = Theme.of(context);
    final messages = InviteHelpRules.messagesFor(focus);

    Widget heading(String key) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(l[key], style: theme.textTheme.titleSmall),
        );

    Widget card(InviteHelpMessage message) {
      final text = InviteFormRules.inviteShareMessage(l[message.key], link);
      return Card(
        key: messageKey(message.id),
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l[message.key], style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton.icon(
                    key: whatsAppKey(message.id),
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: Text(l[KApp.inviteHelpWhatsApp]),
                    onPressed: () => onWhatsApp(message, text),
                  ),
                  OutlinedButton.icon(
                    key: copyKey(message.id),
                    icon: const Icon(Icons.copy, size: 18),
                    label: Text(l[KApp.inviteHelpCopy]),
                    onPressed: () => onCopy(message, text),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final steps = messages.where((m) => m.id == InviteHelpRules.steps.id);
    final purpose = messages.where((m) => m.id != InviteHelpRules.steps.id);
    final stepsFirst = focus == InviteHelpFocus.steps;

    final stepsSection = [
      heading(KApp.inviteHelpStepsHeading),
      for (final m in steps) card(m),
    ];
    final purposeSection = [
      heading(KApp.inviteHelpPurposeHeading),
      for (final m in purpose) card(m),
    ];

    return AppSheetFrame(
      title: l[KApp.inviteHelpTitle],
      subtitle: l[KApp.inviteHelpIntro],
      onClose: () => Navigator.of(context).pop(),
      closeLabel: l[K.commonClose],
      children: [
        if (stepsFirst) ...stepsSection,
        ...purposeSection,
        if (!stepsFirst) ...stepsSection,
      ],
    );
  }
}
