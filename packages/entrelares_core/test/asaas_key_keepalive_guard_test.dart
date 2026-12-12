/// T-120 (12/12/2026) — the weekly read that keeps the production Asaas API
/// key alive, pinned where the cheapest lane can see it.
///
/// Asaas disables a key nobody used for 3 months and expires it for good at 6.
/// `billing-checkout` is the only other caller, and only on a web subscription
/// or a cancel, so on 06/12/2026 the production key went dark three months
/// after the last checkout. `weekly-bulletin` now reads the account's status
/// every Monday. What can rot without any lane noticing — the DB gate has no
/// Asaas key and no Asaas mock, so it only ever sees `not_configured`:
///
///   · the call moving AFTER the kill switch: switching the bulletin off would
///     silently bring the expiry back;
///   · a dry run starting to call Asaas (the gate renders through dry runs);
///   · the read becoming a write, or a read of money;
///   · the sandbox default drifting from `billing-checkout`'s — one environment
///     would keep alive a key the checkout does not use;
///   · the key reaching a log line.
library;

import 'package:test/test.dart';

import 'mirrors/repo_files.dart';

const _probePath = 'supabase/functions/weekly-bulletin/asaas_key.ts';
const _bulletinPath = 'supabase/functions/weekly-bulletin/index.ts';
const _checkoutPath = 'supabase/functions/billing-checkout/index.ts';

/// The source without its comments, so prose that NAMES a rule is not read as
/// code that breaks it.
String _code(String source) => source
    .split('\n')
    .where((line) {
      final t = line.trimLeft();
      return !(t.startsWith('//') || t.startsWith('*') || t.startsWith('/**'));
    })
    .join('\n');

void main() {
  final probe = _code(repoFile(_probePath));
  final bulletin = _code(repoFile(_bulletinPath));
  final checkout = _code(repoFile(_checkoutPath));

  test('the read is the registration status — no money, nothing written', () {
    expect(probe, contains('ASAAS_KEY_PROBE_PATH = "/myAccount/status/"'));
    expect(probe, contains('method: "GET"'));
    expect(probe, isNot(contains('/finance')),
        reason: 'the owner chose a read that carries no financial figure');
    for (final verb in ['"POST"', '"PUT"', '"DELETE"', '"PATCH"']) {
      expect(probe, isNot(contains(verb)), reason: 'the keep-alive only reads');
    }
  });

  test('the sandbox default is the one billing-checkout uses', () {
    final def = RegExp(r'"(https://api-sandbox\.asaas\.com/v3)"');
    final inProbe = def.firstMatch(probe)?.group(1);
    final inCheckout = def.firstMatch(checkout)?.group(1);
    expect(inProbe, isNotNull, reason: '$_probePath lost its sandbox default');
    expect(inCheckout, isNotNull,
        reason: '$_checkoutPath lost its sandbox default');
    expect(inProbe, inCheckout);
    expect(probe, contains('env("ASAAS_API_URL")'),
        reason: 'production opts in to the real API through ASAAS_API_URL, '
            'exactly like the checkout');
  });

  test('every real run reads the key BEFORE the kill switch; a dry run never',
      () {
    final call = bulletin.indexOf('await checkAsaasKey(');
    final killSwitch = bulletin.indexOf('p_key: SWITCH_KEY');
    expect(call, greaterThan(-1), reason: '$_bulletinPath no longer calls it');
    expect(killSwitch, greaterThan(-1));
    expect(call, lessThan(killSwitch),
        reason: 'turning the bulletin off must not let the key expire again');
    expect(bulletin, contains('dryRun ? undefined : await checkAsaasKey('),
        reason: 'a dry run (the DB gate) must never call Asaas');
    expect('await checkAsaasKey('.allMatches(bulletin).length, 1);
  });

  test('a refused key still reaches the operator with the bulletin off', () {
    final off = bulletin.indexOf('if (enabled === false) {');
    expect(off, greaterThan(-1));
    final branch = bulletin.substring(off, bulletin.indexOf('return json({ skipped: "disabled"', off));
    expect(branch, contains('needsAlert(asaas)'));
    expect(branch, contains('sendToOperator('));
  });

  test('the key never reaches a log line', () {
    final logs = RegExp(r'console\.(log|warn|error)\(([^;]*)\);')
        .allMatches('$probe\n$bulletin')
        .map((m) => m.group(2)!);
    for (final line in logs) {
      expect(line, isNot(contains('ASAAS_API_KEY')));
      expect(line, isNot(contains('access_token')));
      expect(line, isNot(contains('key}')));
    }
  });
}
