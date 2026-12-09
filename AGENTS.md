# tiltak-developer: instruksjoner for kodeagenter

`tiltak-developer` er utviklermiljøet til Team Tiltak. Repoet inneholder skript og dokumentasjon, ikke applikasjonskode. Teamets repoer klones til `repos/<repo>` og er egne Git-repoer.

## Repoer

- Repolista står i `repos.txt`. Klon med `./scripts/clone-repos.sh`.
- Hvert repo under `repos/` har egen Git-historikk, branch og remote. Kjør Git med eksplisitt mål, for eksempel `git -C repos/tiltak-okonomi status`.
- Les README og `AGENTS.md` eller `.github/copilot-instructions.md` i repoet før du endrer det. Reglene der gjelder for det repoet.
- Finn bygg- og testkommandoer i repoets dokumentasjon, byggfiler og CI. Ikke anta at alle repoene bruker samme verktøy.
- Jobb bare i repoene brukeren nevner. Ikke utvid til alle repoene under `repos/`.
- Ikke stage repoer under `repos/` i `tiltak-developer`, ikke gjør dem til submoduler og ikke endre remote.

## Løsninger og repoer

Tabellen i README viser alle repoene med teknologi, beskrivelse og namespace.

- **Avtaleløsningen**: `repos/tiltaksgjennomforing` (frontend) og `repos/tiltaksgjennomforing-api` (backend).
- **Refusjonsløsningen**: `repos/tiltak-refusjon` (frontend) og `repos/tiltak-refusjon-api` (backend).
- Spør hvilken løsning brukeren mener hvis det står bare «frontend» eller «backend».

## Domene

- **Avtale**: avtale om et arbeidsmarkedstiltak mellom Nav, arbeidsgiver og deltaker, eventuelt med mentor.
- **Tiltakstype**: arbeidstrening, midlertidig, varig og fireårig lønnstilskudd, mentor, inkluderingstilskudd, sommerjobb og VTAO.
- **Avtalepart og avtalerolle**: `DELTAKER`, `ARBEIDSGIVER` og `MENTOR` logger inn eksternt. `VEILEDER` og `BESLUTTER` er Nav-ansatte.
- **Beslutter**: Nav-ansatt som godkjenner tilskuddsperioder.
- **Tilskuddsperiode**: periode med tilskudd i en avtale. Godkjente perioder går på Kafka til refusjonsløsningen.
- **Refusjon**: arbeidsgivers krav om utbetaling for en tilskuddsperiode. Saksbehandlere kan korrigere dem.

## Plattform og autentisering

- Nais. De fleste apper er i namespace `arbeidsgiver`, noen i `team-tiltak`. `tiltaksgjennomforing-api`, `-prosess`, `-varsel` og `tiltak-tilsagnsbrev` kjører on-prem i FSS, resten i GCP.
- Eksterne brukere logger inn med ID-porten, og frontendene veksler tokenet med TokenX før kall til backend.
- Nav-ansatte logger inn med Entra ID, og frontendene henter on-behalf-of-token.
- Tilgangskontrollen ligger i backend, aldri i frontend. Se `AGENTS.md` i `tiltaksgjennomforing-api` og `tiltak-refusjon-api` før du endrer auth.
- Lokalt brukes `tiltak-fakelogin` til innlogging.

## Før du begynner

1. Kjør `./scripts/sync-repos.sh` hvis brukeren vil ha nyeste versjon. Skriptet henter fra remote, så spør hvis det ikke er avklart.
2. Sjekk arbeidstre og branch i hvert repo du skal endre. Bevar eksisterende endringer, og spør hvis de overlapper oppgaven.
3. Ved samme endring i flere repoer: prøv i ett repo først, og tilpass til hvert repo i stedet for å kopiere patcher.

## Branching, commits og pull requests

- Ikke fetch, pull, bytt branch, commit, push, opprett PR eller deploy uten at brukeren har bedt om det.
- Aldri commit direkte til `main`. Opprett branch bare i repoer som faktisk endres, med samme branchnavn i alle berørte repoer.
- Én pull request per endret repo. Lenk til de andre PR-ene når en endring går på tvers av repoer, og si fra om rekkefølgen på utrulling betyr noe.
- Ikke reset, clean eller slett arbeid du ikke har laget selv.

## Regler for dette repoet

### Shell-skript

- Legg skript i `scripts/`, ikke i rota.
- `set -euo pipefail` øverst, og skriptene skal tåle å kjøres flere ganger.
- Fargeutskrift: grønn (✓ OK), gul (⟳ hopper over), rød (✗ feil).
- Meldinger og kommentarer på norsk bokmål.

### Sikkerhet

- `scripts/setup-harness.sh` bestemmer hva cplt-sandboxen får tilgang til. Endringer der er rød sone: forklar hver tilgang som legges til, og gi aldri tilgang til `~/.kube/config` eller `.env`-filer uten at brukeren ber om det.
- Fødselsnumre, tokens og andre personopplysninger skal aldri i logger, testdata eller commits. fnr-guard stopper fødselsnumre, men er ikke eneste kontroll.
- Utfila fra `scripts/eksporter-funn.mjs` kan inneholde ekte fødselsnumre. Ikke les den inn i samtalen, og ikke legg den i et Git-repo.

### Dokumentasjon

- Norsk bokmål.
- Oppdater `tiltak-developer-feature-inventory.md` når en funksjon fra watson-developer blir satt opp eller endrer status.

### Hva dette repoet ikke er

Ikke legg Kotlin-, TypeScript- eller Java-kode her. Applikasjonene ligger i egne repoer.

## Kjente begrensninger i cplt-sandboxen

- SSH mot GitHub (port 22) er blokkert. Repoene klones med HTTPS.
- `git switch -c`, `git push -u` og lignende kan gi `could not write config file .git/config: Operation not permitted`. Sandboxen sperrer `.git/config`, men branch og push virker.
- Homebrew virker ikke i sandboxen. Kjør `setup-harness.sh` og andre installasjoner i en vanlig terminal.
- Stopper sandboxen en kommando, si hva som ble stoppet og hva brukeren må gjøre. Ikke prøv å gå rundt den.

## Rapportering

Rapporter for hvert repo: hva som er endret, hvilke kontroller som er kjørt med resultat, hvilke som ikke er kjørt og hvorfor, og hva som gjenstår.
