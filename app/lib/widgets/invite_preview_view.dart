import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/invitation_preview.dart';
import 'package:material_ui/material_ui.dart';

import 'app_l10n.dart';
import 'cycle_strip.dart';

/// U-69 — the warm page a caregiver invitation opens on, before any field.
///
/// The reader is often the other parent, who did not choose the app. The page
/// says who prepared WHOSE calendar (names — owner, 30/11/2026), shows the next
/// days already planned in the family's colours, including the reader's own,
/// says what changes for them and what the other side sees, and only then
/// offers the way in. "Agora não" is quiet and keeps the link valid; the
/// explicit "Não quero participar" is F-113's, and this page leaves room for
/// it under the two buttons.
///
/// No rule lives here: which sentence and which days are [InvitePreviewRules];
/// the strip is U-41's [CycleStrip], which already paints colour, initial and
/// one screen-reader sentence per strip.
class InvitePreviewView extends StatelessWidget {
  final InvitationPreview preview;
  final VoidCallback onAccept;
  final VoidCallback onLater;
  final VoidCallback onLearnMore;

  const InvitePreviewView({
    super.key,
    required this.preview,
    required this.onAccept,
    required this.onLater,
    required this.onLearnMore,
  });

  static const acceptKey = ValueKey('invite-preview-accept');
  static const laterKey = ValueKey('invite-preview-later');
  static const learnMoreKey = ValueKey('invite-preview-learn-more');
  static Key stripKey(int index) => ValueKey('invite-preview-strip-$index');

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final text = Theme.of(context).textTheme;

    final hello = InvitePreviewRules.greeting(preview.inviteeName);
    final lead = InvitePreviewRules.lead(
      inviterName: preview.inviterName,
      childNames: [for (final c in preview.children) c.firstName],
      and: l[KApp.childAnd],
    );
    final strips = InvitePreviewRules.strips(
      today: preview.today,
      horizonDays: preview.horizonDays,
      perChild: preview.perChild,
      children: [
        for (final c in preview.children) PreviewChildIn(c.id, c.firstName),
      ],
      days: [
        for (final d in preview.days)
          PreviewDayIn(d.date, d.childId, d.profileId),
      ],
    );
    final views = [
      for (final m in preview.members)
        MemberView(id: m.id, fullName: m.firstName, colorSlot: m.colorSlot),
    ];

    Widget section(String title, List<Widget> body) => Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: text.titleMedium),
              const SizedBox(height: 8),
              ...body,
            ],
          ),
        );

    return Column(
      key: const ValueKey('invite-preview'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.format(hello.key, hello.args), style: text.headlineSmall),
        const SizedBox(height: 8),
        Text(l.format(lead.key, lead.args), style: text.bodyLarge),
        const SizedBox(height: 4),
        Text(
          l.format(KApp.invitePreviewRole, [
            RoleCatalog.translate(preview.roleName, l.current),
            preview.familyName,
          ]),
          style: text.bodyMedium,
        ),
        if (strips.isNotEmpty)
          section(l[KApp.invitePreviewCalendarTitle], [
            for (final (i, s) in strips.indexed) ...[
              if (i > 0) const SizedBox(height: 16),
              if (s.childName case final child?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(l.format(KApp.invitePreviewStripChild, [child]),
                      style: text.labelLarge),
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
            if (InvitePreviewRules.hasOwnDays(strips, preview.inviteeId) &&
                preview.inviteeName.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(l.format(KApp.invitePreviewYourDays, [preview.inviteeName]),
                  style: text.bodyMedium),
            ],
          ]),
        section(l[KApp.invitePreviewChangeTitle], [
          for (final key in InvitePreviewRules.changeKeys)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(l[key], style: text.bodyMedium),
            ),
        ]),
        section(l[KApp.invitePreviewSeenTitle], [
          Text(l[KApp.invitePreviewSeen], style: text.bodyMedium),
        ]),
        const SizedBox(height: 20),
        Text(l[KApp.invitePreviewFree], style: text.titleSmall),
        const SizedBox(height: 24),
        FilledButton(
          key: acceptKey,
          onPressed: onAccept,
          child: Text(l[KApp.invitePreviewAccept]),
        ),
        const SizedBox(height: 8),
        TextButton(
          key: laterKey,
          onPressed: onLater,
          child: Text(l[KApp.invitePreviewLater]),
        ),
        TextButton(
          key: learnMoreKey,
          onPressed: onLearnMore,
          child: Text(l[KApp.invitePreviewLearnMore]),
        ),
      ],
    );
  }
}

/// "Agora não" — a calm line that the link stays valid, and the way back.
class InvitePreviewLaterView extends StatelessWidget {
  final DateTime expiresAt;
  final VoidCallback onBack;
  final VoidCallback onLearnMore;

  const InvitePreviewLaterView({
    super.key,
    required this.expiresAt,
    required this.onBack,
    required this.onLearnMore,
  });

  static const backKey = ValueKey('invite-preview-later-back');

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final text = Theme.of(context).textTheme;
    return Column(
      key: const ValueKey('invite-preview-later-state'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l[KApp.invitePreviewLaterTitle],
            textAlign: TextAlign.center, style: text.headlineSmall),
        const SizedBox(height: 12),
        Text(
          l.format(KApp.invitePreviewLaterBody,
              [l.formatDate(expiresAt.toLocal())]),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        FilledButton.tonal(
          key: backKey,
          onPressed: onBack,
          child: Text(l[KApp.invitePreviewLaterBack]),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: onLearnMore,
          child: Text(l[KApp.invitePreviewLearnMore]),
        ),
      ],
    );
  }
}
