import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Hands a composed message (and, when given, its picture) to the system
/// share sheet — a seam a widget test replaces to read what would leave.
typedef ShareMessage = Future<void> Function(String message,
    {Uint8List? image});

/// Opens WhatsApp's `wa.me` link — a seam for widget tests.
typedef OpenWhatsApp = Future<void> Function(Uri uri);

/// Puts a text on the clipboard — a seam for widget tests.
typedef CopyText = Future<void> Function(String text);

/// What [MessageShare.share] managed to hand the system (U-73).
enum ShareOutcome {
  /// Everything given left: the text, and the picture when there was one.
  shared,

  /// The picture was refused (a browser without file sharing) and the text
  /// left alone — the caller says so, since its button promised the picture.
  imageDropped,

  /// Nothing left; the caller copies the text instead.
  failed,
}

/// U-70's delivery of a composed message, shared since F-117 by both
/// composers (the invitation's and the pending-requests summary). Each
/// channel degrades instead of failing: the share sheet retries with the text
/// alone when the browser refuses the file (desktop Web Share) and says so
/// ([ShareOutcome.imageDropped], U-73), and every channel answers a failure
/// when nothing could leave, so the caller copies the text — which that
/// reader can still paste (F-108).
abstract final class MessageShare {
  /// The system share sheet with [text] and, when given, [image] as a PNG
  /// named [fileName].
  static Future<ShareOutcome> share(
    String text, {
    Uint8List? image,
    required String fileName,
    ShareMessage? via,
  }) async {
    Future<void> send(Uint8List? picture) async {
      if (via != null) {
        await via(text, image: picture);
      } else {
        await SharePlus.instance.share(ShareParams(
          text: text,
          files: picture == null
              ? null
              : [XFile.fromData(picture, mimeType: 'image/png', name: fileName)],
          // T-60: no `mailto:` fallback on a browser without Web Share — it
          // throws instead, and the caller copies.
          mailToFallbackEnabled: false,
        ));
      }
    }

    try {
      await send(image);
      return ShareOutcome.shared;
    } catch (_) {}
    if (image != null) {
      try {
        await send(null);
        return ShareOutcome.imageDropped;
      } catch (_) {}
    }
    return ShareOutcome.failed;
  }

  /// WhatsApp with the text prefilled and no number (the sender picks the
  /// contact). `false` when no app or browser took the link.
  static Future<bool> openWhatsApp(Uri uri, {OpenWhatsApp? via}) async {
    try {
      if (via != null) {
        await via(uri);
        return true;
      }
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// The text to the clipboard. Throws when the clipboard refused it.
  static Future<void> copy(String text, {CopyText? via}) =>
      via != null ? via(text) : Clipboard.setData(ClipboardData(text: text));
}
