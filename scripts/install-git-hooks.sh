#!/usr/bin/env bash
# Installerer fnr-guard i tiltak-developer og repoene i roots i .fnr-guard.json
# (repos/*). --all tar i tillegg med alle andre underliggende Git-repoer.
# Repoer som bruker husky, må ha fnr-guard i .husky/pre-commit. Skriptet sjekker det.
# Se https://github.com/navikt/fnr-guard
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
FNR_GUARD="${FNR_GUARD_BIN:-$ROOT_REPO_DIR/node_modules/.bin/fnr-guard}"

modus=install
alle=false
force=false
for arg in "$@"; do
  case "$arg" in
    --all) alle=true ;;
    --force) force=true ;;
    --status) modus=status ;;
    *) echo "Bruk: $0 [--all] [--force] [--status]" >&2; exit 2 ;;
  esac
done

if ! command -v node >/dev/null 2>&1; then
  echo "node mangler. Installer Node 20+ før du bruker fnr-guard." >&2
  exit 1
fi

if [[ ! -x "$FNR_GUARD" ]]; then
  if command -v fnr-guard >/dev/null 2>&1; then
    FNR_GUARD="$(command -v fnr-guard)"
  else
    echo "Fant ikke fnr-guard. Kjør pnpm install i tiltak-developer først. ~/.npmrc må ha et token med read:packages." >&2
    exit 1
  fi
fi

git -C "$ROOT_REPO_DIR" rev-parse --show-toplevel >/dev/null 2>&1 || {
  echo "Dette skriptet må kjøres fra et Git-repo." >&2
  exit 1
}

repos=("$ROOT_REPO_DIR")
if [[ "$alle" == true ]]; then
  while IFS= read -r -d '' git_metadata; do
    repos+=("${git_metadata%/.git}")
  done < <(find "$ROOT_REPO_DIR" -mindepth 2 -name .git -print0 -prune)
fi

kommando="$modus"
if [[ "$modus" == install && "$force" == true ]]; then
  install_args=(install --force)
else
  install_args=("$kommando")
fi

# Repoer med husky setter core.hooksPath til .husky/_, så fnr-guard ikke kan
# installere egne hooks der. De må ha fnr-guard i .husky/pre-commit selv.
# fnr-guard sjekker ikke det, og melder alltid husky-repoer som ✗. Vi sjekker
# .husky/pre-commit og viser riktig status.

# Tidligere versjoner av skriptet la en blokk i ~/.config/husky/init.sh.
# Den fjernes, siden husky-repoene nå skal ha fnr-guard i .husky/pre-commit.
# Fjern denne delen når alle har kjørt skriptet.
HUSKY_INIT="${XDG_CONFIG_HOME:-$HOME/.config}/husky/init.sh"
HUSKY_START="# >>> tiltak-developer fnr-guard >>>"
HUSKY_SLUTT="# <<< tiltak-developer fnr-guard <<<"

fjern_gammel_husky_blokk() {
  local tmp
  [[ -f "$HUSKY_INIT" ]] && grep -qxF "$HUSKY_START" "$HUSKY_INIT" || return 0
  tmp="$(mktemp "$HUSKY_INIT.XXXXXX")"
  awk -v s="$HUSKY_START" -v e="$HUSKY_SLUTT" '$0==s{skip=1} !skip{print} $0==e{skip=0}' "$HUSKY_INIT" >"$tmp"
  if grep -q '[^[:space:]]' "$tmp"; then
    mv "$tmp" "$HUSKY_INIT"
  else
    rm -f "$tmp" "$HUSKY_INIT"
  fi
  echo "husky: fjernet gammel fnr-guard-blokk fra $HUSKY_INIT"
}

# Leser utskriften fra fnr-guard og bytter ut linjene for husky-repoer med
# resultatet av vår egen sjekk av .husky/pre-commit. Forslaget fnr-guard skriver
# om å endre pre-commit, fjernes. Setter husky_mangler til antall husky-repoer
# uten fnr-guard.
husky_mangler=0

# Farger ✓, ✗ og ⚠ som doctor.sh gjør, men bare når utskriften går til en terminal.
if [[ -t 1 ]]; then
  GREEN=$'\033[0;32m'; YELLOW=$'\033[0;33m'; RED=$'\033[0;31m'; NC=$'\033[0m'
else
  GREEN=''; YELLOW=''; RED=''; NC=''
fi
skriv() {
  local linje="$1"
  linje="${linje/✓/${GREEN}✓${NC}}"
  linje="${linje/✗/${RED}✗${NC}}"
  linje="${linje/⚠/${YELLOW}⚠${NC}}"
  printf '%s\n' "$linje"
}

vis_status() {
  local linje repo_rel hopp=false
  while IFS= read -r linje; do
    if [[ "$linje" =~ ^([[:space:]]*)(✗|⚠)\ ([^:]+):\ .*bruker\ husky ]]; then
      repo_rel="${BASH_REMATCH[3]}"
      if grep -qs 'fnr-guard' "$ROOT_REPO_DIR/$repo_rel/.husky/pre-commit"; then
        skriv "${BASH_REMATCH[1]}✓ $repo_rel: husky, fnr-guard står i .husky/pre-commit"
      else
        skriv "${BASH_REMATCH[1]}✗ $repo_rel: husky, fnr-guard mangler i .husky/pre-commit"
        husky_mangler=$((husky_mangler + 1))
      fi
      hopp=true
      continue
    fi
    if [[ "$hopp" == true && ( -z "${linje//[[:space:]]/}" || "$linje" == *"fnr-guard scan --staged"* ) ]]; then
      continue
    fi
    hopp=false
    skriv "$linje"
  done
}

if [[ "$modus" == install ]]; then
  fjern_gammel_husky_blokk
fi

feil=0
for repo in "${repos[@]}"; do
  if ! git -C "$repo" rev-parse --show-toplevel >/dev/null 2>&1; then
    continue
  fi
  repo_navn="${repo#"$ROOT_REPO_DIR"/}"
  [[ "$repo" == "$ROOT_REPO_DIR" ]] && repo_navn="."
  echo "$repo_navn:"
  kode=0
  if [[ "$modus" == status ]]; then
    utdata="$(cd "$repo" && "$FNR_GUARD" status 2>&1)" || kode=$?
  else
    utdata="$(cd "$repo" && "$FNR_GUARD" "${install_args[@]}" 2>&1)" || kode=$?
  fi
  vis_status <<<"$utdata"
  andre_feil="$(printf '%s\n' "$utdata" | grep -E '✗|⚠' | grep -v 'bruker husky' || true)"
  if [[ -n "$andre_feil" ]]; then
    feil=1
  elif [[ "$kode" -ne 0 ]] && ! printf '%s\n' "$utdata" | grep -q 'bruker husky'; then
    feil=1
  fi
done

if ((husky_mangler > 0)); then
  echo "Legg til fnr-guard i .husky/pre-commit i repoene merket ✗ over. Se https://github.com/navikt/fnr-guard"
  feil=1
fi

exit "$feil"
