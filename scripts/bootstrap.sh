#!/usr/bin/env bash
# Setter opp en ny Mac for Team Tiltak: installerer verktøyene repoene trenger,
# logger inn på GitHub og kjører deretter setup-harness.sh, clone-repos.sh og
# doctor.sh.
#
# Bruk:
#   ./scripts/bootstrap.sh                   # opencode som agent
#   ./scripts/bootstrap.sh --agent copilot   # copilot eller pi
#   ./scripts/bootstrap.sh --dry-run         # vis hva som ville blitt gjort
#
# Kjør i en vanlig terminal, ikke i cplt-sandboxen. Skriptet tåler å kjøres
# flere ganger: det hopper over det som allerede er på plass.
#
# Verktøyvalg (se doctor.sh for versjonskravene):
# - openjdk@25 og maven: alle Maven-repoene bruker Java 25, og ingen har mvnw.
# - node@26: engines krever Node 26, og ett repo krever under 27. Formelen
#   node følger nyeste versjon, så vi låser til node@26.
# - pnpm: teamet bruker pnpm. tiltak-developer trenger det for fnr-guard.
# - colima og docker: docker compose i repoene og Testcontainers i testene.
#   Colima i stedet for Docker Desktop, som krever lisens.
# - python@3.12: setup-harness.sh trenger tomllib (3.11+).
set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

ok()   { echo -e "  ${GREEN}✓${NC}  $1"; }
skip() { echo -e "  ${YELLOW}⟳${NC}  $1"; }
info() { echo -e "  ${BOLD}→${NC}  $1"; }
warn() { echo -e "  ${YELLOW}⚠${NC}  $1"; }
fail() { echo -e "  ${RED}✗${NC}  $1" >&2; exit 1; }
section() { echo ""; echo -e "${BOLD}$1${NC}"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

AGENT="opencode"
DRY_RUN=false
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --agent)
      [[ "$#" -ge 2 ]] || fail "Mangler verdi etter --agent. Gyldige verdier: opencode, copilot, pi."
      AGENT="$2"
      shift
      ;;
    --dry-run) DRY_RUN=true ;;
    *) fail "Ukjent argument: $1. Bruk: $0 [--agent <navn>] [--dry-run]" ;;
  esac
  shift
done
case "$AGENT" in
  opencode|copilot|pi) ;;
  *) fail "Ugyldig agent '$AGENT'. Gyldige verdier: opencode, copilot, pi." ;;
esac

# Kjører kommandoen, eller skriver den ut med --dry-run.
run() {
  if [[ "$DRY_RUN" == true ]]; then
    echo -e "  ${YELLOW}[dry-run]${NC} $*"
  else
    "$@"
  fi
}

# Spør ja/nei. Standardsvaret er nei. Med --dry-run spør skriptet ikke.
ask() {
  local answer
  if [[ "$DRY_RUN" == true ]]; then
    echo -e "  ${YELLOW}[dry-run]${NC} ville spurt: $1 [j/N]"
    return 1
  fi
  read -rp "  $1 [j/N] " answer </dev/tty
  [[ "$answer" =~ ^[jJyY] ]]
}

echo ""
echo -e "${BOLD}🚀 tiltak-developer: oppsett av ny maskin${NC}"
echo "────────────────────────────────────────"

[[ "$(uname -s)" == "Darwin" ]] || fail "Skriptet støtter bare macOS."
[[ -z "${__CPLT_WRAPPED:-}" ]] || fail "Kjør skriptet i en vanlig terminal, ikke i cplt-sandboxen."

# ─── Xcode Command Line Tools ────────────────────────────────────────────────

section "Xcode Command Line Tools (git, clang):"
if xcode-select -p &>/dev/null; then
  skip "Allerede installert"
else
  info "Starter installasjonen. Følg dialogen som åpnes."
  run xcode-select --install || true
  if [[ "$DRY_RUN" == false ]]; then
    read -rp "  Trykk Enter når installasjonen er ferdig. " _ </dev/tty
    xcode-select -p &>/dev/null || fail "Xcode Command Line Tools er fortsatt ikke installert."
  fi
  ok "Installert"
fi

# ─── Homebrew ────────────────────────────────────────────────────────────────

section "Homebrew:"
BREW_BIN=""
for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  [[ -x "$candidate" ]] && BREW_BIN="$candidate" && break
done
if [[ -n "$BREW_BIN" ]]; then
  skip "Allerede installert ($BREW_BIN)"
else
  info "Installerer Homebrew med det offisielle installasjonsskriptet fra brew.sh."
  if [[ "$DRY_RUN" == true ]]; then
    echo -e "  ${YELLOW}[dry-run]${NC} /bin/bash -c \"\$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\""
  else
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  fi
  BREW_BIN="/opt/homebrew/bin/brew"
  [[ "$(uname -m)" == "arm64" ]] || BREW_BIN="/usr/local/bin/brew"
  ok "Homebrew installert"
fi
if [[ -x "$BREW_BIN" ]]; then
  eval "$("$BREW_BIN" shellenv)"
fi

# Homebrew i PATH for nye terminaler, slik installasjonsskriptet anbefaler.
if ! grep -qs 'brew shellenv' "$HOME/.zprofile"; then
  info "Legger Homebrew i PATH i ~/.zprofile"
  if [[ "$DRY_RUN" == false ]]; then
    printf '\neval "$(%s shellenv)"\n' "$BREW_BIN" >>"$HOME/.zprofile"
  fi
fi

BREW_PREFIX="$(brew --prefix 2>/dev/null || dirname "$(dirname "$BREW_BIN")")"

# ─── Verktøy fra Homebrew ────────────────────────────────────────────────────

section "Verktøy fra Homebrew:"
FORMULAE=(
  git gh
  openjdk@25 maven
  node@26 pnpm
  python@3.12
  colima docker docker-compose docker-credential-helper
)
case "$AGENT" in
  opencode)
    if command -v opencode &>/dev/null; then
      skip "opencode er allerede installert ($(command -v opencode))"
    else
      FORMULAE+=(opencode)
    fi
    ;;
esac

for formula in "${FORMULAE[@]}"; do
  if brew list --formula "$formula" &>/dev/null; then
    skip "$formula er allerede installert"
  else
    info "Installerer $formula"
    run brew install --formula "$formula"
  fi
done

if brew list --formula node &>/dev/null; then
  warn "Formelen node er også installert. Den kan gå til Node 27 ved brew upgrade. Vurder brew uninstall node."
fi

case "$AGENT" in
  copilot)
    if command -v copilot &>/dev/null; then
      skip "copilot er allerede installert ($(command -v copilot))"
    else
      info "Installerer copilot-cli"
      run brew install --cask copilot-cli
    fi
    ;;
  pi)
    warn "pi installeres ikke av bootstrap.sh. Se README for oppsett av pi."
    ;;
esac

# ─── Shell-oppsett ───────────────────────────────────────────────────────────

section "Shell-oppsett (~/.zshrc):"
# Blokken mellom markørene skrives på nytt hver gang. Resten av fila står urørt.
ZSHRC="$HOME/.zshrc"
BLOCK_START="# >>> tiltak-developer >>>"
BLOCK_END="# <<< tiltak-developer <<<"
JAVA_HOME_PATH="$BREW_PREFIX/opt/openjdk@25/libexec/openjdk.jdk/Contents/Home"
SHELL_BLOCK="$BLOCK_START
# Skrevet av tiltak-developer/scripts/bootstrap.sh. Endres ved neste kjøring.
# Java 25 og Node 26, som repoene krever.
export JAVA_HOME=\"$JAVA_HOME_PATH\"
export PATH=\"\$JAVA_HOME/bin:$BREW_PREFIX/opt/node@26/bin:\$PATH\"
# Colima som Docker. Testcontainers trenger socketen inne i VM-en.
export DOCKER_HOST=\"unix://\$HOME/.colima/default/docker.sock\"
export TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/var/run/docker.sock
$BLOCK_END"

if [[ "$DRY_RUN" == true ]]; then
  echo -e "  ${YELLOW}[dry-run]${NC} ville skrevet denne blokken i $ZSHRC:"
  printf '%s\n' "$SHELL_BLOCK" | sed 's/^/      /'
else
  touch "$ZSHRC"
  if grep -qF "$BLOCK_START" "$ZSHRC"; then
    cp "$ZSHRC" "$ZSHRC.tiltak-backup"
    awk -v start="$BLOCK_START" -v end="$BLOCK_END" '
      $0 == start { skipping = 1; next }
      $0 == end   { skipping = 0; next }
      !skipping
    ' "$ZSHRC.tiltak-backup" >"$ZSHRC"
  fi
  printf '\n%s\n' "$SHELL_BLOCK" >>"$ZSHRC"
  ok "Oppdatert $ZSHRC"
fi

# Samme miljø for resten av dette skriptet.
export JAVA_HOME="$JAVA_HOME_PATH"
export PATH="$JAVA_HOME/bin:$BREW_PREFIX/opt/node@26/bin:$PATH"
export DOCKER_HOST="unix://$HOME/.colima/default/docker.sock"

# ─── Docker med Colima ───────────────────────────────────────────────────────

section "Docker (Colima):"
# docker compose er en plugin. Docker finner den bare via cliPluginsExtraDirs.
DOCKER_CONFIG_FILE="$HOME/.docker/config.json"
PLUGIN_DIR="$BREW_PREFIX/lib/docker/cli-plugins"
if [[ "$DRY_RUN" == true ]]; then
  echo -e "  ${YELLOW}[dry-run]${NC} ville lagt $PLUGIN_DIR i cliPluginsExtraDirs i $DOCKER_CONFIG_FILE"
else
  mkdir -p "$HOME/.docker"
  /usr/bin/python3 - "$DOCKER_CONFIG_FILE" "$PLUGIN_DIR" <<'PY'
import json, os, sys
path, plugin_dir = sys.argv[1], sys.argv[2]
config = {}
if os.path.exists(path):
    with open(path) as f:
        config = json.load(f)
dirs = config.setdefault("cliPluginsExtraDirs", [])
if plugin_dir not in dirs:
    dirs.append(plugin_dir)
    with open(path, "w") as f:
        json.dump(config, f, indent=2)
        f.write("\n")
PY
  ok "docker compose er satt opp ($DOCKER_CONFIG_FILE)"
fi

if [[ "$DRY_RUN" == false ]] && colima status &>/dev/null; then
  skip "Colima kjører allerede"
else
  info "Starter Colima"
  run colima start
fi
if ask "Starte Colima automatisk ved innlogging? Den bruker minne også når du ikke bruker Docker."; then
  run brew services start colima
fi

# ─── Valgfrie verktøy ────────────────────────────────────────────────────────

section "Valgfrie verktøy:"
install_cask() {
  local cask="$1" description="$2"
  if brew list --cask "$cask" &>/dev/null; then
    skip "$description er allerede installert"
  elif ask "Installere $description?"; then
    run brew install --cask "$cask"
  fi
}
install_cask intellij-idea "IntelliJ IDEA"
install_cask visual-studio-code "VS Code"
install_cask github-copilot-app "Copilot-appen"

# Taps utenfor Homebrew må stoles på eksplisitt før de kan brukes.
nais_tap_ready=false
ensure_nais_tap() {
  [[ "$nais_tap_ready" == true ]] && return 0
  info "naisdevice og nais-cli ligger i Nais sin Homebrew-tap (nais/tap). Den må stoles på før installasjon."
  run brew tap nais/tap
  run brew trust nais/tap
  nais_tap_ready=true
}
if brew list --cask naisdevice &>/dev/null; then
  skip "naisdevice er allerede installert"
elif ask "Installere naisdevice? Trengs for tilgang til dev og prod, også FSS."; then
  ensure_nais_tap
  run brew install --cask nais/tap/naisdevice
fi
if brew list --formula nais &>/dev/null && brew list --formula kubernetes-cli &>/dev/null; then
  skip "nais-cli og kubectl er allerede installert"
elif ask "Installere nais-cli og kubectl?"; then
  ensure_nais_tap
  run brew install --formula nais/tap/nais kubernetes-cli
fi

# ─── Innlogging ──────────────────────────────────────────────────────────────

section "Innlogging på GitHub:"
if gh auth status --hostname github.com &>/dev/null; then
  skip "gh er allerede innlogget"
else
  info "Logger inn med gh. Velg GitHub.com og HTTPS."
  run gh auth login --hostname github.com --git-protocol https --web
fi
info "Lar git bruke gh-innloggingen"
run gh auth setup-git

section "Innlogging på GitHub Packages (@navikt-pakker):"
# Kjøres fra / så pnpm ikke bytter til versjonen i packageManager.
packages_ok() {
  (cd / && pnpm view @navikt/ds-react version --registry=https://npm.pkg.github.com >/dev/null 2>&1 </dev/null)
}
if [[ "$DRY_RUN" == false ]] && packages_ok; then
  skip "pnpm har allerede tilgang"
else
  info "Lag et PAT med read:packages. Siden åpnes i nettleseren."
  run open "https://github.com/settings/tokens/new?scopes=read:packages&description=tiltak-developer%20pnpm"
  info "Logg inn med GitHub-brukernavnet ditt og PAT-en som passord."
  run pnpm login --registry=https://npm.pkg.github.com
  if [[ "$DRY_RUN" == false ]] && ! packages_ok; then
    warn "pnpm har fortsatt ikke tilgang. clone-repos.sh hopper over frontend-avhengighetene."
  fi
fi

# ─── tiltak-developer og resten av oppsettet ─────────────────────────────────

section "fnr-guard i tiltak-developer:"
info "Installerer avhengighetene i tiltak-developer"
if ! run pnpm --dir "$ROOT_DIR" install --frozen-lockfile; then
  warn "pnpm install feilet i tiltak-developer. fnr-guard blir ikke installert."
fi

# Homebrew krever at taps utenfor kjernen er stolt på. setup-harness.sh
# installerer cplt og nav-pilot fra Navs tap.
section "Navs Homebrew-tap (cplt og nav-pilot):"
run brew tap navikt/tap
run brew trust navikt/tap

section "Agent-harness (setup-harness.sh):"
run "$SCRIPT_DIR/setup-harness.sh" --agent "$AGENT"

section "Repoene (clone-repos.sh):"
if ! run "$SCRIPT_DIR/clone-repos.sh"; then
  warn "clone-repos.sh feilet. Se meldingene over, og kjør skriptet på nytt."
fi

section "Sjekk (doctor.sh):"
run "$SCRIPT_DIR/doctor.sh" --agent "$AGENT" || true

echo ""
echo "────────────────────────────────────────"
echo -e "${GREEN}${BOLD}✅ Ferdig.${NC} Åpne en ny terminal, så JAVA_HOME og PATH gjelder."
