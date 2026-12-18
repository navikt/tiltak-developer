#!/usr/bin/env bash
# Starter standardnettleseren med en egen profil som bare når clusteret, og åpner landingssiden.
#
# Chromium-baserte nettlesere (Chrome, Edge, Brave, Vivaldi, Chromium):
#   --host-resolver-rules: bare localhost og mock-oauth2-server får en adresse, alt annet feiler.
#   --proxy-server: alt som ikke går til unntakene, sendes til en port som ikke svarer.
#                   Det stopper også kall rett til IP-adresser.
# Firefox-baserte nettlesere (Firefox, Zen):
#   user.js setter samme sperre: proxy til en port som ikke svarer, og mock-oauth2-server
#   slås opp som 127.0.0.1 (network.dns.localDomains).
#
# Safari og andre nettlesere har ikke slike innstillinger og støttes ikke.
# Velg en annen nettleser med: ./scripts/kind-browser.sh --nettleser <bundle-id> [url ...]
# Profilene ligger i .kind/nettleser/ og deles ikke med din vanlige nettleser.
set -euo pipefail

ROT="$(cd "$(dirname "$0")/.." && pwd)"
ROD='\033[0;31m'; GRONN='\033[0;32m'; GUL='\033[0;33m'; NULL='\033[0m'
feil() { printf "${ROD}✗ %s${NULL}\n" "$1" >&2; exit 1; }
ok()   { printf "${GRONN}✓ %s${NULL}\n" "$1"; }

BUNDLE_ID=""
if [[ "${1:-}" == "--nettleser" ]]; then
  BUNDLE_ID="${2:?Mangler bundle-id etter --nettleser}"
  shift 2
fi
# Åpner landingssiden, som viser alle appene. Oppgi egne adresser som argumenter for å overstyre.
LANDINGSSIDE="http://localhost:8000"
URLS=()
if (( $# )); then
  URLS=("$@")
else
  curl -s --noproxy '*' -o /dev/null --max-time 3 "$LANDINGSSIDE" \
    || feil "Landingssiden svarer ikke på $LANDINGSSIDE. Start port-forward med ./scripts/kind-port-forward.sh"
  URLS=("$LANDINGSSIDE")
fi
(( ${#URLS[@]} )) || feil "Ingen frontender svarer. Start port-forward med ./scripts/kind-port-forward.sh"

if [[ -z "$BUNDLE_ID" ]]; then
  plist="$HOME/Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist"
  if [[ -f "$plist" ]]; then
    BUNDLE_ID="$(plutil -extract LSHandlers json -o - "$plist" 2>/dev/null | node -e '
      let s = ""; process.stdin.on("data", (d) => (s += d)).on("end", () => {
        const h = JSON.parse(s).find((x) => x.LSHandlerURLScheme === "https");
        console.log(h ? h.LSHandlerRoleAll : "");
      });' || true)"
  fi
  # Uten eget valg i macOS er Safari standard.
  BUNDLE_ID="${BUNDLE_ID:-com.apple.safari}"
fi
BUNDLE_ID="$(tr '[:upper:]' '[:lower:]' <<<"$BUNDLE_ID")"

app="$(osascript -e "POSIX path of (path to application id \"$BUNDLE_ID\")" 2>/dev/null || true)"
[[ -n "$app" ]] || feil "Fant ikke nettleseren $BUNDLE_ID"
program="${app%/}/Contents/MacOS/$(defaults read "${app%/}/Contents/Info" CFBundleExecutable)"
[[ -x "$program" ]] || feil "Fant ikke programfila til $BUNDLE_ID i $app"

case "$BUNDLE_ID" in
  com.google.chrome|com.google.chrome.beta|com.microsoft.edgemac|com.brave.browser|com.vivaldi.vivaldi|org.chromium.chromium)
    profil="$ROT/.kind/nettleser/$BUNDLE_ID"
    mkdir -p "$profil"
    ok "Starter $(basename "$app" .app) med isolert profil"
    exec "$program" \
      --user-data-dir="$profil" \
      --host-resolver-rules="MAP localhost 127.0.0.1, MAP mock-oauth2-server 127.0.0.1, MAP * ~NOTFOUND" \
      --proxy-server="http://127.0.0.1:9" \
      --proxy-bypass-list="localhost;127.0.0.1;mock-oauth2-server" \
      --no-first-run --no-default-browser-check \
      --disable-background-networking --disable-component-update --disable-sync \
      --disable-features=OptimizationHints,MediaRouter \
      "${URLS[@]}"
    ;;
  org.mozilla.firefox|org.mozilla.firefoxdeveloperedition|org.mozilla.nightly|app.zen-browser.zen)
    profil="$ROT/.kind/nettleser/$BUNDLE_ID"
    mkdir -p "$profil"
    cat > "$profil/user.js" <<'EOF'
// Skrevet av scripts/kind-browser.sh. Endringer her blir overskrevet.
// Alt utenom localhost og mock-oauth2-server går til en proxy som ikke svarer.
user_pref("network.proxy.type", 1);
user_pref("network.proxy.http", "127.0.0.1");
user_pref("network.proxy.http_port", 9);
user_pref("network.proxy.share_proxy_settings", true);
user_pref("network.proxy.ssl", "127.0.0.1");
user_pref("network.proxy.ssl_port", 9);
user_pref("network.proxy.no_proxies_on", "localhost, 127.0.0.1, mock-oauth2-server");
user_pref("network.proxy.allow_hijacking_localhost", false);
// mock-oauth2-server slås opp som 127.0.0.1, der kind-port-forward.sh lytter.
user_pref("network.dns.localDomains", "mock-oauth2-server");
user_pref("network.trr.mode", 5);
user_pref("network.captive-portal-service.enabled", false);
user_pref("network.connectivity-service.enabled", false);
user_pref("app.update.enabled", false);
user_pref("datareporting.healthreport.uploadEnabled", false);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("toolkit.telemetry.enabled", false);
user_pref("browser.safebrowsing.malware.enabled", false);
user_pref("browser.safebrowsing.phishing.enabled", false);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.aboutwelcome.enabled", false);
EOF
    ok "Starter $(basename "$app" .app) med isolert profil"
    exec "$program" -no-remote -profile "$profil" "${URLS[@]}"
    ;;
  com.apple.safari)
    feil "Safari kan ikke isoleres eller slå opp mock-oauth2-server. Installer Chrome eller Firefox, eller velg en annen nettleser med --nettleser <bundle-id>."
    ;;
  *)
    feil "Nettleseren $BUNDLE_ID støttes ikke. Bruk en Chromium- eller Firefox-basert nettleser med --nettleser <bundle-id>, for eksempel org.mozilla.firefox."
    ;;
esac
