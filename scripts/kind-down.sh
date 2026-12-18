#!/usr/bin/env bash
# Sletter det lokale kind-clusteret «tiltak». Data i clusteret forsvinner.
set -euo pipefail

ROT="$(cd "$(dirname "$0")/.." && pwd)"
GRONN='\033[0;32m'; GUL='\033[0;33m'; NULL='\033[0m'

if kind get clusters 2>/dev/null | grep -qx tiltak; then
  kind delete cluster --name tiltak --kubeconfig "$ROT/.kind/kubeconfig"
  printf "${GRONN}✓ %s${NULL}\n" "Clusteret tiltak er slettet"
else
  printf "${GUL}⟳ %s${NULL}\n" "Clusteret tiltak finnes ikke"
fi
