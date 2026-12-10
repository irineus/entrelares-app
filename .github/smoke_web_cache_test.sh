#!/usr/bin/env bash
# T-117 — the cache guard judged on fixtures, with `curl` stubbed.
#
# `smoke_web_cache.sh` runs against the production host only after a merge, so
# no PR exercises it for real. A guard whose parsing is wrong is either a red
# `main` over a healthy edge or — worse — a green over the 4-hour window it
# exists to catch (T-58's vacuous green). This proves the JUDGEMENT on every PR,
# in seconds, in the `verify` job, next to the S-24 fixtures.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(mktemp -d)
fails=0

# ── stub: `curl -I … -o <file> <host>/<path>?cb=…` writes the headers the
# fixture names for <path> (`$FIX/<path with / as __>`), else a healthy file.
mkdir -p "$root/bin"
cat > "$root/bin/curl" <<'STUB'
#!/usr/bin/env bash
out=""; url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift 2 ;;
    -H|--max-time|--retry) shift 2 ;;
    http*) url="$1"; shift ;;
    *) shift ;;
  esac
done
path="${url#*://}"; path="${path#*/}"; path="${path%%\?*}"
key="${path//\//__}"
if [ -f "$FIX/$key" ]; then
  cp "$FIX/$key" "$out"
else
  printf 'HTTP/2 200\r\ncontent-type: application/javascript\r\ncache-control: public, max-age=0, must-revalidate\r\n\r\n' > "$out"
fi
STUB
chmod +x "$root/bin/curl"

# A build with the files a real `flutter build web` ships (plus the vendored
# Firebase SDK the guard must skip).
build() {
  local b="$1"
  mkdir -p "$b/canvaskit/chromium" "$b/firebasejs/12.0.0"
  touch "$b/main.dart.js" "$b/flutter.js" "$b/flutter_bootstrap.js" \
    "$b/canvaskit/canvaskit.js" "$b/canvaskit/canvaskit.wasm" \
    "$b/canvaskit/chromium/canvaskit.js" "$b/firebasejs/12.0.0/firebase-app.js"
}

headers() { printf 'HTTP/2 200\r\ncontent-type: %s\r\n%s\r\n' "$2" "$3" > "$FIX/$1"; }

# case <name> <expected exit> <expected text in output or "-"> [env…]
case_() {
  local name="$1" want="$2" text="$3"; shift 3
  local got=0 out
  out=$(env "$@" PATH="$root/bin:$PATH" FIX="$FIX" GITHUB_STEP_SUMMARY= \
    bash "$here/smoke_web_cache.sh" https://web.example "$B" 2>&1) || got=$?
  if [ "$got" != "$want" ]; then
    echo "FALHOU: $name — saída $got, esperado $want"; echo "$out" | sed 's/^/    /'; fails=$((fails + 1))
  elif [ "$text" != "-" ] && ! grep -qF -- "$text" <<< "$out"; then
    echo "FALHOU: $name — não disse: $text"; echo "$out" | sed 's/^/    /'; fails=$((fails + 1))
  else
    echo "ok: $name"
  fi
}

fresh() {
  FIX="$root/fix-$1"; B="$root/build-$1"
  rm -rf "$FIX" "$B"; mkdir -p "$FIX"; build "$B"
}

fresh green
case_ "toda resposta max-age=0 passa, e conta os arquivos" 0 "6 verificados"

fresh edge4h
headers main.dart.js application/javascript 'cache-control: public, max-age=14400, must-revalidate'
case_ "o max-age=14400 da borda (o defeito medido) é vermelho" 1 '`/main.dart.js` chega ao navegador com `public, max-age=14400'

fresh engine
headers canvaskit__canvaskit.js application/javascript 'cache-control: public, max-age=14400'
case_ "um canvaskit.js em cache é vermelho (engine velho + wasm novo)" 1 "/canvaskit/canvaskit.js"

fresh nostore
headers main.dart.js application/javascript 'cache-control: no-cache, no-store, must-revalidate'
headers flutter.js application/javascript 'cache-control: no-cache'
case_ "no-store e no-cache passam" 0 "6 verificados"

fresh smaxage
headers main.dart.js application/javascript 'cache-control: public, s-maxage=0, max-age=600'
case_ "s-maxage=0 não esconde um max-age que o navegador obedece" 1 "max-age=600"

fresh fallback
headers flutter.js 'text/html; charset=utf-8' 'cache-control: public, max-age=0, must-revalidate'
case_ "o fallback do _redirects (200 + index.html) é vermelho" 1 "fallback do \`_redirects\`"

fresh noheader
headers main.dart.js application/javascript 'etag: "x"'
case_ "sem Cache-Control é vermelho" 1 "SEM Cache-Control"

fresh firebase
headers firebasejs__12.0.0__firebase-app.js application/javascript 'cache-control: public, max-age=31536000, immutable'
case_ "firebasejs/ (versão no caminho) fica de fora" 0 "6 verificados"

fresh ceiling
headers main.dart.js application/javascript 'cache-control: public, max-age=60'
case_ "o limite é configurável (SMOKE_CACHE_MAX_AGE)" 0 "6 verificados" SMOKE_CACHE_MAX_AGE=60

fresh qa
headers main.dart.js application/javascript 'cache-control: public, max-age=14400'
case_ "no nível warning, avisa e sai 0" 0 "::warning title=Código em cache no navegador::" SMOKE_CACHE_LEVEL=warning

fresh empty
rm -rf "$B"; mkdir -p "$B"
case_ "build sem código: nada lido é vermelho (T-58)" 1 "nada foi verificado"

fresh nomain
rm -f "$B/main.dart.js"
case_ "build sem main.dart.js não é o app: vermelho" 1 "\`main.dart.js\` não foi verificado"

fresh nodir
B="$root/does-not-exist"
case_ "diretório de build inexistente é vermelho" 1 "inexistente"

rm -rf "$root"
if [ "$fails" -gt 0 ]; then
  echo "::error title=T-117 fixtures::$fails caso(s) do smoke_web_cache.sh julgaram errado"
  exit 1
fi
echo "smoke_web_cache.sh: todos os casos julgaram certo."
