/// T-112 — when a restored session may route before its refresh answers.
///
/// Pilot lesson 1.1 refreshed EVERY restored session before routing: a
/// restored session proves nothing, because its refresh token may be dead on
/// the server. Measured in production (edge logs, 03/12/2026) that refresh is a
/// full round trip to GoTrue in us-west-2 — about 0.4 s from Porto Alegre on a
/// warm connection and several seconds on a cold one — paid under the splash on
/// every opening, including the reopening a minute after the last one.
///
/// What the refresh protects is the ACCESS token the next requests carry. A
/// JWT the server issued is verified statelessly until its `exp`, so while it
/// has time left the first screen's reads succeed whatever the refresh token's
/// fate; the refresh can run alongside them, and a refusal still lands on login
/// through the auth stream the app already obeys (lesson 1.1, second half).
/// Only a token that is expired, about to be, or dated by a clock we cannot
/// believe is refreshed BEFORE routing, as before.
///
/// Pure on purpose: the app reads the session and the clock; the decision and
/// its numbers live here, with a test.
library;

/// The access token must have at least this long left for the boot to route
/// before the refresh answers. Ten minutes covers the first screen's reads and
/// a device clock running a few minutes behind the server's — the one skew
/// that would make an expired token look alive here.
const bootRefreshMargin = Duration(minutes: 10);

/// The longest an access token can have left when it was just issued: GoTrue's
/// default JWT lifetime (one hour) plus a minute of slack. More than this means
/// the device clock is behind the server's by more than the slack, so the
/// remaining time is not a reading anybody can trust.
const accessTokenLifetimeMax = Duration(minutes: 61);

/// Whether a restored session must be refreshed BEFORE routing.
///
/// [expiresAt] is the access token's `exp` (server clock, seconds since the
/// epoch, as gotrue stores it); [now] is the device's clock. True when the
/// expiry is unknown, inside [bootRefreshMargin], or further away than a fresh
/// token could be.
bool mustRefreshBeforeRouting({required int? expiresAt, required DateTime now}) {
  if (expiresAt == null) return true;
  final remaining = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000,
          isUtc: true)
      .difference(now.toUtc());
  return remaining < bootRefreshMargin || remaining > accessTokenLifetimeMax;
}
