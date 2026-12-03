"""Serve a browser build and relay its game streams to the local game server."""
import argparse
import asyncio
from collections import Counter
import hashlib
import hmac
import ipaddress
from pathlib import Path
import ssl
import struct
from urllib.parse import urlsplit

from aiohttp import WSMsgType, web

MAX_BUFFER = 327_680
CHUNK_SIZE = 65_536
MAX_CONNECTIONS = 8
IO_TIMEOUT = 30
BUILD_FILES = {"RookhavenBrowser.js", "RookhavenBrowser.wasm", "RookhavenBrowser.data"}

INDEX = """<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Rookhaven</title><link rel="stylesheet" href="play.css"></head>
<body><p id="status" role="status">Loading Rookhaven…</p>
<button id="retry" type="button" hidden>Retry</button>
<canvas id="canvas" tabindex="0" aria-label="Rookhaven game"></canvas>
<script src="play.js"></script></body>
</html>
"""

STYLE = """body { margin: 0; overflow: hidden; background: #171614; color: #eee; font: 16px sans-serif; }
#status { position: fixed; z-index: 1; margin: 1rem; }
#retry { position: fixed; z-index: 1; top: 3.75rem; left: 1rem; padding: 0.4rem 1rem;
    color: #eee; background: #35322c; border: 1px solid #9a8b61; font: inherit; }
canvas { display: block; position: fixed; inset: 0; width: 100%; height: 100%; outline-offset: -2px; }
canvas:focus-visible { outline: 2px solid #9a8b61; }
"""

LAUNCHER = """'use strict';
const assets = new URL('./builds/@BUILD_ID@/', document.currentScript.src);
const canvas = document.getElementById('canvas');
const status = document.getElementById('status');
const retry = document.getElementById('retry');
let started = false;
let failed = false;
function showStartupError(message) {
    if (failed) return;
    failed = true;
    status.hidden = false;
    status.textContent = message;
    retry.hidden = false;
}
retry.addEventListener('click', () => location.reload());
window.addEventListener('unhandledrejection', () => {
    if (!started) showStartupError('Rookhaven could not finish loading. Check your connection and retry.');
});
canvas.addEventListener('contextmenu', event => event.preventDefault());
// Let the browser handle its paste shortcut. SDL normally cancels the
// keydown, which prevents the browser from delivering the clipboard event.
for (const type of ['keydown', 'keyup']) {
    window.addEventListener(type, event => {
        if (document.activeElement === canvas && (event.ctrlKey || event.metaKey) &&
            !event.altKey && event.key.toLowerCase() === 'v') {
            event.stopImmediatePropagation();
        }
    }, true);
}
document.addEventListener('paste', event => {
    if (!started || failed || document.activeElement !== canvas) return;
    event.preventDefault();
    const text = event.clipboardData?.getData('text/plain');
    if (text) Module.ccall('rookhavenPaste', null, ['string'], [text.slice(0, 4096)]);
});

// SDL sizes the game from the CSS box on window resize. The shared client
// also restores its saved desktop dimensions during startup, so ask SDL to
// re-read the viewport when an intrinsic size change disagrees with that box.
let resizeFrame = 0;
const reconcileCanvas = () => {
    if (resizeFrame) return;
    resizeFrame = requestAnimationFrame(() => {
        resizeFrame = 0;
        if (!document.fullscreenElement && canvas.clientWidth && canvas.clientHeight &&
            (canvas.width !== canvas.clientWidth || canvas.height !== canvas.clientHeight)) {
            window.dispatchEvent(new Event('resize'));
        }
    });
};
new MutationObserver(reconcileCanvas).observe(canvas, {
    attributes: true, attributeFilter: ['width', 'height']
});
new ResizeObserver(reconcileCanvas).observe(canvas);

async function launch() {
    if (!window.isSecureContext || !window.crossOriginIsolated) {
        throw new Error('Rookhaven needs a secure, isolated browser tab. Open the Play page directly and retry.');
    }
    if (!navigator.locks) throw new Error('This browser does not support Rookhaven profiles.');
    await navigator.locks.request('rookhaven-player-profile', { ifAvailable: true }, async lock => {
        if (!lock) throw new Error('Rookhaven is already open in another tab.');
        await startClient();
        await new Promise(() => {}); // Keep the profile lock for the lifetime of this page.
    });
}
async function startClient() {
    let wasm;
    try {
        const response = await fetch(new URL('RookhavenBrowser.wasm', assets));
        if (!response.ok) throw new Error();
        wasm = await response.arrayBuffer();
    } catch {
        throw new Error('Unable to download the client. Check your connection and retry.');
    }
    const checksum = await crypto.subtle.digest('SHA-256', wasm);
    const hex = Array.from(new Uint8Array(checksum), b => b.toString(16).padStart(2, '0')).join('');
    window.Module = {
        canvas, wasmBinary: wasm,
        locateFile: filename => new URL(filename, assets).href,
        preRun: [runtime => {
            const profile = '/rookhaven-profile';
            const { FS, IDBFS } = runtime;
            FS.writeFile('/.rookhaven-wasm-sha256', hex);
            FS.mkdir(profile);
            runtime.addRunDependency('rookhaven-profile');
            FS.mount(IDBFS, { autoPersist: true }, profile);
            FS.syncfs(true, error => {
                if (error) {
                    showStartupError('Unable to open browser storage. Allow site storage and retry.');
                    return;
                }
                runtime.removeRunDependency('rookhaven-profile');
            });
        }],
        onRuntimeInitialized() { started = true; status.hidden = true; canvas.focus(); },
        onAbort() { showStartupError('The client stopped. Retry to restart it.'); },
        setStatus(message) { if (!failed) status.textContent = message || ''; }
    };
    const loader = document.createElement('script');
    loader.src = new URL('RookhavenBrowser.js', assets);
    loader.onerror = () => { showStartupError('Unable to load the client. Check your connection and retry.'); };
    document.head.appendChild(loader);
}
launch().catch(error => { showStartupError(error.message); });
"""


def create_app(build: Path, port: int, login_port: int, game_port: int, *,
               public_origin=None, edge_key=None, proxy_header=False,
               max_connections=MAX_CONNECTIONS) -> web.Application:
    if any(not (build / filename).is_file() for filename in BUILD_FILES):
        raise ValueError(f"Incomplete browser build: {build}")
    origin = public_origin or f"http://127.0.0.1:{port}"
    socket_origin = origin.replace("http", "ws", 1)
    build_hash = hashlib.sha256()
    for filename in sorted(BUILD_FILES):
        with (build / filename).open("rb") as asset:
            build_hash.update(hashlib.file_digest(asset, "sha256").digest())
    build_id = build_hash.hexdigest()
    targets = {"login": login_port, "game": game_port}
    active_by_ip = Counter()
    active = 0
    app = web.Application()

    async def set_headers(_request, response):
        response.headers.update({
            "Cross-Origin-Opener-Policy": "same-origin",
            "Cross-Origin-Embedder-Policy": "require-corp",
            "Cache-Control": ("public, max-age=31536000, immutable"
                              if response.status in (200, 206, 304) and
                              response.headers.get("ETag") and _request.path.startswith("/play/builds/")
                              else "no-store"),
            "X-Content-Type-Options": "nosniff",
            "Content-Security-Policy": (
                "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; "
                f"connect-src 'self' {socket_origin}; style-src 'self'; "
                "img-src 'self' data:; worker-src 'self' blob:; frame-ancestors 'none'"
            ),
        })

    def authenticate_edge(request):
        if edge_key is not None:
            supplied = request.headers.get("X-Rookhaven-Edge", "").encode("utf-8")
            if not hmac.compare_digest(supplied, edge_key):
                raise web.HTTPForbidden()

    def player_ip(request):
        if edge_key is None:
            return ipaddress.IPv4Address("127.0.0.1")
        try:
            ip = ipaddress.IPv4Address(request.headers.get("X-Rookhaven-Client-IP", ""))
        except ValueError:
            raise web.HTTPBadRequest(text="A verified IPv4 address is required.") from None
        if ip.is_unspecified or ip.is_multicast or ip.is_loopback or ip.is_reserved:
            raise web.HTTPBadRequest(text="Invalid client IPv4 address.")
        return ip

    async def serve(request):
        authenticate_edge(request)
        name = request.match_info.get("name")
        if name in BUILD_FILES and request.match_info.get("build") == build_id:
            response = web.FileResponse(build / name)
            if name.endswith(".wasm"):
                response.content_type = "application/wasm"
            return response
        if name == "play.js":
            return web.Response(text=LAUNCHER.replace("@BUILD_ID@", build_id),
                                content_type="application/javascript")
        if name == "play.css":
            return web.Response(text=STYLE, content_type="text/css")
        if name is None:
            return web.Response(text=INDEX, content_type="text/html")
        raise web.HTTPNotFound()

    async def relay(request):
        nonlocal active
        authenticate_edge(request)
        ip = player_ip(request)
        if request.headers.get("Origin") != origin:
            raise web.HTTPForbidden()
        socket = web.WebSocketResponse(
            protocols=("binary",), compress=False, max_msg_size=MAX_BUFFER, heartbeat=15
        )
        if socket.can_prepare(request).protocol != "binary":
            raise web.HTTPBadRequest(text="Binary WebSocket upgrade required.")
        if active >= max_connections or active_by_ip[ip] >= MAX_CONNECTIONS:
            raise web.HTTPServiceUnavailable()
        active += 1
        active_by_ip[ip] += 1
        writer = None
        try:
            target = targets[request.match_info["service"]]
            try:
                reader, writer = await asyncio.wait_for(
                    asyncio.open_connection("127.0.0.1", target), 5
                )
                if proxy_header:
                    source_port = request.transport.get_extra_info("peername")[1]
                    writer.write(b"\r\n\r\n\0\r\nQUIT\n\x21\x11\0\x0c" + ip.packed +
                                 ipaddress.IPv4Address("127.0.0.1").packed +
                                 struct.pack("!HH", source_port, target))
                    await asyncio.wait_for(writer.drain(), 5)
            except (OSError, TimeoutError) as error:
                raise web.HTTPServiceUnavailable(text="Local game service is unavailable.") from error
            await socket.prepare(request)

            async def to_browser():
                while data := await asyncio.wait_for(reader.read(CHUNK_SIZE), IO_TIMEOUT):
                    await asyncio.wait_for(socket.send_bytes(data), IO_TIMEOUT)

            async def to_game():
                async for message in socket:
                    if message.type != WSMsgType.BINARY:
                        await socket.close(code=1003, message=b"Binary messages required")
                        return
                    writer.write(message.data)
                    await asyncio.wait_for(writer.drain(), IO_TIMEOUT)

            tasks = [asyncio.create_task(to_browser()), asyncio.create_task(to_game())]
            try:
                done, _ = await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
                for task in done:
                    task.result()
            except (OSError, TimeoutError):
                await socket.close(code=1011, message=b"Local game connection interrupted")
            finally:
                for task in tasks:
                    task.cancel()
                await asyncio.gather(*tasks, return_exceptions=True)
            return socket
        finally:
            if writer:
                writer.close()
                try:
                    await asyncio.wait_for(writer.wait_closed(), 2)
                except (OSError, TimeoutError):
                    writer.transport.abort()
            active -= 1
            active_by_ip[ip] -= 1
            if not active_by_ip[ip]:
                del active_by_ip[ip]

    app.on_response_prepare.append(set_headers)
    app.router.add_get("/play/socket/{service:login|game}", relay)
    app.router.add_get("/play/", serve)
    app.router.add_get("/play/builds/{build}/{name}", serve)
    app.router.add_get("/play/{name}", serve)
    return app


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", type=Path, required=True)
    parser.add_argument("--port", type=int, default=18743)
    parser.add_argument("--login-port", type=int, default=7174)
    parser.add_argument("--game-port", type=int, default=7175)
    parser.add_argument("--bind", default="127.0.0.1")
    parser.add_argument("--origin")
    parser.add_argument("--edge-key-file", type=Path)
    parser.add_argument("--tls-certificate", type=Path)
    parser.add_argument("--tls-key", type=Path)
    parser.add_argument("--proxy-header", action="store_true")
    parser.add_argument("--max-connections", type=int, default=MAX_CONNECTIONS)
    args = parser.parse_args()
    ports = {args.port, args.login_port, args.game_port}
    if len(ports) != 3 or any(not 1024 <= value <= 65535 for value in ports):
        parser.error("Use three distinct loopback ports between 1024 and 65535.")
    if not 1 <= args.max_connections <= 1024:
        parser.error("Use a connection limit between 1 and 1024.")
    edge_key = None
    tls = None
    if any((args.origin, args.edge_key_file, args.tls_certificate, args.tls_key)) or args.bind != "127.0.0.1":
        if not all((args.origin, args.edge_key_file, args.tls_certificate, args.tls_key, args.proxy_header)):
            parser.error("Hosted mode requires an HTTPS origin, edge key, TLS certificate/key and PROXY headers.")
        url = urlsplit(args.origin)
        if (url.scheme != "https" or not url.netloc or url.path or url.query or url.fragment or
                url.username or url.password or not args.origin.isascii() or
                any(char.isspace() for char in args.origin)):
            parser.error("Provide an HTTPS origin without a path or credentials.")
        edge_key = args.edge_key_file.read_bytes().strip()
        if len(edge_key) < 32 or not edge_key.isalnum():
            parser.error("Use an alphanumeric edge key of at least 32 characters.")
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(args.tls_certificate, args.tls_key)
    app = create_app(args.build.resolve(), args.port, args.login_port, args.game_port,
                     public_origin=args.origin, edge_key=edge_key, proxy_header=args.proxy_header,
                     max_connections=args.max_connections)
    web.run_app(app, host=args.bind, port=args.port, access_log=None, ssl_context=tls)
