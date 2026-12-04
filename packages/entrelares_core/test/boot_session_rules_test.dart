import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 4, 12);
  int expIn(Duration d) => now.add(d).millisecondsSinceEpoch ~/ 1000;

  group('mustRefreshBeforeRouting (T-112)', () {
    test('a token with time left routes at once, the refresh runs alongside',
        () {
      expect(
          mustRefreshBeforeRouting(
              expiresAt: expIn(const Duration(minutes: 45)), now: now),
          isFalse);
      expect(
          mustRefreshBeforeRouting(
              expiresAt: expIn(const Duration(minutes: 11)), now: now),
          isFalse);
    });

    test('an expired token refreshes first — the common morning opening', () {
      expect(
          mustRefreshBeforeRouting(
              expiresAt: expIn(const Duration(hours: -3)), now: now),
          isTrue);
    });

    test('inside the margin refreshes first: the first reads need the time',
        () {
      expect(
          mustRefreshBeforeRouting(
              expiresAt: expIn(const Duration(minutes: 9)), now: now),
          isTrue);
      expect(
          mustRefreshBeforeRouting(
              expiresAt: expIn(bootRefreshMargin), now: now),
          isFalse,
          reason: 'exactly the margin left is enough');
    });

    test('an unknown expiry refreshes first', () {
      expect(mustRefreshBeforeRouting(expiresAt: null, now: now), isTrue);
    });

    test(
        'more time left than a fresh token carries means the clock is behind '
        '— not a reading to route on', () {
      expect(
          mustRefreshBeforeRouting(
              expiresAt: expIn(const Duration(minutes: 90)), now: now),
          isTrue);
      expect(
          mustRefreshBeforeRouting(
              expiresAt: expIn(accessTokenLifetimeMax), now: now),
          isFalse);
    });

    test('the device clock is compared in UTC whatever its zone', () {
      final local = now.toLocal();
      expect(
          mustRefreshBeforeRouting(
              expiresAt: expIn(const Duration(minutes: 30)), now: local),
          isFalse);
    });
  });
}
