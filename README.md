# Prosjekt server: drift av skhom.eu

Stanislav Khomiakov, desember 2026.

Oppgaven for uke 49 og 50 er bygget rundt et Windows Server-miljø med Active Directory.

Alle skjermbilder av terminalen viser ekte utdata. Kommandoene ble kjørt 16. desember 2026, kopiert fra terminalen og satt inn som bilder. IP-adresser til andre enn serveren er delvis skjult.

Full rapport med flere detaljer: [rapport/driftsrapport-skhom.pdf](rapport/driftsrapport-skhom.pdf) (skrevet 14. desember). Tallene i denne README-en er nyere.

---

## Sjekkpunkt 0: plan og arkitektur

| Hva | Verdi |
|---|---|
| Server | `ofc-events-prod`, virtuell maskin hos Hetzner (KVM) |
| Operativsystem | Ubuntu 26.04 LTS |
| IPv4 | 167.233.36.29, fast offentlig adresse |
| Domene | skhom.eu (offentlig DNS, ikke Active Directory) |
| Roller | webserver (nginx), brannmur (ufw), Docker for en annen app (OFC Events) |
| Klient | min Windows-PC. Den gjør jobben til CLIENT01: tester DNS, HTTPS og SSH utenfra |

Skissen viser det som faktisk er bygget. De stiplede boksene viser det oppgaven ber om, men som ikke finnes i dette miljøet.

![Arkitektur](img/00-arkitektur.png)

## Sjekkpunkt 1: servergrunnmur, nettverk og DNS

### Steg 1: navn, fast IPv4 og tid

Oppgaven ber om `hostname`, `ipconfig /all` og `Get-Date`. På Linux svarer det til `hostnamectl`, `ip addr` og `timedatectl`.

![hostname](img/t01-hostname.png)

Serveren har én offentlig adresse på eth0. Adressene 172.17 og 172.18 er interne nett for Docker.

![IP og ruter](img/t02-ip.png)

Klokka er synkronisert med NTP. Feil tid kan gi feil med sertifikater, på samme måte som feil tid gir Kerberos-feil i et domene.

![Tid](img/t03-tid.png)

### Steg 2 til 4: DNS og domene

Det finnes ikke AD DS på serveren, så `dcdiag`, SRV-poster og `Get-ADDomain` er ikke kjørt. Domenet skhom.eu er et offentlig DNS-navn. Serveren slår opp navnet sitt slik:

![DNS på serveren](img/t04-dns-server.png)

### Steg 5: test fra klienten

Oppgaven sier at det ikke er nok at alt ser riktig ut på serveren. Derfor tester jeg fra min PC. Jeg spør en ekstern DNS-server (1.1.1.1), så svaret ikke kommer fra en lokal cache.

![DNS fra klienten](img/t20-klient-dns.png)

Kjeden IP → DNS → port → webserver virker fra klienten. http og www sendes videre med 301 til https://skhom.eu.

![HTTP fra klienten](img/t21-klient-http.png)

### Steg 6: domenemedlemskap

Ikke dekket. Det finnes ikke noe domene å melde klienten inn i.

## Sjekkpunkt 2 og 3: katalog og gruppebasert tilgang

Ikke dekket. Det finnes ingen OU-er, globale grupper eller domenelokale grupper. Det jeg kan vise, er hvem som har tilgang til serveren: bare root har et skall, og gruppene sudo og docker er tomme.

![Kontoer](img/t11-kontoer.png)

Tilgang til serveren styres med SSH-nøkkel. Passordinnlogging er slått av. Dette er minste privilegium på et enkelt nivå, men det erstatter ikke AGDLP.

![SSH-innstillinger](img/t09-sshd.png)

## Sjekkpunkt 4: sentral administrasjon

Ikke dekket. Det finnes ingen Group Policy. Det nærmeste er automatiske sikkerhetsoppdateringer (unattended-upgrades), som gjelder hele serveren. Se feilsøking 2 nedenfor.

## Sjekkpunkt 5: logging, sikkerhet og feilsøking

### Steg 1: logghendelse

Loggen for SSH viser mange forsøk med brukernavn som ikke finnes (admin, user, kobie). Det er automatiske angrep fra internett. Siste linje er min egen innlogging med nøkkel.

![SSH-logg](img/t13-sshlogg.png)

### Steg 2: sikkerhetskontroll

Jeg kontrollerte fem ting.

| Kontroll | Resultat | Vurdering |
|---|---|---|
| Brannmur | Bare 22, 80 og 443 er åpne inn | OK |
| Porter som lytter | Databasen og appene lytter bare på 127.0.0.1 | OK |
| Innlogging | Bare nøkkel, ikke passord | OK |
| fail2ban | 1 371 mislykkede forsøk, 46 adresser utestengt | OK, beskyttelsen virker |
| Privilegerte kontoer | Bare root, sudo-gruppa er tom | Dokumentert. root logger inn direkte med nøkkel. I et større miljø ville jeg brukt en egen admin-konto med sudo |

![Brannmur](img/t08-ufw.png)

![Porter](img/t05-porter.png)

![fail2ban](img/t10-fail2ban.png)

Sikkerhetshodene til nettsiden, sett fra klienten:

![Sikkerhetshoder](img/t22-klient-headers.png)

### Steg 3: feilsøking 1, disken var nesten full (14. desember)

| Steg | Hva |
|---|---|
| Symptom | Disken var 84 % full (30 av 38 GB). Nettsiden er liten, så tallet var uventet |
| Hypoteser | 1) gamle versjoner av nettsiden, 2) store logger, 3) Docker |
| Test | `du` på mappene, `journalctl --disk-usage`, `docker system df` |
| Funn | Docker brukte 23 GB, mest byggecache og gamle images. Versjonsmappene brukte 1,1 GB og systemjournalen 1,2 GB |
| Løsning | Slettet gamle versjoner av siden, begrenset journald til 300 MB, `apt-get clean`, `docker builder prune` |
| Ny test | 28 % brukt. Alle nettsteder svarte 200, alle containere var oppe |

Skjermbildet viser ny test 16. desember: 28 % brukt og 0 B byggecache. Tilstanden før ryddingen finnes som tekst i rapporten (kapittel 8, case 3).

![Disk etter rydding](img/t15-disk.png)

### Feilsøking 2: nginx stoppet 15. desember kl. 06.13

| Steg | Hva |
|---|---|
| Symptom | Loggen til nginx viser «Stopping» og «Stopped» 15. desember kl. 06.13.39. Jeg hadde ikke gjort noe på serveren da |
| Hypoteser | 1) noen startet nginx på nytt for hånd, 2) feil i konfigurasjonen, 3) automatisk oppdatering |
| Test | Leste loggen til unattended-upgrades og dpkg for samme minutt |
| Funn | Den automatiske sikkerhetsoppdateringen oppdaterte nginx fra 1.28.3-2ubuntu1.14 til 1.28.3-2ubuntu1.16 og startet tjenesten på nytt. nginx var nede i under ett sekund |
| Løsning | Ingen endring trengs. Automatiske sikkerhetsoppdateringer er et bevisst valg |
| Ny test | nginx er aktiv, `nginx -t` er OK, siden svarer 200 fra klienten |

![nginx-oppdatering](img/t23-nginx-oppdatering.png)

Under samme sjekk så jeg at 76 pakker kan oppdateres. Ingen av dem er sikkerhetsoppdateringer, så de kan vente til en planlagt omstart.

![Oppdateringer](img/t18-oppdateringer.png)

## Sjekkpunkt 6: restart og helsesjekk

Serveren startet sist 13. desember kl. 03.00 UTC. nginx startet kl. 03.00.22, 13 sekunder senere, uten at jeg gjorde noe. (`last` finnes ikke på denne serveren, derfor feilmeldingen i bildet.)

![Restart](img/t14-restart.png)

Tjenestene som skal starte automatisk, er satt til «enabled». ssh står som «disabled», fordi Ubuntu 26.04 starter SSH gjennom `ssh.socket`. Den er «enabled» og «active» (se bildet under feilsøking 2).

![Tjenester](img/t06-tjenester.png)

![nginx -t](img/t07-nginx-t.png)

![Docker](img/t19-docker.png)

Sertifikatet er gyldig til 8. mars 2027 og fornyes av certbot.

![Sertifikat](img/t12-cert.png)

Siden sett fra en nettleser:

![Forside engelsk](img/01-forside-en.png)

![Forside norsk](img/02-forside-no.png)

![Mobil](img/03-work-mobil.png)

## Sjekkpunkt 7: sluttkontroll

| Punkt fra oppgaven | Status |
|---|---|
| Stabil nettverkskonfigurasjon | Ja |
| AD DS og DNS fungerer | Nei, bare offentlig DNS |
| Klienten finner tjenesten via DNS | Ja. Klienten er ikke domenemedlem |
| OU-er, brukere og globale grupper | Nei |
| Filtilgang gjennom GG/DL-grupper | Nei |
| Positiv og negativ tilgangstest | Nei |
| Minst én GPO verifisert | Nei |
| Sikkerhets- og loggkontroll | Ja |
| Minst én feil feilsøkt systematisk | Ja, to |
| Miljøet fungerer etter restart | Ja |

## Ekstra: backup og gjenoppretting

Hva tas backup av:

- Nettsiden: hver utlegging får en egen mappe i `/var/www/portfolio/releases/`. Lenken `current` peker på versjonen som vises. Tilbakerulling betyr å flytte lenken til forrige mappe. Seks versjoner ligger på serveren nå.
- nginx-konfigurasjonen: før hver endring lager jeg en kopi i `/root/nginx-backup-<dato>.tar.gz`.

![Versjoner](img/t16-releaser.png)

Gjenopprettingstest 16. desember: jeg pakket ut den nyeste backupen til en midlertidig mappe og sammenlignet den med `/etc/nginx`. Backupen kan pakkes ut og leses. To filer er forskjellige, fordi jeg endret dem etter at backupen ble tatt 12. desember. Det viser at backupen er et øyeblikksbilde og må tas før hver endring.

![Gjenopprettingstest](img/t17-backup-test.png)

Ikke testet: å faktisk sette tilbake en gammel versjon på den levende siden. Backupene ligger på samme server. Hvis serveren går tapt, går de tapt også. Kildekoden ligger i tillegg på GitHub: https://github.com/komyak27/portfolio

## Uke 50: web, database og integrasjon

| Sjekkpunkt i prøveeksamen | Status |
|---|---|
| A Helsesjekk av uke 1-miljøet | Delvis: helsesjekken av serveren over. Domenedelen finnes ikke |
| B ER-diagram fra kravspesifikasjonen | Dekket, med utvidet nivå (M:M) |
| C IIS | Delvis: nginx i stedet for IIS, med HTTPS. Testet lokalt og fra klient |
| D Database og SQL | Delvis: SQL-skript skrevet for SQL Server, kjørt og testet i SQLite. SQL Server er ikke installert |
| E SQL Server over nettverket | Ikke dekket |
| F Integrasjonsspor | Ikke dekket |
| G Ukjent feilcase | Ikke dekket. Ingen lærer har laget en feil for meg. Feilsøkingene over er feil jeg fant selv |
| H Restart og sluttkontroll | Delvis: gjelder serveren, ikke databasen |

### Sjekkpunkt B: ER-diagram for FjordTek

Filer: [database/fjordtek.dbml](database/fjordtek.dbml) (kan limes inn på dbdiagram.io) og bildet under.

![ER-diagram](img/30-er-diagram.png)

Slik ble kravene til tabeller:

| Krav | Løsning i modellen |
|---|---|
| Navn, e-post og telefon til kunder | Tabellen `Kunde`. E-post er unik, telefon kan være tom |
| Sak med tittel, beskrivelse, status og dato | Tabellen `Sak`. Status kan bare være Åpen, Under arbeid eller Lukket (CHECK) |
| Hver sak hører til én kunde, en kunde kan ha flere saker | `Sak.KundeID` er fremmednøkkel til `Kunde.KundeID`, NOT NULL. Kunde 1 : N Sak |
| Ansatte med navn, avdeling og e-post | Tabellen `Ansatt` |
| En sak tildeles én ansatt, en ansatt kan ha flere saker | `Sak.AnsattID` er fremmednøkkel til `Ansatt.AnsattID`. Den kan være tom til saken er tildelt. Ansatt 1 : N Sak |
| Vis åpne saker for en kunde, vis hvem som behandler en sak | Spørring 3.4 og 3.5 under |

Utvidet nivå: jeg valgte at flere ansatte kan samarbeide om samme sak. Det er en M:M-relasjon. Den løses med koblingstabellen `SakSamarbeid`, der primærnøkkelen er paret (SakID, AnsattID). Samme ansatt kan derfor ikke legges til to ganger på samme sak. `Sak.AnsattID` beholdes som den som har ansvaret.

Viktigste relasjon: Kunde 1 : N Sak. Hele systemet finnes for å følge opp kundenes saker. En sak uten kunde gir ingen mening, derfor er `KundeID` påkrevd. Testen i steg 5 viser at databasen avviser en sak med en kunde som ikke finnes.

Personopplysninger: navn, e-post og telefon i `Kunde`, navn og e-post i `Ansatt`. `Beskrivelse` kan også inneholde personopplysninger, fordi det er fritekst. Kundene kan være bedrifter, men en enkeltperson som kunde er også mulig.

Opplysning jeg bevisst ikke lagrer: personnummer. Systemet trenger det ikke for å følge opp en supportsak. Jeg lagrer heller ikke adresse eller fødselsdato. Det er dataminimering: det som ikke lagres, kan ikke lekke.

### Sjekkpunkt D: database og SQL

SQL Server er ikke installert på noen maskin jeg har tilgang til. Oppgaven sier at da skal man skrive SQL mot ER-modellen. Jeg har gjort det og gått ett steg videre: skriptet er kjørt i en ekte database (SQLite), så resultatene under er faktiske svar, ikke tenkte.

- [database/fjordtek.sql](database/fjordtek.sql) er skrevet i T-SQL for SQL Server: `IDENTITY`, `NVARCHAR`, `GETDATE()` og `GO`.
- [database/test-sqlite.mjs](database/test-sqlite.mjs) leser det samme skriptet, oversetter de få T-SQL-ordene til SQLite og kjører alt. Kjør det med `node database/test-sqlite.mjs` (Node 22 eller nyere).

Forskjeller jeg vet om: SQLite sjekker typer svakere enn SQL Server, og fremmednøkler må slås på med `PRAGMA foreign_keys = ON`. Skriptet er ikke kjørt i SQL Server, så en T-SQL-feil som SQLite ikke ser, kan fortsatt finnes.

Steg 2, tabellene:

![Tabeller](img/sql-01-tabeller.png)

Steg 3, testdata. Personene er oppdiktet. Kunde 1 har tre saker, sak 4 har ingen ansatt ennå.

![Testdata](img/sql-02-testdata.png)

Steg 4, spørringene.

3.1 SELECT fra én tabell:

![SELECT](img/sql-03-select.png)

3.2 SELECT med WHERE, alle åpne saker:

![WHERE](img/sql-04-where.png)

3.3 INNER JOIN, saker med kundenavn. Tabellene `Sak` og `Kunde` kobles på `Sak.KundeID` (FK) = `Kunde.KundeID` (PK). Det er den samme streken som går fra Kunde til Sak i ER-diagrammet. Feltene kan kobles fordi fremmednøkkelen garanterer at hver `KundeID` i `Sak` finnes i `Kunde`.

![JOIN](img/sql-05-join.png)

3.4 Kravet «vis alle åpne saker for en bestemt kunde»:

![Åpne saker for kunde](img/sql-06-aapne-saker-kunde.png)

3.5 Kravet «vis hvilken ansatt som behandler en bestemt sak». Her bruker jeg LEFT JOIN, fordi sak 4 ikke har noen ansatt ennå. Med INNER JOIN ville sak 4 forsvunnet fra svaret.

![Ansatt for sak](img/sql-07-ansatt-for-sak.png)

3.6 Utvidet nivå: alle som jobber med sak 2, gjennom koblingstabellen.

![M:M](img/sql-08-mm-samarbeid.png)

3.7 Antall saker per kunde. Viser at kunde 1 har mer enn én sak.

![Antall per kunde](img/sql-09-antall-per-kunde.png)

Kontrollert UPDATE: SELECT, så UPDATE med WHERE, så SELECT igjen. Bare én rad ble endret. Uten WHERE ville alle seks sakene fått samme ansatt og status.

![UPDATE](img/sql-10-update.png)

Steg 5, kontroll. En sak med kunde 99 blir avvist, fordi kunde 99 ikke finnes. Fremmednøkkelen virker.

![FK-test](img/sql-11-fk-test.png)

Til slutt en sjekk av hver tabell: primærnøkler, fremmednøkler og antall rader stemmer med ER-diagrammet.

![Kontroll](img/sql-12-kontroll.png)

Tilgang med AD-gruppen (`CREATE LOGIN ... FROM WINDOWS`, `db_datareader`, `db_datawriter`) står nederst i skriptet som kommentar. Den krever Active Directory og SQL Server og er ikke kjørt.

Webdelen er dekket av sjekkpunktene for uke 49 over: nginx i stedet for IIS, HTTPS, test fra server og klient. PostgreSQL-databasen på serveren tilhører en annen app (OFC Events) og er ikke brukt her.

## Bruk av KI

Jeg brukte Claude (Anthropic) som assistent til å kjøre kontrollkommandoer, lage bildene av terminalutdata, tegne diagrammene, skrive SQL-skriptet og teksten. Alle tall og utdata kommer fra kommandoer som faktisk ble kjørt på serveren og klienten.
