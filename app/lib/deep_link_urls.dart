import 'package:entrelares_core/entrelares_core.dart';

import 'env.dart';

/// The App Links surface — `https://web.entrelares.app` is the PRODUCT's web
/// origin (the apex `entrelares.app` is the landing). It serves
/// `.well-known/assetlinks.json` for the store shell (F-54) and for the dev
/// flavor. On a device with the app installed and the domain verified, Android
/// opens the app; anywhere else the link degrades gracefully to the web page.
///
/// T-79: the origin is PER ENVIRONMENT ([Env.webOrigin]). Production links go
/// to `web.entrelares.app` as always; a dev build's go to `qa.entrelares.app`,
/// the QA web build on the dev project — before, a dev invitation, recovery or
/// confirmation link landed on the PRODUCTION web, where it means nothing. Each
/// Supabase project's auth redirect allowlist must carry ITS origin.
abstract final class DeepLinkUrls {
  static String get webOrigin => Env.current.webOrigin;
  static String get updatePassword => '$webOrigin/update-password';

  /// The recovery landing, carrying the language of the SCREEN the reset was
  /// asked from (U-13, `AuthMail.languageQueryParam`). The plain constant
  /// above stays as the route's identity — this is what a `resetPasswordForEmail`
  /// call must send, and the mirror test asserts both call sites use it.
  static String updatePasswordFor(AppLanguage language) =>
      '$updatePassword?${AuthMail.languageQueryParam}=${language.code}';

  /// Where GoTrue sends the founder's confirmation e-mail. It lands on the web
  /// sign-in page by design: the account is not usable until the link is
  /// clicked, and that click happens in whatever mail client the person uses,
  /// often on another device.
  static String get login => '$webOrigin/login';

  /// F-116 — the link that lands on the requests waiting for an answer
  /// (Notificações → Para você), signed in or not; an App Link on Android.
  /// F-117's WhatsApp summary carries it, alone on its last line.
  static String get pendingAnswers => PendingLinkRules.linkOn(webOrigin);

  /// The LANDING's origin. Legal pages live there, and that is not a detail of
  /// taste: `webOrigin` is the address changing hands in the cutover, and this
  /// app has no `/privacy` route of its own (lote 4: one copy of the legal
  /// text, opened in the browser). Pointed at `webOrigin`, these links worked
  /// only for as long as the BLAZOR app answered there — the moment the domain
  /// moved they would land on this app, which has nothing to show, and the
  /// policy would become unreachable from inside the product. The landing is a
  /// separate stack that is not moving.
  static const String landingOrigin = 'https://entrelares.app';
  static const String privacy = '$landingOrigin/privacidade';
  static const String terms = '$landingOrigin/termos';

  /// U-69 — L-54's page for the invited caregiver, in the reader's language.
  /// It must be LIVE on the landing before a build linking it ships: the
  /// landing answers an unknown path with its 404 page, but the promise of the
  /// button would still be broken (L-27).
  static String invitedPage(AppLanguage language) => language == AppLanguage.en
      ? '$landingOrigin/en/invited'
      : '$landingOrigin/convidado';
}
