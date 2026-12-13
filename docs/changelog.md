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
| 2026-12-13 | Spelserver, Klient (Båda) | Spelare | Forgotten Works now counts natural spawns by monster type for materials, pages, Bolgrim’s mould and forge activity. New and moved spawns count automatically outside excluded rooms. Bolgrim and the forge explain which creatures to hunt. | Deployed to DEV 10143 on Windows and web with server 1dabc158. Both public packages and login routes verified. Four isolated native runs covered 24 kills with forced successful loot rolls. Repeated contract tests and three passes over all 3,939 DEV spawn entries found 73 matching spawns, including all 11 dwarves. Costs, drop chances and earned progress are unchanged. | Öppen |
| 2026-12-13 | Klient (Webbklient), Spelserver | Spelare | Moving shortcuts between bars now saves both bars together. Normal logout waits for queued edits. Slow requests retry and report failures. | Deployed to DEV web 10142 (b2494ef0) and server c6b7db3a. Two isolated 40-round runs passed, including lost replies and conflicts. Four native database failures rolled back both bars. | Öppen |
| 2026-12-13 | Klient (Webbklient) | Spelare | Reset All and the first preset choice persist after OK. Editing a character's bindings leaves the shared browser preset intact. | Verified on DEV 10142 in Chrome and Edge with two characters. Reset persisted after relogging and preserved bar assignments. Preset and cancel tests passed in isolation. | Öppen |
| 2026-12-13 | Spelserver | Spelare | The Minohell sword stays claimable if inventory is full. Free a slot and try again. | Deployed on DEV c6b7db3a. Two isolated native runs passed, including the nearby fishing rod chest. | Öppen |
| 2026-12-12 | Klient (Webbklient), Spelserver | Spelare | The web client saves WASD and smart walking per account and active hotkeys and action bars per character. | Deployed to DEV web 10141 (8cb484a8) with server 82a69bee. Verified public artifacts, login screen and both gateways. Chrome to Edge passed on two DEV QA characters. Reset, queue, swap and preset defects addressed in DEV 10142. | Öppen |
| 2026-12-12 | Backend | Internt | Native migration 39 to 40 adds account and character settings tables. Deploy the matching server before the web client. | Applied on DEV. Verified schema version 40 and both tables after backup. | Internt |
| 2026-12-12 | Hemsida | Besökare | Latest news appears first on the homepage with a compact mobile layout. Browser tabs use the new site icon. | Already present on DEV. Verified news placement and all three icon hashes against 8132083. | Öppen |
| 2026-12-12 | Spelserver | Internt | Regenerated the Loot Index and Monster Dictionary from the committed DEV 10140 spawn file with 92 monster types and 3,939 spawn entries. | Installed on DEV in 82a69bee. Seven generator tests passed and repeat output matched. | Internt |
| 2026-12-12 | Klient, Spelserver, Hemsida | Internt | Updated the shared development guidance, launch review, forge notes and Premium regression tests. | Included in codex/launch-sync-20261212 across the three repositories. | Internt |
| 2026-12-12 | Spelserver | Spelare | Weapon level requirements now apply in either hand. Halberd and Brutetamer's Staff join Crystal Sword and Double Axe at level 25. | DEV 82a69bee. Isolated tests with the deployed server build. Three isolated runs of 448 equip attempts each passed. | Öppen |
| 2026-12-12 | Spelserver | Spelare | Dwarf Guards can drop Gilded Sword at 0.25%. Barbarian Skullhunters now drop Crystal Sword at 0.09%. | DEV 82a69bee. Isolated tests with the deployed server build. Native loot boundaries passed three times. | Öppen |
| 2026-12-12 | Spelserver | Spelare | Ranger Gambeson grants 4% physical protection and retains its ranged bonuses. Fur Boots now apply their listed speed penalty while equipped. | DEV 82a69bee. Isolated tests with the deployed server build. Three isolated runs verified mitigation and speed. | Öppen |
| 2026-12-12 | Spelserver | Spelare | The Minohell chest awards a Rare Carlin Sword once. Monster drops use ordinary sword rarity chances. | DEV 82a69bee. Isolated tests with the deployed server build. Repeated claims blocked. Full inventory issue reproduced three times and corrected on DEV on 2026-12-13. | Öppen |
| 2026-12-12 | Spelserver | Spelare | Stonewake and Ashen Requiem now require 40 Cinder Glass each. Other recipes still require 20. | DEV 82a69bee. Isolated tests with the deployed server build. Recipe checks passed three times. Map verification failed. Four of eleven dwarf origins are outside the configured list. | Öppen |
| 2026-12-12 | Spelserver, Windowsklient, Webbklient, Backend | Spelare | My Reports supports Swedish letters, identifies staff replies by Discord display name, keeps drafts per ticket and explains background screenshot delivery. Players can reply to separate tickets without a shared 30-second wait. | Published on DEV 10140 for Windows and web with server 940c7b74 and TaskWarden 447ca94. Public packages and relay verified. Conversation tests used local fixtures. | Öppen |
| 2026-12-12 | Spelserver | Spelare | New characters start with zero shop points. Opening the shop no longer grants 1,000 test points. Existing balances are unchanged. | DEV 82a69bee. Isolated tests with the deployed server build. 15 shop opens and 20 refused purchases at zero passed. | Öppen |
| 2026-12-12 | Spelserver | Spelare | Players can finish, claim or abandon a second task after premium expires. Free accounts must finish or abandon all active tasks before taking another. Unclaimed rewards stay reserved until collected. | DEV 82a69bee. Isolated tests with the deployed server build. 25 rapid claims yielded five awards across five cases. Two restart checks confirmed no replay. | Öppen |
| 2026-12-12 | Spelserver | Spelare | House owners receive a login warning within three days of premium expiry. Without renewal, the first restart after expiry returns the house, moves belongings to the depot and refunds outstanding bids. Free premium still counts. | DEV 82a69bee. Isolated tests with the deployed server build. Three evictions transferred belongings once. Four simultaneous buyer tests each charged one buyer. | Öppen |
| 2026-12-10 | Spelserver, Klient (Båda) | Spelare | Capstone becomes available at level 50 through a connected talent path. The path costs 18 points and the Capstone costs one, with no separate spending requirement. | DEV 10138, Windows and web. All 36 paths verified in targeted tests. | Öppen |
| 2026-12-10 | Klient (Båda) | Spelare | The Spellbook replaces the separate Learned Class Spells button. | Published on DEV 10138 for Windows and web. | Öppen |
| 2026-12-10 | Spelserver, Klient (Båda) | Spelare | The Spellbook groups spells by type, shows only spells the character can learn and marks unlearned spells. The hotkey picker lists learned spells only. | DEV 10139. Gameplay verified on the deployed web client and locally on Windows. Windows update verified on DEV. | Öppen |
| 2026-12-12 | Spelserver, Backend | Internt | Added independent supervision and recovery diagnostics for the private review service. | Verified automatic recovery on DEV after worker exit, stalled processing and supervisor exit. No production change. | Internt |
| 2026-12-12 | Spelserver, Backend | Internt | Staff can review how evidence accumulates across days and how later observations change review priority. Added longer simulations and observer recovery checks. | Version 10 verified on DEV and the MacPC staff client. Shadow mode only. No production change. | Internt |
| 2026-12-12 | Spelserver, Backend | Internt | Staff can compare first findings, peaks and final outcomes in read-only simulations, separate from player cases and review statistics. | Ran 23 synthetic sessions on DEV and installed the results in the MacPC staff client. Verified all 14 flagged examples. No production change. | Internt |
| 2026-12-12 | Spelserver, Backend | Internt | The private moderation workspace explains review priority and lets staff rate findings and compare outcomes across rule versions. The local preview remains separate. | DEV shadow mode deployed and verified. Staff client connected on MacPC. No enforcement or production release. Real gameplay findings await validation. | Internt |
| 2026-12-12 | Spelserver, Backend | Internt | The moderation workspace now shows evidence confidence, contrary observations and changes over time. Added an independent review exercise and offline validation checks. | Installed and verified locally on MacPC with isolated QA data. Human review only. No DEV or production release. | Internt |
| 2026-12-12 | Spelserver, Backend | Internt | The moderation preview now explains how new evidence changes an open review and keeps earlier staff decisions visible. | Installed and verified locally on MacPC using isolated QA cases. No DEV or production release. | Internt |
| 2026-12-12 | Spelserver, Backend | Internt | Expanded the moderation preview with separate character histories, preserved initial findings, a Monitor decision and additional examples of repeated routines and changes in play style. | Installed locally on MacPC. Isolated Windows QA only. No DEV or production release. | Internt |
| 2026-12-11 | Spelserver, Backend | Internt | The moderation workspace shows similar routes with detours, successful spell cadence, repeated combat sequences, and the timing of corpse opens and consecutive pickups. The local Windows preview includes labelled QA cases. | MacPC shadow-mode preview. Pending DEV release. | Internt |

## Utskick

| Underlags-ID | Ämne och brytdatum | Hemsida | Discord |
| --- | --- | --- | --- |

Använd `Utkast klart`, `Postat` eller `Ej aktuell` för respektive kanal. Ett färdigt utkast registreras även när Marcus sköter publiceringen själv.
