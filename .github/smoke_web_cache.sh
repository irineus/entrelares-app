#!/usr/bin/env bash
# T-117 — a publish reaches the browser at once: no code file the build ships
# may be cached by the browser.
#
# T-68 proves the edge SERVES the new commit (`build-id.txt`). That was true on
# 05/12/2026 while the owner's phone kept running the previous build for hours:
# `main.dart.js` reached the browser with `max-age=14400`. The Pages origin says
# `max-age=0, must-revalidate` (measured on `entrelares-web.pages.dev`); the
# zone `entrelares.app` raised it, because Cloudflare's Browser Cache TTL
# (default 4 h) OVERRIDES any origin max-age lower than itself. It hit every
# `.js` — `main.dart.js`, `flutter.js`, `canvaskit/*.js` — while
# `canvaskit.wasm` arrived fresh: across a Flutter upgrade, an old engine script
# beside a new wasm is a web app that does not boot. The fix lives at the edge (a
# Cache Rule on the app's hosts: Browser TTL = respect origin); this is the
# guard that the fix stays in place.
#
# SHAPED AROUND THREE TRAPS:
#   * It reads the header ON THE WIRE, never `_headers`: the source file already
#     said the right thing while the browser got 4 h. A check against the source
#     agrees with itself.
#   * The file list comes from the BUILD it is checking (every `.js`, `.mjs` and
#     `.wasm` under it), not from a hand list: a file Flutter adds in its next
#     version is checked the day it ships. `firebasejs/` is skipped — its URL
#     carries the SDK version, so `immutable` there is right (see `_headers`).
#   * `_redirects` answers **200 with index.html** for a path that is not
#     published (T-68). A code file served as `text/html` is therefore a file
#     this script did NOT read, and it goes red — as does a run that read
#     nothing, or that never read `main.dart.js` (T-58: a guard must prove it
#     looked).
#
# Usage: smoke_web_cache.sh <https://host> <build/web dir>
# SMOKE_CACHE_MAX_AGE: the largest browser max-age accepted (default 0, owner).
# SMOKE_CACHE_LEVEL=warning: report and exit 0 (the QA lane, whose custom domain
# is not part of what a merge promises).
set -euo pipefail

host="${1:?usage: smoke_web_cache.sh <https://host> <build/web dir>}"
build="${2:?usage: smoke_web_cache.sh <https://host> <build/web dir>}"
max_age="${SMOKE_CACHE_MAX_AGE:-0}"
level="${SMOKE_CACHE_LEVEL:-error}"

if [ ! -d "$build" ]; then
  echo "::$level title=Cache do canal web::diretório de build inexistente: $build"
  [ "$level" = "warning" ] && exit 0
  exit 1
fi

mapfile -t files < <(cd "$build" && find . -type f \( -name '*.js' -o -name '*.mjs' -o -name '*.wasm' \) \
  -not -path './firebasejs/*' | sed 's|^\./||' | LC_ALL=C sort)

checked=()
violations=()
saw_main=false
work=$(mktemp -d)

for file in "${files[@]}"; do
  # HEAD is enough: the header is the whole question, and `main.dart.js` is
  # megabytes. The query busts the EDGE cache only; what the browser is told is
  # the edge's Cache-Control, which this reads.
  if ! curl -sS -I --max-time 20 --retry 3 \
      -H 'Cache-Control: no-cache' -H 'Pragma: no-cache' \
      -o "$work/head" "$host/$file?cb=$(date +%s%N)"; then
    violations+=("\`/$file\`: a requisição falhou")
    continue
  fi
  head=$(tr -d '\r' < "$work/head" | tr '[:upper:]' '[:lower:]')

  ctype=$(sed -n 's/^content-type:[[:space:]]*//p' <<< "$head" | tail -n 1)
  case "$ctype" in
    text/html*)
      violations+=("\`/$file\` voltou como \`text/html\` — é o fallback do \`_redirects\`, o arquivo NÃO foi lido")
      continue
      ;;
  esac

  cc=$(sed -n 's/^cache-control:[[:space:]]*//p' <<< "$head" | tail -n 1)
  if [ -z "$cc" ]; then
    violations+=("\`/$file\` saiu SEM Cache-Control — o navegador decide sozinho por quanto tempo guarda")
    continue
  fi

  ok=false
  case "$cc" in
    *no-store* | *no-cache*) ok=true ;;
    *)
      # `max-age`, never `s-maxage` (the browser ignores that one).
      age=$(grep -oE '(^|[ ,])max-age=[0-9]+' <<< "$cc" | grep -oE '[0-9]+' | head -n 1 || true)
      if [ -n "$age" ] && [ "$age" -le "$max_age" ]; then ok=true; fi
      ;;
  esac

  if $ok; then
    checked+=("$file")
    [ "$file" = "main.dart.js" ] && saw_main=true
  else
    violations+=("\`/$file\` chega ao navegador com \`$cc\` (limite: max-age=$max_age)")
  fi
done

rm -rf "$work"

if [ "${#checked[@]}" -eq 0 ] && [ "${#violations[@]}" -eq 0 ]; then
  violations+=("nenhum arquivo de código encontrado em \`$build\` — nada foi verificado")
elif ! $saw_main && [ "${#violations[@]}" -eq 0 ]; then
  violations+=("\`main.dart.js\` não foi verificado — o build lido não é o do app")
fi

if [ "${#violations[@]}" -eq 0 ]; then
  echo "Nenhum arquivo de código em cache no navegador em $host: ${#checked[@]} verificados."
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    {
      echo "### Canal web: o código publicado chega ao navegador na hora"
      echo "\`${#checked[@]}\` arquivos de código lidos em \`$host\`, todos com max-age ≤ $max_age (ou no-cache/no-store)."
    } >> "$GITHUB_STEP_SUMMARY"
  fi
  exit 0
fi

{
  echo "### Canal web: o código servido NÃO está provado fresco no navegador"
  echo "O build publicou, mas o que chega ao navegador pode deixar a versão anterior rodando — ou nem foi lido:"
  for v in "${violations[@]}"; do echo "- $v"; done
  echo ""
  echo "Um \`max-age\` acima do da origem (\`max-age=0\` no Pages) vem da BORDA: o Browser Cache TTL da zona \`entrelares.app\` (4 h por padrão) sobrescreve o da origem. O remédio é a Cache Rule de \`web.\`/\`qa.\` com Browser TTL = *Respect origin* (T-117), não um header no repo."
} >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"

for v in "${violations[@]}"; do
  echo "::$level title=Código em cache no navegador::$v"
done
[ "$level" = "warning" ] && exit 0
exit 1
