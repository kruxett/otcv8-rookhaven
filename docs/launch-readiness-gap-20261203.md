# Rookhaven: GAP-analys inför lansering

Granskad 3 december 2026. Beställarens mål: **minst 500 samtidiga spelare och riktiga betalningar från start**. Bedömningen att leveling och Ascensions ger en vanlig spelare cirka tre månaders progression accepteras som planeringsförutsättning; den har inte mätts om här.

**Rekommendation: avvakta publik betalande lansering.** Spelet har mycket fungerande innehåll och ovanligt bra riktad feltestning i flera centrala system. De största luckorna gäller betalningar, säker lagring och återställning av speldata, drift vid 500+ spelare och en samlat verifierad produktionsversion. Mer innehåll är inte den första åtgärden.

Detta är en bred lanseringsgranskning med källkod, befintliga testbevis, nya bakgrundstester och läskontroller i DEV. Den bevisar inte att varje quest, kartväg, stridskombination eller produktionsmiljö fungerar. Ett saknat bevis är markerat som en verifieringslucka, inte som en konstaterad bugg.

## Underlag och avgränsning

| Del | Granskat tillstånd |
| --- | --- |
| Primär klientcheckout | `codex/server-validation`, HEAD `9c54ca9b69a932d3bbe367c8c298a342fdc976ef`, med befintliga lokala ändringar. Dess init anger DEV10112. |
| Aktuell DEV-klientkälla | Befintlig worktree `otcv8-rookhaven-matte`, commit `7a8f2db225f93132880fe6b7a4a3869081a1415b`, gren `codex/dev10124-title-scale`. |
| Primär servercheckout | `main`, commit `20ed6b6ed0e32b4507ba6a0b4bddf723d031d379`, ren vid start. |
| Live DEV-server | Readback: `6c1a22d44137c552db9938c0599ab936cf99f6a6`, klientmanifest 10124. Motsvarande källa granskad i befintliga `Rookhaven-matte` och med `git show`. |
| Webb | `codex/public-website-refresh`, HEAD `1b38289f80039a3e0b5ea058ef9578ab5f8a7042`, med befintliga lokala ändringar. Nya build/testresultat gäller denna arbetskopia. Publik UI-kontroll gäller separat live DEV. |
| Drift | Färsk homelab-inventering, läsning från VM109, publik DEV-webb/updater och relevanta Wiki-sidor om WAN, backup och övervakning. |

Att grenar/worktrees skiljer sig är inte i sig ett produktfel. Det betyder att ett gammalt testkvitto inte automatiskt godkänner dagens publicerade version. Serverdiffen från lokal main till live innehåller bland annat den nya rapportfunktionen, NPC-/kartjusteringar och klientpins.

Ingen förgrundsstyrning användes. Chrome kördes headless med separat tillfällig profil. Inga spelaruppgifter ändrades, inga riktiga betalningar gjordes, inga rapporter skickades och inga tjänster startades om. Inga implementationer, balansvärden, commits eller publiceringar har gjorts som del av analysen.

## Bedömning av hela leveransen

**Rött** betyder att ett lanseringskrav saknas, är felaktigt eller ännu saknar avgörande bevis. **Gult** betyder att implementation/evidens finns men att konkret arbete återstår. **Grönt i granskad omfattning** är inte ett generellt produktionsgodkännande.

| Område | Status | Vad som finns | GAP till målbilden |
| --- | --- | --- | --- |
| Leveling/Ascensionens längd | Accepterad förutsättning | Cirka tre månader enligt beställaren. | Ingen ny tidsbalansering föreslås. Felhantering och integration måste fortfarande verifieras i lanseringsversionen. |
| Ny spelare och konto | Gult | Native registrering, karaktärer, lösenordsbyte, MFA och återställningskoder; tidigare native QA. | Riktig e-post/recovery är avstängd. Full nyinstallation till första jakt på produktionsversionen återstår. |
| Betalningar | Rött | Coins-sida och stängd katalog. | Ingen checkout, betalningsleverantör, orderkedja, webhook eller färdig valuta-/leveransmodell. |
| Butik/premium | Rött | Fungerande katalog och itemleverans; premiumscrolls och nyttoitems. | 1 000 testpoäng per karaktär och gratis premium i live DEV. Ingen betald kontoplånbok. |
| Inventarie, forge, uppgraderingar | Gult | Native atomiska transaktioner, ASan och relevanta feltester historiskt; nya Lua-kontrakt passerar. | Samlad regression mot slutlig version och ekonomisk verifiering. |
| Handel, Personal Store och post | Gult/rött | Stark historisk SQL-/krasch-/konkurrenstestning för Personal Store. | Vanlig post till offline-spelare ignorerar misslyckad sparning. Det är en separat kvarvarande väg. |
| Guild och housing | Gult | Native hantering, behörigheter, auktioner, escrow och tidigare riktade integrationstester. | Hyra/vräkning, återställning och slutversionens regression ska ingå; äldre generella husvägar är inte samma sak som transaktionsskyddad HouseMarket. |
| Combat, klasser och builds | Gult | Sex klasser, passiver, starterspells och omfattande riktad historisk verifiering. | Representativa PvE-/PvP-/partyfall, verkliga resurser och samtidig belastning; inga nya månader av leveling krävs. |
| Quests, karta och resor | Gult | Aktiva spawns, registreringar, många belöningar och vissa riktiga questgenomspelningar. | Tillgänglighet och genomströmning för många grupper, återinträde/restart/death och granskning av kritiska kartvägar. |
| Ekonomi och itemförvärv | Gult | Loot-/NPC-/kartkällor går att spåra. Ingen enkel arbitrage i granskade XML-butiker. | Nettoguld, materialflöden, handel och premiumeffekter under befolkning har inte mätts. |
| Kapacitet 500+ | Rött | Begränsade köer/skydd; historiska tester av latens, små samtidighetsfall och lokal uthållighet. | Inget hittat godkännande av 500 samtidiga spelare, inloggningsstorm eller 24 h representativ last. |
| Publik webb | Gult | Färsk build/lint, 49 API-tester och live desktop/mobilkontroll passerar. | Produktiva adresser/download, korrekt spelstatus, beroendeuppdatering och kvarvarande testprojekt. |
| Support och moderation | Gult | Regler/Discord samt ny native rapportfunktion och kontoavgränsade konversationer i aktuella DEV-källan. | Bemanning, leveransbevakning, incident-/överklagandeflöde och hantering av köp behöver verifieras. |
| Backup och återställning | Rött | VM-backup och deploymentkopior finns som lager. | Dagligt SQL-jobb visar fel, dess NAS-mål nekas vid läskontroll, full återställning av denna leverans är inte bevisad. |
| Säkerhet och missbruk | Gult | Servervalidering, bounded auth, scrypt/MFA och skyddad officiell klient. | Avsedd produktionskonfiguration, rollprov, nya betalningsgränser, driftgränser och riktad säkerhetsgranskning av slutversionen. |
| Release och drift | Rött | Välutvecklad DEV-deployment med receipts/holds och dokumenterad återhämtning. | Verktyget är uttryckligen DEV-only. Produktionsförfarande, vald kandidat och återställningsövning återstår att bevisa. |

## P0: stäng före betalande publik lansering

P0 här är lanseringsgrindar. Tabellen skiljer konstaterade fel från saknad funktion och saknad verifiering. Roller är förslag på ansvar, inte tilldelade personer.

| ID | GAP och evidens | Vad som krävs för att stänga punkten | Föreslagen ansvarig |
| --- | --- | --- | --- |
| L01 | **Betalningskedjan saknas.** `RookhavenWeb/COINS-SHOP.md`, `CoinsEndpoints` och live `/api/v1/coins/catalog` bekräftar stängt köp. | Välj leverantör, valuta, paket/priser och köp-/återbetalningsregler. Implementera serverägda order, verifierade betalbesked, unik leverans per betalning, kvitto och avstämning. Prova testmiljö och en kontrollerad skarp transaktion/återbetalning före öppning. | Webb/API + produkt/ekonomi |
| L02 | **Butikspoäng är inte en betald plånbok.** Både lokal och live `game_shop_config.lua` har `pointsStorage=910500`, `defaultTestPoints=1000`. Spelbutiken läser/skriver karaktärsstorage. | Besluta konto-/karaktärsägande och hantering av testpoäng. Skapa beständig transaktionsjournal och säkert native köpflöde. Samma köp får aldrig debiteras/grantas två gånger. Kredit får inte skrivas över av en online-karaktärs senare save. Verifiera två karaktärer, samtidiga köp, omstart, osäkert commitutfall och återbetalning efter förbrukning. | Server + webb/API |
| L03 | **Kontorecovery är förberedd men inte i drift.** Readback: e-postverifiering och lösenordsåterställning `false`, outbox tom. | Provisionera riktig mailtjänst och privat outbox. Verifiera leverans till externa mailboxar, verifiering före recovery, engångskoder/utgång/replay, generiska fel, MFA-fall och supportfallback. Köa/sända i en fixture är inte leveransbevis. | Server + drift/support |
| L04 | **Daglig SQL-backup rapporterar fel och backupscriptet är svagt kontrollerat.** `DEV SQL Backup` har `LastTaskResult=1`; angivet NAS-mål ger Access denied i administrativ lässession. Scriptet har `exit 1` vid otillgängligt mål, men kontrollerar inte dumpverktygets exitkod och saknar explicit `--single-transaction`. | Felsök jobbets egen identitet, SMB-åtkomst och faktiskt senaste användbara kopia. Kontrollera dump-exit, konsistens, filstorlek/hash, lyckad överföring och retention; larma på misslyckande. Återläs en ny backup i isolerad DB. Ändra inte bara schemat eller tysta larm. | Drift |
| L05 | **Återställningsförmåga och tillåten progressförlust är obevisade.** VM109 finns i veckovis VM-plan. Serverns interval-save är 30 minuter; deploymentbackuper är andra kopior. | Besluta RPO för osparad gameplay, DB och betalda köp separat samt RTO. Öva förlust av spelprocess, DB och värd med isolerad återställning av konto, items, hus/store, plånbok/order och matchande klient/serverpins. Säkerställ återställningskopia och nycklar utanför den felande värden/lagringen. | Drift + server + betalningar |
| L06 | **500+ samtidiga spelare är inte verifierat.** Tidigare serverrapport avgränsar uttryckligen bort uthållig multiplayerlast. Passivrapporten listar samtidiga timer-/mål-/partysvep som omätta. Auth har två workers och kö om åtta väntande jobb. | Kör representativ isolerad last vid 100/250/500 och en överlastnivå. Mät dispatcher-/timerfördröjning, SQL-lås/latens, köer, minne, nät och klientbeteende. Prova inloggningsstorm/reconnect, stora strider, saves och handel. Godkänn 500 först med mätdata och marginal, kö-/avvisningsbeteende och 24 h uthållighet. | Server/performance + drift |
| L07 | **Publik produktionsväg är inte lanseringsverifierad.** Live DEV `/download` är avsiktligt stängd. Rotdomän/www kunde inte DNS-resolveras från granskningsmaskinen; PROD-updaterns HTTPS gav TLS/SNI-fel. `game.rookhaven-ot.com` resolverar till en annan adress än DEV. | Fastställ avsedda PROD-domäner och värd; kontrollera dem från extern anslutning. Publicera korrekt HTTPS-klient, rätt channel/serverendpoint/pins och uppdateringsväg. Ren standardanvändare ska kunna ladda ner, registrera sig och komma in utan manuell hjälp. Det har inte bevisats att PROD-host saknas; dess fungerande leverans har inte verifierats här. | Drift + klient + webb |
| L08 | **Ingen samlad lanseringskandidat har godkänts.** Dagens lokala huvudcheckouts, dirty ändringar och live DEV är olika underlag. DEV-engine är dokumenterat DEV-only; vissa samordnade återställningar kräver manuellt förfarande. | Välj tre exakta källrevisioner, miljöconfig, DB-schema, kart-/itemversion och retailartifact-hashar. Kör relevant acceptansmatris på just dessa. Dokumentera och öva produktionsdeploy/forward-fix/återgång med databasens migrationsgränser. Ett granskat manuellt förfarande kan räcka; ett nytt stort deploymentsystem är inget krav. | Releaseansvarig + drift |
| L09 | **Post till offline-spelare kan kvitteras trots misslyckad sparning.** `src/mailbox.cpp` flyttar/stämplar paketet, ignorerar bool-resultatet från `IOLoginData::savePlayer(&tmpPlayer)` och returnerar `true`. Samma kvarstående risk är uttryckligen dokumenterad i `docs/server-validation-results.md`. | Reproducera SQL-/savefelet isolerat och ge leveransen en beständig, entydig transaktions-/återhämtningsmodell. Bevisa att avsändare/mottagare efter savefel/krasch har exakt ett paket utan förlust. Granska även hyra/vräkningens unchecked-save-väg. HouseMarket har separat transaktionsskydd och ska inte beskrivas som generellt trasig. | Server/persistens |

För L04 visar läskontrollen att målåtkomsten också nekas från administrativ session. Den fastställer inte i sig vilken identitet eller vilket exakt fel den schemalagda körningen fick. Senaste task-resultatet är ett riktigt felutfall, men alla befintliga backuper har inte inventerats eller dömts ut.

För L05 är ett möjligt **förslag att besluta om** högst fem minuters förlust av vanlig progress, noll tappade bekräftade köp och återställd grunddrift inom en timme. Detta är inte ett uppmätt eller redan accepterat krav. Kortare intervall/annan persistens måste belastningstestas. Binlog/PITR skyddar sparade DB-skrivningar; det återskapar inte gameplay som fortfarande bara fanns i serverns RAM. MariaDB beskriver kopplingen mellan grundbackup och loggåterspelning i sin [PITR-dokumentation](https://mariadb.com/docs/server/server-usage/backup-and-restore/mariadb-backup/point-in-time-recovery-pitr-mariadb-backup).

För L01/L02 ska betalningsleverantören vara auktoritativ för betalstatus och servern för pris/paket/innehav. En returnerad webbsida efter checkout räcker inte som betalbevis. Som referens beskriver [Stripes leveransdokumentation](https://docs.stripe.com/checkout/fulfillment.md?ui=full-page) både borttappad retur och upprepade/samtidiga leveransanrop; detta är en referens, inte ett beslut att använda Stripe. Behåll principen att spelarlösenord hanteras i native klient/server. Ett eventuellt köpbevis till webben bör vara separat, kortlivat och snävt avgränsat. Ge inte hela den publika webben spelserverns DB-skrivrättigheter.

För L03 bör aktiveringen behålla engångs-/utgångsskydd och skydd mot massutskick och kontouppräkning; se [OWASP:s recovery-vägledning](https://cheatsheetseries.owasp.org/cheatsheets/Forgot_Password_Cheat_Sheet.html). Native koden har redan delar av dessa kontroller, men ingen riktig e-postleverans har verifierats här.

## P1: färdigställ eller fatta ett uttryckligt risk-/scopebeslut

| ID | GAP | Åtgärd och färdigtkriterium |
| --- | --- | --- |
| Q01 | **Webbstatus är missvisande.** `ServerStatusService.cs` sätter `IsOnline=true` när DB-frågan lyckas, `MaxPlayers=1000`, och använder högsta spelarnivå som `ServerRecord`. Live svarade record 80 trots 0 online; runtime maxPlayers är 0. | Läs riktig spelhälsa och korrekt onlinerekord/kapacitetskonfiguration. Testa spelserver nere med DB uppe, omvänt, stale online-tabell och proxyfel. En `/health/live`-200 är processliv, inte spelbarhet. |
| Q02 | **Slutversionens gameplayregression saknas som sammanhängande kvitto.** Historiska testresultat är omfattande men gäller olika inkrement. | Kör matrisen nedan på L08-kandidaten. Återanvänd oförändrad evidens när källor/kontrakt/artifacts matchar; kör om berörda vägar. Kompilation och screenshots ersätter inte sparning/fel-/speltester. |
| Q03 | **Världens genomströmning för 500 är okänd.** Mini-Anni har en gemensam fyrspelar-kammare och spärr mot nästa grupp. Ice Tomb har två konfigurerade slots. Förvärv kan också bero på få mobs eller gemensamma objekt. | Mät väntetider, spawnkonkurrens, NPC-dialog/trade och blockering i startområdet och senare nyckelquests. Sätt mål för acceptabla köer. 57 hus behöver inte bli 500 hus: avsedd knapphet är ett designval, men ska vara begriplig och inte stoppa grundprogressionen. |
| Q04 | **Guld-/materialekonomi är inte befolkningsverifierad.** Statisk sourceaudit bevisar källor, inte nettoguld per timme eller marknad. Lua-shoppar, tradepacks, crafting och spelarköp ingår inte i den enkla XML-arbitragekontrollen. | Kör riktiga jakt-/sälj-/craftloopar med rimliga supplies och utrustning; mät brutto/netto, konsumtion, dödskostnad, rarity-/materialutbud och sinks. Prova alt-/omstarts-/dubbelklicksfall. Ta med betalda utilityitems. |
| Q05 | **Gratis premium/testekonomi behöver ett skarpt produktbeslut.** Live har `freePremium=true`, men butiken säljer premiumscrolls; utility/premium kan vara överförbara via items. | Bestäm exakt vad premium ger, om köp är kontoägda och vilka saker som är tradebara. Ta bort/konvertera testutdelningar innan ekonomin öppnas. Testa expired premium/Boat Pass, online och offline konsumtion, två karaktärer och säljarens beskrivning. |
| Q06 | **Klasser/partys har inte en komplett spelvaliderad lanseringsjämförelse.** Spelltillgång och förvärv är delvis spårade och tekniska fall finns. Naturligt resursbehov och PvP/partyvärde under last är inte därmed godkänt. | Testa alla sex roller på representativa tidiga/sena utrustningssteg, inklusive ammo, mana, healing, immuniteter, wards, AoE, död/reconnect och vanliga äldre spells. Separera stabilitetsfel från balanspreferenser. Ingen ny total levelinganalys behövs. |
| Q07 | **Missbruk, PvP och personalbehörigheter behöver ett gemensamt acceptansprov.** Rookhaven kör Open PvP; DEV readback visar protectionLevel 1. Officiell klientintegritet stoppar inte alternativa klienter eller extern automation. `/testascension` släpper in grupp-id 3, medan groups.xml beskriver senior tutor med access=0. | Prova vanlig spelare/tutor/senior tutor/GM mot dev-/adminoperationer. Besluta vilka testkommandon som ska finnas i PROD. Prova spawn-/utgångsgriefing, PZ/regler, frag/ban/reconnect och serverbegränsningar. Automatiska flaggor behöver en tydlig gransknings- och överklagandeprocess. |
| Q08 | **Beroendevarningar återstår.** Färsk `npm audit --omit=dev` flaggar två high-poster: react-router och react-router-dom, båda installerade som 7.13.1. | Triage faktisk exponerad kod och uppdatera kompatibelt; kör bygg/nav-/länkregression. API:s NuGet-kontroll rapporterade inga kända sårbara paket. Npm-rubriken är inte bevis på exploaterbar RCE i denna statiska Vite-SPA. |
| Q09 | **Testverktyg och CI är ojämna.** Gamla webbenhetstester kompilerar inte. Ancients-kontraktet förväntar att `axe` är ogiltigt på opcode106, som numera delar schema med Mini-Anni. Serverns äldre build-workflows riktar push mot andra grenar än nuvarande main och produktionsspecifika tester är inte generellt inkopplade. | Få den stödda testsamlingen körbar med tydligt scope och ett sammanhängande kommando. Uppdatera utgångna testantaganden; flytta/avveckla legacytester uttryckligt. Behåll fel- och persistensfallen. CI-resultat ska identifiera vad som faktiskt kördes. |
| Q10 | **Support finns men driftberedskapen är inte visad.** Aktuella DEV-källan har privata rapporter, screenshots som opt-in, kontoavgränsad inbox och TaskWarden-relay. | Verifiera hela kedjan med avsedda testärenden: spelare → privat staffkö → svar → rätt kontos inbox, inklusive frånkoppling, full kö och relayfel. Bemanna lanseringen; besluta eskalering vid itemförlust, betalningsfel, exploiter och överklaganden samt säker hantering av rapportbilagor. Inga nya ärenden skickades i denna analys. |
| Q11 | **Nyspelartest och klientkompatibilitet har luckor.** Native konto-/UI-tester och updaterkvitton finns, men de är inte ett sammanhängande rent användarprov av slutlig PROD. | Ren Windows-installation, vanlig användare utan admin, unpack/start/update, brandvägg/AV/SmartScreen, sparade hotkeys/minimap/settings, borttappad anslutning och återinloggning. Kontrollera stödstatus för OS/renderers. Behåll retro och liten stödd native storlek. Testa förståelse hos nya personer, inte bara utvecklare. |
| Q12 | **Operatörs- och köpvillkor saknar verifierat lanseringsunderlag.** Publika spelregler finns, men det granskade publika flödet visar inte ett färdigt köp-/refund-/integritetsunderlag. | Fastställ operatör/kontakt, priser/kvitton, återbetalning/tvister, personuppgifts- och logg-/bildretention, villkor och rättigheter till distribuerad kod/grafik/ljud. Kontrollera dessa med ansvarig sakkunnig före betald lansering. Detta är en dokumentations-/beslutslucka, ingen slutsats om lagbrott. |

Om Q08: React Routers [RCE-advisory](https://github.com/remix-run/react-router/security/advisories/GHSA-49rj-9fvp-4h2h) kräver Framework Mode och ytterligare prototype-pollution-förutsättning; den aktuella webben levererar en browserrouter som statisk SPA. En annan [navigeringsadvisory](https://github.com/remix-run/react-router/security/advisories/GHSA-wrjc-x8rr-h8h6) kräver att otillförlitliga paths når navigation. Därför redovisas auditträffarna som triage/underhåll, inte som bevis för att denna webb kan fjärrköras. Den här GAP-analysen ersätter inte en fokuserad säkerhetsgranskning av ny betalningskod.

För driftgränsen: WAN-dokumentet visar portforward för DEV7173/7174. Aktuell homelab-inventering har VM109 på OMBSRV03. Kapacitet, uppströms bandbredd och skydd för själva speltrafiken är inte verifierade här. TLS/webbproxy och DNS är inte i sig ett bevis för skydd av spelprotokollet. [Cloudflares TCP/UDP-dokumentation](https://developers.cloudflare.com/spectrum/) illustrerar att det är en separat tjänstefunktion; inget köp eller val av leverantör föreslås som beslutat.

## Sådant som kan vänta

- **Fler klasser, fler stora områden och ytterligare månader av progression.** Inget i denna kontroll visar att det är den första flaskhalsen för launch.
- **World events/raids som inte ingår i löftet för dag ett.** World-event-schedulern är kommenterad bort i globalevents.xml, Blood Moon är disabled och raids.xml har inga aktiva raids. Det är scope, inte automatiskt en bugg. Marknadsför inte sådant som aktivt innan det är det.
- **Ny grafisk redesign.** Den publika webben fungerar i granskade vyer; native klienten ska behålla retro. Prioritera tydliga fel och fungerande flöden.
- **Historiska oanvända monsterdefinitioner.** XML-kontrollen fann nio felaktiga monsterfiler, men ingen matchar de aktuella spawnade monsterfilerna. Städa/avgränsa dem före framtida aktivering; de är inte nio bevisade fel i dagens spawns.
- **Extra administrationspaneler och avancerad analys.** Grundläggande spelhälsa, ekonomisk avstämning, alarm och återställning behöver finnas först.

## Konkret testmatris för lanseringskandidaten

Detta är föreslaget arbete som återstår, inte tester som redan körts.

| Flöde | Viktiga fall | Godkänt när |
| --- | --- | --- |
| Ny installation → första jakt | Publik klient, rätt PROD, registrering, outfit/karaktär, starteritems, NPC/shop, mat/healing, attack/loot, logout. | Ny person slutför flödet utan GM-hjälp; allt finns kvar efter reconnect. |
| Konto och recovery | Fel lösenord, MFA, lost-factor/recovery, verkligt mail, spärr/timeout, online karaktärsdelete. | Rätt ägare får tillbaka konto; fel/replay ger ingen mutation eller informationsläcka. |
| Betalning → Coins → butik | Pris-/paketmanipulation, fel konto, övergiven checkout, sena/dubbla/samtidiga betalbesked, full bag/CAP, två karaktärer, disconnect/crash. | Betald order och native journal stämmer; exakt en kredit och korrekt debit/grant eller tydligt oförbrukad beställning. |
| Sparning/handel | Bank, trade, Personal Store, post, hus/depot, betalda items, server-save, SQL-/commitfel. | Inga förlorade eller dubblerade värden efter krasch/återinloggning. |
| Housing/guild | Köp/bud/proxybud, sista samtidiga bud, refund, private transfer, hyra/vräkning, sleepers, leave/deletion, guildroller/invites/emblem. | Behörigheter, balances och ägande håller i DB, online och efter restart. |
| Quests och resor | Starter-/supplygrindar, Hatchling, Ancients, Mini-Anni, kritiska nycklar/båtar/ritualer, full bag/CAP, fler grupper, död/logout/restart. | Ingen permanent softlock; en belöning där det ska vara en; resurser/queststate bevaras vid avslag. |
| Sex klasser/strid | Vanlig attack, äldre/class spells, passiver, wards/bleed/healing, olika element/immunitet, PvP/PvE och party, supplies. | Rätt mål, kostnad, effekt, cleanup och persistens; faktisk spelupplevelse bedömd separat från formler. |
| 500+ och uthållighet | Spridda spelare och hotspots, mobdensitet, stora partyn/strider, reports, handel/crafting, login/reconnect, save/backup. | Överenskomna P95/P99-/kö-/minnes-/SQLmål hålls utan stateförlust, och systemet återhämtar sig från överlast. |
| Uppdatering/deploy | Föregående retail → kandidat, avbruten nedladdning/start, pins, migration, misslyckad kandidat och forward-fix. | Matchande artifacts används; profiler bevaras; drift kan återställas med dokumenterat förfarande. |
| Operatörsövning | Spel nere med DB uppe, mail/relay/paymentfel, diskfull, felande backup och isolerad restore. | Rätt person larmas och kan följa runbook; köp och progress kan stämmas av efteråt. |

### Lastprovet behöver testa mer än 500 anslutningar

Föreslagen stegring är 100 → 250 → 500 aktiva spelare samt en överlastnivå, exempelvis 750, efter att målen beslutats. Modellera blandningen av jakt, rörelse, inventarie, NPC, party, butik, forge och rapporter; lägg dessutom spelare i samma utsatta områden. En sovande socket är inget gameplaylastprov.

Mät minst dispatcher-/schedulerfördröjning P95/P99, SQL-frågor/lås, samtidiga autentiseringar och avvisningar, in-/utköer, CPU per kärna, privat minne/minnestrend, nättrafik och save-/backupkostnad. Särskilt intressanta kända vägar är auth-kön, passivsystemets mål-/partysvep, Lua-pulser och global quest-/NPC-/spawnkonkurrens.

Välj gränser innan testet. Ett första diskussionsförslag är normal intern action-/dispatcherfördröjning P95 under 100 ms och P99 under 250 ms, men dessa är **föreslagna acceptansvärden**, inte en egenskap som har uppmätts. Separera intern fördröjning från internet-RTT. Lägg ett längre prov över flera saves och minst ett dygnsskifte; 24 h är ett föreslaget första uthållighetsprov. Kör isolerat och prova säker avvisning/återhämtning. Belasta inte publik DEV med 500 testspelare utan ett planerat testfönster.

## Vad som faktiskt kontrollerades nu

| Kontroll | Resultat | Vad resultatet inte bevisar |
| --- | --- | --- |
| Frontend ESLint | Pass: 0 fel, 4 varningar. | Ingen full manuell tillgänglighetsgranskning. |
| TypeScript + Vite build | Pass. | Inget nytt produktionspaket publicerat. |
| Frontend character-search | 5/5 pass. | Inte alla browserflöden. |
| API: PublicBoundary, CoinsCatalogue, PublicHosting, NewsEditor, PublicHouseRead | 49/49 pass, inga skipped. TestServer/mocks/egen temporär contentkatalog; ingen live DB behövs för detta urval. | Inte ett nytt integrationstest mot verklig native DB eller en riktig betalning. |
| Äldre webbenhetstestprojekt | Kompilerar inte: bland annat gammal CharacterService-konstruktor och borttagna Vocation/TownId-fält. | Bevisar inte att de nu mappade publika endpointsen är trasiga. |
| Server Python: casterloot + dokumentgenerator | 14/14 pass. | Inte naturlig drop-/jaktmätning. |
| Mailworker | 4/4 pass med temporär outbox/fake delivery. | Ingen SMTP-kontakt eller verklig leverans. |
| Offline Lua-sviter | 12 sviter passerar efter korrekt fixture/klientval: requests, inventory-cost-selection, Personal Store adapter, forge, Forgotten session, spell eligibility, upgrade permissions, Chain Lightning, house bid rules, task tracker, player command position och player command UI. | Modellerad native IO är inte ett nytt native gameplay-/SQLtest. |
| Ancients ordinarie kontraktrunner | Fail vid utgånget wire-antagande: axe förväntas vara ogiltigt; gemensamt schema tillåter nu Mini-Anni-valet. De föregående belöningsfallen kördes fram till denna assertion. | Inte ett visat fel som ger fel belöning i spelet; sviten är ändå inte grön. |
| Release-smoke-probens egna offlineregressioner | 5/5 pass. | Ingen ny native updater-/världsinloggning. |
| Statisk contentinventering, aktuell DEV-källa | 653 XML-filer parsebara, 9 felaktiga historiska monsterfiler; 0 felaktiga aktiva spawnfiler; 0 saknade filer i kontrollerade XML-script-/monsterreferenser. 3 345 monsterplaceringar, 83 typer, 71 NPC-placeringar/70 namn, 57 hus, 26 questlog-definitioner. | En questlog-definition är inte en fullständig quest; ingen navigations-/stridsverifiering av varje område. |
| OTBM/förvärvsgraf | Rätt spawn-sidecar verifierad för aktuell karta; inga okända attribut för parsern; 66 enkla quest-/chestposter i auditens källgraf. Loot/NPC/kartkällor spårade. | Parsern täcker inte alla dynamiska Lua-belöningar. En dekorativ Ashmarked-itemplacering är inte ensam förvärvsbevis; där finns separat implementation/nativehistorik. |
| Klassiska XML-butiker | 75 item/subtype-köp och 59 säljposter grupperade; ingen positiv enkel kors-NPC köp/sälj-loop hittad. | Omfattar inte alla Lua-/crafting-/tradepack-/spelarmarknadsvägar eller nettoprofit. |
| Live webb headless Chrome | 1440×1000 och 390×844; home/download/coins/rules/news/login/search. Meny öppnar/stänger med Escape; klientlänk navigerar. Ingen horisontell overflow, pageerror, HTTP-fel eller mutationsrequest i provet. Home och download-bilder inspekterades. | Bara utvalda vyer och en browser. Registrering/inloggning sker i native klient. |
| Publika endpoint-/DNSkontroller | DEV status/catalogue svarar, downloads/köp stängda. Korrekt updater-POST returnerar 10124; HEAD på DEV data.zip ger 200. PROD-updater HTTPS fallerar från denna maskin. | GET mot updater ger 405 eftersom API:t använder POST; detta är inte räknat som fel. Ett gissat full-ZIP-paths 404 är inte bevis för felaktigt manifest. |
| Driftreadback | Live revision, manifest, ports, utvalda ofarliga flags, task-resultat och backupscript lästa. `passiveTestEnabled=false`, MFA/account management på, recovery/mail av, freePremium på. | Ingen fullständig inventering av alla produktionsvärdar, grants, backuper eller larmkedjor. |
| Beroenden | Npm production audit: 2 high paketposter; NuGet API inklusive transitiva paket: inga rapporterade sårbarheter. | Ingen komplett dependency-/native-/säkerhetsrevision. |

Första direkta Ancients-körningen saknade runnerns native enum-fixture och räknas inte som produktfel. Task-/command-kontrakt startades först utan nödvändig klientparameter. Task passerade med rätt parameter; command-kontraktet passerade med aktuell DEV-klientworktree. Dessa misslyckade setupförsök finns kvar i evidensen, inte dolda som godkända körningar. Det separata Ancients-felantagandet kvarstår också med rätt runner.

Den fulla äldre source-/formelauditen kunde inte köras direkt i releaseworktreen eftersom dess privata config.lua avsiktligt saknas. Dess läsande acquisition-/kart-/ekonomidel kördes därefter separat med endast `mapName=rookalmost` och `rateLoot=1` från live readback. Ingen privat config kopierades och ingen ny klassbalansgodkännelse hävdas.

## Prioriterad genomförandeordning

1. **Säkra data och bestäm kandidat.** Utred L04 nu; besluta RPO/RTO och verifiera restore. Välj produktionsmål och lanseringsrevisioner. Avgränsa exakt vad som ingår dag ett och hur DEV/testdata hanteras.
2. **Bygg färdigt den betalda kontokedjan.** L01/L02/L03 samt tydliga premium-/refundregler. Återanvänd fungerande native kontohantering och behåll publik webb begränsad. L09 kan hanteras som ett separat, avgränsat persistensfel.
3. **Bevisa 500 och kritiska spelarlooper.** Kör last/uthållighet och testa världens faktiska flaskhalsar. Komplettera gameplay-/ekonomiregression och nyspelartest på kandidaten. Gör inga breda balansändringar bara för att ett testverktyg har gamla antaganden.
4. **Öva produktionssättningen.** Extern DNS/TLS/download, retailuppdatering, migration, larm, support, återställning och betalningsavstämning. Avsluta med ett samlat go/no-go-kvitto för exakta artifacts och kvarvarande accepterade fel.

Ingen trovärdig kalenderuppskattning går att ge innan betalningsscope, produktionsmål och lastresultat är kända. Betalning/plånbok är ett sammanhängande större systemarbete; ett felande backupjobb kan vara betydligt mindre att rätta men har hög prioritet. Börja inte med mer content eller kosmetiska ombyggnader medan dessa risker är öppna.

## Evidens och återanvändbara källor

Nya maskinläsbara resultat och råloggar ligger lokalt i `C:/GitRepos/kruxett/otcv8-rookhaven/out/launch-gap-20261203/`, som är ignorerad utdata. Där finns bland annat `web-checks.json`, `web-public-tests.log`, TRX, `web-unit-tests.log`, serverkontraktens loggar, `server-ancients-proper-runner.log`, `mail-worker-tests.log`, `content-inventory-dev10124.json`, `acquisition-only.json`, `distribution.json`, `backup-live.json`, `backup-confirm.json`, `windows-live.json`, `windows-details.json` och relevanta Wiki-exporter. Driftresultat är privata lokala granskningsunderlag och ska inte publiceras som spelarinformation.

Webbens headless-script, DOM-resultat och bilder finns i `C:/Users/marcu/AppData/Local/Temp/rookhaven-gap-20261203/`. De använder riktiga publika DEV-data, utan API-mockning, autentisering eller skrivningar. Browser-plugin saknades; installerad Chrome med befintlig Playwright användes i headless-läge.

Viktiga befintliga projektkällor:

- `docs/development-testing.md`, `docs/client-resource-integrity.md`, `docs/account-services.md`, `docs/client-only-management.md`.
- Serverns `docs/server-validation-results.md`, `docs/personal-store-transactions.md`, `docs/startup-persistence.md` och `ops/deploy/README.md`.
- Serverns `src/mailbox.cpp:106`, `src/house.cpp:224`, hyresflödet omkring `src/house.cpp:737`, `src/housemarket.cpp` och `src/iologindata.cpp:608`.
- Serverns `data/lib/game_shop_config.lua:6`, `data/lib/core/game_shop.lua:103`, `src/authentication.cpp:39`, `data/globalevents/globalevents.xml` och `data/lib/core/instance_definitions.lua`.
- `docs/passives-fixes-verification.md` (avgränsad belastningsgranskning), `docs/legendary-forgotten-works.md`, serverns Mini-Anni-/Ashmarked- och lootrapporter från 29–30 november.
- Webbens `COINS-SHOP.md`, `deploy/README.md`, `deploy/NEWS-EDITOR.md`, `Program.cs` och `Services/Server/ServerStatusService.cs`.
- Aktuell DEV:s `data/lib/core/player_reports.lua`, klientens `modules/game_bugreport/`, `ops/deploy/forward-game-reports.py` och `report_inbox.py`.
- Wiki: [backupplan](https://wiki.ombergs.se/link/136), [backup/feldomäner](https://wiki.ombergs.se/link/162), [monitoringens avgränsningar](https://wiki.ombergs.se/link/163), [WAN](https://wiki.ombergs.se/link/133). Senaste daterade avsnitt gäller framför äldre historik. Wiki-underlag är inte i sig ett färskt återställningstest.
