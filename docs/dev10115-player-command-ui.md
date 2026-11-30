# DEV10115: player commands and Task Tracker

Published to DEV on 2026-11-30. No main-branch merge or PROD publication.

- Client source: `ac866a14518727d2632ed934c9ee849c30a61c9d` (`codex/player-command-ui`).
- Server runtime: `cf31d8119aac79af74c14006d2cafeb645e9cd77` (`codex/player-command-cleanup`).
- Durable deploy run: `6b988ec7-e443-443a-82b1-e35c03baf2c1` — `SUCCEEDED`, short/60s, auto.
- Server binary unchanged: `bb2b36ec884e1e2e600818cb7fa042f7aa0a53c4fad2e005d74534334a004890`.
- Client version: **10115** (previous DEV10114); production metadata unchanged.

## Delivered

The previously reviewed player-command cleanup and both UI follow-ups are now
live together. Disabled shortcuts: `!buypremium`, `!changesex`, `!uptime`,
`!deathlist`, `!serverinfo`, `!passives`, `!kills`. House purchase/sale/leave
shortcuts were already disabled.

Passive talents/class choice uses the existing client button, including eligible
Ascended players who have not chosen a class. NPC guidance points to that button.
Unjustified kills and the next reduction appear in Cyclopedia > Character >
Battle Results > Recent PvP Kills.

Task Tracker preserves fractional party progress in text and tooltip, renders
active/completed bars, and prevents name/progress overlap. The shared Bestiary
renderer is covered by targeted regressions. Task reward/storage/party credit
rules are unchanged.

Retained: `!online`, `/online`, `!pos`, `/pos`, `!task`, `!taskprogress`, the four
house permission/kick spells, quest phrases, and staff/admin commands. Task
shortcut removal still requires a product decision.

## Verification

- Earlier targeted contracts: task payload/parser/polling 45 checks, command UI
  47, request admission 112, Cyclopedia transport 20, position behavior 10.
  Native Task/Bestiary regression fixture: 122 assertions at 800x640. Earlier
  native Character and passive-button checks are documented in the UI report.
- Retail/static client rebuilt with the DEV endpoint and new integrity manifest;
  1,571 encrypted resources passed native `--verify-resources`. Export validation
  compared 717 monitored resources against source/bytecode. The cache comparison
  found only the six intended runtime files (version plus five UI files); three
  quest-reward resource files differed in line endings only.
- Matched successful native shutdown receipt for the old PID/boot/run, verified
  database backup and client cutover receipt. Server reused its verified binary.
  New process PID 3172 owns both 7173/7174, is native-ready, and passed the
  configured 60-second stability window. Live source, pins and 16 runtime files
  match the selected revision. Map/items, config, engine, schema version 39,
  PROD artifacts and PROD manifest remain unchanged.
- Public updater reports 10114 as outdated and 10115 as current. Downloaded EXE
  and archive SHA256 values match the release artifacts.
- A real unmodified DEV10114 client downloaded the public update and restarted
  as the verified DEV10115 executable/archive. Old process exited with code 0;
  the new child remained stable; native cleanup removed the versioned EXE and
  helper process. No manual executable deletion or injected client scripts.
- Updater test ran on a private Windows desktop without switching the input
  desktop or using mouse/keyboard. Both existing client profiles were restored
  with file hashes and ACL fingerprints verified. No GUI inspection or live
  character login/party hunt is claimed by this release smoke.

The startup log still contains the pre-existing player-deletion/house-trigger
SQL error. It matches the baseline apart from its timestamp; there are no new
startup errors and stderr is empty. This unrelated cleanup defect remains.

Preparation corrections: the initial detached SSH build launcher exited before
changing the cache; cache integrity was rechecked and the build ran through a
tracked SSH session. The source exporter correctly rejected test files from its
source archive allowlist; those were excluded without changing its checks.
Final readiness readback was corrected to use the profile state root's control
file. These did not require changing or retrying the live deployment.

## Evidence

Primary client checkout: `out/player-command-dev10115-20261130/`:
`build-receipt.json`, `client-export-validation.json`, `client-release.json`,
`status-job.json`, `job-receipts.json`, `final-remote-verification.json`,
`public-updater-check.json`, `baseline-startup.json`, `startup-log-summary.json`,
`private-desktop-launch.json`, `updater-tests/run-01/result.json` and its profile
restoration journal. No credentials are stored in this report.
