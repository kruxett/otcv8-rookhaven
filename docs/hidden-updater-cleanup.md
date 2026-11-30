# Hidden updater cleanup — 30 November 2026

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

## Delivery state

Implemented and tested on `codex/hidden-updater-cleanup`, based on the DEV10113
client release. Mirrored into the primary working copy after checking that the
affected source was unchanged. No client version bump, updater publication,
server pin change or deployment. The fix takes effect in the next matching
protected client release. Full HTTP updater/restart was not repeated here.
