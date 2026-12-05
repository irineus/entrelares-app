/// F-116 — the address a WhatsApp summary carries (F-117) so a tap ends on
/// the screen where swap requests are answered: `web.entrelares.app/pendentes`.
///
/// Two gaps, measured in the code on 05/12/2026:
///   · on Android an https link opened the BROWSER (only `/register` and
///     `/update-password` were App Links), where the reader is usually
///     signed out — `/pendentes` joins the `autoVerify` filter;
///   · a signed-out reader was sent to `/login`, and after the sign-in T-64's
///     router (which remembers nothing, on purpose) took them to the calendar.
///
/// The destination therefore travels IN THE URL the browser already shows —
/// `/login?next=pendentes` — and only as a token of a CLOSED set ([targets]),
/// never a free path: nothing is remembered in memory (T-64 stands), and no
/// one can turn the login into an open redirect by writing `?next=` by hand.
///
/// The link carries no token, id or name (§3, T-66: a URL is copied
/// everywhere); who sees what is decided by the reader's own session.
library;

import 'route_rules.dart';

abstract final class PendingLinkRules {
  /// The path itself — Portuguese on purpose, read by people in a chat
  /// (`/verificar/` is the precedent). It never renders anything of its own.
  static const String path = '/pendentes';

  /// The query key the login carries the destination in.
  static const String nextParam = 'next';

  /// The token for "the requests waiting for your answer".
  static const String pendingToken = 'pendentes';

  /// Notificações → Para você: where requests are answered (S-25/U-60).
  static const String pendingTarget = '/notifications?tab=incoming';

  /// The CLOSED set of destinations a login may carry. A token outside it
  /// is ignored — the reader lands where a plain sign-in lands.
  static const Map<String, String> targets = {pendingToken: pendingTarget};

  /// Where a signed-out reader of the link is sent.
  static const String loginWithNext = '/login?$nextParam=$pendingToken';

  /// The destination a sign-in should land on, read from the login's query;
  /// null when there is none or it is not one of [targets].
  static String? targetFrom(Map<String, String> query) =>
      targets[query[nextParam]];

  /// Whether the login says why the reader is there ("Entre para ver os
  /// pedidos que esperam sua resposta" — owner, 05/12/2026).
  static bool showsLoginNote(Map<String, String> query) =>
      query[nextParam] == pendingToken;

  /// The link to hand out, on the environment's web origin (`Env.webOrigin`:
  /// production `https://web.entrelares.app`; a dev build's QA host is not a
  /// verified App Link host, so there the link opens the browser).
  static String linkOn(String webOrigin) => '$webOrigin$path';

  // ── Analytics (T-78: the arrival is an EVENT, because the redirect skips
  // the pageview of `/pendentes` itself) ────────────────────────────────────

  /// Opened by a signed-in reader — straight to Para você.
  static const String stepOpenSignedIn = 'open-in';

  /// Opened signed out — sent to the login.
  static const String stepOpenSignedOut = 'open-out';

  /// The login carried the destination to the end.
  static const String stepAfterLogin = 'after-login';

  /// The step this redirect decision is, or null when it is none of them —
  /// asked with the same (phase, location, query) the redirect is asked with.
  static String? stepFor({
    required AuthPhase phase,
    required String location,
    Map<String, String> query = const {},
  }) =>
      switch (phase) {
        AuthPhase.authed when location == path => stepOpenSignedIn,
        AuthPhase.authed
            when location == RouteRules.login && targetFrom(query) != null =>
          stepAfterLogin,
        AuthPhase.anon when location == path => stepOpenSignedOut,
        _ => null,
      };
}
