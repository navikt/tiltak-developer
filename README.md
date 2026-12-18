# tiltak-developer

Utviklermiljø for Team Tiltak. Repoet samler skript og dokumentasjon for å klone, oppdatere og jobbe på tvers av teamets repoer. Applikasjonskoden ligger i de enkelte repoene.

Team Tiltak lager løsningene for arbeidsmarkedstiltak der Nav, arbeidsgiver og deltaker inngår en avtale, for eksempel arbeidstrening, lønnstilskudd, mentor og sommerjobb. Avtaleløsningen håndterer avtalene og tilskuddsperiodene. Refusjonsløsningen lar arbeidsgivere kreve refusjon for tilskudd som er innvilget.

Repoet bygger på [navikt/watson-developer](https://github.com/navikt/watson-developer). Hva vi har tatt over, og hva som gjenstår, står i [tiltak-developer-feature-inventory.md](tiltak-developer-feature-inventory.md).

## Kom i gang

På en ny Mac installerer `bootstrap.sh` det du trenger, logger deg inn på GitHub og kjører de andre skriptene. Kjør det i en vanlig terminal, ikke i cplt-sandboxen.

```bash
xcode-select --install         # git, hvis du ikke har det
git clone https://github.com/navikt/tiltak-developer.git
cd tiltak-developer
./scripts/bootstrap.sh         # eller --agent copilot, --dry-run for å se hva det gjør
```

`bootstrap.sh` gjør dette, og hopper over det som allerede er på plass:

1. Installerer Homebrew og `git`, `gh`, `openjdk@25`, `maven`, `node@26`, `pnpm`, `python@3.12`, Colima med `docker` og agenten du velger.
2. Skriver `JAVA_HOME`, `PATH` og `DOCKER_HOST` i en egen blokk i `~/.zshrc`, og setter opp `docker compose`.
3. Spør om IntelliJ IDEA, VS Code, Copilot-appen, naisdevice, nais-cli og kubectl.
4. Logger inn med `gh` og `pnpm`. Se [Innlogging](#innlogging).
5. Kjører `setup-harness.sh`, `clone-repos.sh` og `doctor.sh`.

Har du verktøyene fra før, kan du kjøre skriptene hver for seg:

```bash
gh auth login                                          # velg GitHub.com og HTTPS
gh auth setup-git                                      # lar git bruke gh-innloggingen
pnpm login --registry=https://npm.pkg.github.com       # PAT med read:packages som passord

./scripts/setup-harness.sh     # cplt-sandbox, nav-pilot og agent
./scripts/clone-repos.sh       # kloner repoene til repos/
./scripts/doctor.sh            # sjekker verktøy og versjoner
```

`doctor.sh` installerer ingenting. Den sjekker blant annet Java 25, Maven, Node 26, pnpm, Docker, cplt og fnr-guard, og skriver hva som mangler.

Kjør `setup-harness.sh` i en vanlig terminal, utenfor cplt-sandboxen. Skriptet installerer cplt og nav-pilot med Homebrew og oppretter eller oppdaterer `~/.config/cplt/config.toml`. Velg agent med `--agent opencode`, `--agent copilot` eller `--agent pi`. Standard er opencode.

`~/.config/cplt/config.toml` er felles for alle prosjektene du kjører cplt i. Skriptet setter innstillingene under `[sandbox]` hver gang det kjøres, også om du har endret dem selv. `allow_env_files = false` gjelder derfor alle prosjektene dine, ikke bare `tiltak-developer`. Skriptet tar backup av filen før det endrer den.

Sandboxen får ikke lese `.env`-filer eller `~/.kube/config`. Den får heller ingen ekstra tilgang for Maven. Repoene henter interne pakker fra Navs speil av GitHub Packages, som ikke krever token, så `~/.m2/settings.xml` trengs ikke.

### Innlogging

Fem av repoene er interne, så git må være logget inn på GitHub i terminalen. `gh auth login` og `gh auth setup-git` ordner dette. `clone-repos.sh` sjekker innloggingen før det kloner, og stopper uten å klone eller oppdatere noe hvis den mangler.

Frontendrepoene henter `@navikt`-pakker fra GitHub Packages, som krever et token med `read:packages`. Lag et [PAT](https://github.com/settings/tokens) med `read:packages`, og bruk det som passord i `pnpm login --registry=https://npm.pkg.github.com`. Mangler tokenet, kloner `clone-repos.sh` repoene, men installerer ikke frontend-avhengighetene og avslutter med feil.

## Agent i VS Code, IntelliJ eller Copilot-appen

Du kan bruke Copilot i VS Code, IntelliJ eller [Copilot-appen](https://docs.github.com/en/copilot/concepts/copilot-surfaces/github-copilot-app) i stedet for en agent i terminalen. Da trenger du ikke `setup-harness.sh`, og `doctor.sh` kan melde at cplt og nav-pilot mangler.

Dette gjelder alle tre:

- Åpne rotmappa `tiltak-developer`, ikke ett enkelt repo. Copilot leser `AGENTS.md` i rota av prosjektet.
- fnr-guard-hookene ligger i Git og stopper fødselsnumre uansett hvilken agent eller editor som committer.
- Hvert repo i `repos/` er et eget Git-repo. Velg riktig repo før du committer.

### VS Code og IntelliJ

- Repoene i `repos/` har egne instruksjoner. Slå på nestede `AGENTS.md`-filer: `chat.useNestedAgentsMdFiles` i VS Code, og **Settings → GitHub Copilot → Customizations** i IntelliJ.
- Agenten kjører uten sandbox. Den har samme tilgang som deg, også til `.env`-filer, `~/.kube/config` og SSH-nøkler, og kan pushe. Les kommandoene før du godkjenner dem, og ikke slå på automatisk godkjenning av terminalkommandoer.

### Copilot-appen

- Velg en sesjon på denne maskinen, ikke **Cloud**. En cloud-sesjon har ikke `repos/`.
- Appen lager en egen worktree og branch for hver sesjon. `repos/` er ignorert av Git og blir ikke med i en worktree av `tiltak-developer`. Skal du endre et team-repo, legg til `repos/<repo>` som eget repository i appen og start sesjonen der.
- Sandboxen er slått av som standard. Slå den på under **Settings → Repositories → (repoet) → Sandbox → Sandbox new sessions**, og legg `~/.kube` under **Denied**. Sandboxen gir fortsatt tilgang til innloggingen din for git og `gh`, så agenten kan pushe og lage PR-er.

## Repoer

Repoene står i [`repos.txt`](repos.txt), ett per linje. `clone-repos.sh` kloner dem til `repos/<repo>`, som Git ignorerer.

| Repo | Teknologi | Beskrivelse | Namespace |
|---|---|---|---|
| [tiltaksgjennomforing](https://github.com/navikt/tiltaksgjennomforing) | React, Vite, pnpm | Frontend for avtaleløsningen. Kjører som ekstern app (deltaker, arbeidsgiver, mentor) og intern app (veileder, beslutter) | `arbeidsgiver` |
| [tiltaksgjennomforing-api](https://github.com/navikt/tiltaksgjennomforing-api) | Java, Spring Boot | Backend for avtaler og tilskuddsperioder, med tilgangskontroll | `arbeidsgiver` (FSS) |
| [tiltaksgjennomforing-prosess](https://github.com/navikt/tiltaksgjennomforing-prosess) | Java, Spring Boot | Har ingen README | `arbeidsgiver` (FSS) |
| [tiltaksgjennomforing-varsel](https://github.com/navikt/tiltaksgjennomforing-varsel) | Java, Spring Boot | Sender SMS-varsler via Altinn fra Kafka | `arbeidsgiver` (FSS) |
| [tiltak-refusjon](https://github.com/navikt/tiltak-refusjon) | React, pnpm workspaces | Frontend for refusjon. Egne apper for arbeidsgiver og saksbehandler | `arbeidsgiver` |
| [tiltak-refusjon-api](https://github.com/navikt/tiltak-refusjon-api) | Kotlin, Spring Boot | Backend for refusjonskrav fra arbeidsgivere og oppfølging fra saksbehandlere | `arbeidsgiver` |
| [tiltak-okonomi](https://github.com/navikt/tiltak-okonomi) | Kotlin, Spring Boot | Kommunikasjon med OeBS om utbetaling | `arbeidsgiver` |
| [tiltak-tilsagnsbrev](https://github.com/navikt/tiltak-tilsagnsbrev) | Java, Spring Boot | Lager PDF av tilsagnsbrev fra Arena, journalfører og sender via Altinn | `arbeidsgiver` (FSS) |
| [tiltak-vedtaksbrev](https://github.com/navikt/tiltak-vedtaksbrev) | Kotlin, Spring Boot | Sender vedtaksbrev til brukere | `arbeidsgiver` |
| [tiltak-pdfgen](https://github.com/navikt/tiltak-pdfgen) | pdfgenrs, Typst | Lager PDF-dokumenter | `arbeidsgiver` |
| [tiltak-notifikasjon](https://github.com/navikt/tiltak-notifikasjon) | Kotlin, Spring Boot | Notifikasjoner til deltakere på Min side | `team-tiltak` |
| [tiltak-hendelse-aktivitetsplan](https://github.com/navikt/tiltak-hendelse-aktivitetsplan) | Kotlin, Ktor | Lager aktivitetskort i aktivitetsplanen fra avtalehendelser | `team-tiltak` |
| [tiltak-auditlogger](https://github.com/navikt/tiltak-auditlogger) | Kotlin, Spring Boot | Sender audithendelser fra API-ene videre til ArcSight | `team-tiltak` |
| [tiltak-datadeling](https://github.com/navikt/tiltak-datadeling) | Kotlin, Spring Boot | API for å dele tiltaksdata med andre team i Nav | `team-tiltak` |
| [tiltak-stillingstitler](https://github.com/navikt/tiltak-stillingstitler) | Node.js | Typeahead for stillingstitler | `arbeidsgiver` |
| [tiltak-fakelogin](https://github.com/navikt/tiltak-fakelogin) | Node.js | Falsk innlogging for lokal kjøring og test | `arbeidsgiver` |
| [tiltak-felles](https://github.com/navikt/tiltak-felles) | Maven | Felles bibliotek, blant annet `tiltak-persondata` | |
| [tiltak-kafka](https://github.com/navikt/tiltak-kafka) | Konfigurasjon | Kafka-topics for teamets apper | |

Namespace og cluster kommer fra Nais-manifestene i hvert repo. FSS betyr at appen kjører on-prem i `dev-fss` og `prod-fss`.

Nytt repo: legg navnet til i `repos.txt` og kjør `./scripts/clone-repos.sh`.

Et lokalt kind-cluster med avtale- og refusjonsløsningen er beskrevet i [docs/lokal-kind.md](docs/lokal-kind.md).

## Java

Alle backendrepoene bruker Java 25, samme som CI. Bruk Java 25, ikke nyere: på Java 27 feiler Lombok under kompilering.

```bash
brew install openjdk@25
export JAVA_HOME="$(brew --prefix openjdk@25)/libexec/openjdk.jdk/Contents/Home"   # i ~/.zshrc
```

`doctor.sh` sjekker at Maven bruker Java 25.

## Klone og oppdatere repoene

```bash
./scripts/clone-repos.sh                # klon nye repoer og oppdater eksisterende
./scripts/clone-repos.sh --no-install   # uten frontend-avhengigheter
./scripts/sync-repos.sh                 # oppdater tiltak-developer og alle repoer i repos/
./scripts/sync-repos.sh --default-branch  # bytt repoene i repos/ til main/master først
./scripts/status-repos.sh               # branch og endrede filer i alle repoene
./scripts/status-repos.sh --changed     # bare repoer med endringer eller annen branch
```

Begge skriptene oppdaterer med `git pull --ff-only`. De hopper over repoer med ucommittede endringer i sporede filer, så lokalt arbeid blir ikke overskrevet. `sync-repos.sh` bytter ikke branch som standard, og hopper over repoer som ikke står på standardbranchen. Med `--default-branch` bytter det repoene i `repos/` til `main` eller `master` før oppdateringen. Andre brancher og commits på dem blir liggende. Repoer med endringer i sporede filer hoppes over, og `tiltak-developer` bytter aldri branch.

`clone-repos.sh` installerer frontend-avhengigheter med `pnpm install --frozen-lockfile` i repoer som har `pnpm-lock.yaml`. Repoer uten `pnpm-lock.yaml` hoppes over. Teamet bruker pnpm, ikke npm eller yarn.

Til slutt installerer `clone-repos.sh` fnr-guard-hookene i `tiltak-developer` og alle repoene i `repos/`.

## fnr-guard

[fnr-guard](https://github.com/navikt/fnr-guard) stopper commits som inneholder gyldige fødselsnumre eller D-numre. GitHub Actions kjører den på pull requests og push til `main`. Lokalt kjører den som Git-hook.

fnr-guard er en devDependency i `package.json` og hentes fra GitHub Packages. `~/.npmrc` må ha et token med `read:packages` (se [fnr-guard-README](https://github.com/navikt/fnr-guard#før-du-starter-tilgang-til-github-packages)). Installer før du installerer hookene:

```bash
pnpm install
```

```bash
./scripts/install-git-hooks.sh           # installer i tiltak-developer og repos/*
./scripts/install-git-hooks.sh --status  # vis status
```

Repoer som bruker husky (`tiltaksgjennomforing` og `tiltak-refusjon`), styrer hookene selv, så fnr-guard kan ikke installere hooks der. De må ha fnr-guard i `.husky/pre-commit`, som fnr-guard foreslår: `FNR_GUARD_HOOK=1 npx fnr-guard scan --staged`. `install-git-hooks.sh --status` sjekker at linja står der.

`.fnr-guard.json` bestemmer hva som skannes. `roots` er `tiltak-developer` og alle repoene i `repos/`, så hookene installeres og skanner i alle repoene. Repoene i `repos/` har ikke egen config og bruker den i `tiltak-developer`. Er et tall ikke et ekte fødselsnummer, kan du unnta linja med `fnr-guard-ignore: <begrunnelse>`.

For å sjekke om funn i historikken er ekte personer, kan du eksportere numrene til en fil utenfor repoet:

```bash
node scripts/eksporter-funn.mjs ~/fnr-funn.txt --history
```

Fila inneholder personopplysninger hvis numrene er ekte. Slett den når du er ferdig, og legg den aldri i et Git-repo.

## Katalogstruktur

```
tiltak-developer/
├── repos.txt
├── package.json         ← fnr-guard som devDependency
├── .npmrc               ← @navikt-pakker fra GitHub Packages, uten token
├── .fnr-guard.json
├── .github/workflows/fnr-guard.yml
├── scripts/
│   ├── bootstrap.sh     ← setter opp en ny Mac og kjører de andre skriptene
│   ├── clone-repos.sh
│   ├── doctor.sh
│   ├── sync-repos.sh
│   ├── status-repos.sh
│   ├── setup-harness.sh
│   ├── kind-up.sh       ← lokalt kind-cluster, se docs/lokal-kind.md
│   ├── kind-port-forward.sh
│   ├── kind-browser.sh
│   ├── kind-watch.sh
│   ├── kind-verify.sh
│   ├── kind-down.sh
│   ├── lib/cplt_config.py   ← skriver cplt-konfigurasjonen for setup-harness.sh
│   ├── install-git-hooks.sh
│   └── eksporter-funn.mjs
├── kind/                 ← manifester og konfigurasjon for kind-clusteret
└── repos/                ← klonede repoer, ignorert av Git
```

## Nyttige lenker

| Ressurs | Lenke |
|---|---|
| GitHub-team | [navikt/team-tiltak](https://github.com/orgs/navikt/teams/team-tiltak) |
| Kunnskapsbase | [navikt/team-tiltak-kunnskapsbase](https://github.com/navikt/team-tiltak-kunnskapsbase/wiki) |
| Slack | [#arbeidsgiver-tiltak](https://nav-it.slack.com/archives/CCM9QUY3U) |
| Nais console | [console.nav.cloud.nais.io](https://console.nav.cloud.nais.io) |
