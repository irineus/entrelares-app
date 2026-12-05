import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:entrelares_core/entrelares_core.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'app_l10n.dart';
import 'pending_days_picture.dart';
import 'ui/ui.dart';

/// What one of the sheet's actions hands the launcher: the full text (the
/// requester's draft, then the link alone on the last line), whether they
/// changed it, and — for the system share only — the picture as PNG.
class PendingSummaryOutgoing {
  final String text;
  final bool edited;
  final Uint8List? image;
  const PendingSummaryOutgoing(this.text, {required this.edited, this.image});
}

/// The picture's inputs, already computed by [PendingSummaryRules].
class PendingSummaryPicture {
  final List<PictureLane> lanes;
  final List<MemberView> views;
  final int moreDays;
  final int requestCount;
  final String semanticsLabel;
  const PendingSummaryPicture({
    required this.lanes,
    required this.views,
    required this.moreDays,
    required this.requestCount,
    required this.semanticsLabel,
  });
}

/// F-117 — the requester's summary of the requests waiting for ONE person,
/// ready for WhatsApp: U-70's composer shape (owner, 05/12/2026). The field
/// opens with [PendingSummaryRules.draft] and is freely editable; F-116's
/// link is never in it — shown under it and appended on its own last line
/// when the message leaves, so no edit can break it. Below, the picture of
/// the weeks as they would be (on by default, sent only through the system
/// share — WhatsApp's link carries text alone). U-73: with the picture on,
/// the pinned row reads "Enviar com a imagem" / "Só o texto no WhatsApp";
/// off, "Compartilhar" / "Enviar pelo WhatsApp".
///
/// It only presents: the text is the core rule's, the actions are callbacks.
/// Nothing typed here reaches our server.
class PendingSummarySheet extends StatefulWidget {
  /// The person who must answer, by first name ("" when unknown).
  final String targetFirstName;
  final String draft;

  /// F-116's link to the requests waiting for the reader.
  final String link;

  /// Null draws no picture (nothing to draw, or the read failed).
  final PendingSummaryPicture? picture;

  final Future<void> Function(PendingSummaryOutgoing out) onShare;
  final Future<void> Function(PendingSummaryOutgoing out) onWhatsApp;
  final Future<void> Function(PendingSummaryOutgoing out) onCopy;

  const PendingSummarySheet({
    super.key,
    required this.targetFirstName,
    required this.draft,
    required this.link,
    required this.picture,
    required this.onShare,
    required this.onWhatsApp,
    required this.onCopy,
  });

  static const Key sheetKey = ValueKey('pending-summary-sheet');
  static const Key fieldKey = ValueKey('pending-summary-field');
  static const Key copyKey = ValueKey('pending-summary-copy');
  static const Key imageToggleKey = ValueKey('pending-summary-image-toggle');
  static const Key pictureKey = ValueKey('pending-summary-picture');

  @override
  State<PendingSummarySheet> createState() => _PendingSummarySheetState();
}

class _PendingSummarySheetState extends State<PendingSummarySheet> {
  late final _field = TextEditingController(text: widget.draft);
  final _boundary = GlobalKey();
  bool _withImage = true;
  bool _busy = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  PendingSummaryOutgoing _outgoing({Uint8List? image}) =>
      PendingSummaryOutgoing(
        PendingSummaryRules.compose(_field.text, widget.link),
        edited: PendingSummaryRules.isEdited(_field.text, widget.draft),
        image: image,
      );

  /// The thumbnail itself, rendered to PNG — what is seen is what leaves. A
  /// failure sends the text alone rather than failing the share (U-70).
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
        final image =
            widget.picture != null && _withImage ? await _capture() : null;
        await widget.onShare(_outgoing(image: image));
      });

  @override
  Widget build(BuildContext context) {
    final l = AppL10n.of(context).l;
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final name = widget.targetFirstName.trim();
    final picture = widget.picture;

    final withImage = picture != null && _withImage;

    return AppSheetFrame(
      key: PendingSummarySheet.sheetKey,
      title: name.isEmpty
          ? l[KApp.pendingSummarySend]
          : l.format(KApp.pendingSummarySheetTitle, [name]),
      subtitle: name.isEmpty
          ? null
          : l.format(KApp.pendingSummarySheetIntro, [name]),
      onClose: () => Navigator.of(context).pop(),
      closeLabel: l[K.commonClose],
      // U-73: with the picture on, the primary says the picture goes — the
      // system share is the only channel that carries a file; wa.me is the
      // secondary, and it says it takes the text alone.
      primaryLabel: l[withImage ? KApp.shareWithImage : KApp.commonShare],
      onPrimary: _busy ? null : _share,
      secondaryLabel:
          l[withImage ? KApp.shareTextOnlyWhatsApp : KApp.inviteHelpWhatsApp],
      onSecondary:
          _busy ? null : () => _run(() => widget.onWhatsApp(_outgoing())),
      busy: _busy,
      children: [
        const SizedBox(height: Spacing.sm),
        TextField(
          key: PendingSummarySheet.fieldKey,
          controller: _field,
          minLines: 5,
          maxLines: 14,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: l[KApp.inviteHelpMessageLabel],
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: Spacing.xs),
        Text(l.format(KApp.pendingSummaryLinkNote, [widget.link]),
            style:
                theme.textTheme.bodySmall?.copyWith(color: tokens.textMuted)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: PendingSummarySheet.copyKey,
            icon: const Icon(Icons.copy, size: 18),
            label: Text(l[KApp.inviteHelpCopy]),
            onPressed:
                _busy ? null : () => _run(() => widget.onCopy(_outgoing())),
          ),
        ),
        if (picture != null) ...[
          const SizedBox(height: Spacing.sm),
          SwitchListTile(
            key: PendingSummarySheet.imageToggleKey,
            contentPadding: EdgeInsets.zero,
            title: Text(l[KApp.pendingSummaryImageToggle]),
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
                child: PendingDaysPicture(
                  key: PendingSummarySheet.pictureKey,
                  lanes: picture.lanes,
                  views: picture.views,
                  moreDays: picture.moreDays,
                  requestCount: picture.requestCount,
                  semanticsLabel: picture.semanticsLabel,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: Spacing.sm),
      ],
    );
  }
}
