/// S-17 — which Edge Functions run WITHOUT the platform's `verify_jwt` gate is
/// written twice, on purpose: `.github/functions.sh` decides what CI deploys
/// with `--no-verify-jwt` (both projects), and `supabase/config.toml` decides
/// what the LOCAL stack serves that way — the stack the DB gate runs on since
/// T-94. Nothing compared them, and they had drifted: `send-push-notification`
/// (F-09) and `send-support-request` (F-68) shipped without the gate while the
/// local stack kept it on, so the gate exercised a door production does not
/// have.
///
/// The drift is silent in both directions. A function with the gate on locally
/// and off in production makes a test that SHOULD prove "our code refuses an
/// anonymous caller" pass on the platform's 401 instead; the opposite makes a
/// local caller with a new-model key (`sb_secret_…` on `apikey`, not a JWT)
/// pass where production answers 401 before the function runs. Since S-17 the
/// legacy JWT keys are disabled, so no key a cron or a function-to-function
/// call carries can satisfy the gate any more — which side a function is on
/// matters more, not less.
library;

import 'dart:io';

import 'package:test/test.dart';

import 'repo_files.dart';

/// The names in a `NAME="a b c"` assignment of `.github/functions.sh`.
Set<String> _shellList(String name) {
  final match = RegExp('^$name="([^"]*)"', multiLine: true)
      .firstMatch(repoFile('.github/functions.sh'));
  expect(match, isNotNull,
      reason: '`$name="…"` not found in .github/functions.sh. If it was '
          'renamed, rename it here too.');
  return match!.group(1)!.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toSet();
}

/// Each `[functions.<name>]` table of `supabase/config.toml` with its
/// `verify_jwt` value (null when the table does not set it: the CLI default,
/// which is ON).
Map<String, bool?> _configTables() {
  final lines = repoFile('supabase/config.toml').split('\n');
  final tables = <String, bool?>{};
  String? current;
  for (final raw in lines) {
    final line = raw.trim();
    if (line.startsWith('#') || line.isEmpty) continue;
    final header = RegExp(r'^\[functions\.([a-z0-9-]+)\]$').firstMatch(line);
    if (header != null) {
      current = header.group(1);
      tables[current!] = null;
      continue;
    }
    if (line.startsWith('[')) {
      current = null;
      continue;
    }
    final setting = RegExp(r'^verify_jwt\s*=\s*(true|false)$').firstMatch(line);
    if (current != null && setting != null) {
      tables[current] = setting.group(1) == 'true';
    }
  }
  return tables;
}

Set<String> _functionsOnDisk() => Directory(
        '${repoRoot().path}/supabase/functions')
    .listSync()
    .whereType<Directory>()
    .map((d) => d.uri.pathSegments.where((s) => s.isNotEmpty).last)
    .where((name) => !name.startsWith('_'))
    .toSet();

void main() {
  test('every function deployed without the gate is served without it locally',
      () {
    final config = _configTables();
    final missing = _shellList('FUNCTIONS_NO_JWT')
        .where((f) => config[f] != false)
        .toList()
      ..sort();
    expect(missing, isEmpty,
        reason: 'functions.sh deploys these with --no-verify-jwt, but '
            'supabase/config.toml does not say `verify_jwt = false` for them, '
            'so the local stack (the DB gate) serves them WITH the gate: '
            '$missing');
  });

  test('every function deployed with the gate keeps it locally', () {
    final config = _configTables();
    final off = _shellList('FUNCTIONS_WITH_JWT')
        .where((f) => config[f] == false)
        .toList()
      ..sort();
    expect(off, isEmpty,
        reason: 'functions.sh deploys these WITH the gate, but '
            'supabase/config.toml turns it off locally: $off');
  });

  test('the two lists name every function on disk exactly once', () {
    final noJwt = _shellList('FUNCTIONS_NO_JWT');
    final withJwt = _shellList('FUNCTIONS_WITH_JWT');
    expect(noJwt.intersection(withJwt), isEmpty);
    expect(noJwt.union(withJwt), _functionsOnDisk());
  });

  test('config.toml names no function that does not exist', () {
    final unknown = _configTables().keys.toSet().difference(_functionsOnDisk());
    expect(unknown, isEmpty);
  });
}
