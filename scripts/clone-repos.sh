#!/usr/bin/env bash
# Kloner repoene i repos.txt til repos/<repo>, og oppdaterer dem som allerede er klonet.
#
# Bruk:
#   ./scripts/clone-repos.sh                 # klon eller oppdater alle repoer
#   ./scripts/clone-repos.sh --no-install    # ikke installer frontend-avhengigheter
#
# Tilpasset fra navikt/watson-developer (scripts/clone-repos.sh, f52cd03).
# Avvik fra Watson:
# - Repolista ligger i repos.txt, ikke i skriptet.
# - Bruk GITHUB_ORG=annen-org for en annen organisasjon.
# - Installerer med pnpm i alle repoer som har pnpm-lock.yaml, ikke bare i navngitte repoer.
# - Kjører ikke setup.sh fra de klonede repoene automatisk.
# - Hopper over oppdatering av repoer med endringer i sporede filer.
# - Feil i hookinstallasjonen stopper ikke skriptet.
#
# fnr-guard-hookene installeres til slutt i tiltak-developer og alle repoene i
# repos/, som i Watson. roots i .fnr-guard.json styrer hvilke repoer som får hooks.

set -euo pipefail

GITHUB_ORG="${GITHUB_ORG:-navikt}"
install_dependencies=true

for arg in "$@"; do
  case "$arg" in
    --no-install) install_dependencies=false ;;
    *) echo "Ukjent argument: $arg. Bruk: $0 [--no-install]" >&2; exit 2 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LIST="$ROOT_DIR/repos.txt"
REPOS_DIR="$ROOT_DIR/repos"

if [[ ! -f "$LIST" ]]; then
  echo "Fant ikke $LIST" >&2
  exit 1
fi

mkdir -p "$REPOS_DIR"

GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

REPOS=()
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%%#*}"
  line="$(printf '%s' "$line" | tr -d '[:space:]')"
  [[ -z "$line" ]] && continue
  if [[ ! "$line" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
    echo "Ugyldig reponavn i repos.txt: $line" >&2
    exit 1
  fi
  [[ " ${REPOS[*]-} " == *" $line "* ]] && continue
  REPOS+=("$line")
done <"$LIST"

echo "📁 Kloner tiltak-repoer til: $REPOS_DIR"
echo ""

install_frontend() {
  local repo_name="$1" repo_path="$2"

  [[ "$install_dependencies" == true && -f "$repo_path/package.json" ]] || return 0

  if [[ ! -f "$repo_path/pnpm-lock.yaml" ]]; then
    echo -e "  ${YELLOW}⟳${NC} Hopper over frontend-avhengigheter (mangler pnpm-lock.yaml)"
    return 0
  fi

  if ! command -v pnpm >/dev/null 2>&1; then
    echo -e "  ${YELLOW}⟳${NC} Hopper over frontend-avhengigheter (pnpm mangler)"
    return 0
  fi

  echo -e "  ${YELLOW}📦${NC} Installerer frontend-avhengigheter (pnpm)..."
  if ! (cd "$repo_path" && pnpm install --frozen-lockfile); then
    echo -e "  ${RED}✗${NC} Installasjon feilet for $repo_name"
    return 1
  fi
}

clone_repo() {
  local repo_name="$1"
  local repo_path="$REPOS_DIR/$repo_name"

  if [[ -d "$repo_path" ]]; then
    echo -e "${YELLOW}⟳${NC} $repo_name eksisterer allerede, oppdaterer..."
    if [[ -n "$(git -C "$repo_path" status --porcelain --untracked-files=no)" ]]; then
      echo -e "  ${YELLOW}⟳${NC} Hopper over: endringer i sporede filer"
    elif git -C "$repo_path" pull --ff-only --quiet </dev/null; then
      echo -e "  ${GREEN}✓${NC} Oppdatert"
    else
      echo -e "  ${RED}✗${NC} Kunne ikke oppdatere (sjekk branch og lokale commits)"
    fi
  else
    echo -e "${GREEN}⬇${NC} Kloner $repo_name..."
    if git clone --quiet "https://github.com/$GITHUB_ORG/$repo_name.git" "$repo_path" </dev/null; then
      echo -e "  ${GREEN}✓${NC} Klonet"
    else
      echo -e "  ${RED}✗${NC} Kloning feilet"
      return 1
    fi
  fi

  install_frontend "$repo_name" "$repo_path"
}

temp_dir="$(mktemp -d)"
trap 'rm -rf "$temp_dir"' EXIT
pids=()
output_files=()

for repo_name in "${REPOS[@]}"; do
  output_file="$temp_dir/$repo_name"
  clone_repo "$repo_name" >"$output_file" 2>&1 &
  pids+=("$!")
  output_files+=("$output_file")
done

failed=0
for i in "${!pids[@]}"; do
  if ! wait "${pids[$i]}"; then
    failed=$((failed + 1))
  fi
  cat "${output_files[$i]}"
done

echo ""
if [[ "$failed" -gt 0 ]]; then
  echo -e "${RED}✗${NC} Ferdig med $failed feil"
  exit 1
fi

if ! "$SCRIPT_DIR/install-git-hooks.sh"; then
  echo -e "${YELLOW}⚠${NC}  Kunne ikke installere fnr-guard. Kjør ./scripts/install-git-hooks.sh på nytt"
fi

echo "✅ Ferdig!"
