#!/usr/bin/env bash
# Videresender frontendene, innloggingen og API-ene til 127.0.0.1.
#
#   ./scripts/kind-port-forward.sh            start i bakgrunnen
#   ./scripts/kind-port-forward.sh --stopp    stopp
#   ./scripts/kind-port-forward.sh --status   vis om den kjører
#   ./scripts/kind-port-forward.sh --forgrunn kjør i terminalen, stopp med Ctrl+C
#
# Logg: .kind/port-forward.log
set -euo pipefail

ROT="$(cd "$(dirname "$0")/.." && pwd)"
export KUBECONFIG="$ROT/.kind/kubeconfig"
NS=tiltak
PIDFIL="$ROT/.kind/port-forward.pid"
LOGG="$ROT/.kind/port-forward.log"

GRONN='\033[0;32m'; GUL='\033[0;33m'; NULL='\033[0m'
ok()   { printf "${GRONN}✓ %s${NULL}\n" "$1"; }
hopp() { printf "${GUL}⟳ %s${NULL}\n" "$1"; }

kjorer() { [[ -f "$PIDFIL" ]] && kill -0 "$(cat "$PIDFIL")" 2>/dev/null; }

vis_adresser() {
  ok "Landingsside på http://localhost:8000"
  ok "tiltaksgjennomforing (ekstern) på http://localhost:3000/tiltaksgjennomforing"
  ok "tiltaksgjennomforing (intern) på http://localhost:3010/tiltaksgjennomforing"
  ok "tiltak-refusjon-arbeidsgiver på http://localhost:3001"
  ok "tiltak-refusjon-saksbehandler på http://localhost:3002"
  ok "mock-oauth2-server på http://mock-oauth2-server:8080 (via kind-browser.sh)"
  ok "tiltaksgjennomforing-api på http://127.0.0.1:18080/tiltaksgjennomforing-api"
  ok "tiltak-refusjon-api på http://127.0.0.1:18081"
}

PIDS=()
stopp_videresendinger() {
  local pid
  # Stopp kubectl mens løkka fortsatt er forelder, og deretter løkka før den rekker å starte på nytt.
  for pid in "${PIDS[@]}"; do pkill -P "$pid" 2>/dev/null || true; done
  for pid in "${PIDS[@]}"; do kill "$pid" 2>/dev/null || true; done
}

videresend() {
  local svc="$1" porter="$2"
  # kubectl port-forward mister forbindelsen når poden startes på nytt. Koble til igjen.
  while true; do
    kubectl -n "$NS" port-forward --address 127.0.0.1 "svc/$svc" "$porter" >/dev/null 2>&1 || true
    sleep 2
  done &
  PIDS+=($!)
}

case "${1:-}" in
  --forgrunn)
    trap stopp_videresendinger EXIT
    trap 'exit 0' INT TERM
    # Innloggingen må ha samme port utenfor og inne i clusteret, så issuer i tokenene stemmer.
    videresend mock-oauth2-server 8080:8080
    # Landingssiden serveres av eksterne-mocks.
    videresend eksterne-mocks 8000:8080
    videresend tiltaksgjennomforing-ekstern 3000:3000
    videresend tiltaksgjennomforing-intern 3010:3010
    videresend tiltak-refusjon-arbeidsgiver 3001:3001
    videresend tiltak-refusjon-saksbehandler 3002:3002
    # API-ene direkte, for feilsøking. Frontendene går ikke via disse.
    videresend tiltaksgjennomforing-api 18080:8080
    videresend tiltak-refusjon-api 18081:8081
    vis_adresser
    wait
    ;;
  --stopp)
    if kjorer; then
      kill "$(cat "$PIDFIL")"
      rm -f "$PIDFIL"
      ok "Port-forward er stoppet"
    else
      rm -f "$PIDFIL"
      hopp "Port-forward kjører ikke"
    fi
    ;;
  --status)
    if kjorer; then ok "Port-forward kjører (pid $(cat "$PIDFIL"))"; else hopp "Port-forward kjører ikke"; fi
    ;;
  "")
    if kjorer; then
      hopp "Port-forward kjører allerede (pid $(cat "$PIDFIL"))"
    else
      mkdir -p "$ROT/.kind"
      nohup "$0" --forgrunn >"$LOGG" 2>&1 &
      echo $! >"$PIDFIL"
      ok "Port-forward kjører i bakgrunnen. Stopp med: $0 --stopp"
    fi
    vis_adresser
    ;;
  *)
    echo "Ukjent valg: $1. Bruk --stopp, --status eller --forgrunn." >&2
    exit 1
    ;;
esac
