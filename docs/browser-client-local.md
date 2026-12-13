# Local browser client build

The browser target compiles the existing C++ client and loads its Lua, OTUI and
retro layout from the same sources as Windows. The browser package uses Lua
source for Lua 5.1. The Windows build keeps its LuaJIT bytecode format. The
generated resource manifests identify the exact resources shipped to each
target.

## Build from PowerShell

Provision Emscripten SDK **6.0.13**, CMake 3.25 or newer, Ninja, Git and Python
3.10 or newer. Install and activate the pinned SDK inside its checkout:

```powershell
python <emsdk-directory>/emsdk.py install 6.0.13
python <emsdk-directory>/emsdk.py activate --embedded 6.0.13
```

From the client repository:

```powershell
./tools/build-browser.ps1 -EmsdkDirectory <emsdk-directory> -PublicKeyFile tools/keys/dev-rsa.txt
```

The default login endpoint is the disposable local endpoint. The build downloads
pinned sources for its WebAssembly libraries and writes build outputs under
`out/build/browser`. Stage a completed build before serving it so a rebuild
cannot replace one of the files while a player is loading.

```powershell
./tools/stage-browser-release.ps1 -BuildDirectory out/build/browser -StageDirectory out/browser-release/local
```

## Play against a disposable local server

Use Python 3.11 or newer for the gateway and install `aiohttp==3.14.5`. Build
both clients with the disposable TFS instance's public RSA modulus. Use a
newly built TFS in a copied runtime/database. Configure two free loopback
relay ports in the copied `config.lua`, as shown below. Copy the browser
stage's `browser_integrity_expected.txt` and the Windows package's
`client_integrity_expected.txt` into the copied server's `data/`. Each file
contains the resource fingerprint followed by the executable SHA-256.
Use `passiveTestEnabled = false` to exercise normal compatibility checks.

```powershell
python tools/serve-browser-fixture.py --build out/browser-release/local/assets --login-port 7176 --game-port 7177 --proxy-header
```

Open `http://127.0.0.1:18743/play/`. The preview serves the client with the
browser isolation headers and sends the existing login and game byte streams
through two WebSocket routes on the same origin. The launcher hashes the
WebAssembly bytes it actually starts for the compatibility proof. Settings,
hotkey files and saved minimap data use the origin's IndexedDB profile. One
tab can write the profile at a time. Use the same origin across updates so a
new asset version can load the existing profile.

An older TFS fixture can still be used to isolate browser rendering and
settings checks. Point the gateway at that fixture's normal TCP login and game
ports, omit `--proxy-header`, and use the browser pin temporarily in the old
fixture's `data/client_integrity_expected.txt`.

## Play on a phone

After sign-in, rotate the phone to landscape. The movement pad is visible by
default. Hold or drag on it to walk and use the right-side controls with the
other thumb. Tap the map to walk to a destination. **Move** shows or hides the
pad and remembers the choice on the current browser.

Use the full-screen button where the browser supports it. On iPhone, use
Safari's **Add to Home Screen** with **Open as Web App** for a standalone session.
This session uses its own browser storage.

The four mobile ability slots map to the first four slots in the standard first
action bar. Tap an empty slot or use **Edit** to assign an available spell, an
item, or spell words. The mobile spell picker reads the current character's
available spells from the game server. Deploy the companion server Lua changes
with the browser build. No database or `config.lua` changes are required.

Tap **Attack** to target the nearest eligible monster. The game server filters
targets for visibility, line of sight, combat rules and player ownership. The
current target stays locked until it is lost or the player taps **Stop**.
Hold **Attack** to enter manual selection and tap a specific creature. Each
new automatic selection requires a new tap.

## Mobile account and character creation

On phones, **Create account** opens native browser fields for the account name,
email and passwords. **Create character** opens a native name field and sex
selector. Both forms scroll above the keyboard and use the same in-game account
service as the desktop dialogs. Cancelling clears the fields and returns to the
previous screen.
The threaded browser build requires HTTPS and cross-origin isolation. If Opera
cannot isolate the page, turn off Data savings and retry. Opera Mini may require
switching to a full browser. Play responses request that proxies avoid transforming
both the launch page and the versioned assets.

## Mobile trade and outfit windows

During gameplay, NPC and player trade, outfits, and tradepack orders fit to the
available landscape viewport. The HUD hides while these dialogs are open and
returns after closing them. NPC offers use shorter cards so the price and item
remain visible on short screens. Options keeps its tabs and settings scrollable,
with the confirmation button below both columns.

## Account settings sync

Once the game authenticates the player, the web client loads WASD and smart
walking for the account, and the active hotkey bindings and action-bar
assignments for the character. The first compatible session in a browser can
import its current setup into sections that have no saved account data. To
switch hotkeys, select a preset in the Hotkeys window and confirm it. The
account keeps the resulting active bindings. The other local presets stay in
that browser profile.

Confirm movement changes with **OK** in Options and hotkey edits with **OK** in
Hotkeys. The action bar saves as assignments are confirmed. The client reports
when the game server acknowledges a save. If another session saved a newer
version of the same section first, the server keeps that version and the client
loads it. Layout, graphics, minimap data, and credentials continue to use the
device profile.

The browser waits for outstanding edits on normal logout. Wait for the save
confirmation before closing a tab. Moving a shortcut across bars uses one
transaction for both bars. A lost reply can be retried without advancing the
same revisions twice. If a timeout persists after three attempts, another edit
retries the queue. After a conflict check the reloaded settings before leaving.
Run `luajit tools/tests/browser-settings-queue.lua` from the client root to test
delayed loads, duplicate replies and logout ordering.

The game server owns the settings and database migration 39 → 40. Publish a
server binary that requires schema 40, its Lua changes and the migration, then
publish the matching browser build and integrity pin. The sync uses the normal
authenticated game connection and requires no new `config.lua` setting.

## Prepare DEV

Build and stage the same source revision with the DEV public RSA modulus and
the release endpoint. Keep the Windows package on its existing updater workflow.
The browser launcher uses immutable, content-addressed asset URLs generated from
all three browser files, and loads the launcher fresh on each page load.
The WebAssembly loader also keeps the game-data package in IndexedDB and checks
its content version before reuse. When the data cache is unavailable, the
loader downloads the package normally.
For coordinated updates stage both artifacts before updating either channel.
Keep the previous browser stage, browser pin and private edge settings together
as a rollback set.

**Add these two lines to DEV's private `config.lua` when enabling browser play.**
Use two free ports distinct from the ordinary login, game and status ports.
The following values are examples.

```lua
browserLoginPort = 7176
browserGamePort = 7177
```

These are startup-only and bind to IPv4 loopback on the TFS host. Copy the
staged browser pin to that runtime's `data/browser_integrity_expected.txt`.
The existing Windows login continues to use `data/client_integrity_expected.txt`.
The relay path takes only the browser pin, and the direct path takes only the
Windows pin. This change requires a new TFS executable and no database migration.

Run the staged gateway on the same host as TFS. Keep the staged
`browser-loading-background.jpg` next to `serve-browser-fixture.py`. For hosted
mode give it the private IPv4 bind, the exact public HTTPS origin, the private
TLS certificate/key, an owner-protected file with an alphanumeric edge key of
at least 32 characters, and `--proxy-header`. For example:

```powershell
python <stage>/serve-browser-fixture.py --build <stage>/assets --bind <private-ip> --port 18743 --login-port 7176 --game-port 7177 --origin https://dev.rookhaven-ot.com --tls-certificate <certificate> --tls-key <key> --edge-key-file <edge-key-file> --proxy-header --max-connections 128
```

Restrict the private gateway listener to the website reverse proxy. The
website Play overlay authenticates to the gateway over TLS, verifies its
certificate, and replaces forwarded headers with the address resolved by the
trusted public edge. TFS uses that IPv4 address for existing connection and ban
checks. Browser connections require an IPv4 client address while TFS uses its
current IPv4 address model.

Enable the optional Play website configuration from the website repository's
`deploy/compose.play.yml` and `deploy/play.conf.example`. The public edge must
pass WebSocket upgrades for the two socket routes. To roll back, close the
optional website route or restore the previous browser stage and matching pin
together. Existing Windows updater artifacts are independent of this route.

Before any rollout, smoke-test the two real release paths against the rebuilt
TFS. Check normal and rejected pins on both listeners, game entry, movement,
backpack/chat, logout, browser profile restart, and the staged asset hashes.
Use a private local fixture for this test.

With Python Playwright and Chrome installed, smoke-test the running gateway
with a fresh browser profile. This checks startup, one active tab per profile,
and reuse of the game-data archive after navigation and a browser restart.

```powershell
python tools/tests/browser-launcher-smoke.py http://127.0.0.1:18743/play/
```
