/// S-02 in router terms: which screens an unauthenticated visitor may reach,
/// and where everyone else is sent. Mirror of the web's `MainLayout.EnforceAuth`
/// allow-list.
///
/// **There is no remembered destination any more (T-64, 08/09/2026).** There
/// used to be: the session gate has to answer BEFORE routing (pilot lesson
/// 1.1), the app parked the cold entry on `/splash` while it did, and the
/// destination was held in a `pendingLocation` to be handed back afterwards.
/// On the web that whole apparatus was a defect factory — go_router runs the
/// top-level redirect at most once per navigation and reports the parked
/// `/splash` late, so the memory was spent by the wrong evaluation and the
/// address bar disagreed with the screen. The app now simply **does not build
/// a router until the gate has answered** (`main.dart`), so the browser's own
/// URL is still the URL when routing starts and the first decision made about
/// it is the right one. Nothing to remember, nothing to lose.
library;

import 'pending_link_rules.dart';

enum AuthPhase {
  /// The restored session is still being validated. **The router does not
  /// exist in this phase** — the app shows the splash instead of routing at
  /// all, which is what leaves the browser's URL untouched. Kept in the enum
  /// because the app's own phase machine needs the state.
  gate,

  /// No live session.
  anon,

  /// F-57: a validated session with NO profile — an OAuth sign-up whose
  /// profile `handle_new_user` deferred. The app is closed to it except the
  /// onboarding screen, where family (or invitation claim) and S-13 consent
  /// are collected.
  onboarding,

  /// A validated session.
  authed,
}

abstract final class RouteRules {
  /// Where the app sits while the gate answers on a platform that hands it no
  /// URL of its own (Android's cold start). On the web the browser's address is
  /// the initial location and this is never entered by the app itself — but it
  /// stays a real route, because an old bookmark or PWA shortcut may still name
  /// it, and it is in [anonymousOnlyRoutes] so a signed-in visitor who lands
  /// here gets the calendar.
  static const String splash = '/splash';
  static const String login = '/login';
  static const String register = '/register';
  static const String resetPassword = '/reset-password';
  static const String updatePassword = '/update-password';

  /// F-57: where a profile-less (deferred OAuth) session lives until it
  /// founds a family or claims its invitation.
  static const String onboarding = '/onboarding';

  static const String home = '/';

  /// F-68: "Ajuda e contato". Public AND reachable signed in — deliberately
  /// NOT in [anonymousOnlyRoutes], because the person who most needs it may be
  /// either side of the login (`/update-password`'s shape).
  static const String help = '/help';

  /// F-64: the public check of a verifiable report — `/verificar/<id>`, the
  /// URL the PDF's QR opens. Reachable in EVERY phase: the lawyer holding the
  /// paper has no account, and a signed-in reader must not be bounced to the
  /// calendar either.
  static const String verifyPrefix = '/verificar/';

  static bool isVerify(String location) => location.startsWith(verifyPrefix);

  /// Reachable without a session. `/update-password` is here even though the
  /// recovery visitor is technically authenticated: opening it anonymously
  /// shows the web's own "invalid session" message instead of bouncing.
  static const Set<String> publicRoutes = {
    login,
    register,
    resetPassword,
    updatePassword,
    help,
  };

  /// Screens an authenticated visitor has no business on: a sign-up form
  /// cannot apply to them, and a login form is already answered. F-57 adds
  /// the onboarding screen — despite the name, a FULLY onboarded visitor has
  /// no business there either (their family already exists), and the
  /// onboarding PHASE forces its own route regardless of this set.
  static const Set<String> anonymousOnlyRoutes = {
    splash,
    login,
    register,
    resetPassword,
    onboarding,
  };

  static bool isPublic(String location) =>
      publicRoutes.contains(location) || isVerify(location);

  /// Where the router should send this visitor; null means "stay here".
  ///
  /// Staying is the answer that matters on the web: the location this is asked
  /// about is the URL the reader typed, pasted, refreshed or tapped in a
  /// notification, and an authenticated reader keeps it untouched.
  ///
  /// [location] is the PATH (`matchedLocation`); [query] is read for ONE
  /// thing only — F-116's closed `next` token on the login
  /// ([PendingLinkRules]). It is not a remembered destination: it lives in
  /// the URL the browser shows, and T-64 stands.
  static String? redirect({
    required AuthPhase phase,
    required String location,
    Map<String, String> query = const {},
  }) =>
      switch (phase) {
        // Unreachable in practice — the app renders the splash instead of
        // routing while the gate decides, precisely so that nothing moves the
        // URL before the answer. Null keeps that promise if it is ever asked.
        AuthPhase.gate => null,
        // F-116: the link's reader signs in and lands on the answers — the
        // destination rides in the login's own URL.
        AuthPhase.anon when location == PendingLinkRules.path =>
          PendingLinkRules.loginWithNext,
        AuthPhase.anon => isPublic(location) ? null : login,
        // F-57: a profile-less session is confined to the onboarding screen —
        // the S-11 leaving confinement's shape, for the opposite end of the
        // account's life.
        // F-89: and to Help — the "não consigo entrar" F-68 was built for.
        AuthPhase.onboarding =>
            location == onboarding || isVerify(location) || location == help
                ? null
                : onboarding,
        // F-116: `/pendentes` never renders; a signed-in reader goes straight
        // to Para você, and so does a login that carried the token.
        AuthPhase.authed when location == PendingLinkRules.path =>
          PendingLinkRules.pendingTarget,
        AuthPhase.authed
            when location == login &&
                PendingLinkRules.targetFrom(query) != null =>
          PendingLinkRules.targetFrom(query),
        AuthPhase.authed =>
            anonymousOnlyRoutes.contains(location) ? home : null,
      };
}
