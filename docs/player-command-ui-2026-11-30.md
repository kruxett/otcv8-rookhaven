# Player command UI migration — 30 November 2026

Published together as DEV10115 from client `codex/player-command-ui` and server
`codex/player-command-cleanup`. See [release verification](dev10115-player-command-ui.md)
for the exact runtime commits, client pins, updater test and limitations.
The existing player-command cleanup remains part of the server branch.

## Passive talents and class choice

The retro client already has a `passivesButton` control, labelled Passive talents,
which opens the permanent talent tree via opcode103. Reuse this control.
Previously it only existed after a permanent class/tree snapshot. The server
hello now includes `canChooseClass` for an enabled, compatible Ascended player
with a valid native state and no locked class. This also makes the existing
button available to reopen a cancelled class choice. It sends the existing
`open` action, which retains `ClassChoice.offerAscended` validation. No class
selection, allocation, combat or respec rules change.

Disable the `!passives` registration. The Nameless's two relevant dialogues,
class hint and failed-save retry message now point to the Passive talents button.
Normal permanent-class access remains; logout/disabled capability removes the
button. No duplicate controls were introduced.

## Unjustified kills

Disable `!kills`. Add the count and time to next reduction above the existing
Character > Battle Results > Recent PvP Kills history. Keep history transport
and rows unchanged. A separate admitted `character.killStatus` request returns
only the requesting player's current native skull timer and configured frag
interval, formatted as count/remaining seconds. No database query or client-
supplied target identity is used. The existing visible-page poll refreshes it
once per second; it is not fetched while another/hidden page is selected.

The exact-interval case now shows a full interval until the next reduction,
instead of the old command's misleading zero seconds. Zero penalties clears
the old countdown. The parser rejects malformed, negative and oversized values.

## Task Tracker follow-up: fixed locally on 2026-11-30

A separate Task Tracker already exists in the retro game buttons, in addition
to the NPC Task Board. It requests `tasks.active` without an NPC session,
shows active tasks and completed tasks awaiting turn-in, and polls every 1.5s
while visible. It does not grant rewards or start/cancel tasks remotely.

The two reported display defects are now fixed:

- The payload preserves the task system's existing tenths-of-a-kill precision.
  For example, party credit of 12.5 reaches the tracker as 12.5, including the
  tooltip. Whole numbers display without a redundant .0 suffix. Storage,
  party credit allocation, task requirements and reward handling are unchanged.
- Active and completed fills both receive an explicit image rectangle and
  widget width. The previous active branch cleared the image rectangle; the
  native fixture showed no visible fill. Shared Bestiary bars are covered too.
- Task names are bounded before the progress label, preventing overlap in the
  narrow retro tracker. The complete name remains in the existing tooltip.

Keep `!task` and `!taskprogress` unchanged until Marcus decides to remove them.
House spells `aleta sio`, `aleta som`, `aleta grav`, `alana sio` remain explicitly
approved and unchanged. `!pos` and `/pos` remain available.

Follow-up verification:

- 45 isolated checks execute the actual server builder and client parser:
  fractional/integer/zero/bounded progress, completed rows, duplicate suppression,
  removed task definitions, empty replies and older integer payloads. The real
  polling callbacks are checked with a controlled scheduler for visible-only
  refresh, both trackers, reopen, offline and cancellation.
- 122 native assertions at 800x640: text and tooltip, partial/completed Task and
  Bestiary trackers, title/progress separation, refresh/completion/claim/empty/
  reopen states, and the real 60px Bestiary detail widgets reused through zero,
  partial, milestone, completed and reset states. Detail widget tests exercise
  the shared renderer, not a full online Bestiary navigation session.
- Existing player-command UI (47), request contract (112) and Cyclopedia
  transport (20) assertions pass. Lua syntax and Git whitespace checks pass.
- Negative controls fail against the old server flooring, old native tooltip
  formatting and old bar renderer. The first native spacing assertion was
  corrected for OTUI's inclusive right-edge convention; no extra production
  adjustment was needed for that fixture correction.
- Native tests run on a private noninteractive Windows desktop. No desktop
  switch, mouse/keyboard control, login, server/player mutation or updater run.
  The dedicated QA profile is restored with its original file hashes checked.
  The known missing Discord RPC DLL warning is limited to the QA package.

Evidence in the primary client checkout:
`out/task-tracker-fix-20261130-run03/` (native screenshot/log/result, profile
restoration and contract results); `out/task-tracker-fix-20261130-negative-bar/`
contains the old-renderer negative control. Earlier attempts are retained.
Reusable tests: server `tools/tests/task-tracker.lua <client-checkout>` and
client `tools/tests/task-tracker-native.lua` (private-desktop QA fixture).

These fixes were subsequently published as DEV10115 with a real native updater
test; see the release report above. Real online party hunting was not run. No
broad passive suite is selected: this change affects tracker serialization and rendering.

## Earlier player-command UI verification

-47 isolated source-contract assertions: skull-timer boundaries, parser, labels,
 stale countdown clearing/closed view, passive button gating and open action,
 server eligibility and existing class offer/tree route, task payload behavior.
-112 existing client-request contract assertions including the new admitted
 action.20 existing Cyclopedia transport regression assertions.
- Syntax parsing for changed Lua, XML registration checks, no remaining runtime
 `!passives` dialogue references, preserved task aliases/house spell registry,
 and git diff checks.
- Native QA client rendered the modified Character page at800x640, navigated
 the real category buttons, checked bounds, populated history, cleared history
 and penalties, created the unchosen-class button, dispatched its actual mouse-
 release callback to a fixture protocol, retained the permanent-class button,
 and removed it on disabled capability. Existing Task Tracker rendered active
 and completed fixture tasks. No network connection or real player mutation.
- Native PASS on a separate noninteractive Windows desktop, without switching
 desktop or controlling mouse/keyboard. The existing dedicated QA profile was
 restored and its file hashes verified; no normal player profile was changed.

The initial native fixtures were corrected to use the encrypted resource loader,
provide an online protocol stub, and invoke the top-menu's real mouse-release
callback. These were test harness issues; no production workaround was added.
The QA package logs the known missing Discord RPC DLL warning; it is not a
publishable client package. No broad passive gameplay suite, live login or
published updater test was run for these local changes.

Evidence: primary client checkout `out/player-command-ui-20261130-run04/`,
including native-result.json, native-log.txt, profile-restored.json,
syntax-and-registry.json and the two player-command screenshots. Earlier
failed fixture attempts remain in the adjacent run folders for traceability.
