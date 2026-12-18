# Lokalt kind-cluster for avtale og refusjon

Det lokale kind-clusteret kjører avtaleløsningen og refusjonsløsningen med frontender, API-er, innlogging og Kafka. Frontendene kjører i prodmodus med Wonderwall og Texas, som i Nais. Clusteret bruker bare syntetiske testdata og kaller ikke dev, labs, prod eller andre eksterne tjenester mens det kjører.

## Kom i gang

Du trenger `kind`, `kubectl`, Docker (Colima), Maven, Node og pnpm. Installer i en vanlig terminal, utenfor cplt-sandboxen. Clusteret trenger minst 6 GB minne i Docker.

```bash
brew install kind
colima start --memory 8
```

```bash
./scripts/kind-up.sh                     # bygger images, lager clusteret og starter appene
./scripts/kind-port-forward.sh           # gjør appene tilgjengelige på 127.0.0.1, kjører i bakgrunnen
./scripts/kind-browser.sh                # åpner landingssiden i en isolert nettleserprofil
```

Landingssiden på `http://localhost:8000` viser alle appene, om de kjører, om du er innlogget og hvilke testbrukere som gjelder.

### Skript

| Skript | Hva det gjør |
|---|---|
| `kind-up.sh` | Bygger images, lager clusteret og ruller ut alt. Starter port-forward på nytt hvis den kjører. |
| `kind-up.sh --bare-frontender` | Bygger bare frontendene. API-imagene gjenbrukes. |
| `kind-up.sh --uten-bygg` | Bygger ingenting. Bruker images som finnes. |
| `kind-port-forward.sh` | Starter port-forward i bakgrunnen. `--stopp`, `--status` og `--forgrunn` finnes. Logg: `.kind/port-forward.log`. |
| `kind-browser.sh` | Åpner landingssiden i standardnettleseren med en isolert profil. Se [Nettleseren](#nettleseren). |
| `kind-watch.sh <frontend>` | Bygger klientkoden på nytt ved endringer og kopierer den inn i podene. Se [Endre frontendene](#endre-frontendene). |
| `kind-verify.sh` | Sjekker at podene ikke når internett, at Kafka og innloggingen svarer, og at `/fake-kafka` er av. |
| `kind-down.sh` | Sletter clusteret. Data i clusteret forsvinner. |

Kubeconfig for clusteret ligger i `.kind/kubeconfig`, ikke i `~/.kube/config`. Git ignorerer `.kind/`. Bruk den med `export KUBECONFIG="$PWD/.kind/kubeconfig"`.

### Adresser

| Adresse | App |
|---|---|
| `http://localhost:8000` | Landingssiden |
| `http://localhost:3000/tiltaksgjennomforing` | Avtaleløsningen for deltaker, arbeidsgiver og mentor (ID-porten) |
| `http://localhost:3010/tiltaksgjennomforing` | Avtaleløsningen for veileder og beslutter (Entra ID) |
| `http://localhost:3001/refusjon` | Refusjonsløsningen for arbeidsgiver (ID-porten) |
| `http://localhost:3002` | Refusjonsløsningen for saksbehandler (Entra ID) |
| `http://mock-oauth2-server:8080` | Innloggingen. Navnet virker bare i nettleseren fra `kind-browser.sh`. |
| `http://127.0.0.1:18080/tiltaksgjennomforing-api` | Avtale-API-et direkte, for feilsøking |
| `http://127.0.0.1:18081` | Refusjons-API-et direkte, for feilsøking |

## Innlogging og testbrukere

`mock-oauth2-server` etterligner ID-porten, TokenX og Entra ID. Innloggingssiden viser testbrukerne for appen du logger inn i. Etter innloggingen kommer du tilbake til den appen.

| App | Testbrukere |
|---|---|
| Avtaleløsningen, ekstern | «Testbruker i avtaleløsningen». Rollen (deltaker, arbeidsgiver eller mentor) velger du i appen før innloggingen. |
| Avtaleløsningen, intern | Veileder `Z123456` og beslutter `B123456` |
| Refusjon for arbeidsgiver | «Arbeidsgiver» |
| Refusjon for saksbehandler | Saksbehandler `X123456` |

Under «Egen bruker» kan du skrive brukernavn og claims selv. Knappen for for lavt sikkerhetsnivå skal avvises av Wonderwall.

Altinn-mockene gir alle innloggede de samme organisasjonene, uansett fødselsnummer. Hvilke avtaler og refusjoner arbeidsgiveren ser, avgjøres av valgt bedrift. Bedrift `999999999` finnes i Altinn-mockene til begge API-ene og har refusjoner i testdataene. Skal en refusjon fra en tilskuddsperiode du godkjenner selv vises for arbeidsgiveren, må avtalen ha bedrift `999999999` eller `910825550`.

Avtale-API-et regner ut alderen fra fødselsnummeret. Siffer 7–9 (individnummeret) bestemmer århundret: 000–499 gir 1900-tallet, og 500–999 med årstall 00–39 gir 2000-tallet. Velger du feil individnummer, kan deltakeren bli over 100 år, og avtalen stoppes av regelen om 72 år.

### Slik henger innloggingen sammen

1. Wonderwall i frontendens pod sender brukeren til `mock-oauth2-server`.
2. Frontendens Express-server validerer tokenet med oasis.
3. Texas i poden veksler tokenet. Eksterne apper bruker TokenX, interne apper bruker on-behalf-of mot Entra ID.
4. API-et validerer det vekslede tokenet og sjekker tilgangen.

Hver frontend har egne nøkler for Texas og Wonderwall i Secret `<app>-auth`. `kind-up.sh` lager dem én gang per cluster. De ligger bare i clusteret.

`mock-oauth2-server` er satt opp for å ligne de ekte tjenestene (`tokenCallbacks` i `21-mock-oauth2-server.yaml`):

- Tokens fra innloggingen har appens klient-ID som `aud`.
- TokenX-veksling gir `acr=Level4`, som ekte TokenX gjør for `idporten-loa-high`.
- Vekslede tokens får `aud` fra `audience` (TokenX) eller `scope` (on-behalf-of).

Mocken lager nye signeringsnøkler når den starter på nytt. Wonderwall og API-ene må da startes på nytt. `kind-up.sh` gjør det.

## Nettleseren

`kind-browser.sh` starter standardnettleseren med egen profil i `.kind/nettleser/`. Profilen slipper bare trafikk til `localhost` og `mock-oauth2-server`. Alt annet går til en proxy som ikke svarer.

- Chromium-baserte nettlesere (Chrome, Edge, Brave, Vivaldi, Chromium) bruker `--host-resolver-rules` og `--proxy-server`.
- Firefox-baserte nettlesere (Firefox, Zen) får en `user.js` med samme sperre.
- Safari støttes ikke. Den kan ikke slå opp `mock-oauth2-server` eller sperre trafikk ut.

Velg en annen nettleser med `./scripts/kind-browser.sh --nettleser <bundle-id>`, for eksempel `org.mozilla.firefox`.

## Endre frontendene

```bash
./scripts/kind-watch.sh tiltak-refusjon-arbeidsgiver
./scripts/kind-watch.sh tiltak-refusjon-saksbehandler
./scripts/kind-watch.sh tiltaksgjennomforing          # både ekstern og intern app
```

Skriptet kjører `vite build --watch` på maskinen og kopierer klientkoden inn i podene etter hvert bygg. Last inn siden på nytt når skriptet melder «Synket til …». Innloggingskjeden er den samme som før.

- Det er ingen hot module replacement (HMR). Siden må lastes inn på nytt.
- Endringer i Express-serveren krever nytt image: `./scripts/kind-up.sh --bare-frontender`.
- Synket kode forsvinner når poden starter på nytt. Kjør skriptet igjen.

## Hva clusteret inneholder

| Pod | Innhold |
|---|---|
| `kafka` | Én broker i KRaft-modus uten TLS. Jobben `kafka-topics` oppretter 15 topics. |
| `mock-oauth2-server` | Innlogging for ID-porten, TokenX og Entra ID, med innloggingssiden fra `kind/innlogging/login.html` |
| `eksterne-mocks` | WireMock med landingssiden og mocker for dekoratøren, ID-porten-metadata, stillingstitler, notifikasjoner og statussjekker. Mappingene ligger i `kind/mocks/`. |
| `tiltaksgjennomforing-api` | Lokal oppstartsklasse fra testkoden med H2, WireMock og testdata |
| `tiltak-refusjon-api` | Lokal oppstartsklasse fra testkoden med H2, WireMock, fakes og testdata |
| `tiltaksgjennomforing-ekstern` og `-intern` | Samme image, med Wonderwall og Texas som sidecars |
| `tiltak-refusjon-arbeidsgiver` og `-saksbehandler` | Med Wonderwall og Texas som sidecars |

### API-ene

- API-ene kjører de lokale oppstartsklassene fra testkoden, som labs gjør. Avhengigheter med test-scope kopieres til `target/kind-libs` med `mvn dependency:copy-dependencies`, så `pom.xml` ikke må endres.
- `kind/config/<app>/application-kind.yaml` legges inn som ConfigMap og lastes med `SPRING_CONFIG_ADDITIONAL_LOCATION`. Filene slår på Kafka mot `kafka:9092`, slår av `/fake-kafka` og peker innloggingen mot `mock-oauth2-server`.
- Avtale-API-et har alltid en fake-Kafka-produsent i lokalprofilen. I kind peker den mot en port som ikke svarer, så refusjoner bare kan komme via Kafka.
- DVH-meldinger bruker Avro. Skjemaene ligger i minnet (`mock://kind`), uten schema registry.
- `kind/Dockerfile.api` bruker en JDK, fordi testdataene i avtale-API-et bruker Mockito.
- API-ene bruker H2. Clusteret tester derfor ikke PostgreSQL-migrasjoner eller varig lagring.

### Koblinger mellom appene

| Fra | Til | Kobling |
|---|---|---|
| Frontendene | API-ene | HTTP via frontendens Express-server, med token fra Texas |
| `tiltaksgjennomforing-api` | `tiltak-refusjon-api` | Kafka: godkjente, annullerte og forkortede tilskuddsperioder |
| `tiltak-refusjon-api` | `tiltaksgjennomforing-api` | Kafka: `tiltak-refusjon-endret-status` |
| API-ene | `mock-oauth2-server` | Metadata og JWKS for tokenvalidering |
| Frontendene | `eksterne-mocks` | Dekoratør, stillingstitler og notifikasjoner |

Disse topicene skrives til, men ingen app i clusteret leser dem: SMS, DVH, avtalehendelser, audit, `tiltak-refusjon-godkjent`, `tiltak-refusjon-korrigert` og `tiltak-varsel`. Les dem direkte fra Kafka ved behov.

## Avvik fra prod

- **Wonderwall og ID-porten:** `mock-oauth2-server` oppgir ikke `acr_values_supported`, som Wonderwall krever med provider `idporten`. `eksterne-mocks` serverer metadataene med feltet lagt til (`kind/mocks/idporten-metadata.json`). Endepunktene peker fortsatt til mocken.
- **Sikkerhetsnivå:** TokenX-veksling gir alltid `Level4`. Wonderwall slipper bare gjennom `idporten-loa-high`, så `Level3` testes ikke.
- **Veksling uten validering:** `mock-oauth2-server` validerer ikke brukertokenet før veksling, slik ekte TokenX gjør. Tokenet valideres bare i frontenden og API-et.
- **Ingen intern dekoratør:** De interne appene vises uten Modia-header. CSP-en tillater bare scripts fra `*.nav.no`. Saksbehandlerappen gir en CSP-feil i nettleserkonsollen.
- **Mock av ekstern dekoratør:** Den har bare en header med lenke til startsiden og en utloggingsknapp.
- **Cookies:** Appene deler `localhost` og skilles bare av port. Wonderwall har eget cookie-prefiks per app. De to avtaleappene deler cookien `innlogget-part`, så rollen kan hoppe når du bytter mellom dem.
- **Én replika og sesjoner i minnet:** Hver app har én pod, og Wonderwall lagrer sesjonene i minnet. Sesjonene forsvinner når poden starter på nytt.

## Sikkerhet og nettverk

- NetworkPolicy `kun-internt` sperrer all trafikk ut av namespacet, bortsett fra DNS. `kind-verify.sh` sjekker sperren fra API-podene.
- kindnet håndhever NetworkPolicy, men en ny pod er ikke beskyttet de første sekundene. kindnet må først legge IP-adressen inn i sperrereglene.
- Kubernetes-noden henter offentlige images ved oppsett. NetworkPolicy gjelder pods, ikke noden. Alle offentlige images er låst til digest i `kind-up.sh` og manifestene.
- Alle port-forwards binder til `127.0.0.1`. Alle programmer på maskinen din kan likevel lage tokens hos `mock-oauth2-server` som API-ene godtar. Tokens fra mocken skal aldri godtas i dev, labs eller prod.
- Testdataene er syntetiske. Logger, testdata og dokumentasjon skal ikke inneholde ekte fødselsnumre, tokens eller nøkler.

## Endringer i apprepoene

Clusteret bruker kode som ikke er merget i apprepoene ennå:

| Repo | Endring | Status |
|---|---|---|
| `tiltaksgjennomforing` | Vis appen uten dekoratør når dekoratøren ikke svarer | [PR #1609](https://github.com/navikt/tiltaksgjennomforing/pull/1609) |
| `tiltaksgjennomforing` og `tiltak-refusjon` | Ikke logg tokenets claims når tokenveksling feiler | Branch `fix/logg-tokenfeil-uten-claims`, ikke committet |
| `tiltaksgjennomforing` og `tiltak-refusjon` (arbeidsgiver) | `DECORATOR_LOCAL_URL` peker dekoratøren og CSP mot mocken | Ikke committet |

Uten `DECORATOR_LOCAL_URL` prøver de eksterne appene å hente dekoratøren fra nav.no. Det blir stoppet av sperren. Refusjonsappen viser da siden uten dekoratør. Avtaleappen henger til PR #1609 er merget.

## Feilsøking

- **Siden svarer ikke rett etter `kind-up.sh`:** Port-forward kobler seg til nye pods etter noen sekunder. Last inn på nytt.
- **Innloggingen feiler med signaturfeil:** `mock-oauth2-server` har startet på nytt med nye nøkler. Kjør `./scripts/kind-up.sh --uten-bygg`.
- **Port opptatt:** Gamle port-forward-prosesser holder portene. Kjør `pkill -f kind-port-forward.sh` og `pkill -f 'port-forward --address 127.0.0.1 svc/'`.
- **Logger:** `kubectl -n tiltak logs deploy/<app> -c app`, `-c wonderwall` eller `-c texas`.

Kjente feilmeldinger:

- Avtale-API-et logger `ERROR` fra `RefusjonEndretStatusKafkaConsumer`. Testdataene i refusjons-API-et sender statusendringer for tilskuddsperioder som ikke finnes i testdataene til avtale-API-et. Meldingene hoppes over.
- Avtale-API-et logger `WARN` om `fake-kafka-er-av`. Det er fake-Kafka-produsenten, og det er meningen.

## Ikke satt opp

- `tiltak-okonomi`, med Artemis som MQ og et skript som svarer som OEBS
- `tiltak-pdfgen`. Funksjoner som lager PDF, feiler.
- `tiltaksgjennomforing-varsel`, `-prosess`, `tiltak-vedtaksbrev`, `tiltak-tilsagnsbrev`, `tiltak-notifikasjon`, `tiltak-hendelse-aktivitetsplan`, `tiltak-auditlogger`, `tiltak-datadeling` og `tiltak-stillingstitler`. Stillingstitler er mocket.
- Systemer utenfor teamet, som OEBS, JOARK, Altinn, DVH og Arena

## Kilder

- Arkitekturskissen i [Figma](https://www.figma.com/board/4dMOCIYbOQCgpShJe2Uwgy/Arkitekturskisser-mm.?node-id=2338-3197)
- [Kafka-topics i avtale-API-et](../repos/tiltaksgjennomforing-api/src/main/java/no/nav/tag/tiltaksgjennomforing/infrastruktur/kafka/Topics.java)
- [README for refusjons-API-et](../repos/tiltak-refusjon-api/README.md)
- [TokenX-referansen i Nais-dokumentasjonen](https://doc.nais.io/auth/tokenx/reference), om hvordan `acr` gjøres om
- [Konfigurasjon av Wonderwall](https://github.com/nais/wonderwall/blob/main/docs/configuration.md)
- [mock-oauth2-server](https://github.com/navikt/mock-oauth2-server)

Lenkene til `repos/` virker når repoene er klonet med `./scripts/clone-repos.sh`.
