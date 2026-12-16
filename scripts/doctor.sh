#!/usr/bin/env bash
# Sjekker at verktøyene tiltak-developer og teamets repoer trenger, er installert
# i riktig versjon. Skriptet installerer ingenting. Det skriver hva som mangler,
# og hvordan du installerer det.
#
# Bruk:
#   ./scripts/doctor.sh
#   ./scripts/doctor.sh --agent copilot
#
# Tilpasset fra navikt/watson-developer (scripts/doctor.sh, f52cd03).
# Avvik fra Watson:
# - Installerer ikke manglende verktøy med Homebrew.
# - Krever Java 25 og Maven i stedet for Java 21+ og Gradle, og Node 26.
# - Sjekker ikke kind, tilt, kubectl, gcloud, k9s eller MCP-servere, som vi
#   ikke bruker ennå.
# - Docker som ikke kjører, gir advarsel, ikke feil.
set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

ERRORS=0

ok()   { echo -e "  ${GREEN}✓${NC}  $1"; }
warn() { echo -e "  ${YELLOW}⚠${NC}  $1"; }
fail() { echo -e "  ${RED}✗${NC}  $1"; ERRORS=$((ERRORS + 1)); }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Minstekrav, hentet fra repoene:
# - Java: <java.version> i pom.xml er 25 i alle repoene. Se check_java.
# - Node: "engines" i package.json krever >=26, ett repo krever <27.
# - Python: setup-harness.sh trenger tomllib (3.11+).
JAVA_VERSJON=25
NODE_MIN=26
NODE_MAX_EXCL=27

AGENT=""
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --agent)
      [[ "$#" -ge 2 ]] || { echo "Mangler verdi etter --agent. Gyldige verdier: opencode, copilot, pi." >&2; exit 2; }
      AGENT="$2"
      shift
      ;;
    *) echo "Ukjent argument: $1. Bruk: $0 [--agent <navn>]" >&2; exit 2 ;;
  esac
  shift
done

# Samme rekkefølge som setup-harness.sh: flagg, miljøvariabel, lagret valg, opencode.
if [[ -z "$AGENT" ]]; then
  agent_file="$HOME/.config/tiltak-developer/agent"
  if [[ -n "${TILTAK_AGENT:-}" ]]; then
    AGENT="$TILTAK_AGENT"
  elif [[ -r "$agent_file" ]]; then
    IFS= read -r AGENT <"$agent_file" || AGENT=""
  fi
  AGENT="${AGENT:-opencode}"
fi

check_cmd() {
  local cmd="$1" hint="$2"
  if command -v "$cmd" &>/dev/null; then
    ok "$cmd ($(command -v "$cmd"))"
    return 0
  fi
  fail "$cmd er ikke installert. $hint"
  return 1
}

# Finner en JDK med gitt hovedversjon: Homebrew (openjdk@N) eller en JDK
# registrert i macOS (/usr/libexec/java_home). Skriver JAVA_HOME-stien.
finn_jdk() {
  local major="$1" kandidat prefix versjon
  local kandidater=()
  if prefix="$(brew --prefix "openjdk@$major" 2>/dev/null)" && [[ -d "$prefix" ]]; then
    kandidater+=("$prefix/libexec/openjdk.jdk/Contents/Home")
  fi
  if kandidat="$(/usr/libexec/java_home -v "$major" 2>/dev/null)"; then
    kandidater+=("$kandidat")
  fi
  for kandidat in "${kandidater[@]+"${kandidater[@]}"}"; do
    [[ -x "$kandidat/bin/java" ]] || continue
    versjon="$("$kandidat/bin/java" -version 2>&1 | grep -v '^Picked up' | head -1 | awk -F'"' '{print $2}' | cut -d. -f1)"
    if [[ "$versjon" == "$major" ]]; then
      echo "$kandidat"
      return 0
    fi
  done
  return 1
}

# Alle repoene bruker Java 25. Nyere Java gir feil (testet 10.12.2026):
# - Java 27: Lombok krasjer under kompilering (tiltak-tilsagnsbrev).
# Sjekker derfor at JDK 25 finnes, og at Maven bruker den.
check_java() {
  local jdk mvn_java
  if jdk="$(finn_jdk "$JAVA_VERSJON")"; then
    ok "Java $JAVA_VERSJON ($jdk)"
  else
    fail "Fant ikke Java $JAVA_VERSJON. brew install openjdk@$JAVA_VERSJON"
    return
  fi
  command -v mvn &>/dev/null || return
  mvn_java="$(mvn -v 2>/dev/null | sed -n 's/^Java version: \([0-9]*\).*/\1/p')"
  if [[ "$mvn_java" == "$JAVA_VERSJON" ]]; then
    ok "Maven bruker Java $mvn_java"
  else
    fail "Maven bruker Java ${mvn_java:-ukjent}, ikke $JAVA_VERSJON. Legg til i ~/.zshrc: export JAVA_HOME=\"$jdk\""
  fi
}

check_node() {
  check_cmd node "brew install node@26" || return
  local version
  version="$(node --version | grep -oE '[0-9]+' | head -1)"
  if ((version < NODE_MIN)); then
    fail "node v$version er for gammel. Repoene krever Node $NODE_MIN eller nyere"
  elif ((version >= NODE_MAX_EXCL)); then
    warn "node v$version. Minst ett repo krever Node under $NODE_MAX_EXCL"
  else
    ok "node v$version"
  fi
}

check_python() {
  local candidate
  for candidate in python3 python3.13 python3.12 python3.11; do
    if command -v "$candidate" &>/dev/null \
      && "$candidate" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' 2>/dev/null; then
      ok "$candidate $("$candidate" -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")') (setup-harness.sh trenger 3.11+)"
      return
    fi
  done
  fail "Fant ikke python 3.11 eller nyere, som setup-harness.sh trenger. brew install python@3.12"
}

echo ""
echo -e "${BOLD}🔍 tiltak-developer: sjekk av verktøy${NC}"
echo "────────────────────────────────────────"
if [[ -n "${__CPLT_WRAPPED:-}" ]]; then
  warn "Kjører i cplt-sandboxen. Installer manglende verktøy i en vanlig terminal."
fi

echo ""
echo -e "${BOLD}Grunnleggende:${NC}"
if [[ "$(uname -s)" == "Darwin" ]]; then
  ok "macOS"
else
  fail "Skriptene støtter bare macOS"
fi
if xcode-select -p &>/dev/null; then
  ok "Xcode Command Line Tools"
else
  fail "Xcode Command Line Tools mangler. xcode-select --install"
fi
check_cmd brew "Se https://brew.sh" || true
check_cmd git "brew install git" || true

echo ""
echo -e "${BOLD}GitHub:${NC}"
if check_cmd gh "brew install gh"; then
  if gh auth status --hostname github.com &>/dev/null; then
    ok "gh er innlogget"
  else
    fail "gh er ikke innlogget. gh auth login"
  fi
fi

echo ""
echo -e "${BOLD}Backend (Java og Maven):${NC}"
check_cmd mvn "brew install maven" || true
check_java

echo ""
echo -e "${BOLD}Frontend (Node og pnpm):${NC}"
check_node
if command -v pnpm &>/dev/null; then
  ok "pnpm $(pnpm --version 2>/dev/null | tail -1)"
else
  fail "pnpm er ikke installert. brew install pnpm"
fi

echo ""
echo -e "${BOLD}Docker:${NC}"
if check_cmd docker "brew install colima docker docker-compose"; then
  if docker info &>/dev/null; then
    ok "Docker kjører"
  else
    warn "Docker kjører ikke. Start Colima med colima start før du bruker docker compose i repoene"
  fi
fi

echo ""
echo -e "${BOLD}Agent og sandbox:${NC}"
check_python
check_cmd cplt "brew install navikt/tap/cplt" || true
check_cmd nav-pilot "brew install navikt/tap/nav-pilot" || true
case "$AGENT" in
  opencode|copilot|pi) check_cmd "$AGENT" "Se README for oppsett av agenten" || true ;;
  *) fail "Ugyldig agent '$AGENT'. Gyldige verdier: opencode, copilot, pi" ;;
esac

echo ""
echo -e "${BOLD}fnr-guard:${NC}"
if [[ -x "$ROOT_DIR/node_modules/.bin/fnr-guard" ]]; then
  if ! "$SCRIPT_DIR/install-git-hooks.sh" --status; then
    ERRORS=$((ERRORS + 1))
  fi
else
  fail "fnr-guard er ikke installert. Kjør pnpm install og ./scripts/install-git-hooks.sh"
fi

echo ""
echo "────────────────────────────────────────"
if ((ERRORS == 0)); then
  echo -e "${GREEN}${BOLD}✅ Alt er på plass${NC}"
else
  echo -e "${RED}${BOLD}❌ $ERRORS feil. Rett dem og kjør ./scripts/doctor.sh på nytt${NC}"
  exit 1
fi
