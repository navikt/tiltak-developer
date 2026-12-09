# Funksjoner fra watson-developer som vi skal sette opp her

Lista viser funksjonene i [navikt/watson-developer](https://github.com/navikt/watson-developer) og hvor langt vi har kommet med hver av dem i dette repoet. Målet er et `tiltak-developer`-repo for Team Tiltak.

Referansen er Watson-commit [`f52cd03`](https://github.com/navikt/watson-developer/tree/f52cd03f324792caba914805dabf18f083a1db6c). Status er sist vurdert 4. desember 2026.

## Statusverdier

- **done**: på plass her
- **delvis**: noe er på plass, men det mangler deler sammenlignet med Watson
- **todo**: ikke startet

## Oversikt

| Funksjon i Watson | Status her | Det vi har nå | Neste steg |
|---|---|---|---|
| Oppsett av ny Mac med verktøy og valg av agent ([`bootstrap.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/bootstrap.sh)) | todo | Ingen oppsettskript. Verktøyene er installert manuelt på denne maskinen. | Tilpasse: strukturen kan kopieres, men verktøylista må byttes til det Team Tiltak bruker. Lag `bootstrap.sh` for verktøyene teamet trenger. |
| Agent-sandbox (cplt) og nav-pilot ([`setup-harness.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/setup-harness.sh)) | delvis | Utkast i `scripts/setup-harness.sh`, ikke kjørt eller reviewet. Gir ikke bredere tilgang enn Watson: ingen `.env`-filer, ingen porter, og `gradle.properties` bare med `--allow-gradle-properties`. Agentpakke er ikke med. | Review tilgangene (rød sone), test skriptet på en maskin med Python 3.11+ og commit. |
| Kontroll av verktøy og versjoner ([`doctor.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/doctor.sh)) | todo | Ingenting. | Tilpasse: rammeverket for sjekkene kan kopieres, men kravene er våre egne. Bestem hvilke verktøy og versjoner Team Tiltak krever, for eksempel Java, Node, Docker og Gradle. |
| Kloning av repoer ([`clone-repos.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/clone-repos.sh)) | done | `scripts/clone-repos.sh` kloner repoene i `repos.txt` til `repos/<repo>` parallelt, som Watson, og oppdaterer eksisterende repoer med `pull --ff-only`. Installerer frontend-avhengigheter med pnpm (`--no-install` slår av) og installerer fnr-guard-hooks i alle repoene til slutt. | Commit. |
| Lokal Kubernetes (kind) og samlet oppstart med Tilt ([`Tiltfile`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/Tiltfile)) | todo | Ingen `Tiltfile`. `kind` og `tilt` er ikke installert. | Skrive selv: kind-oppsettet kan kopieres, men Tiltfile må skrives for våre tjenester. Velg hvilke tjenester som skal kjøre lokalt først. |
| Lokal innlogging med testprofiler ([`start.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/start.sh)) | todo | Ingenting. | Skrive selv: profilmenyen kan brukes som mønster, men innlogging og roller er annerledes i tiltak. Finn ut om `tiltak-fakelogin` eller mock OAuth skal brukes, og hvilke roller vi trenger, for eksempel veileder, arbeidsgiver, deltaker og beslutter. |
| MCP-oppsett fra felles serverliste ([`setup-mcp.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/setup-mcp.sh)) | todo | Ingen serverliste eller skript. | Kopiere: skriptet kan brukes som det er, vi lager bare vår egen `mcp-servere.txt`. Bestem hvilke MCP-servere teamet skal bruke. |
| Synkronisering av klonede repoer ([`sync-repos.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/sync-repos.sh)) | done | `scripts/sync-repos.sh` oppdaterer `repos/<repo>` for repoene i `repos.txt` og rotrepoet med `pull --ff-only`. Hopper over repoer med lokale endringer, på annen branch eller uten remote. Kontroll av fnr-guard, MCP og agentpakke er ikke med. | Commit. Legg til kontrollene når MCP og agentpakke finnes. |
| fnr-guard i lokale hooks og CI ([`fnr-guard-plan.md`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/fnr-guard-plan.md)) | delvis | `.fnr-guard.json`, `scripts/install-git-hooks.sh`, `.github/workflows/fnr-guard.yml` (SHA-pinnet, bare `contents: read`) og `package.json` med `@navikt/fnr-guard` 1.0.0 fra GitHub Packages. Ikke kjørt. | Kjør `pnpm install` og `./scripts/install-git-hooks.sh`, sjekk at hooken stopper et testnummer, og commit. |
| Eksport av fnr-funn ([`eksporter-funn.mjs`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/eksporter-funn.mjs)) | done | `scripts/eksporter-funn.mjs`. Skriver aldri funn til terminalen, nekter utfil i Git-repo og lager fila med rettigheter `600`. | Commit sammen med fnr-guard. |
| Agentpakke med agenter, skills, instruksjoner og hooks ([`.github/`](https://github.com/navikt/watson-developer/tree/f52cd03f324792caba914805dabf18f083a1db6c/.github)) | todo | Mappene `.github`, `.opencode`, `.agents`, `.claude` og `.pi` er tomme. | Tilpasse: strukturen og felles innhold fra nav-pilot kan gjenbrukes, men instruksjoner og skills må handle om tiltak. Avklar om vi skal ha en egen tiltak-agentpakke via nav-pilot. |
| Lokale testdata og WireMock-stubs ([`seed-local-data.sh`](https://github.com/navikt/watson-developer/blob/f52cd03f324792caba914805dabf18f083a1db6c/scripts/seed-local-data.sh)) | todo | Ingenting. | Skrive selv: testdata og stubs avhenger av våre tjenester og integrasjoner. Vent til vi har lokal oppstart med Tilt. |
| Dokumentasjon for oppsett, lokalmiljø, domene og onboarding ([`docs/`](https://github.com/navikt/watson-developer/tree/f52cd03f324792caba914805dabf18f083a1db6c/docs)) | delvis | `README.md` beskriver oppstart, repoer, kloning, synkronisering og fnr-guard. `AGENTS.md` har regler for agenter. Vi mangler beskrivelse av lokalmiljøet, domeneordbok og onboarding-sjekkliste. | Tilpasse: disposisjonen kan kopieres, men innholdet skriver vi selv. Skriv resten når lokalmiljøet finnes. |

## Til slutt
Se over alle filer og avdekk:
- mulige feil eller bugs
- kommentarer som ikke lenger er korrekte
- kommentarer/avklaringer som ikke er besvart
- kommentarer som er overflødige
- Gå igjennom "avvik fra Watson" meldinger i kodefiler og tekst

