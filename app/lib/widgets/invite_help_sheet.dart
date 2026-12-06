import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'app_l10n.dart';
import 'invite_days_picture.dart';
import 'ui/ui.dart';

/// What one of the sheet's actions hands the page: the template the founder
/// started from (its analytics token), the full text (the founder's message,
/// then the link alone on the last line), whether they changed the draft, and
/// — for the system share only — the picture of the next days as PNG.
class InviteHelpOutgoing {
  final InviteHelpMessage template;
  final String text;
  final bool edited;
  final Uint8List? image;
  const InviteHelpOutgoing(this.template, this.text,
      {required this.edited, this.image});
}

/// U-70 + U-71 — the ONE sheet a caregiver invitation leaves from.
///
/// F-112 opened it from the gentle nudge and the card's ⋮ with three
/// name-less messages; since U-70 every "Compartilhar" opens it too (owner,
/// 01/12/2026). The founder picks a template (chips), the field opens with it
/// — the invited person's and the children's first names already in — and
/// edits it freely; the invitation link is never in the field, it is shown
/// under it and appended on its own last line when the message leaves, so no
/// edit can break it. Below: the picture of the next days (on by default,
/// sent only through the system share — WhatsApp's link carries text alone;
/// U-73: with it on the row reads "Enviar com a imagem" / "Só o texto no
/// WhatsApp", off "Compartilhar" / "Enviar pelo WhatsApp") and
/// U-71's calm tips, folded: the founder opens them only if they want.
///
/// It only presents: the order, the texts and the tips are [InviteHelpRules]
/// (core); the actions are callbacks, so the page owns sharing, launching,
/// the clipboard and the analytics. Nothing the founder types reaches our
/// server.
class InviteHelpSheet extends StatefulWidget {
  /// The invitation's link, appended to every message on its own line.
  final String link;
  final InviteHelpFocus focus;

  /// The invited seat's first name ("" for a legacy invitation).
  final String inviteeFirstName;

  /// The family's children, first names in their order.
  final List<String> childNames;

  /// The next days to draw ([InvitePreviewRules.strips]); empty draws no
  /// picture and offers the "plan first" tip instead.
  final List<PreviewStrip> strips;
  final List<MemberView> views;

  /// "Compartilhar" / "Enviar com a imagem" (U-73): the system share sheet,
  /// with the picture when on.
  final Future<void> Function(InviteHelpOutgoing out) onShare;

  /// "Enviar pelo WhatsApp" / "Só o texto no WhatsApp" (U-73): the text alone
  /// (wa.me carries no file).
  final Future<void> Function(InviteHelpOutgoing out) onWhatsApp;

  /// "Copiar": the text alone.
  final Future<void> Function(InviteHelpOutgoing out) onCopy;

  const InviteHelpSheet({
    super.key,
    required this.link,
    required this.focus,
    required this.inviteeFirstName,
    required this.childNames,
    required this.strips,
    required this.views,
    required this.onShare,
    required this.onWhatsApp,
    required this.onCopy,
  });

  static Key chipKey(String id) => ValueKey('invite-help-chip-$id');
  static const Key fieldKey = ValueKey('invite-help-field');
  static const Key copyKey = ValueKey('invite-help-copy');
  static const Key imageToggleKey = ValueKey('invite-help-image-toggle');
  static const Key pictureKey = ValueKey('invite-help-picture');
  static const Key tipsKey = ValueKey('invite-help-tips');

  @override
  State<InviteHelpSheet> createState() => _InviteHelpSheetState();
}

class _InviteHelpSheetState extends State<InviteHelpSheet> {
  final _field = TextEditingController();
  final _boundary = GlobalKey();
  late InviteHelpMessage _template =
      InviteHelpRules.messagesFor(widget.focus).first;
  String _draft = '';
  bool _drafted = false;
  bool _withImage = true;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_drafted) {
      _drafted = true;
      _useTemplate(_template);
    }
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Localization get _l => AppL10n.of(context).l;

  String _draftFor(InviteHelpMessage message) {
    final l = _l;
    final hello = InviteHelpRules.greeting(widget.inviteeFirstName);
    final body = InviteHelpRules.body(message,
        childNames: widget.childNames, and: l[KApp.childAnd]);
    return InviteHelpRules.draft(
        l.format(hello.key, hello.args), l.format(body.key, body.args));
  }

  /// A chip replaces the field with its template — the founder's edits of
  /// the previous one go with it, as switching a draft does anywhere.
  void _useTemplate(InviteHelpMessage message) {
    _template = message;
    _draft = _draftFor(message);
    _field.text = _draft;
  }

  InviteHelpOutgoing _outgoing({Uint8List? image}) => InviteHelpOutgoing(
        _template,
        InviteHelpRules.compose(_field.text, widget.link),
        edited: InviteHelpRules.isEdited(_field.text, _draft),
        image: image,
      );

  bool get _hasPicture => widget.strips.isNotEmpty;

  /// The thumbnail itself, rendered to PNG — what the founder sees is what
  /// leaves. A failure (no layer yet, a renderer without readback) sends the
  /// text alone rather than failing the share.
  Future<Uint8List?> _capture() async {
    try {
      final boundary = _boundary.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary) return null;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() => _run(() async {
        final image = _hasPicture && _withImage ? await _capture() : null;
        await widget.onShare(_outgoing(image: image));
      });

  @override
  Widget build(BuildContext context) {
    final l = _l;
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final name = widget.inviteeFirstName.trim();
    final children =
        ChildRules.joinNames(widget.childNames, and: l[KApp.childAnd]);
    final tips = InviteHelpRules.tips(
        childNames: widget.childNames,
        and: l[KApp.childAnd],
        hasPlannedDays: _hasPicture);

    final withImage = _hasPicture && _withImage;

    return AppSheetFrame(
      title: name.isEmpty
          ? l[KApp.inviteHelpTitle]
          : l.format(KApp.inviteHelpTitleNamed, [name]),
      subtitle: l[KApp.inviteHelpIntro],
      onClose: () => Navigator.of(context).pop(),
      closeLabel: l[K.commonClose],
      // U-73: with the picture on, the primary says the picture goes — the
      // system share is the only channel that carries a file; wa.me is the
      // secondary, and it says it takes the text alone.
      primaryLabel: l[withImage ? KApp.shareWithImage : KApp.commonShare],
      onPrimary: _busy ? null : _share,
      secondaryLabel:
          l[withImage ? KApp.shareTextOnlyWhatsApp : KApp.inviteHelpWhatsApp],
      onSecondary: _busy
          ? null
          : () => _run(() => widget.onWhatsApp(_outgoing())),
      busy: _busy,
      children: [
        const SizedBox(height: Spacing.sm),
        Wrap(
          spacing: Spacing.sm,
          runSpacing: Spacing.xs,
          children: [
            for (final m in InviteHelpRules.messagesFor(widget.focus))
              ChoiceChip(
                key: InviteHelpSheet.chipKey(m.id),
                label: Text(l[m.labelKey]),
                selected: m.id == _template.id,
                onSelected: (_) => setState(() => _useTemplate(m)),
              ),
          ],
        ),
        const SizedBox(height: Spacing.md),
        TextField(
          key: InviteHelpSheet.fieldKey,
          controller: _field,
          minLines: 4,
          maxLines: 10,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: l[KApp.inviteHelpMessageLabel],
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: Spacing.xs),
        Text(l.format(KApp.inviteHelpLinkNote, [widget.link]),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: tokens.textMuted)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: InviteHelpSheet.copyKey,
            icon: const Icon(Icons.copy, size: 18),
            label: Text(l[KApp.inviteHelpCopy]),
            onPressed:
                _busy ? null : () => _run(() => widget.onCopy(_outgoing())),
          ),
        ),
        if (_hasPicture) ...[
          const SizedBox(height: Spacing.sm),
          SwitchListTile(
            key: InviteHelpSheet.imageToggleKey,
            contentPadding: EdgeInsets.zero,
            title: Text(l[KApp.inviteHelpImageToggle]),
            subtitle: Text(l[KApp.inviteHelpImageNote]),
            value: _withImage,
            onChanged: (v) => setState(() => _withImage = v),
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: _withImage ? 1 : 0.4,
            child: RepaintBoundary(
              key: _boundary,
              child: Theme(
                data: AppTheme.light,
                child: InviteDaysPicture(
                  key: InviteHelpSheet.pictureKey,
                  strips: widget.strips,
                  views: widget.views,
                  childNames: children,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: Spacing.sm),
        ExpansionTile(
          key: InviteHelpSheet.tipsKey,
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: Spacing.sm),
          leading: const Icon(Icons.lightbulb_outline),
          title: Text(l[KApp.inviteTipsTitle]),
          // Folded, always (owner, 01/12/2026): the founder reads the tips
          // only if they want to.
          initiallyExpanded: false,
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final tip in tips)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(Icons.check_circle_outline,
                            size: 18, color: tokens.textMuted),
                      ),
                    ),
                    const SizedBox(width: Spacing.sm),
                    Expanded(
                      child: Text(l.format(tip.key, tip.args),
                          style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
