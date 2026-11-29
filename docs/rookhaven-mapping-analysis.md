# Rookhaven mapping: analys och skill

2026-11-29. Tre agenter gjorde oberoende analyser med samma fulla ämnesområde;
huvudagenten granskade originalet visuellt i RME, jämförde slutsatserna och skrev
den gemensamma skillen. Inga kartändringar eller publiceringar ingick.

Skill: `C:/Users/marcu/.codex/skills/rookhaven-mapping/SKILL.md`.
Anrop: `$rookhaven-mapping`. Ämnesreferenser: terrain, architecture,
caves-and-habitats, verification samt original-examples med riktiga RME-bilder.
Den kan väljas automatiskt för Rookhaven-kartarbete.

## Källor och avgränsning

Originalets OTBM, house-/spawn-sidecars, itemdata och RME8.60 brushes/borders.
Visuella referenser från Rookhaven, Stillshore, västra läger/våtmarker, grottor
och kalla ön. Vi analyserade båda ytmiljöer och underjordiska exempel, inte
varje tile manuellt. Hela det ofärdiga norra området uteslöts med konservativ
buffert x31880–32420,y31540–32020 på samtliga våningar. Experimentkopior användes
inte som kvalitetsreferenser.

Oberoende rapporter och råevidens ligger i `out/map-skill-analysis/agent-a.md`,
`agent-b.md`, `agent-c.md`. Originalet och sidecars hashkontrolleras i
`original-integrity.json`. RME-bilderna visar verklig originalkopia med
ShowAllFloors på; de är visuella sammanhang, inte serverfunktionstester.

## Gemensamma beslut

- En huvudskill med ämnesreferenser. Separata självständiga skills skulle nu
  duplicera samma palette-, bevarande-, MCP- och kvalitetsregler.
- Lokal miljö styr markfamilj, kantlager, trädtäthet och föremål. Originalet
  har både tät kustskog och alternativt gräs9043 i färdiga miljöer.
- Borders är riktade materialövergångar. Samma XML-namn kan avse grund,
  kant, grottvägg eller husvägg; native familj/stack/rendering måste kontrolleras.
- Byggnader ska ha begriplig funktion, cirkulation, sammanhängande väggar,
  rättvända väggföremål, hela möbeldelar och färdiga berörda våningar/tak.
- Grottor kräver rumsligt jakt-/utforskningsflöde, fungerande nedgångar,
  landningar och återvägar. Minst1SQM gäller avsedda passager efter dekoration.
- Monsterområden formas kring invånare och terräng, inte lika slumpkvoter.
  Befintliga spawnvärden är exempel; balans kräver jämförelse och speltest.
- Ett komplett representativt prov ska jämföras med originalet innan stora
  utökningar. Antal detaljer eller godkända gångvägar räcker inte som estetiskt bevis.

## Begränsningar

Slutpaketet granskades av samtliga tre agenter efter sammanställning. Alla
instämde i innehållet; ett förtydligande om obligatorisk verifieringsreferens
och mindre läsbarhetsrättningar infördes. En agent gjorde även en framåtriktad
granskning med ett tänkt skogsläger, hus och stege. Skill-validatorn passerade
och samtliga lokala referens-/bildlänkar kontrollerades.

Denna uppgift ändrade ingen karta och utförde inget nytt jakt-/gångtest på
originalet. Strukturellt observerade hål-/stegpar är inte nyverifierade actions.
Skillen kräver sådana kontroller när en karta faktiskt ändras. Den ersätter
inte visuell bedömning eller användarens godkännande av ett första områdesprov.

## Fördjupning efter kartprovet, 2026-11-29

Det första provet visade att en ID-atlas och breda råd inte lärde ut tillräckligt
om själva kompositionen. Fördjupningen ersätter därför isolerade itemexempel som
huvudrecept med sammanhängande scener: tillfart, huvudform, öppet/tätt, materialmöte,
bruk, invånare och fortsatt rutt. Tre agenter gjorde åter oberoende analyser över
hela ämnesområdet; huvudagenten samordnade RME och jämförde nya faktiska bilder.
Alla kartbesök gjordes genom MCP/kameran på en byte-identisk originalkopia.
Ingen karta byggdes eller sparades. Användarens osparade ötest lämnades orört.

### Vad som nu faktiskt täcks

| Del | Referens och evidens | Instruktion som ändrats/fördjupats |
| --- | --- | --- |
| Materialmöten | 31949,32061,7, verklig bild och riktade tile-staplar | Dirt/gräs/vatten kan behöva flera legitima kantlager; inga mekaniska rensningar |
| Sandstrand | Marcus egna två sömmar i uppladdad bild | Rätt sandkant först, lokala vegetation-/grenkluster därefter; ön i övrigt är inte stilförebild |
| Bro och brygga | 31934,32077,7 med båda tillfarter; arbetsbrygga31900,32085,7 | Hela följden från gata över spann/landfästen till fortsatt rutt; olika funktion ger olika konstruktion |
| Skog och landskap | Väster om Stillshore, nytt originalutsnitt | Klippmassor/gläntor och tätare kronmassor formar helheten före småobjekt; ingen jämn scatter |
| Vanlig fauna | Hage i Rookhavens västra närområde, ny bild och spawn-data | Får/höns hör till brukad mark, deer/rabbit till grön omgivning; inga obligatoriska läger runt djur |
| Monsterhabitat | 32182,32051,7, ny bild och originaldata | Våtmarksfläckar/låg vegetation, död ved, selektiva nät och öppna stråk; inte generisk spindelskog eller många utgrävda pölar |
| Större naturlig/bebodd grotta | 31815,32120,10, ny bild och originaldata | Oregelbunden cirkulation, funktionellt möblerade fickor och råare förbindelser; inte ett identiskt rum per art |
| Grus och composites | 31798–31803,32116–32122,10, närbild och native brushdata | Grusfamiljer är carpet med mitt-/kant-/hörndelar; quarter-rock är inte ett helt objekt |
| Djup jord-/lavagrotta | 31925,32210,13, ny bild och originaldata | Halsar, bredare rum och grenar med lokala lavafickor |
| Djupt vulkanområde | 32046,32230,15, ny bild och originaldata | Förgrenat mörkt landnät genom lava, varierande bredd, kanter och byggda kontraster |
| Hus och vägg-/golvobjekt | Stillshore/Rookhaven och bebodda grottfickor | Tillfart, användning, möblering, orienterade fästen, hela möbler, våningar och tak läses som en helhet |
| Hål och andra våningslänkar | Tidigare strukturella originalpar och aktuella kontraktskrav | Tillfart, destination/offset och retur måste verifieras; strukturparet är inte ett nytt actiontest |

Utöver detta behålls första granskningens kalla ö, västra våtmarker, ovanjordiska
byggnadsfamiljer och grundare grottnät som kompletterande referenser. Vi har inte
manuellt granskat varje tile i hela kartan. Samma konservativa Northern Wilds-spärr
gäller på alla våningar; inga tidigare experiment blir kvalitetsförebilder.

### Viktiga rättelser och beslut

- Giltiga sammansatta borders skiljs från felaktiga dubbleringar. Ett allmänt
  förbud mot dubbla kanter skulle försämra originalets materialmöten.
- Carpet6374/6476-familjer byggs som sammanhängande konturer; de är inte slumpbara
  grusobjekt. Stenar och möbler kan också vara flerdelade.
- MCP stöder vid granskningen ground/wall, inte direkt native carpet/doodad.
  Instruktionerna kräver verifierade kompletta konstruktioner genom MCP eller
  separat verifierat verktygsstöd; de lovar inte en operation som saknas.
- Lugn mark behöver inte fyllas med en ny aktivitet. Sammanhängande habitat är
  något annat än identiska dekorpaket vid varje spawn.
- Den brutna träövergången i materialbilden får bara illustrera strandkomposition.
  Två liknande runda minotaurkomplex på z14 valdes bort som normgivande, eftersom
  färdigstatus/access/syfte inte är fastställda.
- Monsterförmågor som ranged, AoE, fields, flykt och summons påverkar rum och sikt.
  Minst1SQM är fortfarande en tillgänglighetsgräns, inte rekommenderad stridsbredd.
- En huvudskill behålls med ämnesreferenser och en ny scenstudie. Separata hus-/
  dungeon-skills skulle ännu duplicera material-, MCP- och bevarandereglerna.

### Dokumentation och kontroll

Ny referens: `references/scene-workbook.md` under den installerade skillen.
Nio nya oskalade originalutsnitt kompletterar befintliga bilder. Råbilder,
crop-proveniens och de tre oberoende rapporterna finns i
`out/map-skill-deep-20261129/`. Editoröverlägg märks som sådana; det är inte
syntetiska gameplaybilder eller bevis på klientspelbarhet.

Skill-validatorn passerade,42 lokala dokument-/bildlänkar fungerar och alla16
referensbilder kan läsas. Originalkartan, dess ursprungliga spawn-/house-XML och
referenskopian matchar tidigare hashvärden; kontrollen ligger i fördjupningens
`original-integrity.json`. Ingen DEV-/PROD-ändring eller publicering ingick.

Alla tre agenterna slutgranskade det reviderade paketet och instämde utan
blockerande invändningar. En agent gjorde dessutom ett framåtriktat planeringstest
för kust, skog, fauna, bro och bebodd underjord. Testet valde relevanta relationer,
ett prov med svår materialskarv och fullständiga anslutningar samt separata
funktionskontroller. Det flaggade att byggplats/underplan måste fastställas och
att möbellistan inte ska överföras mekaniskt mellan arter. Det senare förtydligades
i scenstudien. Testets plan finns i `out/map-skill-deep-20261129/forward-test-a.md`;
det var inget faktiskt bygge eller speltest.

Denna uppgift är en fördjupad analys och uppdatering av instruktioner. Den innebär
inget nytt byggt kartprov, ingen ny native gång-/actiontest och ingen jaktbalansering.
Nästa faktiska bygge måste visa resultatet i ett representativt sammanhängande prov
och verifiera berörda funktioner. De uppdaterade instruktionerna är ingen garanti
för likvärdighet med en erfaren mapper.
