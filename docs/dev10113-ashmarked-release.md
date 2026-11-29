# DEV10113: Ashmarked rewards and caster progression

Published to DEV on 29 November 2026. Server and client changes are pushed on
`codex/ashmarked-dev10113` in their respective repositories. No main merge or
PROD publication was performed.

## Release contents and commits

- Server `92903a47`: tested ordinary caster loot and level-7/13/20 progression.
- Server `b4ffa2d2`: retain intrinsic elemental damage in rarity-upgraded Look text.
- Server `5922a4b2`: five Mini-Annihilator reward chests, ten Common Ashmarked
  weapons, server-owned choices and expanded reward room.
- Server runtime `490f344e1fbbd5fbe79f21642dc005d66006a45b`: matching DEV10113
  executable/resource pins and encrypted resource checksums.
- Client `41a8b75f`: bounded RME connector and mapping guidance; developer tooling,
  not shipped gameplay content.
- Client source `2e05ce07`: approved item assets, explicit reward choices and
  DEV10113 version. PROD source version remains1008.

The release builds on the actual DEV revision `de1a8ca1`, preserving the already
published Hatchling chest/inventory fix, Etched Warhammer progression and loot
reference generator. Old keyring concept drafts and `.codex-attachments` remain
local; they are not verified release content. Original working copies are retained;
the release was assembled in dedicated worktrees instead of discarding local work.

## Deployment proof

Run `d67e4410-5c33-4974-9b51-4b17db66a5b3` completed **SUCCEEDED** through the
installed supervisor/controller, with60seconds of warning, orderly stop, database
and previous-release backups, native Release build, coordinated client publication
and at least60seconds of verified server stability.

The native shutdown receipt matches the job, old PID1240 and old boot identity;
`success=true`, no save errors. New PID2428 owns both7173 and7174. Server binary:
`bb2b36ec884e1e2e600818cb7fa042f7aa0a53c4fad2e005d74534334a004890`.
Database backup SHA256:
`b03ce75fb744ad7e7f83fb0b818650713634a52c602aac371d466b3696191d02`.
Client cutover receipt is VERIFIED. Runtime Git source is clean and matches the
selected commit. Configuration, deploy engine, schema39 and PROD artifacts and
manifest are unchanged. Actual client checksum enforcement remains enabled.

Startup uses `rookalmost`. Map SHA256:
`d1f5f4d8bdd66a1e654187455e2c01a3ce2712782d23341f599d5466fde52c78`.
Eight live map/item/script/sidecar files match release content (text compared after
BOM/line-ending normalization). OTB SHA256:
`84c86a5a0b99e8c13453081bbea1a8e4a30fd44e5b9087f11d5ebc38f50e4254`.
Five chests and their displayed pairs were previously checked in the native quest
fixture; the live server loaded that exact approved map. No live QA player was
created or modified for this deployment.

## Client verification

Retail static build, QA flags disabled. Native `--verify-resources` succeeded.
1571 encrypted archive members;717 relevant source/bytecode/resource equality
checks passed, including the reward module and new DAT/SPR. New client pins:

- Resource fingerprint: `30c35006e6021d520e8df7560c2dce6427f562c9de2dc8d3cc0f1637c62dd5bd`.
- EXE: `7be4691fb48288da513c2cbad68653bd13997480bffe830be0b0164888b73c55`.
- data.zip: `cc2cbd5d1d4c0e018f5f9fa9c546d8bdd9a8f89009fec721937a6c5dce598f8b`.

Public updater API offers10113 to10112 and reports10113 up to date. Actual public
EXE/archive downloads match those hashes. DLLs match the previous published10112
package. Original12316 DAT records,12768 OTB records and46262 sprites are preserved;
ten new sprites match the approved artwork.

**Actual native updater/restart remains unverified.** An ordinary, unmodified
published10112 client was launched through a noninteractive SSH session on DEV.
It failed before reaching the updater because the session exposes Microsoft GDI
Generic/OpenGL1.1, below the client's OpenGL2 requirement. The run is recorded as
FAILED_NATIVE_UPDATER_CHECK, not a successful update. Its exact owned process was
stopped and the original absent profiles restored. No graphics workaround or
weakened resource checks were shipped. Marcus's running desktop client and profile
were left untouched. API/download verification does not replace this missing
native transition or a normal live character login.

## Regression evidence

Fresh release-source checks:40 quest UI contracts,7 caster data tests,7 loot
reference tests, RME bridge/policy tests, asset preservation and combined-source
compatibility. Native tests from the unchanged feature sources are reused and
explicitly identified in the evidence:

-97 quest checks: four players, lever, teleport, every chest/choice, refusal paths,
  inventory constraints and existing Forgotten Ancients behaviour.
- Four normal-stat level30 players with finite supplies completed the real fight
  and claimed rewards;11 aggregate cases and39 Look cases in party-05. Earlier
  failed attempts remain documented in the party report.
- Caster native run:187 assertions including132 attacks, loaded loot and equip
  boundaries in both hands.

No full passive suite, natural farming-time study, new PvP session or fresh live
quest traversal is claimed.

## Observed limitations and preparation corrections

- One prepare attempt hit a transient read lock on supervisor.json before any job
  was saved. Status was reconciled to the previous successful job; one subsequent
  prepare succeeded. No stop/deploy was retried blindly and engine code was unchanged.
- The export allowlist initially included test sources, which its guard refused.
  The release wrapper was corrected to select runtime sources; tests remain in Git.
- Startup retains two previously recorded issues: duplicate UID50000 and the SQL
  error in expired-character cleanup. No new matching startup error was observed.
  They are not represented as fixed by this release.

Detailed local evidence is in the primary client checkout under
`out/ashmarked-dev10113-20261129/`: job/receipt files, source/package reports,
final-remote-verification.json, startup-readback.json, public-updater-check.json,
reused-native-evidence.json and native-updater-evidence/.
