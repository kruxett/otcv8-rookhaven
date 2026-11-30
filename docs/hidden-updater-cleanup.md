# Hidden updater cleanup â€” 30 November 2026

The versioned client starts a detached CMD helper after promoting itself to the
normal executable. Detaching its process handle did not suppress the console.
Add the Windows-only Boost.Process `create_no_window` property to that launch,
with its explicit header. The existing command, retry delay,30-attempt bound,
exact target and promotion/relaunch behaviour are unchanged.

This uses [Boost.Process's Windows extension](https://www.boost.org/doc/libs/1_87_0/doc/html/doxygen/namespaceboost_1_1process_1_1v1_1_1windows_1a9bb95dbf9ad5c2eabb323fcc0aea583b.html)
for the documented [CREATE_NO_WINDOW process flag](https://learn.microsoft.com/en-us/windows/win32/procthread/process-creation-flags).

## Verification

- Full native Release client compiled and linked against the existing DEV10113
  resource set. Native `--verify-resources` returned0 with the expected fingerprint.
- A standalone native Windows probe extracts the actual cleanup lambda directly
  from resourcemanager.cpp. Test-only observers inspect the flags actually passed
  through Boost to CreateProcess and the CMD/normal PING retry child's console.
- Negative control removes only the new creation flag: it retains a console
  window handle. The fixed helper and PING child have window handle0 and no visible
  window. The server's noninteractive session itself hides the baseline window;
  this is not a claim of a visually observed desktop flash.
- Missing target starts no helper. A held file remains intact until its handle is
  closed, then is removed. Paths with spaces, parentheses and ampersand work.
- A file held throughout the retry limit remains intact and the helper exits
  within the bounded40-second observation. Base and unrelated executables survive.
- Probe PASS ALL. No gameplay or passive tests selected: only process creation
  changes; deletion and retry behaviour were exercised natively.

The initial probe incorrectly equated console attachment with visible windows;
CREATE_NO_WINDOW can still permit attachment while returning no console window.
The corrected probe checks actual creation flags, GetConsoleWindow and visibility.
An observation-start race and missing test User32 link were corrected. The build
wrapper also misread PowerShell's unavailable ExitCode; a checked Python process
then confirmed the verifier's actual zero exit. These were harness corrections;
the production patch remained six added lines throughout.

Evidence: primary client checkout `out/updater-cleanup-20261130/native-result.txt`,
`build-result.json`, `native-verify-output.txt`; isolated remote tests under
`C:/CodexUpdaterCleanup-20261130/`. The shared build source was backed up and
restored to its previous hash after compilation.

Tested source SHA256:
`78908578a6b0f81e49745773371cc7acb30c3dd4c860f0fa9c8c26c6f48fd999`.
Built executable SHA256:
`ccd9eb9e468634b0b72b87774e0d2ad8c0639c8a15532412974948b894895603`.

## Published DEV10114 — 30 November 2026

Published at Marcus's request. Client code/version commit `b638495b` includes
fix `af5ae2ef`; matching server pins are commit
`a738050b80ec248f3a15c809f9fad27986b6b7e7`. These remain separate codex branches.

- Full static native Release build, encrypted packaging and native resource
  verification passed. All 25,188 cached build inputs were checked before the
  delta; only resourcemanager.cpp and init.lua changed semantically.
- 717 selected resource/source comparisons passed. Three questreward source
  files required the previous package's CRLF convention for exact comparison;
  their LF-normalized contents are identical to the committed source. The
  temporary working-copy line endings were restored after validation.
- Comparing complete encrypted archives against published10113 found exactly
  one changed entry, init.luac. No gameplay/resource or dependency DLL changes.
- Coordinated short/auto deployment
  `dad2a05b-e1c9-40bd-ac63-808de1206390` reached SUCCEEDED. Old PID5148 exited with
  the matching successful native save receipt (no errors), database backup was
  verified, and client cutover receipt is VERIFIED. New PID5928 owns7173/7174
  and passed the required60-second stable period. Native server binary reused.
- Fresh readback verified all six publication artifacts, unchanged runtime
  config, deployment engine, map/items/quest definitions, database schema39 and
  PROD artifacts/manifest. Client integrity enforcement remains enabled.
- Public HTTP API offers10114 to10113 and reports10114 up to date. Downloaded
  EXE/data bytes match the verified package.
- Real retail10113 client performed the actual public HTTP update to10114,
  exited normally (code0), and started the matching replacement client. The
  replacement stayed stable, and versioned EXE/bridge/CMD helper disappeared
  through native cleanup; no manual deletion or injected Lua was used.
- That native test ran on a separate Windows desktop without SwitchDesktop,
  mouse or keyboard input. The user's input desktop remained Default. Both
  existing client profile trees were restored with matching byte/ACL fingerprints;
  no test clients remain. Native test PASS_REAL_UPDATER10113_TO10114.
- Initial background wrapper attempts stopped before profile mutation because
  Windows PowerShell inherited an incompatible PSModulePath. Explicit built-in
  module discovery corrected the harness; production code was unchanged.

Published EXE SHA256:
`9e322e616d0fb783a4b7c3bbc8ff69c1ffa69d10d5f5209968248a87ab391164`.
Published data.zip SHA256:
`2e835900e384ab26e04f927f01ba8d0b145a0cc2f79d80c3abbbdc31e2ece5e2`.

The no-console property is established by the focused native probe above;
no foreground visual inspection was performed. Gameplay/login and passive
suites were not repeated: this release changes only updater process creation
and version/pins. Existing unrelated working changes were not published.

Release evidence is under the primary client checkout's
`out/updater-cleanup-dev10114-20261130/`: build-receipt.json,
client-export-validation.json, archive-delta.json, status-job.json,
job-receipts.json, final-remote-verification.json, public-updater-check.json,
private-desktop-launch.json and updater-tests/run-01/result.json.

Startup log readback still contains the pre-existing database error in expired
character cleanup (`houses` trigger/table conflict). It was confirmed in the
previous05:00 server startup log as well; this client-only release neither
introduces nor fixes it. Current stderr is empty and the deployment is SUCCEEDED.
Evidence: startup-log-summary.json and preexisting-startup-warning.json.
