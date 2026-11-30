# Player command UI migration — 30 November 2026

Implemented locally on client `codex/player-command-ui` and server
`codex/player-command-cleanup`. Not pushed or deployed. Release the client and
server together, with fresh client version/integrity pins, after approval.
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

## Task review: commands unchanged pending decision

A separate Task Tracker already exists in the retro game buttons, in addition
to the NPC Task Board. It requests `tasks.active` without an NPC session,
shows active tasks and completed tasks awaiting turn-in, and polls every1.5s
while visible. It does not grant rewards or start/cancel tasks remotely.

Two findings before replacing `!task` / `!taskprogress`:

1. The server tracker payload floors fractional party credit;12.5 is sent as12.
   The chat command preserves12.5. This was reproduced by executing the actual
   tracker payload builder against an isolated task fixture.
2. The native preview showed the12/20 active task text but an unfilled progress
   bar; the completed task's green bar rendered. This is an observed fixture
   rendering issue, not a live hunting test. Investigate the shared bestiary
   bar renderer/assets before calling the tracker a complete replacement.

Keep both task aliases unchanged until Marcus decides. House spells
`aleta sio`, `aleta som`, `aleta grav`, `alana sio` remain explicitly approved
and unchanged. Quest rituals and all other retained gameplay stay registered.

## Verification actually run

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
