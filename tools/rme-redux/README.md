# RME Redux MCP connector

Local MCP stdio access to the released RME Redux Lua API. The upstream experimental
MCP-SERVER branch is separate from the current alpha release; this connector uses
the released editor's `app.storage`, `app.transaction`, tile/brush APIs and
cooperative `app.yield`/`app.sleep` instead of replacing the editor binary.
It opens no network listener and does not execute supplied Lua or shell commands.

Copy `connector.lua` into an RME scripts package, alongside a local `config.json`:

```json
{
  "map": "C:/path/to/a/disposable-map-copy.otbm",
  "bounds": { "minX": 31588, "maxX": 31639, "minY": 32128, "maxY": 32167, "z": 7 }
}
```

Register the package's main file with a `manifest.lua` (autorun false). Open the
approved map copy and run **Rookhaven MCP connector** (Ctrl+Alt+M). A modeless Stop
button ends the connection; closing the map also stops it. Each edit is one native
undo transaction. Save the copy through RME's normal Save command; the bridge does
not write OTBM files or expose a general filesystem/save API.

In alpha-612 the Scripts menu entry toggles the package's enabled state. After
stopping the connector, toggle that entry off and on to start another session.
The currently running Codex chat may need a restart before a newly registered MCP
server appears in its native tool catalog; the stdio protocol also works directly.

MCP command: `node bridge.cjs C:/path/to/the/editor/scripts/rookhaven_mcp`.
Configuration is user-specific; do not commit absolute paths or client assets.

Tools: status, camera, item search, brush listing, tile inspection, bounded read-only
area scans (at most 65,536 tiles), bounded tile
editing, stop. Edits require the exact configured map filename and rectangle.
Ground/wall brushes and actual item IDs are validated before opening a transaction.
Do not configure the game server's original/live map as the working copy.

Tile edits also accept an existing creature name, a spawn time (10–3600 seconds)
and a spawn radius (1–10). Unknown creatures and invalid spawn settings are
rejected before any tile mutation. Tile reads include creature/spawn information.
The rat-cave prototype and saved-spawn verification are under the task's
`rat-cave/` output directory. It has not been tested in-game or connected to a
surface entrance.

Only one request may be active across clients. After an interrupted request or
timeout, inspect the copy before retrying. A crashed client may leave the empty
`request.lock` directory; remove it only after the prior client is stopped and the
edit outcome is known. Heartbeat and response JSON files are IPC artifacts, not
proof that an OTBM file was saved. Reopening and inspecting the saved copy is a
separate verification step.

Protocol checks: `node --test tools/rme-redux/bridge.test.cjs`.
The task evidence and map copy live under `out/rme-redux-sandbox-20261128/`.
These files are not game client/server release resources.

Verified in the real alpha-612 editor on 2026-11-28: MCP initialization, item/brush
queries, tile reads, camera movement and three bounded edit transactions. A mixed
valid/out-of-bounds edit was rejected with the map still unchanged. The sandbox
map was saved, closed and reopened; five representative tiles matched a second
MCP read exactly and the reopened map reported no unsaved changes. Original map,
house and spawn file hashes remained unchanged. This is an editor prototype;
server loading, creature encounters and in-game traversal were not tested.

Stillshore surface prototype: `out/rme-stillshore-north-20261128/`. All map edits
went through MCP on an exact-path copy restricted to z=7. The saved map loads in
an isolated native game server. Its 19 new spawn locations have 434 tested cardinal
movement steps from existing roads; existing large walkable components remain
connected. Temporary monster occupancy is removed in the isolated navigation
fixture, while normal item/terrain collision remains enabled. This is terrain
verification, not a player combat or hunt-balance playtest. See that output's
README and final result JSON for evidence and limits.
