#!/usr/bin/env bash
# Henter nye endringer i tiltak-developer og repoene i repos.txt.
#
# Bruk:
#   ./scripts/sync-repos.sh                    # bytter aldri branch
#   ./scripts/sync-repos.sh --default-branch   # bytter repoene i repos/ til main/master først
#
# Repoene ligger i repos/<repo>. Skriptet bruker kun fetch og
# fast-forward-pull når det oppdaterer repoer. Med --default-branch bytter det
# til standardbranchen i repoer uten endringer i sporede filer. Andre brancher
# og commits på dem blir liggende urørt. tiltak-developer bytter aldri branch,
# fordi skriptet selv ligger der.
# Kontroll av hooks og MCP kan legges til senere.

set -o pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
list="$script_dir/repos.txt"

updated=()
unchanged=()
skipped=()
failed=()
seen_paths=()
switched=()
switch_default=false

if [[ ! -f "$list" ]]; then
  printf 'Fant ikke %s\n' "$list" >&2
  exit 1
fi

for arg in "$@"; do
  case "$arg" in
    --default-branch) switch_default=true ;;
    *)
      printf 'Ukjent argument: %s. Bruk: %s [--default-branch]\n' "$arg" "$0" >&2
      exit 2
      ;;
  esac
done

contains() {
  local needle="$1" item
  shift
  for item in "$@"; do
    [[ "$item" == "$needle" ]] && return 0
  done
  return 1
}

skip_repo() {
  local path="$1" reason="$2"
  skipped+=("$path ($reason)")
  printf 'Hopper over %s (%s)\n' "$path" "$reason"
}

fail_repo() {
  local path="$1" reason="$2"
  failed+=("$path ($reason)")
  printf 'Feilet %s (%s)\n' "$path" "$reason" >&2
}

sync_repo() {
  local repo_path="$1" label="$2" may_switch="${3:-false}" remotes status default_branch current_branch upstream before after remote origin_found
  printf '== %s ==\n' "$label"

  if [[ ! -d "$repo_path" ]]; then
    skip_repo "$label" 'mangler repo, kjør ./scripts/clone-repos.sh'
    return 0
  fi

  if ! git -C "$repo_path" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    skip_repo "$label" 'mangler Git-repo, kjør ./scripts/clone-repos.sh'
    return 0
  fi

  remotes="$(git -C "$repo_path" remote 2>/dev/null)" || {
    fail_repo "$label" 'kunne ikke lese remoter'
    return 0
  }
  if [[ -z "$remotes" ]]; then
    skip_repo "$label" 'ingen remote'
    return 0
  fi
  origin_found=0
  while IFS= read -r remote; do
    if [[ "$remote" == 'origin' ]]; then
      origin_found=1
      break
    fi
  done <<< "$remotes"
  if ((origin_found == 0)); then
    skip_repo "$label" 'mangler origin-remote'
    return 0
  fi

  if ! status="$(git -C "$repo_path" status --porcelain --untracked-files=no 2>/dev/null)"; then
    fail_repo "$label" 'kunne ikke lese Git-status'
    return 0
  fi
  if [[ -n "$status" ]]; then
    skip_repo "$label" 'endringer i sporede filer'
    return 0
  fi

  if ! git -C "$repo_path" fetch; then
    fail_repo "$label" 'git fetch feilet'
    return 0
  fi

  default_branch="$(git -C "$repo_path" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
  default_branch="${default_branch#origin/}"
  if [[ -z "$default_branch" ]]; then
    if git -C "$repo_path" show-ref --verify --quiet refs/remotes/origin/main || git -C "$repo_path" show-ref --verify --quiet refs/heads/main; then
      default_branch='main'
    elif git -C "$repo_path" show-ref --verify --quiet refs/remotes/origin/master || git -C "$repo_path" show-ref --verify --quiet refs/heads/master; then
      default_branch='master'
    else
      skip_repo "$label" 'fant ingen standardbranch'
      return 0
    fi
  fi

  current_branch="$(git -C "$repo_path" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
  if [[ "$may_switch" == true && "$current_branch" != "$default_branch" ]]; then
    # git switch nekter hvis usporede filer ville blitt overskrevet.
    if ! git -C "$repo_path" switch --quiet "$default_branch"; then
      fail_repo "$label" "kunne ikke bytte til $default_branch"
      return 0
    fi
    switched+=("$label (fra ${current_branch:-frakoblet HEAD} til $default_branch)")
    printf 'Byttet %s fra %s til %s\n' "$label" "${current_branch:-frakoblet HEAD}" "$default_branch"
    current_branch="$default_branch"
  fi
  if [[ -z "$current_branch" ]]; then
    skip_repo "$label" 'HEAD er frakoblet'
    return 0
  fi
  if [[ "$current_branch" != "$default_branch" ]]; then
    skip_repo "$label" "branch er $current_branch, ikke standardbranchen $default_branch"
    return 0
  fi

  upstream="$(git -C "$repo_path" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || true)"
  if [[ "$upstream" != "origin/$default_branch" ]]; then
    skip_repo "$label" 'mangler upstream til origin/standardbranchen'
    return 0
  fi

  if ! git -C "$repo_path" merge-base --is-ancestor HEAD "$upstream"; then
    skip_repo "$label" 'kan ikke fast-forwardes'
    return 0
  fi

  before="$(git -C "$repo_path" rev-parse HEAD)" || {
    fail_repo "$label" 'kunne ikke lese HEAD'
    return 0
  }
  if ! git -C "$repo_path" pull --ff-only; then
    if ! git -C "$repo_path" merge-base --is-ancestor HEAD "$upstream"; then
      skip_repo "$label" 'kan ikke fast-forwardes'
    else
      fail_repo "$label" 'git pull --ff-only feilet'
    fi
    return 0
  fi
  after="$(git -C "$repo_path" rev-parse HEAD)" || {
    fail_repo "$label" 'kunne ikke lese HEAD etter pull'
    return 0
  }

  if [[ "$before" == "$after" ]]; then
    unchanged+=("$label")
    printf 'Uendret %s\n' "$label"
  else
    updated+=("$label")
    printf 'Oppdatert %s\n' "$label"
  fi
}

print_group() {
  local title="$1" item
  shift
  printf '\n%s\n' "$title"
  if (($# == 0)); then
    printf '  Ingen\n'
    return
  fi
  for item in "$@"; do
    printf '  - %s\n' "$item"
  done
}

# Ta med tiltak-developer selv.
sync_repo "$script_dir" 'tiltak-developer'

while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%%#*}"
  line="$(printf '%s' "$line" | tr -d '[:space:]')"
  [[ -z "$line" ]] && continue

  repo_path="$script_dir/repos/$line"
  if contains "$repo_path" "${seen_paths[@]}"; then
    continue
  fi
  seen_paths+=("$repo_path")
  sync_repo "$repo_path" "repos/$line" "$switch_default"
done <"$list"

if [[ "$switch_default" == true ]]; then
  print_group 'Byttet branch' "${switched[@]}"
fi
print_group 'Oppdatert' "${updated[@]}"
print_group 'Uendret' "${unchanged[@]}"
print_group 'Hoppet over' "${skipped[@]}"
print_group 'Feilet' "${failed[@]}"

if ((${#failed[@]} > 0)); then
  exit 1
fi
