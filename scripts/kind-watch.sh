#!/usr/bin/env bash
# Bygger klientkoden til en frontend på nytt ved hver endring og kopierer den inn i podene.
# Hele innloggingskjeden (Wonderwall, Texas og Express-serveren) beholdes. Last inn siden på nytt
# i nettleseren etter at skriptet melder at bygget er synket.
#
#   ./scripts/kind-watch.sh tiltak-refusjon-arbeidsgiver
#   ./scripts/kind-watch.sh tiltak-refusjon-saksbehandler
#   ./scripts/kind-watch.sh tiltaksgjennomforing          (både ekstern og intern app)
#
# Bare klientkoden synkes. Endringer i Express-serveren krever nytt image:
#   ./scripts/kind-up.sh --bare-frontender
# Synket kode forsvinner når poden starter på nytt. Kjør skriptet igjen.
set -euo pipefail

ROT="$(cd "$(dirname "$0")/.." && pwd)"
export KUBECONFIG="$ROT/.kind/kubeconfig"
NS=tiltak

GRONN='\033[0;32m'; GUL='\033[0;33m'; ROD='\033[0;31m'; NULL='\033[0m'
ok()   { printf "${GRONN}✓ %s${NULL}\n" "$1"; }
hopp() { printf "${GUL}⟳ %s${NULL}\n" "$1"; }
feil() { printf "${ROD}✗ %s${NULL}\n" "$1" >&2; exit 1; }

case "${1:-}" in
  tiltak-refusjon-arbeidsgiver|tiltak-refusjon-saksbehandler)
    app="$1"
    repo="$ROT/repos/tiltak-refusjon"
    utdata="$repo/${app#tiltak-refusjon-}/dist"
    bygg=(pnpm --filter "$app" exec vite build --watch)
    deployments=("$app")
    maal=/build
    ;;
  tiltaksgjennomforing)
    repo="$ROT/repos/tiltaksgjennomforing"
    utdata="$repo/dist/client"
    bygg=(pnpm exec vite build --watch)
    deployments=(tiltaksgjennomforing-ekstern tiltaksgjennomforing-intern)
    maal=/app/client
    ;;
  *)
    feil "Bruk: $0 tiltak-refusjon-arbeidsgiver | tiltak-refusjon-saksbehandler | tiltaksgjennomforing"
    ;;
esac

for deploy in "${deployments[@]}"; do
  kubectl -n "$NS" get deploy "$deploy" >/dev/null 2>&1 || feil "Fant ikke $deploy i clusteret. Kjør ./scripts/kind-up.sh"
done

synk() {
  local deploy pod
  for deploy in "${deployments[@]}"; do
    pod="$(kubectl -n "$NS" get pods -l "app=$deploy" --field-selector=status.phase=Running \
      -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || true)"
    if [[ -z "$pod" ]]; then
      hopp "$deploy har ingen pod som kjører, hopper over"
      continue
    fi
    if tar -C "$utdata" -cf - . | kubectl -n "$NS" exec -i "$pod" -c app -- tar -xf - -C "$maal" 2>/dev/null; then
      ok "$(date +%H:%M:%S) Synket til $deploy. Last inn siden på nytt."
    else
      printf "${ROD}✗ %s${NULL}\n" "Klarte ikke å synke til $deploy. Er imaget bygget etter at kind-watch.sh kom? Kjør ./scripts/kind-up.sh --bare-frontender"
    fi
  done
}

ok "Følger endringer i ${repo#"$ROT/"}. Stopp med Ctrl+C."
cd "$repo"
# Vite skriver «built in» hver gang et bygg er ferdig.
"${bygg[@]}" 2>&1 | while IFS= read -r linje; do
  case "$linje" in
    *"built in"*) synk ;;
    *rror*) printf "${ROD}%s${NULL}\n" "$linje" ;;
  esac
done
