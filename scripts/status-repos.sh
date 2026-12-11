#!/usr/bin/env bash
# Viser branch og endrede filer for tiltak-developer og alle repoene i repos.txt.
# Skriptet henter ikke fra remote. Foran/bak gjelder siste fetch.
#
# Bruk:
#   ./scripts/status-repos.sh             # alle repoer
#   ./scripts/status-repos.sh --changed   # bare repoer som har endringer eller ikke er på standardbranchen
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
LIST="$ROOT_DIR/repos.txt"

bare_endret=false
for arg in "$@"; do
  case "$arg" in
    --changed) bare_endret=true ;;
    *) echo "Ukjent argument: $arg. Bruk: $0 [--changed]" >&2; exit 2 ;;
  esac
done

if [[ -t 1 ]]; then
  GREEN=$'\033[0;32m'; YELLOW=$'\033[0;33m'; RED=$'\033[0;31m'; BOLD=$'\033[1m'; NC=$'\033[0m'
else
  GREEN=''; YELLOW=''; RED=''; BOLD=''; NC=''
fi

vis_repo() {
  local path="$1" navn="$2" branch standard upstream teller foran bak endringer info=""

  if [[ ! -d "$path" ]]; then
    [[ "$bare_endret" == true ]] && return 0
    printf '%s %s%s%s: ikke klonet\n' "${YELLOW}⟳${NC}" "$BOLD" "$navn" "$NC"
    return 0
  fi

  branch="$(git -C "$path" symbolic-ref --quiet --short HEAD 2>/dev/null || echo "(frakoblet $(git -C "$path" rev-parse --short HEAD))")"
  standard="$(git -C "$path" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
  standard="${standard#origin/}"
  endringer="$(git -C "$path" status --short 2>/dev/null)"

  upstream="$(git -C "$path" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || true)"
  if [[ -n "$upstream" ]]; then
    teller="$(git -C "$path" rev-list --left-right --count "HEAD...$upstream" 2>/dev/null || echo "0 0")"
    foran="${teller%%[[:space:]]*}"
    bak="${teller##*[[:space:]]}"
    ((foran > 0)) && info+=" ↑$foran"
    ((bak > 0)) && info+=" ↓$bak"
  else
    info+=" (ingen upstream)"
  fi

  local paa_standard=true
  [[ -n "$standard" && "$branch" != "$standard" ]] && paa_standard=false

  if [[ "$bare_endret" == true && -z "$endringer" && "$paa_standard" == true && -z "${info// /}" ]]; then
    return 0
  fi

  local symbol="${GREEN}✓${NC}" branch_farge="$branch"
  [[ "$paa_standard" == false ]] && branch_farge="${YELLOW}${branch}${NC}"
  [[ -n "$endringer" ]] && symbol="${RED}✗${NC}"

  printf '%s %s%s%s [%s]%s\n' "$symbol" "$BOLD" "$navn" "$NC" "$branch_farge" "$info"
  if [[ -n "$endringer" ]]; then
    printf '%s\n' "$endringer" | sed 's/^/    /'
  fi
}

vis_repo "$ROOT_DIR" "tiltak-developer"

if [[ -f "$LIST" ]]; then
  sett=" "
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="$(printf '%s' "$line" | tr -d '[:space:]')"
    [[ -z "$line" || "$sett" == *" $line "* ]] && continue
    sett+="$line "
    vis_repo "$ROOT_DIR/repos/$line" "repos/$line"
  done <"$LIST"
fi

echo ""
echo "✓ rent  ✗ endrede filer  gul branch: ikke standardbranchen  ↑ foran  ↓ bak (fra siste fetch)"
