# Rookhaven changelog

Gemensam arbetslogg för spelservern, Windows- och webbklienten samt hemsidan och webb-API:t. Använd den som underlag för utvecklingsuppdateringar, Discord-inlägg och patch notes.

## Så hålls loggen aktuell

1. Lägg till en kort rad när du har gjort en konkret, relevant ändring. Ange vilka områden som ändrades och vad spelaren, besökaren eller teamet märker. Använd en gemensam rad när flera områden levererar samma beteende. Ge fristående ändringar egna rader även om de släpps samtidigt. En ren analys utan genomförd ändring behöver ingen rad.
2. Uppdatera samma rad efter test, DEV-publicering eller lansering. Skriv faktisk leveransstatus, exempelvis `Lokalt`, `Verifierat på DEV` eller `Live`. Ange status per område om en del rullas ut separat. Lägg till version eller intern referens när den hjälper. Håll säkerhetskänsliga detaljer och spelardata utanför loggen.
3. När Marcus ber om ett inlägg eller patch notes, välj relevanta rader fram till önskat brytdatum utifrån läsaren och vilken leverans texten gäller. Följ urvalet nedan.
4. När texten är klar, märk varje inkluderad rad med `Utkast klart` och ett underlags-ID i formatet `YYYY-MM-DD-01`. Registrera samtliga avsedda kanaler i tabellen för utskick. Lämna övriga rader öppna för framtida inlägg. Använd samma ID vid textrevisioner och återanvänd ett pågående underlag om Marcus ber om samma uppdatering igen.
5. Ändra kanalens status till `Postat` när publiceringen är bekräftad. Lägg till datum och länk när de finns. Hemsidan och Discord kan publicera vid olika tillfällen. Märk ändringsraden som `Postat` när alla avsedda kanaler är klara. Behåll historiken. Om en publicerad funktion senare ändras, lägg till en ny rad som beskriver skillnaden.

## Område och urval för inlägg

| Område | Använd för |
| --- | --- |
| `Hemsida` | Publika webbsidor, nyheter, innehåll, navigering och webbgränssnitt |
| `Klient` | Spelklienten. Ange `Windows`, `Webbklient` eller `Båda` om det påverkar vilka som får ändringen. |
| `Spelserver` | Spelregler, balans, quests, karta, NPC:er och andra beteenden som servern styr |
| `Backend` | Webb-API, databas, drift, deploy och andra tekniska ändringar utan egen synlig funktion |

Område beskriver **var ändringen gjordes**. Målgrupp beskriver **vem som påverkas**. Märk ändringar med `Spelare`, `Besökare` eller `Internt`. En serverbugg som påverkar spelare hör hemma i publika anteckningar. En databasändring kan också vara relevant om den till exempel minskar nedtid. Beskriv då effekten för spelarna eller besökarna. Rent internt underhåll hör hemma i teamets logg.

- **Patch notes** tar med ändringar för spelare eller besökare som faktiskt ingår i den aktuella releasen. Ange plattform eller miljö när det spelar roll.
- **Utvecklingsuppdateringar** kan också ta med pågående arbete som är intressant för publiken. Ange tydligt om det är under utveckling, på DEV eller live.
- **Inlägg på hemsidan och Discord** anpassas till respektive publik. Publiceringskanalen avgör inte vilket område ändringen tillhör. Ta bara med relevanta rubriker och nämn en funktion som berör flera områden en gång.

## Ändringar

| Datum | Område | Målgrupp | Ändring | Leverans | Kommunikation |
| --- | --- | --- | --- | --- | --- |
| 2026-12-10 | Spelserver, Klient (Båda) | Spelare | Capstone låses upp genom en sammanhängande talangväg. Vägen kostar 18 poäng och Capstone kostar 1. Tidigaste möjliga upplåsning är level 49 efter sista Ascension med dagens poängkurva. | Lokalt. Katalog och talangvägar verifierade för alla sex klasser. Native integrationstest och samordnad DEV-publicering återstår. | Öppen |

## Utskick

| Underlags-ID | Ämne och brytdatum | Hemsida | Discord |
| --- | --- | --- | --- |

Använd `Utkast klart`, `Postat` eller `Ej aktuell` för respektive kanal. Ett färdigt utkast registreras även när Marcus sköter publiceringen själv.
