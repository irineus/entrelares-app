#!/usr/bin/env bash
# S-24 — a deployment of the PRODUCTION Pages project that no merge made.
#
# WHY THIS EXISTS: Cloudflare scopes `Cloudflare Pages Edit` to a whole
# ACCOUNT, never to one project, so `CLOUDFLARE_API_TOKEN_QA` — a repo-level
# secret every same-repo PR branch can read — can deploy to `entrelares-web`
# (web.entrelares.app) if a workflow edited on a branch tells it to. The only
# PREVENTION is a second Cloudflare account; the owner chose DETECTION instead
# (09/12/2026): this script, run hourly from `main` by `web-deploy-watch.yml`.
#
# WHAT IT TRUSTS, and what it does not:
#   * NOT the deployment's `commit_hash`/`branch` metadata — `wrangler pages
#     deploy --commit-hash` writes whatever it is told;
#   * NOT `build-id.txt` — a rogue bundle stamps any sha it likes;
#   * the TIME WINDOW of the step `Publish to Cloudflare Pages` of a
#     `deploy-web` job, in a `verify` run on `main` started by `push` or
#     `workflow_dispatch`. GitHub writes those timestamps, and no PR branch can
#     produce a run with that event on `main` without merging.
# Every deployment created since the cutoff must fall inside exactly one such
# window, and each window may hold at most one deployment (a rogue deploy timed
# to land inside a legitimate publish would otherwise hide behind it).
#
# Output: `deploy_watch_findings.json` (array, possibly empty) and the run
# summary. A finding is NOT an exit 1 here — the workflow's alert step decides
# what is new. A read failure IS: a watch that cannot see must go red
# (the owner reads the red run's e-mail; owner, 09/12/2026).
set -euo pipefail

project="entrelares-web"
publish_step="Publish to Cloudflare Pages"
publish_job="deploy-web"
slack=60   # seconds of clock skew allowed around a publish step

if [ -z "${CLOUDFLARE_API_TOKEN:-}" ] || [ -z "${CLOUDFLARE_ACCOUNT_ID:-}" ]; then
  echo "::error title=web-deploy-watch::CLOUDFLARE_API_TOKEN ou CLOUDFLARE_ACCOUNT_ID vazio no Environment production — o vigia está CEGO (S-24)"
  exit 1
fi
repo="${GITHUB_REPOSITORY:?}"
since="${WATCH_SINCE:?WATCH_SINCE (ISO-8601) is required}"
lookback_hours="${WATCH_LOOKBACK_HOURS:-48}"
summary="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
findings_file="${DEPLOY_WATCH_FINDINGS:-deploy_watch_findings.json}"

now=$(date -u +%s)
since_epoch=$(date -u -d "$since" +%s)
cutoff=$(( now - lookback_hours * 3600 ))
[ "$since_epoch" -gt "$cutoff" ] && cutoff=$since_epoch

work=$(mktemp -d)
cf() {
  curl -sS --fail-with-body --max-time 30 \
    -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
    "https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/pages/projects/$project$1"
}
# Cloudflare: `2026-12-09T10:00:00.123456Z`; GitHub: `2026-12-09T10:00:00Z`.
jq_ts='def ts: sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdateiso8601;'

# ── 1. The deployments, newest first, back to the cutoff ─────────────────────
: > "$work/deployments.jsonl"
page=1
while :; do
  cf "/deployments?per_page=25&page=$page" > "$work/page.json"
  jq -e '.success == true' "$work/page.json" > /dev/null \
    || { echo "::error title=web-deploy-watch::a API da Cloudflare recusou a listagem: $(jq -c '.errors' "$work/page.json")"; exit 1; }
  jq -c "$jq_ts"' .result[] | {id, short_id, created_on, environment,
           branch: (.deployment_trigger.metadata.branch // null),
           url, aliases, t: (.created_on | ts)}' "$work/page.json" >> "$work/deployments.jsonl"
  count=$(jq '.result | length' "$work/page.json")
  oldest=$(jq -r "$jq_ts"' [.result[].created_on | ts] | min // 0' "$work/page.json")
  if [ "$count" -lt 25 ] || [ "$oldest" -lt "$cutoff" ] || [ "$page" -ge 40 ]; then break; fi
  page=$((page + 1))
done

# The deployment SERVING web.entrelares.app is judged whatever its age, as long
# as it is younger than WATCH_SINCE: a rogue canonical older than the lookback
# would mean the watch was down when it landed.
cf "" > "$work/project.json"
jq -e '.success == true' "$work/project.json" > /dev/null \
  || { echo "::error title=web-deploy-watch::a API da Cloudflare recusou o projeto: $(jq -c '.errors' "$work/project.json")"; exit 1; }
jq -c "$jq_ts"' .result.canonical_deployment // empty | {id, short_id, created_on, environment,
         branch: (.deployment_trigger.metadata.branch // null),
         url, aliases, t: (.created_on | ts), canonical: true}' "$work/project.json" > "$work/canonical.json"

jq -s --argjson cutoff "$cutoff" --argjson since "$since_epoch" --slurpfile canon "$work/canonical.json" '
  (map(select(.t >= $cutoff))
   + [ $canon[] | select(.t >= $since) ])
  | group_by(.id) | map(.[0] + {canonical: (any(.[]; .canonical == true))})
' "$work/deployments.jsonl" > "$work/judged.json"

judged=$(jq 'length' "$work/judged.json")
if [ "$judged" -eq 0 ]; then
  {
    echo "### web-deploy-watch: nenhum deploy de \`$project\` desde $(date -u -d @"$cutoff" +%FT%TZ)"
    echo "Nada a conferir nesta rodada."
  } >> "$summary"
  echo '[]' > "$findings_file"
  exit 0
fi

# ── 2. The legitimate publish windows ────────────────────────────────────────
# Runs created up to a day before the oldest judged deployment: a publish waits
# behind three gates and can start long after its run was created.
oldest_judged=$(jq '[.[].t] | min' "$work/judged.json")
runs_since=$(date -u -d @"$(( oldest_judged - 86400 ))" +%Y-%m-%dT%H:%M:%SZ)
gh api --paginate \
  "repos/$repo/actions/workflows/verify.yml/runs?branch=main&per_page=100&created=%3E%3D$runs_since" \
  > "$work/runs.json"
jq -r --arg repo "$repo" '.workflow_runs[]
  | select((.event == "push" or .event == "workflow_dispatch")
           and .head_branch == "main"
           and .head_repository.full_name == $repo)
  | .id' "$work/runs.json" | sort -u > "$work/run_ids.txt"

: > "$work/windows.jsonl"
while read -r run_id; do
  [ -n "$run_id" ] || continue
  gh api --paginate "repos/$repo/actions/runs/$run_id/jobs?filter=all&per_page=100" \
    | jq -c --arg job "$publish_job" --arg step "$publish_step" --argjson now "$now" --arg run "$run_id" \
        "$jq_ts"' .jobs[] | select(.name == $job) as $j
         | $j.steps[]? | select(.name == $step and .started_at != null)
         | {run: $run, job: $j.id, attempt: $j.run_attempt,
            start: (.started_at | ts),
            end: (if .completed_at then (.completed_at | ts) else $now end)}' \
    >> "$work/windows.jsonl"
done < "$work/run_ids.txt"

# ── 3. Match ─────────────────────────────────────────────────────────────────
jq -n --slurpfile d "$work/judged.json" --slurpfile w "$work/windows.jsonl" --argjson slack "$slack" '
  ($d[0]) as $deps | $w as $wins
  | [ $deps[] | . as $dep
      | ([ $wins[] | select($dep.t >= .start - $slack and $dep.t <= .end + $slack) ]) as $hits
      | $dep + {windows: $hits} ]
  | . as $matched
  | [ $matched[]
      | . as $m
      | if ($m.windows | length) == 0 then $m + {reason: "fora de qualquer janela de deploy-web da main"}
        elif ([ $matched[] | select(any(.windows[]; . as $x | $m.windows | any(. == $x))) ] | length) > 1
          then $m + {reason: "mais de um deploy na mesma janela de deploy-web"}
        else empty end
      | del(.windows, .t) ]
' > "$findings_file"

found=$(jq 'length' "$findings_file")
{
  echo "### web-deploy-watch: $judged deploy(s) de \`$project\` conferido(s), $found fora do lugar"
  echo "Janela: desde $(date -u -d @"$cutoff" +%FT%TZ) · janelas legítimas de \`$publish_job\`: $(wc -l < "$work/windows.jsonl" | tr -d ' ')"
  echo
  echo "| Deploy | Criado | Ambiente | Branch (metadado) | Situação |"
  echo "|---|---|---|---|---|"
  jq -r --slurpfile f "$findings_file" '.[] | . as $d
    | ([ $f[0][] | select(.id == $d.id) ][0].reason // "ok — dentro de uma janela de deploy-web") as $r
    | "| `\(.short_id)`\(if .canonical then " (servindo)" else "" end) | \(.created_on) | \(.environment) | \(.branch // "—") | \($r) |"' \
    "$work/judged.json"
} >> "$summary"
