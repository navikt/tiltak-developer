#!/usr/bin/env bash
# Bygger images og starter det lokale kind-clusteret «tiltak».
# Se docs/lokal-kind.md.
set -euo pipefail

ROT="$(cd "$(dirname "$0")/.." && pwd)"
CLUSTER=tiltak
NS=tiltak
export KUBECONFIG="$ROT/.kind/kubeconfig"

GRONN='\033[0;32m'; GUL='\033[0;33m'; ROD='\033[0;31m'; NULL='\033[0m'
ok()    { printf "${GRONN}✓ %s${NULL}\n" "$1"; }
hopp()  { printf "${GUL}⟳ %s${NULL}\n" "$1"; }
feil()  { printf "${ROD}✗ %s${NULL}\n" "$1" >&2; exit 1; }

BYGG=true
BYGG_API=true
case "${1:-}" in
  --uten-bygg) BYGG=false ;;
  --bare-frontender) BYGG_API=false ;;
esac

# Offentlige images som noden henter selv. kind load feiler for images med flere plattformer
# når Docker bare har én av dem. NetworkPolicy gjelder pods, ikke noden.
OFFENTLIGE_IMAGES=(
  docker.io/apache/kafka:3.9.1
  ghcr.io/navikt/mock-oauth2-server@sha256:b9fa251aefee22a97c32534d23a1c400f01dbd483ab263b013d89f6d60d96691
  ghcr.io/nais/wonderwall@sha256:5b208872fb5bdbc6f2904a9b19e7de62f12e731ece2d6e338037dbb02a101eda
  ghcr.io/nais/texas@sha256:074bb64f379ce5a70989d5c529f9e7566cf770d16619611f6ce1481abe0645d7
  docker.io/wiremock/wiremock@sha256:0d4ecb3e4dc8213fd7a4d37d6a78f6e6b553a6d2e15bd51b0999781282ac61b3
)
EGNE_IMAGES=(tiltaksgjennomforing-api:kind tiltak-refusjon-api:kind tiltak-refusjon-arbeidsgiver:kind tiltak-refusjon-saksbehandler:kind tiltaksgjennomforing:kind)

for verktoy in kind kubectl docker mvn pnpm node; do
  command -v "$verktoy" >/dev/null || feil "$verktoy mangler. Installer i en vanlig terminal, for eksempel: brew install $verktoy"
done
docker info >/dev/null 2>&1 || feil "Docker svarer ikke. Start Colima med: colima start --memory 8"
minne_gb=$(( $(docker info --format '{{.MemTotal}}') / 1024 / 1024 / 1024 ))
(( minne_gb >= 6 )) || feil "Docker har ${minne_gb} GB minne. Clusteret trenger minst 6. Kjør: colima stop && colima start --memory 8"

for repo in tiltaksgjennomforing-api tiltak-refusjon-api tiltak-refusjon tiltaksgjennomforing; do
  [[ -d "$ROT/repos/$repo" ]] || feil "repos/$repo mangler. Kjør ./scripts/clone-repos.sh"
done

bygg_api() {
  local repo="$1" jar="$2" main="$3"
  local dir="$ROT/repos/$repo"
  echo "Bygger $repo"
  # Testene kjøres ikke her. CI i apprepoet kjører dem.
  mvn -q -f "$dir/pom.xml" -B package -DskipTests
  # Avhengigheter med test-scope trengs av den lokale oppstartsklassen (WireMock, H2 og testdata).
  rm -rf "$dir/target/kind-libs"
  mvn -q -f "$dir/pom.xml" -B dependency:copy-dependencies \
    -DexcludeScope=runtime -DoutputDirectory="$dir/target/kind-libs"
  docker build -q -f "$ROT/kind/Dockerfile.api" \
    --build-arg JAR="$jar" --build-arg MAIN_CLASS="$main" \
    -t "$repo:kind" "$dir/target" >/dev/null
  ok "Image $repo:kind"
}

# Bygger en app i tiltak-refusjon (arbeidsgiver eller saksbehandler) i prodmodus.
bygg_refusjon_frontend() {
  local app="$1"
  local dir="$ROT/repos/tiltak-refusjon"
  local kontekst="$ROT/.kind/bygg/tiltak-refusjon-$app"
  echo "Bygger tiltak-refusjon-$app"
  (cd "$dir" && pnpm install --frozen-lockfile >/dev/null \
    && pnpm --filter tiltak-refusjon-komponenter run build >/dev/null \
    && pnpm --filter "tiltak-refusjon-$app" exec vite build >/dev/null)
  (cd "$dir/$app/server" && rm -rf dist && pnpm install --frozen-lockfile >/dev/null && pnpm run build >/dev/null \
    && pnpm install --prod --frozen-lockfile >/dev/null)
  rm -rf "$kontekst" && mkdir -p "$kontekst/server"
  cp "$dir/$app/server/dist/index.cjs" "$kontekst/server/"
  # -RP beholder pnpm sine symlenker. cp -r i postbuild følger dem på macOS, og da mangler avhengigheter.
  cp -RP "$dir/$app/server/node_modules" "$kontekst/server/"
  cp -R "$dir/$app/dist" "$kontekst/build"
  # Gjenoppretter utviklingsavhengighetene i server/.
  (cd "$dir/$app/server" && pnpm install --frozen-lockfile >/dev/null)
  docker build -q -f "$ROT/kind/Dockerfile.refusjon-frontend" -t "tiltak-refusjon-$app:kind" "$kontekst" >/dev/null
  ok "Image tiltak-refusjon-$app:kind"
}

# Bygger avtalefrontenden. Samme image brukes for ekstern og intern app.
bygg_tiltaksgjennomforing() {
  local dir="$ROT/repos/tiltaksgjennomforing"
  local kontekst="$ROT/.kind/bygg/tiltaksgjennomforing"
  echo "Bygger tiltaksgjennomforing"
  (cd "$dir" && pnpm install --frozen-lockfile >/dev/null && pnpm run build >/dev/null)
  (cd "$dir/server" && pnpm install --frozen-lockfile >/dev/null && pnpm run build >/dev/null \
    && pnpm install --prod --frozen-lockfile >/dev/null)
  rm -rf "$kontekst" && mkdir -p "$kontekst/server"
  cp -R "$dir/dist/client" "$kontekst/client"
  cp "$dir/dist/server/index.cjs" "$kontekst/server/"
  # -RP beholder pnpm sine symlenker, se bygg_refusjon_frontend.
  cp -RP "$dir/server/node_modules" "$kontekst/server/"
  (cd "$dir/server" && pnpm install --frozen-lockfile >/dev/null)
  docker build -q -f "$ROT/kind/Dockerfile.tiltaksgjennomforing" -t tiltaksgjennomforing:kind "$kontekst" >/dev/null
  ok "Image tiltaksgjennomforing:kind"
}

if $BYGG && $BYGG_API; then
  bygg_api tiltaksgjennomforing-api tiltaksgjennomforing-api-1.0.0-SNAPSHOT.jar \
    no.nav.tag.tiltaksgjennomforing.LokalTiltaksgjennomforingApplication
  bygg_api tiltak-refusjon-api app.jar \
    no.nav.arbeidsgiver.tiltakrefusjon.LokalTiltakRefusjonApplicationKt
fi
if $BYGG; then
  bygg_refusjon_frontend arbeidsgiver
  bygg_refusjon_frontend saksbehandler
  bygg_tiltaksgjennomforing
else
  hopp "Bygger ikke images (--uten-bygg)"
fi

mkdir -p "$ROT/.kind"
if kind get clusters 2>/dev/null | grep -qx "$CLUSTER"; then
  hopp "Clusteret $CLUSTER finnes"
else
  kind create cluster --config "$ROT/kind/cluster.yaml" --kubeconfig "$KUBECONFIG"
  ok "Clusteret $CLUSTER er opprettet"
fi

for image in "${EGNE_IMAGES[@]}"; do
  kind load docker-image --name "$CLUSTER" "$image" >/dev/null
done
for image in "${OFFENTLIGE_IMAGES[@]}"; do
  docker exec "$CLUSTER-control-plane" crictl pull "$image" >/dev/null
done
ok "Images er lastet inn i clusteret"

kubectl apply -f "$ROT/kind/manifests/00-namespace.yaml" -f "$ROT/kind/manifests/01-networkpolicy.yaml" >/dev/null
for app in tiltaksgjennomforing-api tiltak-refusjon-api; do
  kubectl -n "$NS" create configmap "$app-kind" \
    --from-file="$ROT/kind/config/$app/application-kind.yaml" \
    --dry-run=client -o yaml | kubectl apply -f - >/dev/null
done
kubectl -n "$NS" create configmap mock-oauth2-innlogging --from-file="$ROT/kind/innlogging/login.html" \
  --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl -n "$NS" create configmap landingsside --from-file="$ROT/kind/landingsside/index.html" \
  --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl -n "$NS" create configmap eksterne-mocks --from-file="$ROT/kind/mocks/" \
  --dry-run=client -o yaml | kubectl apply -f - >/dev/null

# Nøkler for innloggingen. Hver frontend får egne nøkler, som i Nais. De lages én gang per cluster
# og ligger bare i clusteret.
FRONTENDER=(tiltak-refusjon-arbeidsgiver tiltak-refusjon-saksbehandler tiltaksgjennomforing-ekstern tiltaksgjennomforing-intern)
for app in "${FRONTENDER[@]}"; do
  if kubectl -n "$NS" get secret "$app-auth" >/dev/null 2>&1; then
    hopp "Secret $app-auth finnes"
    continue
  fi
  client_jwk="$(node -e '
    const { generateKeyPairSync, randomUUID } = require("node:crypto");
    const { privateKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
    console.log(JSON.stringify({ ...privateKey.export({ format: "jwk" }), kid: randomUUID(), alg: "RS256", use: "sig" }));
  ')"
  kubectl -n "$NS" create secret generic "$app-auth" \
    --from-literal=wonderwall-encryption-key="$(openssl rand -base64 32)" \
    --from-literal=client-jwk="$client_jwk" >/dev/null
  ok "Secret $app-auth er opprettet"
done
kubectl -n "$NS" delete secret kind-auth --ignore-not-found >/dev/null

kubectl apply -f "$ROT/kind/manifests/10-kafka.yaml" \
  -f "$ROT/kind/manifests/21-mock-oauth2-server.yaml" -f "$ROT/kind/manifests/22-eksterne-mocks.yaml" >/dev/null
kubectl -n "$NS" rollout status deploy/kafka --timeout=180s
kubectl -n "$NS" wait --for=condition=complete job/kafka-topics --timeout=180s
ok "Kafka og topics er klare"
# tiltak-fakelogin er erstattet av mock-oauth2-server.
kubectl -n "$NS" delete deploy/tiltak-fakelogin svc/tiltak-fakelogin --ignore-not-found >/dev/null
for deploy in mock-oauth2-server eksterne-mocks; do
  kubectl -n "$NS" rollout status "deploy/$deploy" --timeout=180s
done

# Nye images med samme tag krever ny pod, men bare for deployments som fantes fra før.
rull_ut() {
  local fantes=() deploy
  for deploy in "$@"; do
    kubectl -n "$NS" get deploy "$deploy" >/dev/null 2>&1 && fantes+=("deploy/$deploy")
  done
  for deploy in "$@"; do
    kubectl apply -f "$ROT/kind/manifests/"*"-$deploy.yaml" >/dev/null
  done
  if (( ${#fantes[@]} )); then
    kubectl -n "$NS" rollout restart "${fantes[@]}" >/dev/null
  fi
  for deploy in "$@"; do
    kubectl -n "$NS" rollout status "deploy/$deploy" --timeout=600s
  done
}

rull_ut tiltaksgjennomforing-api tiltak-refusjon-api
ok "API-ene er klare"
rull_ut tiltak-refusjon-arbeidsgiver tiltak-refusjon-saksbehandler tiltaksgjennomforing-ekstern tiltaksgjennomforing-intern
ok "Frontendene er klare"

# Port-forward holder fast i podene som fantes da den startet. Start den på nytt hvis den kjører.
if [[ -f "$ROT/.kind/port-forward.pid" ]] && kill -0 "$(cat "$ROT/.kind/port-forward.pid")" 2>/dev/null; then
  "$ROT/scripts/kind-port-forward.sh" --stopp >/dev/null
  "$ROT/scripts/kind-port-forward.sh" >/dev/null
  ok "Port-forward er startet på nytt"
fi

cat <<EOF

Bruk clusteret med:
  export KUBECONFIG="$KUBECONFIG"
  ./scripts/kind-port-forward.sh
  ./scripts/kind-browser.sh
  ./scripts/kind-verify.sh
EOF
