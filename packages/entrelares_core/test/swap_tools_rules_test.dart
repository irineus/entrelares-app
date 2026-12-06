import 'package:entrelares_core/entrelares_core.dart';
import 'package:test/test.dart';

/// F-119 — the F-114 conveniences behind ONE key, each with its own token.
void main() {
  group('SwapToolsRules.locked', () {
    test('a free family meets the gate while the key is on', () {
      expect(SwapToolsRules.locked(premiumOnly: true, isPremium: false), isTrue);
    });

    test('Premium (a trial included — the caller computes it) passes', () {
      expect(SwapToolsRules.locked(premiumOnly: true, isPremium: true), isFalse);
    });

    test('the operator turned the key off: nobody is gated', () {
      expect(
          SwapToolsRules.locked(premiumOnly: false, isPremium: false), isFalse);
    });

    test('a failed entitlement read keeps the door open (no wrongful block)',
        () {
      expect(SwapToolsRules.locked(premiumOnly: true, isPremium: null), isFalse);
    });
  });

  test('one token per feature, each a gate the ask and the funnel know', () {
    expect(SwapToolsRules.gates, {
      'swap-preview',
      'swap-summary',
      'swap-approve-all',
    });
    for (final gate in SwapToolsRules.gates) {
      expect(PremiumAskRules.gates, contains(gate));
      expect(PremiumAskRules.normalizeGate(gate), gate);
      expect(PremiumAskRules.gateLabelKey(gate),
          isNot(K.notifRenderPremiumGateFamily),
          reason: '"$gate" would be asked for as "a família"');
      // A gate token is an analytics prop value too (premium-gate-click).
      expect(
          AnalyticsCatalog.filterProps(
              AnalyticsEvents.premiumGateClick, {'gate': gate}),
          {'gate': gate});
    }
  });

  test('the door lands on the plan page with its gate (U-35)', () {
    expect(SwapToolsRules.planLocation(SwapToolsRules.approveAllGate),
        '/family/plan?gate=swap-approve-all');
  });

  test('the key is read with the seeded default: on', () {
    expect(const PublicSettings({}).swapToolsPremiumOnly, isTrue);
    expect(
        const PublicSettings({'swap_tools.premium_only': 'false'})
            .swapToolsPremiumOnly,
        isFalse);
  });
}
