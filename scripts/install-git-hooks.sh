#!/usr/bin/env bash
# Installerer fnr-guard i tiltak-developer og repoene i roots i .fnr-guard.json
# (repos/*). --all tar i tillegg med alle andre underliggende Git-repoer.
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

feil=0
for repo in "${repos[@]}"; do
  if ! git -C "$repo" rev-parse --show-toplevel >/dev/null 2>&1; then
    continue
  fi
  repo_navn="${repo#"$ROOT_REPO_DIR"/}"
  [[ "$repo" == "$ROOT_REPO_DIR" ]] && repo_navn="."
  echo "$repo_navn:"
  if ! (cd "$repo" && "$FNR_GUARD" "${install_args[@]}"); then
    feil=1
  fi
done

exit "$feil"
