import 'package:entrelares_core/entrelares_core.dart';
import 'package:entrelares_db_contracts/models/invitation_preview.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'app_l10n.dart';
import 'cycle_strip.dart';
import 'ui/ui.dart';

/// U-69 — the warm page a caregiver invitation opens on, before any field.
///
/// The reader is often the other parent, who did not choose the app. The page
/// says who prepared WHOSE calendar (names — owner, 30/11/2026), shows the next
/// days already planned in the family's colours with the reader's own days
/// ringed, and then — one short card per point, each with its icon and, where
/// a picture says it faster, a small drawing of the app's own UI — what
/// changes for them and what the other side sees. Only then the way in.
///
/// Owner, 01/12/2026: "o primeiro contato amigável e fácil de ler" — so the
/// blocks arrive one after the other (a short fade and rise, nothing spins)
/// and the calendar assembles itself day by day. With the system's reduced
/// motion on, everything is simply there.
///
/// No rule lives here: which sentence and which days are [InvitePreviewRules];
/// the strip is U-41's [CycleStrip]. The drawings are decoration: they repeat,
/// with the family's own names, what the sentence beside them already says, so
/// a screen reader skips them.
class InvitePreviewView extends StatefulWidget {
  final InvitationPreview preview;
  final VoidCallback onAccept;
  final VoidCallback onLater;
  final VoidCallback onLearnMore;

  /// F-113 — "Não quero participar": opens the question, never declines by
  /// itself.
  final VoidCallback onDecline;

  const InvitePreviewView({
    super.key,
    required this.preview,
    required this.onAccept,
    required this.onLater,
    required this.onLearnMore,
    required this.onDecline,
  });

  static const acceptKey = ValueKey('invite-preview-accept');
  static const laterKey = ValueKey('invite-preview-later');
  static const declineKey = ValueKey('invite-preview-decline');
  static const learnMoreKey = ValueKey('invite-preview-learn-more');
  static const freeKey = ValueKey('invite-preview-free');
  static Key stripKey(int index) => ValueKey('invite-preview-strip-$index');

  @override
  State<InvitePreviewView> createState() => _InvitePreviewViewState();
}

class _InvitePreviewViewState extends State<InvitePreviewView>
    with TickerProviderStateMixin {
  /// The blocks' entrance, staggered.
  late final AnimationController _entrance = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));

  /// The calendar's days, one after the other, once its block has arrived.
  late final AnimationController _days = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100));

  bool _started = false;

  static const _blocks = 6;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
      _days.value = 1;
      return;
    }
    _entrance.forward();
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      if (mounted) _days.forward();
    });
  }

  @override
  void dispose() {
    _entrance.dispose();
    _days.dispose();
    super.dispose();
  }

  /// Block [index] fades in and rises a little, after the one before it.
  Widget _reveal(int index, Widget child) {
    final start = 0.5 * index / (_blocks - 1);
    final curve = CurvedAnimation(
        parent: _entrance,
        curve: Interval(start, (start + 0.5).clamp(0.0, 1.0),
            curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(curve),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final text = Theme.of(context).textTheme;
    final tokens = context.tokens;
    final preview = widget.preview;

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
    final inviter = _memberNamed(preview, preview.inviterName);
    final ownDays = InvitePreviewRules.hasOwnDays(strips, preview.inviteeId) &&
        preview.inviteeName.trim().isNotEmpty;

    return Column(
      key: const ValueKey('invite-preview'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _reveal(
          0,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.format(hello.key, hello.args), style: text.headlineSmall),
              const SizedBox(height: Spacing.sm),
              Text(l.format(lead.key, lead.args), style: text.bodyLarge),
              const SizedBox(height: Spacing.xs),
              Text(
                l.format(KApp.invitePreviewRole, [
                  RoleCatalog.translate(preview.roleName, l.current),
                  preview.familyName,
                ]),
                style: text.bodyMedium?.copyWith(color: tokens.textMuted),
              ),
            ],
          ),
        ),
        if (strips.isNotEmpty) ...[
          const SizedBox(height: Spacing.lg),
          _reveal(
            1,
            AppCard(
              title: l[KApp.invitePreviewCalendarTitle],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, s) in strips.indexed) ...[
                    if (i > 0) const SizedBox(height: Spacing.md),
                    if (s.childName case final child?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: Spacing.xs),
                        child: Text(
                            l.format(KApp.invitePreviewStripChild, [child]),
                            style: text.labelLarge),
                      ),
                    CycleStrip(
                      key: InvitePreviewView.stripKey(i),
                      views: views,
                      reveal: _days,
                      highlightId: ownDays ? preview.inviteeId : null,
                      days: [
                        for (final (offset, carer) in s.carers.indexed)
                          GeneratedDay(s.start.add(Duration(days: offset)),
                              carer ?? -1, null),
                      ],
                    ),
                  ],
                  if (ownDays) ...[
                    const SizedBox(height: Spacing.sm),
                    Row(
                      children: [
                        // The legend is one of the strip's own cells: the
                        // reader's colour, initial and ring.
                        ExcludeSemantics(
                          child: Builder(builder: (context) {
                            final mine = tokens.slot(
                                profileSlotIndex(preview.inviteeId, views));
                            return Container(
                              width: 24,
                              height: 24,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: mine.tone.solid,
                                border:
                                    Border.all(color: tokens.text, width: 2),
                                borderRadius: BorderRadius.circular(Radii.sm),
                              ),
                              child: Text(
                                displayInitials(preview.inviteeId, views),
                                style: text.labelSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    height: 1,
                                    color: mine.tone.onSolid),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: Text(
                              l.format(KApp.invitePreviewYourDays,
                                  [preview.inviteeName]),
                              style: text.bodyMedium),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: Spacing.md),
        _reveal(
          2,
          AppBanner(
            key: InvitePreviewView.freeKey,
            tone: tokens.success,
            icon: Icons.volunteer_activism_outlined,
            message: l[KApp.invitePreviewFree],
          ),
        ),
        const SizedBox(height: Spacing.lg),
        _reveal(
          3,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l[KApp.invitePreviewChangeTitle], style: text.titleMedium),
              const SizedBox(height: Spacing.sm),
              _PointCard(
                icon: Icons.calendar_month_outlined,
                text: l[InvitePreviewRules.changeKeys[0]],
              ),
              _PointCard(
                icon: Icons.swap_horiz,
                text: l[InvitePreviewRules.changeKeys[1]],
                drawing: _SwapDrawing(
                  name: preview.inviterName,
                  initials: inviter == null
                      ? '?'
                      : displayInitials(inviter.id, views),
                  slot: tokens.slot(
                      inviter == null ? 0 : profileSlotIndex(inviter.id, views)),
                ),
              ),
              _PointCard(
                icon: Icons.history,
                text: l[InvitePreviewRules.changeKeys[2]],
                drawing: _HistoryDrawing(name: preview.inviterName),
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        _reveal(
          4,
          _PointCard(
            icon: Icons.visibility_outlined,
            title: l[KApp.invitePreviewSeenTitle],
            text: l[KApp.invitePreviewSeen],
            drawing: _SeenDrawing(
              name: preview.inviteeName,
              initials: displayInitials(preview.inviteeId, views),
              slot: tokens.slot(profileSlotIndex(preview.inviteeId, views)),
            ),
          ),
        ),
        const SizedBox(height: Spacing.lg),
        _reveal(
          5,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                key: InvitePreviewView.acceptKey,
                onPressed: widget.onAccept,
                child: Text(l[KApp.invitePreviewAccept]),
              ),
              const SizedBox(height: Spacing.sm),
              TextButton(
                key: InvitePreviewView.laterKey,
                onPressed: widget.onLater,
                child: Text(l[KApp.invitePreviewLater]),
              ),
              // F-113: the respectful "no" — as quiet as "Agora não", and
              // only a question until the next screen's button.
              TextButton(
                key: InvitePreviewView.declineKey,
                onPressed: widget.onDecline,
                child: Text(l[KApp.invitePreviewDecline]),
              ),
              TextButton(
                key: InvitePreviewView.learnMoreKey,
                onPressed: widget.onLearnMore,
                child: Text(l[KApp.invitePreviewLearnMore]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The inviter among the members, by the first name the RPC sent — used
  /// only to paint the drawing in their colour.
  static PreviewMember? _memberNamed(InvitationPreview p, String name) {
    for (final m in p.members) {
      if (m.firstName == name && m.id != p.inviteeId) return m;
    }
    return null;
  }
}

/// One point of the page: an icon, the sentence, and — where a picture says
/// it faster — a small drawing under it.
class _PointCard extends StatelessWidget {
  final IconData icon;
  final String? title;
  final String text;
  final Widget? drawing;

  const _PointCard({
    required this.icon,
    required this.text,
    this.title,
    this.drawing,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: tokens.accent.container,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 22, color: tokens.accent.onContainer),
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title case final t?) ...[
                        Text(t, style: theme.titleSmall),
                        const SizedBox(height: Spacing.xs),
                      ],
                      Text(text, style: theme.bodyMedium),
                    ],
                  ),
                ),
              ],
            ),
            if (drawing case final d?) ...[
              const SizedBox(height: Spacing.md),
              ExcludeSemantics(child: d),
            ],
          ],
        ),
      ),
    );
  }
}

/// The frame every drawing sits in: a light outline and the word "Exemplo",
/// so nobody takes it for a request that really exists.
class _DrawingFrame extends StatelessWidget {
  final Widget child;
  const _DrawingFrame({required this.child});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l = AppL10n.of(context).l;
    return Container(
      padding: const EdgeInsets.all(Spacing.sm),
      decoration: BoxDecoration(
        border: Border.all(color: tokens.outline),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l[KApp.invitePreviewExample],
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: tokens.textMuted)),
          const SizedBox(height: Spacing.xs),
          child,
        ],
      ),
    );
  }
}

/// A swap request as the app shows it: who asks, and the two answers.
class _SwapDrawing extends StatelessWidget {
  final String name;
  final String initials;
  final SlotColors slot;
  const _SwapDrawing(
      {required this.name, required this.initials, required this.slot});

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final tokens = context.tokens;
    return _DrawingFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppAvatar(initials: initials, slot: slot, radius: 14),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: Text(l.format(KApp.invitePreviewSwapExample, [name]),
                    style: Theme.of(context).textTheme.bodySmall),
              ),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.xs,
            children: [
              AppBadge(text: l[K.frozenApprove], tone: tokens.success),
              AppBadge(text: l[K.frozenRejectAction], tone: tokens.neutral),
            ],
          ),
        ],
      ),
    );
  }
}

/// One line of the Histórico: who did it, and when.
class _HistoryDrawing extends StatelessWidget {
  final String name;
  const _HistoryDrawing({required this.name});

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    return _DrawingFrame(
      child: AppTimelineEntry(
        tone: context.tokens.neutral,
        marker: Icons.edit_calendar_outlined,
        title: Text(l.format(KApp.invitePreviewHistoryExample, [name]),
            style: Theme.of(context).textTheme.bodySmall),
        timestamp: l[KApp.invitePreviewHistoryWhen],
        isLast: true,
      ),
    );
  }
}

/// The reader as the others will see them: their initial and colour.
class _SeenDrawing extends StatelessWidget {
  final String name;
  final String initials;
  final SlotColors slot;
  const _SeenDrawing(
      {required this.name, required this.initials, required this.slot});

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    return _DrawingFrame(
      child: Row(
        children: [
          AppAvatar(initials: initials, slot: slot, radius: 14),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Text(
                name.trim().isEmpty
                    ? l[KApp.invitePreviewSeenExample]
                    : name,
                style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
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
        ExcludeSemantics(
          child: Icon(Icons.schedule_outlined,
              size: 48, color: context.tokens.accent.solid),
        ),
        const SizedBox(height: Spacing.md),
        Text(l[KApp.invitePreviewLaterTitle],
            textAlign: TextAlign.center, style: text.headlineSmall),
        const SizedBox(height: Spacing.md),
        Text(
          l.format(KApp.invitePreviewLaterBody,
              [l.formatDate(expiresAt.toLocal())]),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: Spacing.lg),
        FilledButton.tonal(
          key: backKey,
          onPressed: onBack,
          child: Text(l[KApp.invitePreviewLaterBack]),
        ),
        const SizedBox(height: Spacing.sm),
        TextButton(
          onPressed: onLearnMore,
          child: Text(l[KApp.invitePreviewLearnMore]),
        ),
      ],
    );
  }
}

/// F-113 — the invitee's "no", in three faces: the question (with the way
/// back), the calm line after it, and the page a declined link opens on later.
/// No reason is asked; [inviterName] is the inviter's first name, or empty.
enum InviteDeclineFace { ask, done, again }

class InviteDeclineView extends StatelessWidget {
  final InviteDeclineFace face;
  final String inviterName;

  /// [InviteDeclineFace.ask] only: confirm, back to the invitation, and
  /// whether the call is running / failed.
  final VoidCallback? onConfirm;
  final VoidCallback? onBack;
  final bool busy;
  final bool failed;

  const InviteDeclineView({
    super.key,
    required this.face,
    required this.inviterName,
    this.onConfirm,
    this.onBack,
    this.busy = false,
    this.failed = false,
  });

  static const confirmKey = ValueKey('invite-decline-confirm');
  static const backKey = ValueKey('invite-decline-back');

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final text = Theme.of(context).textTheme;
    final who = inviterName.trim().isEmpty
        ? l[KApp.invitePreviewDeclineSomeone]
        : inviterName.trim();
    final (title, body) = switch (face) {
      InviteDeclineFace.ask => (
          l[KApp.invitePreviewDeclineAskTitle],
          l.format(KApp.invitePreviewDeclineAskBody, [who]),
        ),
      InviteDeclineFace.done => (
          l[KApp.invitePreviewLaterTitle],
          l.format(KApp.invitePreviewDeclinedBody, [who]),
        ),
      InviteDeclineFace.again => (
          l[KApp.invitePreviewDeclinedAgainTitle],
          l.format(KApp.invitePreviewDeclinedAgainBody, [who]),
        ),
    };
    return Column(
      key: ValueKey('invite-decline-${face.name}'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Icon(
              face == InviteDeclineFace.ask
                  ? Icons.help_outline
                  : Icons.check_circle_outline,
              size: 48,
              color: context.tokens.accent.solid),
        ),
        const SizedBox(height: Spacing.md),
        Text(title, textAlign: TextAlign.center, style: text.headlineSmall),
        const SizedBox(height: Spacing.md),
        Text(body, textAlign: TextAlign.center),
        if (face == InviteDeclineFace.ask) ...[
          if (failed) ...[
            const SizedBox(height: Spacing.md),
            Text(l[KApp.invitePreviewDeclineError],
                textAlign: TextAlign.center,
                style: text.bodyMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: Spacing.lg),
          FilledButton.tonal(
            key: confirmKey,
            onPressed: busy ? null : onConfirm,
            child: Text(l[KApp.invitePreviewDecline]),
          ),
          const SizedBox(height: Spacing.sm),
          TextButton(
            key: backKey,
            onPressed: busy ? null : onBack,
            child: Text(l[KApp.invitePreviewDeclineBack]),
          ),
        ],
      ],
    );
  }
}
