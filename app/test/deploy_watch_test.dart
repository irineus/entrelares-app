// S-24 (09/12/2026) — the hourly watch over the PRODUCTION Pages project.
//
// `CLOUDFLARE_API_TOKEN_QA` is readable by every same-repo PR branch, and
// Cloudflare scopes `Pages Edit` to the whole account, so that token CAN
// deploy to `entrelares-web`. The owner chose detection over a second
// Cloudflare account: `web-deploy-watch.yml` runs `.github/deploy_watch.sh`
// hourly from `main` and alarms on any deployment that no `deploy-web` publish
// window explains.
//
// The JUDGEMENT is exercised on fixtures by `.github/deploy_watch_test.sh` in
// the `verify` job. These pin the half that can rot in silence: the watch's
// triggers and credentials, and the two NAMES it matches on — the job
// `deploy-web` and its step `Publish to Cloudflare Pages`. Rename either in
// `verify.yml` and every legitimate publish reads as a rogue one.
import 'dart:io';

import 'package:entrelares_app/env.dart';
import 'package:flutter_test/flutter_test.dart';

String _code(String source) => source
    .split(RegExp(r'\r?\n'))
    .where((line) => !line.trimLeft().startsWith('#'))
    .join('\n');

String _job(String workflow, String name) {
  final lines = workflow.split('\n');
  final start = lines.indexOf('  $name:');
  expect(start, isNot(-1), reason: 'job $name exists');
  final end = lines.indexWhere(
      (l) => RegExp(r'^  [a-z0-9-]+:$').hasMatch(l), start + 1);
  return lines.sublist(start, end == -1 ? lines.length : end).join('\n');
}

void main() {
  final watch =
      _code(File('../.github/workflows/web-deploy-watch.yml').readAsStringSync());
  final verify = _code(File('../.github/workflows/verify.yml').readAsStringSync());
  final script = _code(File('../.github/deploy_watch.sh').readAsStringSync());

  group('the watch runs from main, never from a branch', () {
    final on = watch.substring(watch.indexOf('\non:'), watch.indexOf('\npermissions:'));

    test('it is scheduled hourly and dispatchable, and nothing else', () {
      expect(on, contains('schedule:'));
      expect(on, contains('cron: "23 * * * *"'),
          reason: 'hourly (owner, 09/12/2026), off the top of the hour');
      expect(on, contains('workflow_dispatch:'));
      for (final trigger in ['push:', 'pull_request', 'workflow_run']) {
        expect(on, isNot(contains(trigger)),
            reason: 'a branch must never run the job that holds the '
                'production token, and a PR run proves nothing here');
      }
    });

    test('a manual run is a dry run unless told otherwise', () {
      final dryRun = on.substring(on.indexOf('dry_run:'));
      expect(dryRun.substring(0, dryRun.indexOf('lookback_hours:')),
          contains('default: true'));
    });

    test('it reads the PRODUCTION token inside `production`, filing no deployment',
        () {
      final job = _job(watch, 'watch');
      expect(job, contains('    environment:\n      name: production\n'
          '      deployment: false\n'));
      expect(job,
          contains(r'CLOUDFLARE_API_TOKEN: ${{ secrets.CLOUDFLARE_API_TOKEN }}'));
      // The issue body NAMES the QA token as the suspect; what matters is
      // that no step reads it.
      expect(job, isNot(contains('secrets.CLOUDFLARE_API_TOKEN_QA')),
          reason: 'the watch exists BECAUSE of the QA token; it never holds it');
    });

    test('it alerts the production Sentry, and the DSN cannot drift', () {
      expect(watch, contains('SENTRY_DSN_PROD: ${Env.prod.sentryDsn}'));
      expect(watch, contains('"rogue_deploy"'));
    });
  });

  group('what it matches on still exists in verify.yml', () {
    test('the publish job and step it trusts are the ones that publish', () {
      final deploy = _job(verify, 'deploy-web');
      expect(deploy, contains('- name: Publish to Cloudflare Pages\n'));
      expect(deploy, contains('--project-name=entrelares-web '));
      expect(script, contains('publish_job="deploy-web"'));
      expect(script, contains('publish_step="Publish to Cloudflare Pages"'));
      expect(script, contains('project="entrelares-web"'));
    });

    test('only a run of main, by push or dispatch, opens a legitimate window',
        () {
      expect(script, contains('.event == "push" or .event == "workflow_dispatch"'));
      expect(script, contains('.head_branch == "main"'));
      expect(script, contains(r'.head_repository.full_name == $repo'));
    });

    test('it never writes to Cloudflare', () {
      expect(RegExp(r'-X\s*(POST|PUT|PATCH|DELETE)').hasMatch(script), isFalse);
      expect(script, isNot(contains('wrangler')));
    });

    test('its judgement is proven on every PR', () {
      expect(_job(verify, 'verify'),
          contains('run: bash .github/deploy_watch_test.sh'));
    });
  });
}
