# Funksjoner fra watson-developer som vi skal sette opp her

Lista viser funksjonene i [navikt/watson-developer](https://github.com/navikt/watson-developer) og hvor langt vi har kommet med hver av dem i dette repoet. Målet er et `tiltak-developer`-repo for Team Tiltak.

Referansen er Watson-commit [`f52cd03`](https://github.com/navikt/watson-developer/tree/f52cd03f324792caba914805dabf18f083a1db6c). Status er sist vurdert 10. desember 2026.

## Statusverdier

- ✅ **done**: på plass her
- 🟡 **delvis**: noe er på plass, men det mangler deler sammenlignet med Watson
- ❌ **todo**: ikke startet
- ⏸️ **utsatt**: bevisst valgt bort inntil videre

## Oversikt

| Funksjon i Watson | Status her | Det vi har nå | Neste steg |
|---|---|---|---|
| Oppsett av ny Mac med verktøy og valg av agent ([`bootstrap.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/bootstrap.sh)) | ✅ done | `scripts/bootstrap.sh` installerer Homebrew, Git, gh, Java 25, Maven, Node 26 (`node@26`), pnpm, Python 3.12, Colima med Docker og agenten, skriver `JAVA_HOME`, `PATH` og `DOCKER_HOST` i `~/.zshrc`, logger inn med gh og pnpm og kjører `setup-harness.sh`, `clone-repos.sh` og `doctor.sh`. IntelliJ, VS Code, Copilot-appen, naisdevice, nais-cli og kubectl er valgfrie. Ikke kjørt på en ny maskin ennå, bare med `--dry-run`. | Kjør på en ny maskin og rett det som feiler. |
| Agent-sandbox (cplt) og nav-pilot ([`setup-harness.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/setup-harness.sh)) | ✅ done | `scripts/setup-harness.sh` og `scripts/lib/cplt_config.py`, kjørt uten feil. Gir ikke bredere tilgang enn Watson: ingen `.env`-filer, ingen porter og ingen Maven- eller Gradle-filer med token. | Ingen. |
| Kontroll av verktøy og versjoner ([`doctor.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/doctor.sh)) | ✅ done | `scripts/doctor.sh` sjekker macOS, Xcode-verktøy, Homebrew, Git, gh, Java 25, Maven, Node 26, pnpm, Docker, Python 3.11+, cplt, nav-pilot, agenten og fnr-guard. Installerer ingenting, i motsetning til Watson. | Utvid når vi tar i bruk kind, Tilt eller MCP. |
| Kloning av repoer ([`clone-repos.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/clone-repos.sh)) | ✅ done | `scripts/clone-repos.sh` kloner repoene i `repos.txt` til `repos/<repo>` parallelt, som Watson, og oppdaterer eksisterende repoer med `pull --ff-only`. Installerer frontend-avhengigheter med pnpm (`--no-install` slår av) og installerer fnr-guard-hooks i alle repoene til slutt. | Commit. |
| Lokal Kubernetes (kind) og samlet oppstart med Tilt ([`Tiltfile`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/Tiltfile)) | ❌ todo | Ingen `Tiltfile`. `kind` og `tilt` er ikke installert. | Skrive selv: kind-oppsettet kan kopieres, men Tiltfile må skrives for våre tjenester. Velg hvilke tjenester som skal kjøre lokalt først. |
| Lokal innlogging med testprofiler ([`start.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/start.sh)) | ❌ todo | Ingenting. | Skrive selv: profilmenyen kan brukes som mønster, men innlogging og roller er annerledes i tiltak. Finn ut om `tiltak-fakelogin` eller mock OAuth skal brukes, og hvilke roller vi trenger, for eksempel veileder, arbeidsgiver, deltaker og beslutter. |
| MCP-oppsett fra felles serverliste ([`setup-mcp.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/setup-mcp.sh)) | ❌ todo | Ingen serverliste eller skript. | Kopiere: skriptet kan brukes som det er, vi lager bare vår egen `mcp-servere.txt`. Bestem hvilke MCP-servere teamet skal bruke. |
| Synkronisering av klonede repoer ([`sync-repos.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/sync-repos.sh)) | ✅ done | `scripts/sync-repos.sh` oppdaterer `repos/<repo>` for repoene i `repos.txt` og rotrepoet med `pull --ff-only`. Hopper over repoer med lokale endringer, på annen branch eller uten remote. Kontroll av fnr-guard, MCP og agentpakke er ikke med. | Commit. Legg til kontrollene når MCP og agentpakke finnes. |
| fnr-guard i lokale hooks og CI ([`fnr-guard-plan.md`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/fnr-guard-plan.md)) | 🟡 delvis | `.fnr-guard.json`, `scripts/install-git-hooks.sh`, `.github/workflows/fnr-guard.yml` (SHA-pinnet, bare `contents: read`) og `package.json` med `@navikt/fnr-guard` 1.0.0 fra GitHub Packages. Ikke kjørt. | Kjør `pnpm install` og `./scripts/install-git-hooks.sh`, sjekk at hooken stopper et testnummer, og commit. |
| Eksport av fnr-funn ([`eksporter-funn.mjs`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/eksporter-funn.mjs)) | ✅ done | `scripts/eksporter-funn.mjs`. Skriver aldri funn til terminalen, nekter utfil i Git-repo og lager fila med rettigheter `600`. | Commit sammen med fnr-guard. |
| Agentpakke med agenter, skills, instruksjoner og hooks ([`.github/`](https://github.com/navikt/watson-developer/tree/f52cd03f324792caba914805dabf18f083a1db6c/.github)) | ⏸️ utsatt | Teamet har ikke behov for egen agentpakke nå. | Ta opp igjen ved behov. |
| Lokale testdata og WireMock-stubs ([`seed-local-data.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/seed-local-data.sh)) | ❌ todo | Ingenting. | Skrive selv: testdata og stubs avhenger av våre tjenester og integrasjoner. Vent til vi har lokal oppstart med Tilt. |
| Dokumentasjon for oppsett, lokalmiljø, domene og onboarding ([`docs/`](https://github.com/navikt/watson-developer/tree/f52cd03f324792caba914805dabf18f083a1db6c/docs)) | 🟡 delvis | `README.md` beskriver oppstart, repoer, kloning, synkronisering og fnr-guard. `AGENTS.md` har regler for agenter. Vi mangler beskrivelse av lokalmiljøet, domeneordbok og onboarding-sjekkliste. | Tilpasse: disposisjonen kan kopieres, men innholdet skriver vi selv. Skriv resten når lokalmiljøet finnes. |

## Til slutt
Se over alle filer og avdekk:
- mulige feil eller bugs
- kommentarer som ikke lenger er korrekte
- kommentarer/avklaringer som ikke er besvart
- kommentarer som er overflødige
- Gå igjennom "avvik fra Watson" meldinger i kodefiler og tekst

