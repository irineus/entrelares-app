#!/usr/bin/env bash
# T-68 — a red `main` reaching a human, through the destination T-66 already
# stood up.
#
# WHY NOT THE PRODUCT'S OWN RAILS (the card's explicit trap):
#   * Resend is ONE shared account capped at 100/day and `send-auth-email` has
#     no fallback behind it (§5). An alert storm competing with sign-up
#     confirmations is the failure T-67 exists to prevent.
#   * Push hangs off an AFTER INSERT trigger on `notifications` (F-09), whose
#     rows are FAMILY data with ten pinned types. An ops alert is not a family
#     notification and must never enter that table.
# Neither name appears in this file, and a test in `web_channel_test` keeps it
# that way.
#
# WHY SENTRY AND NOT A SECOND NOTIFIER: the GitHub failure e-mail already
# arrives — measured on the 10/09 incident, 20 seconds after the run concluded.
# What it cannot do is stand out: in those same three days GitHub sent 13
# CI-failure e-mails, 10 of them routine PR noise. This one carries the
# exception type `PipelineFailure` in its subject and lands in the stream that
# already means "production is breaking" (runbook §13.5).
#
# The DSN is PUBLIC config by construction — it can only WRITE events, which is
# why it ships in every browser that loads the web channel (`env.dart`). It is
# passed in rather than repeated here, and `web_channel_test` pins the value in
# the workflow against `Env.prod.sentryDsn`.
set -euo pipefail

dsn="${1:?usage: ops_alert.sh <dsn> <failed jobs> <run url> <sha>}"
jobs="${2:?usage: ops_alert.sh <dsn> <failed jobs> <run url> <sha>}"
run_url="${3:?usage: ops_alert.sh <dsn> <failed jobs> <run url> <sha>}"
sha="${4:?usage: ops_alert.sh <dsn> <failed jobs> <run url> <sha> [published] [android_only]}"
# T-73: `true` when `smoke_web.sh` proved the commit is served, so the red came
# from a check AFTER the publish (the served CSP, T-73, or the browser cache,
# T-117). Absent means what it always meant.
published="${5:-}"
# T-79: `true` when `play-internal` is the ONLY red job — the web channel
# published, and naming web.entrelares.app would send the reader to the wrong
# console.
android_only="${6:-}"
# S-24: `rogue_deploy` when `web-deploy-watch` found a deployment of the
# production Pages project that no merge made. Then <failed jobs> names the
# watch and <sha> carries the DEPLOYMENT id, so the fingerprint groups per
# deployment: one alert each, never one per hourly run.
kind="${7:-}"
workflow="verify"
item="T-68"

# https://<key>@<host>/<project>
key="${dsn#https://}"; key="${key%%@*}"
rest="${dsn#*@}"; host="${rest%%/*}"; project="${rest##*/}"

event_id=$(cat /proc/sys/kernel/random/uuid | tr -d '-')
now=$(date -u +%Y-%m-%dT%H:%M:%S.000Z)
short="${sha:0:7}"

# PT-BR because a human reads it at whatever hour it fires, and this repo already
# writes its run summaries that way. Code and comments stay English.
if [ "$kind" = "rogue_deploy" ]; then
  workflow="web-deploy-watch"
  item="S-24"
  title="entrelares-web recebeu um deploy que nenhum merge fez ($short)"
  consequence="Um deploy no projeto Pages de PRODUÇÃO caiu fora da janela de todo deploy-web da main. Se for production, web.entrelares.app pode estar servindo código nunca mergeado: rollback no painel da Cloudflare e revogar o token usado (S-24)."
elif [ "$android_only" = "true" ]; then
  title="main vermelha em $short: $jobs — o Android não subiu para a Internal testing"
  consequence="O canal web NÃO foi afetado. A faixa Internal testing da Play segue com o build anterior; a Production só muda pelo play-promote, então nenhum usuário foi afetado."
elif [ "$published" = "true" ]; then
  title="main vermelha em $short: $jobs — web.entrelares.app publicou, mas o que serve falhou numa checagem de borda"
  consequence="O merge CHEGOU a web.entrelares.app. Uma checagem do que é SERVIDO ficou vermelha: script que a própria CSP bloqueia (T-73, injeção de borda até prova em contrário) ou código com cache no navegador, que segura o build anterior (T-117, Cache Rule da zona). O passo vermelho do deploy-web diz qual."
else
  title="main vermelha em $short: $jobs — web.entrelares.app não publicou"
  consequence="O merge NÃO chegou a web.entrelares.app. O canal segue servindo o build anterior."
fi

# The fingerprint carries the SHA on purpose. Grouping by job alone would make
# the SECOND incident land inside an existing issue, and an issue that is open
# but unresolved fires no new-issue alert — a silent alarm, which is the exact
# defect this item exists to close. One issue per failing commit; re-runs of the
# SAME commit group together, so an incident alerts once, not once per attempt.
event=$(jq -nc \
  --arg id "$event_id" --arg ts "$now" --arg title "$title" \
  --arg jobs "$jobs" --arg run "$run_url" --arg sha "$sha" --arg short "$short" \
  --arg consequence "$consequence" --arg workflow "$workflow" --arg item "$item" \
  '{
    event_id: $id, timestamp: $ts, platform: "other", level: "error",
    environment: "prod", logger: "ci",
    exception: { values: [ { type: "PipelineFailure", value: $title } ] },
    fingerprint: [ "ci", $workflow, $jobs, $sha ],
    tags: { channel: "ci", workflow: $workflow, job: $jobs, branch: "main", commit: $short },
    extra: {
      run_url: $run,
      consequencia: $consequence,
      item: $item
    }
  }')

printf '%s\n%s\n%s\n' \
  "$(jq -nc --arg id "$event_id" --arg ts "$now" '{event_id: $id, sent_at: $ts}')" \
  "$(jq -nc --argjson len "$(printf '%s' "$event" | wc -c)" '{type: "event", content_type: "application/json", length: $len}')" \
  "$event" > /tmp/ops_alert.envelope

# Auth in the QUERY and a `text/plain` body — the same shape the client uses and
# the runbook verifies by hand (§13.4). The envelope is written in binary-safe
# form above: a CRLF anywhere in it is rejected with
# `missing newline after header or payload`, which reads like a malformed JSON
# and is not one.
code=$(curl -sS --max-time 30 -o /tmp/ops_alert.out -w '%{http_code}' \
  -X POST -H 'Content-Type: text/plain;charset=UTF-8' \
  --data-binary @/tmp/ops_alert.envelope \
  "https://$host/api/$project/envelope/?sentry_key=$key&sentry_version=7")

if [ "$code" = "200" ]; then
  echo "Sentry aceitou o alerta ($(cat /tmp/ops_alert.out))."
  exit 0
fi

echo "::error title=Alerta não enviado::Sentry respondeu $code: $(cat /tmp/ops_alert.out)"
exit 1
