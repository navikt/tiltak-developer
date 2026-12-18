#!/usr/bin/env bash
# Sjekker det lokale kind-clusteret: isolasjon, Kafka, innloggingen og at /fake-kafka er av.
set -euo pipefail

ROT="$(cd "$(dirname "$0")/.." && pwd)"
export KUBECONFIG="$ROT/.kind/kubeconfig"
NS=tiltak

GRONN='\033[0;32m'; ROD='\033[0;31m'; NULL='\033[0m'
FEIL=0
ok()   { printf "${GRONN}✓ %s${NULL}\n" "$1"; }
feil() { printf "${ROD}✗ %s${NULL}\n" "$1"; FEIL=1; }

# Kjører en kommando i en pod som allerede kjører. En ny pod er ikke beskyttet de første
# sekundene, fordi kindnet først må legge IP-adressen inn i sperrereglene.
i_pod() {
  local maal="$1"; shift
  kubectl -n "$NS" exec "$maal" -- bash -c "$1" >/dev/null 2>&1
}

for app in tiltaksgjennomforing-api tiltak-refusjon-api; do
  if i_pod "deploy/$app" 'timeout 5 bash -c "</dev/tcp/tiltak-fakelogin.ekstern.dev.nav.no/443"'; then
    feil "$app når tiltak-fakelogin.ekstern.dev.nav.no. Sperren mot eksterne tjenester virker ikke."
  else
    ok "$app når ikke tiltak-fakelogin.ekstern.dev.nav.no"
  fi
  if i_pod "deploy/$app" 'timeout 5 bash -c "</dev/tcp/1.1.1.1/443"'; then
    feil "$app når internett (1.1.1.1). Sperren mot eksterne tjenester virker ikke."
  else
    ok "$app når ikke internett"
  fi
done

if i_pod deploy/tiltaksgjennomforing-api 'timeout 5 bash -c "</dev/tcp/kafka/9092"'; then
  ok "API-ene når Kafka i clusteret"
else
  feil "API-ene når ikke Kafka i clusteret"
fi

if i_pod deploy/tiltaksgjennomforing-api 'timeout 5 bash -c "</dev/tcp/mock-oauth2-server/8080"'; then
  ok "API-ene når mock-oauth2-server i clusteret"
else
  feil "API-ene når ikke mock-oauth2-server i clusteret"
fi

status="$(kubectl -n "$NS" exec deploy/tiltaksgjennomforing-api -- bash -c 'exec 3<>/dev/tcp/tiltak-refusjon-api/8081; printf "POST /fake-kafka/tilskuddsperiode-godkjent HTTP/1.0\r\nHost: x\r\nContent-Type: application/json\r\nContent-Length: 2\r\n\r\n{}" >&3; head -1 <&3' 2>/dev/null || true)"
case "$status" in
  *" 2"[0-9][0-9]*) feil "/fake-kafka svarer i tiltak-refusjon-api: $status" ;;
  "") feil "Fikk ikke svar fra tiltak-refusjon-api" ;;
  *) ok "/fake-kafka er av i tiltak-refusjon-api (${status%$'\r'})" ;;
esac

grupper="$(kubectl -n "$NS" exec deploy/kafka -- /opt/kafka/bin/kafka-consumer-groups.sh \
  --bootstrap-server kafka:9092 --list 2>/dev/null || true)"
if grep -q '^tiltak-refusjon-api' <<<"$grupper"; then
  ok "tiltak-refusjon-api er registrert som Kafka-konsument"
else
  feil "Fant ingen konsumentgruppe for tiltak-refusjon-api"
fi

exit "$FEIL"
