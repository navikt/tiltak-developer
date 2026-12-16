#!/usr/bin/env bash
# Setter opp agent-harnessen (cplt-sandbox, nav-pilot og valgt agent) for utviklere i Team Tiltak.
#
# Tilpasset fra navikt/watson-developer (scripts/setup-harness.sh, f52cd03).
# Avvik fra Watson er markert med «Avvik fra Watson».
# Idempotent — trygt å kjøre flere ganger.
set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
BOLD='\033[1m'
NC='\033[0m'

ok()   { echo -e "  ${GREEN}✓${NC}  $1"; }
skip() { echo -e "  ${YELLOW}⟳${NC}  $1"; }
fail() { echo -e "  ${RED}✗${NC}  $1"; exit 1; }
info() { echo -e "  ${BOLD}ℹ${NC}  $1"; }

AGENT_ARG=""
AGENT_FLAG_SET=false
while [[ "$#" -gt 0 ]]; do
    case "$1" in
        --agent)
            [[ "$#" -ge 2 ]] || fail "Mangler verdi etter --agent. Gyldige verdier: opencode, copilot, pi."
            AGENT_ARG="$2"
            AGENT_FLAG_SET=true
            shift
            ;;
        *) fail "Ukjent argument: $1. Bruk --agent <navn>." ;;
    esac
    shift
done

resolve_agent() {
    local agent_file
    agent_file="$HOME/.config/tiltak-developer/agent"
    if [[ "$AGENT_FLAG_SET" == true ]]; then
        AGENT="$AGENT_ARG"
        AGENT_SOURCE="flag"
    elif [[ -n "${TILTAK_AGENT:-}" ]]; then
        AGENT="$TILTAK_AGENT"
        AGENT_SOURCE="env"
    elif [[ -f "$agent_file" ]]; then
        IFS= read -r AGENT < "$agent_file" || AGENT=""
        AGENT_SOURCE="file"
    else
        AGENT="opencode"
        AGENT_SOURCE="default"
    fi

    case "$AGENT" in
        opencode|copilot|pi) ;;
        *) fail "Ugyldig agent '$AGENT'. Gyldige verdier: opencode, copilot, pi." ;;
    esac
}

resolve_agent
if [[ "$AGENT_SOURCE" == "flag" || "$AGENT_SOURCE" == "env" ]]; then
    AGENT_CONFIG_DIR="$HOME/.config/tiltak-developer"
    mkdir -p "$AGENT_CONFIG_DIR"
    printf '%s\n' "$AGENT" > "$AGENT_CONFIG_DIR/agent"
fi

# ─── Plattformsjekk ──────────────────────────────────────────────────────────

if [[ "$(uname -s)" != "Darwin" ]]; then
    fail "Dette scriptet støtter kun macOS"
fi

if ! command -v brew &>/dev/null; then
    fail "Homebrew er ikke installert — se https://brew.sh"
fi

echo ""
echo -e "${BOLD}🔒 Tiltak: oppsett av cplt og $AGENT${NC}"
echo "────────────────────────────────────────"

# ─── Installer cplt ──────────────────────────────────────────────────────────

echo ""
echo -e "${BOLD}cplt (sandbox):${NC}"

if command -v cplt &>/dev/null; then
    skip "cplt er allerede installert ($(cplt --version 2>/dev/null || echo 'ukjent versjon'))"
else
    info "Installerer cplt..."
    brew install navikt/tap/cplt
    ok "cplt installert"
fi

# ─── Installer nav-pilot ─────────────────────────────────────────────────────

echo ""
echo -e "${BOLD}nav-pilot:${NC}"

if command -v nav-pilot &>/dev/null; then
    skip "nav-pilot er allerede installert ($(nav-pilot --version 2>/dev/null || echo 'ukjent versjon'))"
else
    info "Installerer nav-pilot..."
    brew install navikt/tap/nav-pilot
    ok "nav-pilot installert"
fi

# ─── Detekter node version manager ──────────────────────────────────────────

# n (tj/n) installerer node til $N_PREFIX/bin, og standardprefikset er /usr/local.
detect_n_prefix() {
    if ! command -v n &>/dev/null && [[ -z "${N_PREFIX:-}" ]]; then
        return 1
    fi
    local prefix="${N_PREFIX:-/usr/local}"
    if [[ ! -x "$prefix/bin/node" ]]; then
        return 1
    fi
    echo "$prefix"
}

detect_node_path() {
    # fnm
    if [[ -d "$HOME/Library/Application Support/fnm" ]]; then
        echo "$HOME/Library/Application Support/fnm"
        return
    fi
    if [[ -d "$HOME/.local/share/fnm" ]]; then
        echo "$HOME/.local/share/fnm"
        return
    fi

    # nvm
    if [[ -d "${NVM_DIR:-$HOME/.nvm}" ]]; then
        echo "${NVM_DIR:-$HOME/.nvm}"
        return
    fi

    # volta
    if [[ -d "$HOME/.volta" ]]; then
        echo "$HOME/.volta"
        return
    fi

    # mise (kun node-installasjoner)
    if [[ -d "$HOME/.local/share/mise/installs/node" ]]; then
        echo "$HOME/.local/share/mise/installs/node"
        return
    fi

    return 1
}

echo ""
echo -e "${BOLD}Node version manager:${NC}"

NODE_PATH=""
BREW_PREFIX="$(brew --prefix)"
NODE_BIN="$(command -v node || true)"
if N_PREFIX_PATH=$(detect_n_prefix); then
    if [[ "$N_PREFIX_PATH" == "/usr/local" ]]; then
        # Sandboxen kan allerede lese /usr/local, så standardoppsettet til n
        # trenger ingen ekstra read-path.
        NODE_PATH=""
        ok "n-node ($N_PREFIX_PATH/bin/node), trenger ingen ekstra tilgang"
    else
        NODE_PATH="$N_PREFIX_PATH"
        ok "Detektert n: $NODE_PATH"
    fi
elif NODE_PATH=$(detect_node_path); then
    ok "Detektert: $NODE_PATH"
elif [[ -n "$NODE_BIN" && "$NODE_BIN" == "$BREW_PREFIX/"* ]]; then
    # Homebrew-node ligger under Homebrew-prefikset, som sandboxen allerede kan
    # lese (samme grunn som for Homebrew-JDK under). Ingen ekstra read-path trengs.
    NODE_PATH=""
    ok "Homebrew-node ($NODE_BIN), trenger ingen ekstra tilgang"
else
    echo ""
    info "Kunne ikke detektere node version manager automatisk."
    info "Vanlige stier: \$N_PREFIX (n), ~/.nvm (nvm), ~/.volta (volta), ~/.local/share/fnm (fnm). Node fra Homebrew trenger ingen sti."
    echo ""
    read -rp "  Sti til din node version manager (eller trykk Enter for å hoppe over): " NODE_PATH
    if [[ -z "$NODE_PATH" ]]; then
        echo -e "  ${YELLOW}⟳${NC}  Hopper over — du kan legge til read-path manuelt i ~/.config/cplt/config.toml"
    else
        # Ekspander ~ til $HOME
        NODE_PATH="${NODE_PATH/#\~/$HOME}"
        if [[ ! -d "$NODE_PATH" ]]; then
            fail "Katalogen finnes ikke: $NODE_PATH"
        fi
        ok "Bruker: $NODE_PATH"
    fi
fi

# ─── Detekter JDK (for Maven-prosjektene) ─────────────────────────────

detect_java_home() {
    # Foretrekk en Homebrew-installert JDK — disse ligger under /opt/homebrew/
    # og unngår cplt-sandboxens read-blokkering av ~/Library/Java/JavaVirtualMachines.
    local brew_jdk
    # Repoene bruker Java 25. Formelen openjdk er nyeste versjon, som Lombok
    # ikke støtter, så den brukes ikke.
    for formula in openjdk@25; do
        if brew_jdk="$(brew --prefix "$formula" 2>/dev/null)" && [[ -d "$brew_jdk" ]]; then
            echo "$brew_jdk"
            return
        fi
    done

    # Fallback: jenv-styrt JDK. Disse ligger under ~/Library/Java/JavaVirtualMachines
    # og krever at stien legges til allow.read eksplisitt (håndteres under).
    if command -v jenv &>/dev/null; then
        local jenv_home
        if jenv_home="$(jenv prefix 2>/dev/null)" && [[ -d "$jenv_home" ]]; then
            # Følg symlink til den faktiske JDK-installasjonen
            echo "$(cd "$jenv_home" && pwd -P)"
            return
        fi
    fi

    return 1
}

echo ""
echo -e "${BOLD}Java/JDK (for Maven-prosjektene):${NC}"

JAVA_HOME_PATH=""
JDK_IS_JENV_MANAGED=false
if JAVA_HOME_PATH=$(detect_java_home); then
    if [[ "$JAVA_HOME_PATH" == "$HOME/Library/Java/JavaVirtualMachines/"* ]]; then
        JDK_IS_JENV_MANAGED=true
        ok "Detektert (jenv-styrt): $JAVA_HOME_PATH"
        info "Denne stien legges til allow.read — anbefaler ellers en Homebrew-JDK (brew install openjdk@25)"
    else
        ok "Detektert (Homebrew): $JAVA_HOME_PATH"
    fi
else
    skip "Fant ingen JDK automatisk — installer med: brew install openjdk@25"
fi

# ─── Generer cplt-config ─────────────────────────────────────────────────────

echo ""
echo -e "${BOLD}cplt-konfigurasjon:${NC}"

CONFIG_DIR="$HOME/.config/cplt"
CONFIG_FILE="$CONFIG_DIR/config.toml"

# Rotkatalogen til tiltak-developer. De klonede repoene ligger under repos/.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TILTAK_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Bygg read-array
# - Xcode CLI tools (git, clang etc.)
# - node version manager (hvis detektert)
# - Ingen Maven-filer. Repoene henter interne pakker fra Navs speil av GitHub
#   Packages (github-package-registry-mirror.gc.nav.no), som ikke krever token.
#   Sandboxen trenger derfor ikke ~/.m2/settings.xml. ~/.m2/repository er
#   lokal cache for Maven, ikke secrets.
#   Avvik fra Watson: Watson gir lesetilgang til ~/.gradle/gradle.properties,
#   som ofte inneholder token til GitHub Packages.
# - detektert JDK (Homebrew eller jenv-styrt) — se detect_java_home over.
#   Maven og IDE-er kan trenge å lese JDK-filer direkte,
#   så vi legger til stien uansett hvilken JDK som ble funnet.
#
# NB: ~/.kube/config gis bevisst IKKE lesetilgang her. Filen inneholder som
# regel et klientsertifikat/-nøkkel eller token med cluster-admin-tilgang til
# klusteret (kind lagrer ikke bare metadata der), og det er ikke ønskelig at
# sandbox-agenten skal ha slik tilgang som standard — selv om det lokale
# kind-klusteret ikke inneholder ekte hemmeligheter. Kjør kubectl/Tilt direkte
# i terminalen (utenfor sandboxen), eller legg til tilgangen selv i
# ~/.config/cplt/config.toml hvis du bevisst ønsker at agenten skal kunne
# bruke kubectl/Tilt.
READ_PATHS='["/Applications/Xcode.app"'
if [[ -n "$NODE_PATH" ]]; then
    READ_PATHS="$READ_PATHS, \"$NODE_PATH\""
fi
if [[ -n "$JAVA_HOME_PATH" ]]; then
    READ_PATHS="$READ_PATHS, \"$JAVA_HOME_PATH\""
fi
READ_PATHS="$READ_PATHS]"

# Config genereres/oppdateres av scripts/lib/cplt_config.py. Skriptet bruker
# tomllib (Python 3.11+) til å lese og verifisere config, og endrer bare
# nøklene det styrer. Resten av filen (kommentarer, andre nøkler og seksjoner)
# står uendret.
#
# - Ved oppretting: [allow] får read/write/ports med stiene over, og
#   standardverdiene under [sandbox] settes.
# - Ved oppdatering: tiltak-root legges til i write, standardverdiene under
#   [sandbox] settes, og eventuell tilgang til ~/.kube og skrivetilgang til
#   foreldrekatalogen til tiltak-root fjernes. Se cplt_config.py.
FRESH_WRITE_PATHS='["'"$TILTAK_ROOT"'"]'
FRESH_CACHE_EXEC='["ms-playwright"]'
# Avvik fra Watson: Watson åpner port 5174 for frontend. Vi vet ikke ennå
# hvilke porter vi trenger lokalt, så ingen porter åpnes.
PORTS_JSON='[]'
REQUIRED_WRITE='["'"$TILTAK_ROOT"'"]'
REQUIRED_PORTS='[]'
LEGACY_KUBECONFIG_PATH="$HOME/.kube/config"

# Finn en brukbar python3.11+ (kreves for tomllib, som brukes til å lese/
# skrive cplt-config trygt). Mangler den, installerer vi python@3.12 med
# Homebrew i stedet for å feile på en ren maskin.
resolve_python() {
    local candidate
    for candidate in python3 python3.13 python3.12 python3.11; do
        if command -v "$candidate" &>/dev/null \
            && "$candidate" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' 2>/dev/null; then
            command -v "$candidate"
            return 0
        fi
    done
    return 1
}

PYTHON_BIN="$(resolve_python || true)"
if [[ -z "$PYTHON_BIN" ]]; then
    info "Fant ingen python3.11+ — installerer python@3.12 automatisk med Homebrew..."
    brew install python@3.12 &>/dev/null || true
    # python@3.12 er keg-only i Homebrew og legger ikke nødvendigvis en
    # uversjonert `python3` på PATH — let derfor eksplisitt etter formelens
    # egen binærkatalog og legg den til PATH før vi prøver på nytt.
    BREW_PY_PREFIX="$(brew --prefix python@3.12 2>/dev/null || true)"
    if [[ -n "$BREW_PY_PREFIX" && -d "$BREW_PY_PREFIX/libexec/bin" ]]; then
        export PATH="$BREW_PY_PREFIX/libexec/bin:$PATH"
    elif [[ -n "$BREW_PY_PREFIX" && -d "$BREW_PY_PREFIX/bin" ]]; then
        export PATH="$BREW_PY_PREFIX/bin:$PATH"
    fi
    PYTHON_BIN="$(resolve_python || true)"
fi
if [[ -z "$PYTHON_BIN" ]]; then
    fail "Fant ikke python3.11+ (kreves for tomllib, brukt til å lese/skrive cplt-config), og automatisk installasjon feilet. Kjør: brew install python@3.12, og sørg for at \$(brew --prefix python@3.12)/libexec/bin er på PATH"
fi

mkdir -p "$CONFIG_DIR"

set +e
MERGE_RESULT="$("$PYTHON_BIN" "$SCRIPT_DIR/lib/cplt_config.py" \
    "$CONFIG_FILE" "$READ_PATHS" "$FRESH_WRITE_PATHS" "$FRESH_CACHE_EXEC" "$PORTS_JSON" \
    "$REQUIRED_WRITE" "$REQUIRED_PORTS" "$LEGACY_KUBECONFIG_PATH" "$AGENT")"
set -e

CONFIG_CHANGED=false
case "$MERGE_RESULT" in
    CREATED)
        ok "Opprettet $CONFIG_FILE"
        CONFIG_CHANGED=true
        ;;
    UPDATED*)
        BACKUP_FILE="${MERGE_RESULT#UPDATED }"
        info "Tok backup av eksisterende config: $BACKUP_FILE"
        ok "Oppdaterte $CONFIG_FILE med nødvendige tilganger uten å overskrive øvrige innstillinger"
        CONFIG_CHANGED=true
        ;;
    ALREADY_OK)
        skip "Config finnes allerede med nødvendige tilganger: $CONFIG_FILE"
        ;;
    NO_TOMLLIB)
        fail "python3 mangler tomllib (krever Python 3.11+) — kan ikke sjekke/oppdatere $CONFIG_FILE trygt"
        ;;
    PARSE_ERROR*)
        fail "Kunne ikke lese $CONFIG_FILE som TOML: ${MERGE_RESULT#PARSE_ERROR }"
        ;;
    PATCH_VERIFICATION_FAILED*)
        fail "Automatisk oppdatering av $CONFIG_FILE besto ikke verifisering (${MERGE_RESULT#PATCH_VERIFICATION_FAILED }) — ingen endringer ble skrevet. Rediger filen manuelt."
        ;;
    *)
        fail "Uventet resultat fra cplt-config-oppdatering: $MERGE_RESULT"
        ;;
esac

# ─── MCP-servere ─────────────────────────────────────────────────────────────

echo ""
info "MCP-oppsett er ikke laget ennå for tiltak-developer"

# ─── Restart-sjekk ────────────────────────────────────────────────────────────
# cplt-sandboxen leser config ved oppstart av den sandboxede prosessen.
# Hvis vi nettopp endret configen mens en agent/økt allerede kjører inne i
# sandboxen (dvs. $__CPLT_WRAPPED er satt), vil den økten fortsette å bruke de
# gamle tilgangene — og kommandoer som mvn vil da feile med
# "Operation not permitted" helt til økten restartes.
if [[ "$CONFIG_CHANGED" == true ]]; then
    echo ""
    if [[ -n "${__CPLT_WRAPPED:-}" ]]; then
        echo -e "${YELLOW}⚠${NC}  Denne økten kjører allerede inne i cplt-sandboxen med den forrige konfigurasjonen."
        echo "   De nye tilgangene trer først i kraft i en ny økt."
        echo "   Avslutt denne $AGENT-økten og start den på nytt før du fortsetter,"
        echo "   ellers vil kommandoer som mvn sannsynligvis feile."
    else
        info "Restart '$AGENT' (eller åpne en ny terminal) for at de nye cplt-tilgangene skal tre i kraft."
    fi
fi

# ─── Shell-install ───────────────────────────────────────────────────────────

echo ""
echo -e "${BOLD}Shell-alias:${NC}"

if cplt --shell-install --agent "$AGENT" 2>&1 | grep -q "already"; then
    skip "Shell-alias var allerede konfigurert"
else
    ok "'$AGENT' kjører nå gjennom cplt-sandboxen"
fi

# ─── Oppsummering ────────────────────────────────────────────────────────────

echo ""
echo "────────────────────────────────────────"
echo -e "${GREEN}${BOLD}✅ Ferdig!${NC}"
echo ""
echo "  Neste steg:"
echo "    1. Restart shell (eller: source ~/.zshrc)"
echo "    2. Kjør: cplt doctor"
echo "    3. Start $AGENT med sandbox: $AGENT"
echo ""
