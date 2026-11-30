# DEV10116: Geomancer's Spellbook and Ranger Gambeson loot

Published to DEV on 2026-11-30. Both source branches are pushed; no main merge
or PROD publication.

- Client source: ba295a863e47c6365fe2252482e2bb6e990b5005,
  branch codex/geomancer-spellbook.
- Server runtime: 0ae093da99db997f9d95c461ddbc6e45b1b2781e,
  branch codex/geomancer-ranger-loot.
- Deploy job: b088d302-40c9-4326-9981-acddbde06e68, SUCCEEDED,
  short/60-second warning, auto with the existing verified server binary.
- DEV client: 10115 to 10116.

## Delivered

The approved Geomancer's Spellbook artwork is imported as SID 12878, CID 11915,
sprite 46273. The offhand has 14 DEF, +1 magic level, 18 oz and level 20. It uses
ordinary shield rules and the existing spellbook action, with a 0.30% base
drop chance from Dwarf Geomancer. The ordinary spellbook drop is retained.
Ranger Gambeson 12704 is now an Elf Scout drop at 0.10% base chance; existing
item stats and all other monster loot are unchanged. Runtime loot multipliers
still apply; these are XML base chances, not measured hunting frequencies.

The client includes the previously published DEV10115 player-command and Task
Tracker fixes. The former source branch was merged before building to preserve
those fixes.

## Verification

- Earlier isolated native server/MariaDB tests: 49 checks for item definitions,
  equip/unequip and +1 ML with wand/rod in both hands, level 19 refusal/20
  acceptance, invalid slots, two-handed and double-shield conflicts, Look,
  movement, native loot boundaries, ordinary wire Use and logout/relogin.
  Seven Monster Dictionary tests pass. Actual imported CID 11915 was rendered
  by the native client in a separate local preview. See the item reports.
- The remote build cache matched 25,432 previous source hashes. The final build
  verified 25,439 source inputs, a retail/static DEV profile, unchanged runtime
  DLLs and 1,571 encrypted resources through native --verify-resources.
  Export validation matched 717 monitored resources to source/LuaJIT bytecode.
- Package comparison with 10115 found only version, DAT and SPR changes plus
  CRLF/LF changes in Character's OTUI. Decoding proved that layout identical
  after newline normalization. Every other resource is byte-identical.
  New resource and binary RH2 pins differ from 10115; live enforcement is on.
- The successful native save receipt matches the run, old PID 6076 and its boot
  identity. The post-stop database backup was independently hash-checked.
  Client cutover is VERIFIED for all six artifacts.
- New PID 2992 owns 7173/7174, is native-ready and passed the controller's
  60-second stability window. Live revision, 13 runtime files and six published
  artifacts match. Startup error scan and stderr are empty. Config, engine,
  map/spawns, schema 39 and PROD bytes/manifest remain unchanged.
- Public updater offers 10116 to 10115 and considers 10116 current. Downloaded
  EXE/data.zip hashes match the verified release.
- An unmodified retail 10115 client performed the actual HTTP update and
  native restart to 10116. Old process exited 0; the verified new child stayed
  stable; native cleanup removed the versioned executable and its helper.
  No injected scripts or manual executable deletion. Both existing client
  profiles were restored with file/ACL fingerprints verified. The private
  desktop test never changed the user's input desktop or sent desktop input.

The initial detached build launcher exited before starting cache verification.
Inspection found no child, log output or resource-stage mutation; the successful
build used a tracked SSH session and reverified the cache. The initial package
delta assertion was too strict about OTUI newline bytes; exact decrypted newline
equivalence was then checked. Neither required retrying the live deployment.

No live character login, live drop farming or new GUI inspection was performed
in this release smoke. Gameplay evidence is from the isolated native tests.
No designated live QA credentials were available, and no player was created or
modified for this deployment. Unchanged passive gameplay was not retested.

## Artifact identity and evidence

- Client EXE: fbced81f9fc935dd15c883143783d2122bdf2c7d6f2461c28dbfc2ea9252fcc9
- data.zip: c7ba44e07361d3848024f2c00bd4a1131ac1148b90ce037cdc4f132c45df8be8
- Resource fingerprint: e86fe308d99a176f3dccf69395b440c8e33d2a07c4309df95fe9a7e6b04c13e6
- Server EXE: bb2b36ec884e1e2e600818cb7fa042f7aa0a53c4fad2e005d74534334a004890

Local release evidence is in the primary client's
out/geomancer-dev10116-20261130/, including build-receipt,
client-export-validation, package-delta-verification, status-job, job-receipts,
final-remote-verification, startup-log-summary, public-updater-check and
updater-tests/run-01/result.json. Local gameplay evidence is under
out/caster-offhand-20261130/integration-04/ and import-preview-03/.
