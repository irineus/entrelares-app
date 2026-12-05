/// F-116 — `/pendentes`: the link that lands on the answers.
///
/// What this suite holds: the link never renders, a signed-out reader is sent
/// to a login that CARRIES the destination in its own URL, the sign-in lands
/// on Para você, and the carried destination is a token of a closed set — a
/// hand-written `?next=` cannot make the login an open redirect.
library;

import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

void main() {
  const pending = PendingLinkRules.path;
  const target = PendingLinkRules.pendingTarget;

  group('the address', () {
    test('is /pendentes and lands on Notificações → Para você', () {
      expect(pending, '/pendentes');
      expect(target, '/notifications?tab=incoming');
      expect(PendingLinkRules.loginWithNext, '/login?next=pendentes');
    });

    test('is built on the environment\'s web origin, with nothing else in it',
        () {
      // §3/T-66: a URL is copied everywhere — no token, id or name rides in
      // it; who sees what is the reader's own session.
      expect(PendingLinkRules.linkOn('https://web.entrelares.app'),
          'https://web.entrelares.app/pendentes');
      expect(Uri.parse(PendingLinkRules.linkOn('https://web.entrelares.app'))
          .hasQuery, isFalse);
    });
  });

  group('signed in', () {
    test('the link goes straight to Para você — it never renders', () {
      expect(RouteRules.redirect(phase: AuthPhase.authed, location: pending),
          target);
    });

    test('a login that carried the token lands on Para você', () {
      expect(
          RouteRules.redirect(
              phase: AuthPhase.authed,
              location: RouteRules.login,
              query: const {'next': 'pendentes'}),
          target);
    });

    test('an unknown token is ignored — never an open redirect', () {
      for (final next in [
        'https://evil.example',
        '//evil.example',
        '/family/delete',
        'notifications',
        '',
      ]) {
        expect(
            RouteRules.redirect(
                phase: AuthPhase.authed,
                location: RouteRules.login,
                query: {'next': next}),
            RouteRules.home,
            reason: 'next=$next is not in the closed set');
      }
    });

    test('the token is read on the LOGIN only (decided 05/12/2026)', () {
      // Criar conta / Esqueci a senha do not carry the destination: whoever
      // reaches /pendentes without an account cannot be a request's target
      // (a pending member is never a swap counterpart, F-56).
      expect(
          RouteRules.redirect(
              phase: AuthPhase.authed,
              location: RouteRules.register,
              query: const {'next': 'pendentes'}),
          RouteRules.home);
      // And a real screen with a stray `next` is left alone.
      expect(
          RouteRules.redirect(
              phase: AuthPhase.authed,
              location: '/family',
              query: const {'next': 'pendentes'}),
          isNull);
    });
  });

  group('signed out', () {
    test('the link is sent to a login that carries the destination', () {
      expect(RouteRules.redirect(phase: AuthPhase.anon, location: pending),
          PendingLinkRules.loginWithNext);
    });

    test('that login is public — the URL stays as the browser shows it', () {
      final login = Uri.parse(PendingLinkRules.loginWithNext);
      expect(
          RouteRules.redirect(
              phase: AuthPhase.anon,
              location: login.path,
              query: login.queryParameters),
          isNull);
    });

    test('the login says why the reader is there — only for this token', () {
      expect(PendingLinkRules.showsLoginNote(const {'next': 'pendentes'}),
          isTrue);
      expect(PendingLinkRules.showsLoginNote(const {}), isFalse);
      expect(PendingLinkRules.showsLoginNote(const {'next': 'outra'}), isFalse);
    });
  });

  group('elsewhere', () {
    test('the gate routes nothing, and onboarding stays confined', () {
      expect(RouteRules.redirect(phase: AuthPhase.gate, location: pending),
          isNull);
      expect(
          RouteRules.redirect(phase: AuthPhase.onboarding, location: pending),
          RouteRules.onboarding);
    });
  });

  group('the arrival event (T-78)', () {
    test('each step is named by the same question the redirect answers', () {
      expect(
          PendingLinkRules.stepFor(phase: AuthPhase.authed, location: pending),
          'open-in');
      expect(PendingLinkRules.stepFor(phase: AuthPhase.anon, location: pending),
          'open-out');
      expect(
          PendingLinkRules.stepFor(
              phase: AuthPhase.authed,
              location: RouteRules.login,
              query: const {'next': 'pendentes'}),
          'after-login');
    });

    test('nothing else is a step', () {
      expect(
          PendingLinkRules.stepFor(
              phase: AuthPhase.anon,
              location: RouteRules.login,
              query: const {'next': 'pendentes'}),
          isNull,
          reason: 'the login itself is not an arrival — open-out already '
              'counted it');
      expect(
          PendingLinkRules.stepFor(
              phase: AuthPhase.authed, location: RouteRules.login),
          isNull);
      expect(
          PendingLinkRules.stepFor(
              phase: AuthPhase.onboarding, location: pending),
          isNull);
      expect(
          PendingLinkRules.stepFor(phase: AuthPhase.authed, location: '/'),
          isNull);
    });

    test('every step is a token the catalogue lets through', () {
      for (final step in [
        PendingLinkRules.stepOpenSignedIn,
        PendingLinkRules.stepOpenSignedOut,
        PendingLinkRules.stepAfterLogin,
      ]) {
        expect(
            AnalyticsCatalog.filterProps(
                AnalyticsEvents.pendingLink, {'step': step}),
            {'step': step});
      }
    });
  });
}
