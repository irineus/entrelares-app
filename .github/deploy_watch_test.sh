#!/usr/bin/env bash
# S-24 — the deploy watch judged on fixtures, with `curl` and `gh` stubbed.
#
# The watch runs only from `main`, inside the `production` Environment, so no
# PR can exercise it against the real APIs — and a watch whose matcher is wrong
# is either an hourly false alarm or, worse, a green over a rogue deploy (the
# vacuous green T-58 is about). This proves the JUDGEMENT on every PR, in
# seconds, in the `verify` job: what counts as a legitimate publish window,
# what does not, and that a watch that cannot read goes red.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(mktemp -d)
fails=0

# ── stubs ────────────────────────────────────────────────────────────────────
mkdir -p "$root/bin"
cat > "$root/bin/curl" <<'STUB'
#!/usr/bin/env bash
out=""; url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -H|-w|-X|--max-time|--data-binary) shift 2 ;;
    http*) url="$1"; shift ;;
    *) shift ;;
  esac
done
if [[ "$url" == */envelope/* ]]; then
  echo '{"id":"stub"}' > "$out"; printf '200'; exit 0
fi
if [ -f "$FIX/curl_fail" ]; then
  echo '{"success":false,"errors":[{"code":10000,"message":"Authentication error"}]}'; exit 22
fi
if [[ "$url" == */deployments\?* ]]; then
  page=$(sed -E 's/.*[?&]page=([0-9]+).*/\1/' <<< "$url")
  cat "$FIX/deployments_$page.json" 2>/dev/null || echo '{"success":true,"result":[]}'
else
  cat "$FIX/project.json"
fi
STUB
cat > "$root/bin/gh" <<'STUB'
#!/usr/bin/env bash
url="${*: -1}"
if [[ "$url" == */actions/workflows/verify.yml/runs* ]]; then cat "$FIX/runs.json"; exit 0; fi
if [[ "$url" =~ /actions/runs/([0-9]+)/jobs ]]; then
  cat "$FIX/jobs_${BASH_REMATCH[1]}.json" 2>/dev/null || echo '{"jobs":[]}'; exit 0
fi
echo "unexpected gh call: $*" >&2; exit 1
STUB
chmod +x "$root/bin/curl" "$root/bin/gh"

# ── fixture builders ─────────────────────────────────────────────────────────
dep() { # id created_on environment branch
  jq -nc --arg id "$1" --arg c "$2" --arg e "$3" --arg b "$4" \
    '{id: $id, short_id: ($id[0:8]), created_on: $c, environment: $e,
      deployment_trigger: {type: "ad_hoc", metadata: {branch: $b}},
      url: ("https://" + $id[0:8] + ".entrelares-web.pages.dev"), aliases: null}'
}
win() { # run job attempt start end
  jq -nc --arg s "$4" --arg e "$5" --argjson j "$2" --argjson a "$3" \
    '{id: $j, name: "deploy-web", run_attempt: $a,
      steps: [ {name: "Build web (production config)", started_at: $s, completed_at: $s},
               {name: "Publish to Cloudflare Pages", started_at: $s, completed_at: $e} ]}'
}
# `setup` runs in THIS shell (never at the end of a pipe, where it would set
# FIX in a subshell); the deployments are piped into `deployments` after it.
setup() { FIX="$root/$1"; export FIX; mkdir -p "$FIX"; }
deployments() { jq -sc '{success: true, result: .}' > "$FIX/deployments_1.json"; }
canonical() { jq -c '{success: true, result: {name: "entrelares-web", canonical_deployment: .}}' > "$FIX/project.json"; }
runs() { # jsonl of {id,event,head_branch} on stdin
  jq -sc '{workflow_runs: map(. + {head_repository: {full_name: "irineus/entrelares-app"}})}' > "$FIX/runs.json"
}
jobs() { jq -sc '{jobs: .}' > "$FIX/jobs_$1.json"; }

run_watch() { # lookback_hours → exit code; findings in $FIX/findings.json
  PATH="$root/bin:$PATH" \
  CLOUDFLARE_API_TOKEN="stub" CLOUDFLARE_ACCOUNT_ID="acc" \
  GITHUB_REPOSITORY="irineus/entrelares-app" \
  WATCH_SINCE="2026-01-01T00:00:00Z" WATCH_LOOKBACK_HOURS="$1" \
  GITHUB_STEP_SUMMARY="$FIX/summary.md" DEPLOY_WATCH_FINDINGS="$FIX/findings.json" \
    bash "$here/deploy_watch.sh" > "$FIX/out.log" 2>&1
}
expect() { # description actual expected
  if [ "$2" = "$3" ]; then echo "ok   — $1"
  else echo "FAIL — $1: got [$2], want [$3]"; fails=$((fails + 1)); fi
}
flagged() { jq -r '[.[].short_id] | sort | join(",")' "$FIX/findings.json"; }

# Two legitimate publishes from `main` (a push, and a dispatch on its 2nd attempt).
legit_runs() {
  { echo '{"id":1,"event":"push","head_branch":"main"}'
    echo '{"id":2,"event":"workflow_dispatch","head_branch":"main"}'
    echo '{"id":3,"event":"pull_request","head_branch":"feature/x"}'
    echo '{"id":4,"event":"push","head_branch":"feature/main-lookalike"}'
  } | runs
  win 1 11 1 2026-03-10T10:00:00Z 2026-03-10T10:01:00Z | jobs 1
  { win 2 21 1 2026-03-11T12:00:00Z 2026-03-11T12:00:20Z
    win 2 22 2 2026-03-11T12:30:00Z 2026-03-11T12:31:00Z; } | jobs 2
  # A PR run and a non-main push that publish at 15:00 — never a legitimate window.
  win 3 31 1 2026-03-12T15:00:00Z 2026-03-12T15:01:00Z | jobs 3
  win 4 41 1 2026-03-12T15:00:00Z 2026-03-12T15:01:00Z | jobs 4
}
D1=aaaaaaaa-0000-0000-0000-000000000001
D2=bbbbbbbb-0000-0000-0000-000000000002
D3=cccccccc-0000-0000-0000-000000000003
D4=dddddddd-0000-0000-0000-000000000004

# ── cases ────────────────────────────────────────────────────────────────────
setup clean
{ dep $D1 2026-03-10T10:00:30.123456Z production main
  dep $D2 2026-03-11T12:30:40.5Z production main; } | deployments
dep $D2 2026-03-11T12:30:40.5Z production main | canonical
legit_runs
run_watch 100000 && rc=0 || rc=$?
expect "every deploy inside a main publish window: green, nothing flagged" "$rc:$(flagged)" "0:"

setup rogue
{ dep $D3 2026-03-12T15:00:30Z production main
  dep $D1 2026-03-10T10:00:30.123456Z production main; } | deployments
dep $D3 2026-03-12T15:00:30Z production main | canonical
legit_runs
run_watch 100000 && rc=0 || rc=$?
expect "a deploy only a PR run (or a non-main push) could have made is flagged, whatever its metadata says" \
  "$rc:$(flagged)" "0:cccccccc"
expect "the reason names it" "$(jq -r '.[0].reason' "$FIX/findings.json")" "fora de qualquer janela de deploy-web da main"
expect "the serving deployment is marked" "$(jq -r '.[0].canonical' "$FIX/findings.json")" "true"

setup twin
{ dep $D1 2026-03-10T10:00:30.123456Z production main
  dep $D4 2026-03-10T10:00:50Z preview evil; } | deployments
dep $D1 2026-03-10T10:00:30.123456Z production main | canonical
legit_runs
run_watch 100000 && rc=0 || rc=$?
expect "a second deploy hiding inside a legitimate window flags both" "$rc:$(flagged)" "0:aaaaaaaa,dddddddd"

setup canonical_old
: | deployments
dep $D3 2026-03-12T15:00:30Z production main | canonical
legit_runs
run_watch 1 && rc=0 || rc=$?
expect "a rogue SERVING deployment older than the lookback is still judged" "$rc:$(flagged)" "0:cccccccc"

setup quiet
: | deployments
dep $D2 2026-03-11T12:30:40.5Z production main | canonical
legit_runs
run_watch 1 && rc=0 || rc=$?
expect "nothing new and a legitimate canonical: green, nothing flagged" "$rc:$(flagged)" "0:"

setup blind
dep $D1 2026-03-10T10:00:30Z production main | deployments
dep $D1 2026-03-10T10:00:30Z production main | canonical
legit_runs
touch "$FIX/curl_fail"
run_watch 100000 && rc=0 || rc=$?
expect "a watch that cannot read Cloudflare goes RED" "$([ "$rc" -ne 0 ] && echo red || echo green)" "red"

FIX="$root/notoken"; mkdir -p "$FIX"
PATH="$root/bin:$PATH" CLOUDFLARE_API_TOKEN="" CLOUDFLARE_ACCOUNT_ID="acc" GITHUB_REPOSITORY="o/r" \
  WATCH_SINCE="2026-01-01T00:00:00Z" GITHUB_STEP_SUMMARY=/dev/null DEPLOY_WATCH_FINDINGS="$FIX/f.json" \
  bash "$here/deploy_watch.sh" > /dev/null 2>&1 && rc=0 || rc=$?
expect "an empty token is RED, never a silent green" "$([ "$rc" -ne 0 ] && echo red || echo green)" "red"

# The Sentry envelope of a rogue deploy groups per DEPLOYMENT, under the watch's name.
PATH="$root/bin:$PATH" bash "$here/ops_alert.sh" \
  "https://key@o1.ingest.us.sentry.io/42" "web-deploy-watch" "https://run" "$D3" "" "" "rogue_deploy" > /dev/null
event=$(sed -n 3p /tmp/ops_alert.envelope)
expect "the rogue-deploy alert is fingerprinted per deployment" \
  "$(jq -c '.fingerprint' <<< "$event")" "[\"ci\",\"web-deploy-watch\",\"web-deploy-watch\",\"$D3\"]"
expect "and names S-24" "$(jq -r '.extra.item' <<< "$event")" "S-24"
PATH="$root/bin:$PATH" bash "$here/ops_alert.sh" \
  "https://key@o1.ingest.us.sentry.io/42" "deploy-web" "https://run" "abcdef1234" > /dev/null
event=$(sed -n 3p /tmp/ops_alert.envelope)
expect "a red main still alerts exactly as before (T-68)" \
  "$(jq -c '[.fingerprint, .extra.item]' <<< "$event")" '[["ci","verify","deploy-web","abcdef1234"],"T-68"]'

if [ "$fails" -gt 0 ]; then
  echo "::error title=deploy_watch_test::$fails asserção(ões) falharam — o vigia do S-24 julga errado"
  exit 1
fi
echo "deploy_watch_test: todas as asserções passaram."
