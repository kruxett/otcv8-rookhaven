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
LOADING_ART = Path(__file__).with_name("browser-loading-background.jpg")
LOADING_PORTRAIT_ART = Path(__file__).with_name("browser-loading-portrait.jpg")
MOBILE_ICONS = {"attack.png", "chat.png", "use.png", "keypad.png", "keypad_pointer.png"}
MOBILE_ART = Path(__file__).with_name("mobile-ui")
if not MOBILE_ART.is_dir():
    MOBILE_ART = Path(__file__).resolve().parents[1] / "data/images/game/mobile"
REPORT_REPLY_ART = Path(__file__).with_name("mobile-ui") / "report-reply.png"
if not REPORT_REPLY_ART.is_file():
    REPORT_REPLY_ART = MOBILE_ART.parent / "reports/reply.png"

INDEX = """<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Rookhaven</title><link rel="stylesheet" href="play.css">
<link rel="manifest" href="play.webmanifest"></head>
<body>
<canvas id="canvas" tabindex="0" aria-label="Rookhaven game"></canvas>
<form id="mobile-login" aria-label="Game sign-in fields" hidden>
  <input aria-label="Account name" name="username" autocomplete="username" autocapitalize="none" spellcheck="false" maxlength="256" enterkeyhint="next">
  <input aria-label="Password" name="password" type="password" autocomplete="current-password" maxlength="256" enterkeyhint="done">
  <input aria-label="Authenticator code" name="otp" autocomplete="one-time-code" inputmode="numeric" maxlength="6" enterkeyhint="done">
</form>
<div id="mobile-creation" hidden>
  <form id="mobile-account" hidden role="dialog" aria-modal="true" aria-labelledby="mobile-account-title" aria-describedby="mobile-account-status">
    <h2 id="mobile-account-title" tabindex="-1">Create account</h2>
    <label>Account name<input name="account" required autocomplete="username" autocapitalize="none" spellcheck="false" minlength="4" maxlength="20" enterkeyhint="next"></label>
    <label>Email<input name="email" type="email" required autocomplete="email" autocapitalize="none" spellcheck="false" maxlength="254" enterkeyhint="next"></label>
    <label>Password<input name="password" type="password" required autocomplete="new-password" minlength="10" maxlength="40" enterkeyhint="next"></label>
    <label>Confirm password<input name="confirm" type="password" required autocomplete="new-password" minlength="10" maxlength="40" enterkeyhint="done"></label>
    <p id="mobile-account-status" role="status" aria-live="polite"></p>
    <div><button type="button">Cancel</button><button type="submit" disabled>Create</button></div>
  </form>
  <form id="mobile-character" hidden role="dialog" aria-modal="true" aria-labelledby="mobile-character-title" aria-describedby="mobile-character-status">
    <h2 id="mobile-character-title" tabindex="-1">Create character</h2>
    <label>Character name<input name="name" required minlength="3" maxlength="29" autocomplete="off" autocapitalize="words" spellcheck="false" enterkeyhint="done"></label>
    <label><span id="mobile-character-sex">Sex</span><select name="sex" aria-labelledby="mobile-character-sex"><option value="1">Male</option><option value="0">Female</option></select></label>
    <p id="mobile-character-status" role="status" aria-live="polite"></p>
    <div><button type="button">Cancel</button><button type="submit" disabled>Create</button></div>
  </form>
</div>
<div id="touch-game" hidden>
  <div id="rotate-to-play" role="status">
    <div><h2>Rotate to play</h2><p>Turn your phone sideways.</p></div>
  </div>
  <div id="touch-vitals" aria-label="Character vitals">
    <span id="touch-health">HP</span><span id="touch-mana">MP</span>
    <button id="touch-report-reply" type="button" title="Open the report with a new reply from the support team" hidden><img src="mobile-ui/report-reply.png" alt="">Read support reply</button>
  </div>
  <div id="touch-controls">
    <nav id="touch-actions" aria-label="Game controls">
      <div class="touch-menu">
        <button type="button" data-control="bag" aria-pressed="false">Bag</button>
        <button type="button" data-control="gear" aria-pressed="false">Gear</button>
        <button type="button" data-control="keypad" aria-pressed="false">Move</button>
        <button type="button" data-control="chat" aria-label="Chat"><img src="mobile-ui/chat.png" alt=""></button>
        <button type="button" id="touch-fullscreen" aria-label="Full screen" title="Full screen" hidden>&#x26F6;</button>
      </div>
      <div class="touch-abilities" aria-label="Abilities">
        <button type="button" data-control="ability" data-slot="1" aria-label="Ability 1"></button>
        <button type="button" data-control="ability" data-slot="2" aria-label="Ability 2"></button>
        <button type="button" data-control="ability" data-slot="3" aria-label="Ability 3"></button>
        <button type="button" data-control="ability" data-slot="4" aria-label="Ability 4"></button>
      </div>
      <div class="touch-thumb">
        <button type="button" data-control="ability-edit" aria-pressed="false">Edit</button>
        <button type="button" data-control="loot" hidden disabled>Loot</button>
        <button type="button" data-control="use" aria-label="Use" aria-pressed="false"><img src="mobile-ui/use.png" alt=""></button>
        <button type="button" data-control="stop-attack" aria-label="Stop attack" hidden>Stop</button>
        <button type="button" data-control="attack" aria-label="Attack" aria-pressed="false" title="Tap to attack. Hold to select a target."><img src="mobile-ui/attack.png" alt=""></button>
      </div>
    </nav>
    <div id="touch-keypad" role="group" aria-label="Movement pad" hidden>
      <img src="mobile-ui/keypad_pointer.png" alt="" draggable="false">
    </div>
    <div id="touch-fullscreen-help" role="status" hidden></div>
    <div id="touch-ability-modal" hidden>
      <form aria-label="Ability entry">
        <label for="touch-ability-input">Spell words</label>
        <input id="touch-ability-input" maxlength="255" spellcheck="false" autocomplete="off" enterkeyhint="done">
        <div><button type="button" id="touch-ability-cancel">Cancel</button><button type="submit">Done</button></div>
      </form>
    </div>
    <form id="touch-chat" hidden>
      <input id="touch-message" aria-label="Chat message" placeholder="Chat message" maxlength="255" enterkeyhint="send">
      <button type="submit">Send</button>
      <button type="button" id="touch-close-chat" aria-label="Close chat">Close</button>
    </form>
  </div>
</div>
<section id="loading" aria-label="Game startup">
  <div class="loading-panel">
    <h1>Entering Rookhaven</h1>
    <div class="loading-detail">
      <p id="status" role="status">Preparing the client…</p>
      <span id="percentage" aria-hidden="true"></span>
    </div>
    <progress id="progress" max="100" aria-label="Game download progress"></progress>
    <button id="retry" type="button" hidden>Retry</button>
  </div>
</section>
<script src="play.js"></script></body>
</html>
"""

STYLE = """body { margin: 0; overflow: hidden; background: #101217; color: #eee4cf; font: 16px Verdana, sans-serif; }
canvas { display: block; position: fixed; inset: 0; width: 100%; height: 100%; outline-offset: -2px; }
canvas:focus-visible { outline: 2px solid #9a8b61; }
#mobile-login { position: fixed; inset: 0; z-index: 2; pointer-events: none; }
.touch-browser canvas, .touch-browser #mobile-login {
    inset: env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left);
    width: calc(100% - env(safe-area-inset-left) - env(safe-area-inset-right));
    height: calc(100% - env(safe-area-inset-top) - env(safe-area-inset-bottom));
}
.touch-browser canvas { touch-action: none; }
#mobile-login input { position: absolute; box-sizing: border-box; pointer-events: auto;
    background: #272727; color: #eee; border: 1px solid #626262; border-radius: 0;
    padding: 0 5px; font: 16px Verdana, sans-serif; }
#mobile-login input:focus { outline: 1px solid #ba9d65; }
#mobile-creation { position: fixed; inset: 0; z-index: 3; box-sizing: border-box; overflow: auto;
    overscroll-behavior: contain; background: #10110edb; padding: 8px max(8px, env(safe-area-inset-right))
    max(8px, env(safe-area-inset-bottom)) max(8px, env(safe-area-inset-left)); }
#mobile-creation form { max-width: 22rem; margin: 0 auto; padding: 14px; background: #252420;
    border: 1px solid #78694c; box-shadow: inset 0 0 0 2px #151410; }
#mobile-creation h2 { margin: 0 0 12px; font: bold 22px Georgia, serif; }
#mobile-creation label { display: grid; gap: 4px; font-size: 13px; margin-bottom: 10px; }
#mobile-creation :is(input, select) { box-sizing: border-box; width: 100%; min-height: 38px; padding: 5px 8px;
    color: #eee; background: #141412; border: 1px solid #78694c; border-radius: 0; font: inherit; font-size: 16px; }
#mobile-creation :focus-visible { outline: 2px solid #ba9d65; outline-offset: 1px; }
#mobile-creation [role="status"] { min-height: 1.3em; font-size: 13px; margin: 0 0 10px; }
#mobile-creation .is-error { color: #ffb6aa; }
#mobile-creation form > div { display: flex; justify-content: flex-end; gap: 8px; }
#mobile-creation button { min-height: 40px; padding: 0 14px; color: inherit; background: #3a3225;
    border: 1px solid #78694c; font: inherit; }
#mobile-creation button:disabled { opacity: .55; }
#touch-vitals { position: fixed; left: env(safe-area-inset-left); right: auto; width: min(52%, 24rem); color: #f0dfb8;
    background: linear-gradient(#2c2b28, #181816); border-color: #74613f; }
#touch-vitals { top: env(safe-area-inset-top); height: 28px; box-sizing: border-box; display: flex;
    gap: 5px; align-items: center; padding: 3px 6px; border-bottom: 1px solid #74613f;
    text-align: center; font: bold 12px Verdana, sans-serif; pointer-events: none; }
#touch-vitals span { flex: 1; padding: 1px 3px; border: 1px solid #655844;
    background: linear-gradient(90deg, var(--bar-color) var(--fill, 0%), #171716 var(--fill, 0%)); }
#touch-report-reply { height: 26px; border: 1px solid #89754e; color: #ffda92; background: #312d25;
    pointer-events: auto; font: bold 11px Verdana, sans-serif; touch-action: manipulation; }
#touch-report-reply img { width: 16px; height: 11px; vertical-align: middle; margin-right: 4px; image-rendering: pixelated; }
@media (max-width: 740px) {
    #touch-vitals:has(#touch-report-reply:not([hidden])) { width: calc(100% - 262px - env(safe-area-inset-right) - env(safe-area-inset-left));
        padding: 2px; gap: 2px; }
    #touch-vitals:has(#touch-report-reply:not([hidden])) span { font-size: 10px; white-space: nowrap; padding: 1px 2px; }
}
#touch-health { --bar-color: #783531; }
#touch-mana { --bar-color: #374c7c; }
#touch-controls { position: fixed; inset: 0; color: #f0dfb8; pointer-events: none; }
#touch-actions { position: absolute; inset: 0; }
#touch-game.has-dialog #touch-actions, #touch-game.has-dialog #touch-vitals,
#touch-game.has-dialog #touch-chat, #touch-game.has-dialog #touch-fullscreen-help { display: none; }
#touch-actions.has-ability-editor { visibility: hidden; }
.touch-menu, .touch-thumb { position: absolute; display: flex; gap: 5px;
    right: max(6px, env(safe-area-inset-right)); pointer-events: none; }
.touch-menu { top: max(2px, env(safe-area-inset-top)); }
.touch-thumb { bottom: max(5px, env(safe-area-inset-bottom)); }
.touch-abilities { position: absolute; right: calc(6px + env(safe-area-inset-right));
    bottom: calc(53px + env(safe-area-inset-bottom)); display: flex; gap: 4px; pointer-events: none; }
#touch-controls .touch-abilities button { width: 46px; height: 48px; padding: 0;
    border: 1px solid transparent; background: transparent; }
#touch-controls .touch-abilities button:active, #touch-controls .touch-abilities.is-editing button {
    border-color: #e4c487; background: #d3a85e26; }
#touch-controls .touch-abilities[hidden], #touch-ability-modal[hidden] { display: none; }
#touch-ability-modal { position: absolute; inset: 0; z-index: 3; background: #101217b0;
    display: grid; place-items: center; pointer-events: auto; }
#touch-ability-modal form { display: grid; gap: 8px; width: min(320px, 85vw); padding: 11px;
    background: #252523; border: 1px solid #89754e; }
#touch-ability-modal input { min-height: 36px; box-sizing: border-box; padding: 4px 8px;
    background: #272727; border: 1px solid #89754e; color: inherit; font: 16px Verdana, sans-serif; }
#touch-ability-modal form div { display: flex; justify-content: end; gap: 5px; }

#touch-chat { position: absolute; bottom: max(4px, env(safe-area-inset-bottom));
    left: max(6px, env(safe-area-inset-left)); right: max(6px, env(safe-area-inset-right));
    display: flex; gap: 4px; max-width: 720px; margin: auto; pointer-events: auto; }
#touch-actions[hidden], #touch-chat[hidden] { display: none; }
#touch-controls button, #touch-message { min-height: 44px; box-sizing: border-box; color: inherit;
    background: linear-gradient(#37342f, #25231f); border: 1px solid #89754e; border-radius: 0; }
#touch-controls button { min-width: 44px; padding: 0 7px; font: bold 12px Verdana, sans-serif;
    touch-action: manipulation; pointer-events: auto; }
#touch-controls .touch-menu button { min-height: 28px; }
.touch-menu img { width: 24px; height: 24px; }
.touch-thumb img { width: 40px; height: 40px; }
.touch-menu img, .touch-thumb img { display: block; image-rendering: pixelated; }
#touch-controls button[hidden], #touch-keypad[hidden], #touch-fullscreen-help[hidden] { display: none; }
#touch-fullscreen { font-size: 19px !important; }
#touch-keypad {
    position: absolute; left: max(8px, env(safe-area-inset-left)); bottom: max(8px, env(safe-area-inset-bottom));
    width: clamp(110px, 42vh, 150px); aspect-ratio: 1; pointer-events: auto;
    background: url("mobile-ui/keypad.png") center / contain no-repeat;
    image-rendering: pixelated; touch-action: none; user-select: none;
}
#touch-keypad img { position: absolute; width: 32%; left: 50%; top: 50%;
    transform: translate(-50%, -50%); pointer-events: none; }
#touch-fullscreen-help { position: absolute; right: max(6px, env(safe-area-inset-right));
    top: 36px; max-width: min(320px, 85vw); padding: 8px; border: 1px solid #89754e;
    background: #23211e; color: #f0dfb8; font: 12px Verdana, sans-serif; }
#touch-chat button { flex: 0 0 auto; padding: 0 8px; }
#touch-controls button[aria-pressed="true"] { color: #fff1c8; border-color: #e4c487; background: #55452d; }
#touch-controls button[data-control="attack"] {
    -webkit-touch-callout: none; -webkit-user-select: none; user-select: none;
}
#touch-controls button[data-control="attack"] img { pointer-events: none; }
#touch-controls button[data-attacking="true"] { border-color: #cb6851; background: #593227; }
#touch-controls button:disabled { color: #9e9583; border-color: #51493a; }
#touch-controls :focus-visible { outline: 2px solid #e4c487; outline-offset: -3px; }
#touch-message { flex: 1; width: 0; font: 16px Verdana, sans-serif; padding: 0 8px; }
#rotate-to-play { display: none; position: fixed; inset: 0; z-index: 1; place-items: center;
    padding: 1.25rem; background: #101217de; text-align: center; touch-action: none; }
#rotate-to-play div { padding: 1.15rem 1.5rem; border: 1px solid #74613f;
    background: linear-gradient(#252523, #171714); box-shadow: inset 0 0 0 3px #111211; }
#rotate-to-play h2 { margin: 0 0 0.6rem; color: #f0dfb8; font: bold 1.25rem Georgia, serif; }
#rotate-to-play p { margin: 0; font-size: 0.875rem; }
@media (orientation: portrait) {
    #touch-vitals, #touch-controls { visibility: hidden; }
    #rotate-to-play { display: grid; }
}
#loading { position: fixed; z-index: 1; inset: 0; display: grid; align-items: end; justify-items: center;
    box-sizing: border-box; padding: 1rem 1rem clamp(2rem, 11vh, 7rem);
    background: linear-gradient(180deg, #1012170a 40%, #101217e6 100%),
        #101217 url("loading-background.jpg") center 35% / cover no-repeat; }
#loading:has(#status[hidden]) { display: none; }
.loading-panel { box-sizing: border-box; width: min(100%, 32rem); padding: 1.15rem 1.35rem 1.25rem;
    background: linear-gradient(#252523fa, #171714fa); border: 1px solid #74613f;
    box-shadow: inset 0 0 0 3px #111211, 0 8px 28px #000b; }
.loading-panel h1 { margin: 0 0 0.75rem; color: #f0dfb8; font: bold 1.35rem Georgia, serif; }
.loading-detail { display: flex; justify-content: space-between; gap: 1rem; align-items: baseline;
    color: #d7cebb; font-size: 0.875rem; }
#status { margin: 0; }
#percentage { font-variant-numeric: tabular-nums; color: #e4c487; }
#progress { display: block; box-sizing: border-box; width: 100%; height: 0.65rem; margin-top: 0.65rem;
    appearance: none; background: #10110f; border: 1px solid #72644a; accent-color: #b78a45; }
#progress[hidden] { display: none; }
#progress::-webkit-progress-bar { background: #10110f; }
#progress::-webkit-progress-value { background: linear-gradient(90deg, #8b5a30, #dfb46a); }
#progress::-moz-progress-bar { background: #c79751; }
#progress:not([value]) { background: linear-gradient(90deg, #10110f, #685537, #10110f); }
#retry { margin-top: 0.9rem; padding: 0.4rem 1rem; color: #f0dfb8; background: #35322c;
    border: 1px solid #9a8b61; font: inherit; cursor: pointer; }
#retry:focus-visible { outline: 2px solid #e4c487; outline-offset: 3px; }
@media (max-aspect-ratio: 20/33) {
    #loading { background-image: linear-gradient(180deg, #1012170a 40%, #101217e6 100%),
        url("loading-portrait.jpg"); background-position: center; }
}
"""

LAUNCHER = r"""'use strict';
const assets = new URL('./builds/@BUILD_ID@/', document.currentScript.src);
const canvas = document.getElementById('canvas');
const status = document.getElementById('status');
const retry = document.getElementById('retry');
const progress = document.getElementById('progress');
const percentage = document.getElementById('percentage');
const mobileLogin = document.getElementById('mobile-login');
const loginFields = Array.from(mobileLogin.querySelectorAll('input'));
const mobileCreation = document.getElementById('mobile-creation');
const creationForms = Array.from(mobileCreation.querySelectorAll('form'));
let activeCreationForm = null;
const mobilePlatform = navigator.userAgentData?.mobile === true ||
    /Android|iPhone|iPad|iPod/i.test(navigator.userAgent) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
const touchLogin = mobilePlatform && matchMedia('(pointer: coarse)').matches;
window.rookhavenIsMobileBrowser = touchLogin;
if (touchLogin) document.body.classList.add('touch-browser');
const touchGame = document.getElementById('touch-game');
const touchActions = document.getElementById('touch-actions');
const touchChat = document.getElementById('touch-chat');
const touchMessage = document.getElementById('touch-message');
const touchButtons = Array.from(touchActions.querySelectorAll('[data-control]'));
const attackButton = touchActions.querySelector('[data-control="attack"]');
const stopAttackButton = touchActions.querySelector('[data-control="stop-attack"]');
function setAttackLock(active) {
    attackButton.dataset.attacking = String(active);
    stopAttackButton.hidden = !active;
}
const keypad = document.getElementById('touch-keypad');
const keypadPointer = keypad.querySelector('img');
const fullscreen = document.getElementById('touch-fullscreen');
const fullscreenHelp = document.getElementById('touch-fullscreen-help');
const portrait = matchMedia('(orientation: portrait)');
const applePhone = /iPhone|iPod/i.test(navigator.userAgent);
let keypadEnabled = true;
try { keypadEnabled = localStorage.getItem('rookhaven-touch-keypad') !== 'off'; } catch {}
let keypadPointerId = null;
let gameVisible = false;
let gameDialogVisible = false;
let touchAction = '';
let editingAbilities = false;
let abilityEditorVisible = false;
const abilities = touchActions.querySelector('.touch-abilities');
const abilityEdit = touchActions.querySelector('[data-control="ability-edit"]');
const abilityModal = document.getElementById('touch-ability-modal');
const abilityInput = document.getElementById('touch-ability-input');
function showAbilityInput(payload) {
    abilityModal.hidden = !payload;
    abilityInput.value = '';
    abilityModal.style.bottom = '';
    if (payload) {
        const {label, value} = JSON.parse(payload);
        abilityModal.querySelector('label').textContent = label;
        abilityInput.value = value;
    }
    queueMicrotask(updateKeypadVisibility);
}
abilityModal.querySelector('form').addEventListener('submit', event => {
    event.preventDefault();
    gameControl('ability-input', abilityInput.value);
});
document.getElementById('touch-ability-cancel').addEventListener('click', () => gameControl('ability-input-cancel'));
function setAbilityEdit(enabled) {
    editingAbilities = enabled;
    abilityEdit.setAttribute('aria-pressed', String(enabled));
    abilities.classList.toggle('is-editing', enabled);
}
let mapTouch;
let helpTimer;
let loginVisible = false;
let started = false;
let failed = false;

function updateMobileLogin() {
    mobileLogin.hidden = !(touchLogin && started && !failed && loginVisible);
    if (mobileLogin.hidden) {
        for (const field of loginFields) field.value = '';
    }
}
window.rookhavenSetLoginVisible = visible => {
    loginVisible = visible;
    updateMobileLogin();
};
window.rookhavenSetLoginField = (index, x, y, width, height, value) => {
    if (!touchLogin) return;
    const field = loginFields[index - 1];
    field.style.left = x * 100 + '%';
    field.style.top = y * 100 + '%';
    field.style.width = width * 100 + '%';
    field.style.height = height * 100 + '%';
    if (document.activeElement !== field && field.value !== value) field.value = value;
};
for (const [index, field] of loginFields.entries()) {
    field.addEventListener('input', () => {
        Module.ccall('rookhavenLoginInput', null, ['number', 'string'], [index + 1, field.value]);
    });
    field.addEventListener('keydown', event => {
        if (event.key !== 'Enter' || event.isComposing) return;
        event.preventDefault();
        if (index === 0) loginFields[1].focus();
        else field.blur();
    });
}
mobileLogin.addEventListener('submit', event => event.preventDefault());

window.rookhavenSetAccountCreation = (kind, busy, allowed, message, error) => {
    if (!touchLogin) return;
    const form = creationForms[kind - 1] ?? null;
    const changed = form !== activeCreationForm;
    if (changed && activeCreationForm) {
        activeCreationForm.hidden = true;
        activeCreationForm.reset();
    }
    activeCreationForm = form;
    mobileCreation.hidden = !form;
    canvas.inert = Boolean(form);
    if (!form) {
        if (changed) canvas.focus({preventScroll:true});
        return;
    }
    const status = form.querySelector('[role=status]');
    status.textContent = message;
    status.classList.toggle('is-error', error);
    for (const control of form.elements) control.disabled = busy;
    form.querySelector('[type=submit]').disabled = busy || !allowed;
    form.hidden = false;
    if (changed) {
        positionTouchForms();
        mobileCreation.scrollTop = 0;
        form.querySelector('h2').focus({preventScroll:true});
    }
};
function creationAction(form, action, data = '') {
    if (started && !failed && form === activeCreationForm) {
        Module.ccall('rookhavenAccountCreation', null, ['string', 'string'], [action, data]);
    }
}
for (const form of creationForms) {
    const submit = form.querySelector('[type=submit]');
    const cancel = form.querySelector('[type=button]');
    const fields = Array.from(form.querySelectorAll('input'));
    form.addEventListener('submit', event => {
        event.preventDefault();
        if (!submit.disabled) creationAction(form, 'submit', JSON.stringify(Object.fromEntries(new FormData(form))));
    });
    cancel.addEventListener('click', () => creationAction(form, 'cancel'));
    form.addEventListener('keydown', event => {
        if (event.isComposing) return;
        if (event.key === 'Escape' && !cancel.disabled) {
            event.preventDefault();
            creationAction(form, 'cancel');
        }
        const index = fields.indexOf(event.target);
        if (event.key === 'Enter' && index >= 0 && fields[index + 1]) {
            event.preventDefault();
            fields[index + 1].focus();
        }
    });
}

function gameControl(command, text = '') {
    Module.ccall('rookhavenGameControl', null, ['string', 'string'], [command, text]);
}
function setTouchChat(open) {
    touchActions.hidden = open;
    touchChat.hidden = !open;
    updateKeypadVisibility();
    if (open) touchMessage.focus();
    else {
        touchMessage.value = '';
        touchChat.style.bottom = '';
    }
}
window.rookhavenSetGameControls = (visible, drawer, action) => {
    if (drawer === 'report-update') {
        document.getElementById('touch-report-reply').hidden = !visible || action !== 'reply';
        return;
    }
    if (drawer === 'dialog') {
        gameDialogVisible = action === 'open';
        touchGame.classList.toggle('has-dialog', gameDialogVisible);
        updateKeypadVisibility();
        return;
    }
    if (drawer === 'attack-state') {
        setAttackLock(visible && action === 'locked');
        return;
    }
    if (drawer === 'ability-editor') {
        abilityEditorVisible = !!action;
        touchActions.classList.toggle('has-ability-editor', abilityEditorVisible);
        queueMicrotask(updateKeypadVisibility);
        return;
    }
    if (drawer === 'ability-input') {
        showAbilityInput(action);
        return;
    }
    if (!visible) {
        setAttackLock(false);
        showAbilityInput('');
        abilityEditorVisible = false;
        touchActions.classList.remove('has-ability-editor');
    }
    touchGame.hidden = !visible;
    touchAction = action;
    abilities.hidden = !!drawer;
    abilityEdit.hidden = !!drawer;
    if (!visible || drawer) setAbilityEdit(false);
    if (gameVisible !== visible) {
        gameVisible = visible;
        updateKeypadVisibility();
    }
    if (!visible) setTouchChat(false);
    for (const button of touchButtons) {
        const command = button.dataset.control;
        if (button.hasAttribute('aria-pressed')) {
            if (command === 'ability-edit') continue;
            if (command === 'keypad') {
                button.setAttribute('aria-pressed', String(keypadEnabled));
                continue;
            }
            button.setAttribute('aria-pressed', String([drawer, action].includes(command) ||
                                                       (drawer === 'loot' && command === 'bag')));
        }
        if (command === 'loot') {
            button.disabled = drawer !== 'loot';
            button.hidden = button.disabled;
        }
    }
};
window.rookhavenSetVitals = (health, maxHealth, mana, maxMana) => {
    for (const [id, label, value, max] of [
        ['touch-health', 'HP', health, maxHealth], ['touch-mana', 'MP', mana, maxMana]
    ]) {
        const bar = document.getElementById(id);
        bar.textContent = label + ' ' + value + '/' + max;
        const fill = max > 0 ? Math.max(0, Math.min(100, 100 * value / max)) : 0;
        bar.style.setProperty('--fill', fill + '%');
    }
};
function stopKeypad() {
    if (keypadPointerId === null) return;
    const id = keypadPointerId;
    keypadPointerId = null;
    keypadPointer.style.left = keypadPointer.style.top = '50%';
    if (keypad.hasPointerCapture(id)) keypad.releasePointerCapture(id);
    gameControl('keypad-stop');
}

function updateKeypadVisibility() {
    const visible = gameVisible && !gameDialogVisible && keypadEnabled && !abilityEditorVisible && touchChat.hidden && abilityModal.hidden && !portrait.matches;
    if (!visible) stopKeypad();
    if (keypad.hidden === !visible) return;
    keypad.hidden = !visible;
}

function pointIn(element, event) {
    const box = element.getBoundingClientRect();
    const axis = (value, start, size) => Math.round(1000 * Math.min(1, Math.max(0, (value - start) / size)));
    return [axis(event.clientX, box.x, box.width), axis(event.clientY, box.y, box.height)];
}

function moveKeypad(event, command) {
    const [x, y] = pointIn(keypad, event);
    const dx = x - 500, dy = y - 500;
    const scale = Math.min(1, 320 / Math.max(1, Math.hypot(dx, dy)));
    keypadPointer.style.left = (500 + dx * scale) / 10 + '%';
    keypadPointer.style.top = (500 + dy * scale) / 10 + '%';
    gameControl(command, x + ',' + y);
}

keypad.addEventListener('pointerdown', event => {
    if (keypadPointerId !== null || event.button !== 0) return;
    event.preventDefault();
    keypadPointerId = event.pointerId;
    keypad.setPointerCapture(event.pointerId);
    moveKeypad(event, 'keypad-press');
});
keypad.addEventListener('pointermove', event => {
    if (event.pointerId === keypadPointerId) moveKeypad(event, 'keypad-move');
});
for (const type of ['pointerup', 'pointercancel', 'lostpointercapture']) {
    keypad.addEventListener(type, event => {
        if (event.pointerId === keypadPointerId) stopKeypad();
    });
}

canvas.addEventListener('pointerdown', event => {
    if (event.pointerType === 'touch' && keypadPointerId !== null &&
        (touchAction === 'use' || touchAction === 'attack')) {
        mapTouch = {id:event.pointerId, x:event.clientX, y:event.clientY};
        event.preventDefault();
    }
});
canvas.addEventListener('pointerup', event => {
    if (mapTouch?.id !== event.pointerId) return;
    if (Math.hypot(event.clientX - mapTouch.x, event.clientY - mapTouch.y) < 14) {
        gameControl('keypad-map-action', pointIn(canvas, event).join(','));
    }
    mapTouch = undefined;
    event.preventDefault();
});
canvas.addEventListener('pointercancel', () => { mapTouch = undefined; });
for (const type of ['touchstart', 'touchmove', 'touchend']) {
    canvas.addEventListener(type, event => {
        if (mapTouch || (keypadPointerId !== null && ['use', 'attack'].includes(touchAction))) {
            event.stopImmediatePropagation();
            event.preventDefault();
        }
    }, {capture:true, passive:false});
}

portrait.addEventListener('change', updateKeypadVisibility);
window.addEventListener('blur', stopKeypad);
window.addEventListener('pagehide', stopKeypad);
document.addEventListener('visibilitychange', () => { if (document.hidden) stopKeypad(); });

const canFullscreen = document.fullscreenEnabled && !!document.documentElement.requestFullscreen;
const standalone = matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
const installHelp = 'In Safari, open Share, choose Add to Home Screen, then enable Open as Web App.';
fullscreen.hidden = !touchLogin || standalone || (!canFullscreen && !applePhone);
function showFullscreenHelp(message) {
    clearTimeout(helpTimer);
    fullscreenHelp.textContent = message;
    fullscreenHelp.hidden = false;
    helpTimer = setTimeout(() => { fullscreenHelp.hidden = true; }, 6500);
}
fullscreen.addEventListener('click', async () => {
    stopKeypad();
    if (!canFullscreen) {
        showFullscreenHelp(installHelp);
        return;
    }
    try {
        if (document.fullscreenElement) {
            await document.exitFullscreen();
        } else {
            await document.documentElement.requestFullscreen();
            try { await screen.orientation?.lock?.('landscape'); } catch {}
        }
    } catch {
        showFullscreenHelp(applePhone ? installHelp : 'Full screen is unavailable in this browser window.');
    }
});
document.addEventListener('fullscreenchange', () => {
    stopKeypad();
    fullscreen.setAttribute('aria-label', document.fullscreenElement ? 'Exit full screen' : 'Full screen');
    fullscreen.title = fullscreen.getAttribute('aria-label');
    window.dispatchEvent(new Event('resize'));
});

document.getElementById('touch-report-reply').addEventListener('click', () => gameControl('report-reply'));

function activateTouchAction(button) {
    const command = button.dataset.control;
    if (command === 'chat') {
        setAbilityEdit(false);
        setTouchChat(true);
    }
    if (command === 'ability-edit') {
        stopKeypad();
        setAbilityEdit(!editingAbilities);
        return;
    }
    if (command === 'ability') {
        gameControl(editingAbilities ? 'edit-ability' : 'ability', button.dataset.slot);
        setAbilityEdit(false);
        return;
    }
    if (command === 'keypad') {
        keypadEnabled = !keypadEnabled;
        try { localStorage.setItem('rookhaven-touch-keypad', keypadEnabled ? 'on' : 'off'); } catch {}
        button.setAttribute('aria-pressed', String(keypadEnabled));
        updateKeypadVisibility();
        return;
    }
    gameControl(command);
}
let attackPress = null;
let suppressAttackClick = 0;
function clearAttackPress() {
    if (attackPress) clearTimeout(attackPress.timer);
    attackPress = null;
}
attackButton.addEventListener('pointerdown', event => {
    if (event.pointerType !== 'touch' || attackPress) return;
    event.preventDefault();
    attackButton.setPointerCapture(event.pointerId);
    attackPress = {id:event.pointerId, x:event.clientX, y:event.clientY, used:false};
    const press = attackPress;
    press.timer = setTimeout(() => {
        if (attackPress !== press || !gameVisible || portrait.matches) return;
        press.used = true;
        gameControl('manual-attack');
    }, 500);
});
attackButton.addEventListener('pointermove', event => {
    if (attackPress?.id !== event.pointerId) return;
    if (Math.hypot(event.clientX-attackPress.x, event.clientY-attackPress.y) > 14) {
        clearTimeout(attackPress.timer);
        attackPress.used = true;
    }
});
attackButton.addEventListener('pointerup', event => {
    if (attackPress?.id !== event.pointerId) return;
    event.preventDefault();
    const tap = !attackPress.used && document.elementFromPoint(event.clientX,event.clientY)?.closest('button') === attackButton;
    clearAttackPress();
    suppressAttackClick = performance.now() + 700;
    if (tap) gameControl('attack');
});
for (const event of ['pointercancel','lostpointercapture']) attackButton.addEventListener(event, clearAttackPress);
attackButton.addEventListener('contextmenu', event => event.preventDefault());
document.addEventListener('visibilitychange', () => { if (document.hidden) clearAttackPress(); });
window.addEventListener('blur', clearAttackPress);
portrait.addEventListener('change', clearAttackPress);
attackButton.addEventListener('click', event => {
    if (event.pointerType !== 'touch' && (event.detail === 0 || performance.now() > suppressAttackClick)) {
        gameControl('attack');
    }
});
for (const button of touchButtons) {
    if (button === attackButton) continue;
    let secondPointer = null;
    button.addEventListener('pointerdown', event => {
        if (event.pointerType === 'touch' && keypadPointerId !== null &&
            ['stop-attack', 'use', 'loot', 'ability'].includes(button.dataset.control)) {
            secondPointer = event.pointerId;
            button.setPointerCapture(event.pointerId);
            event.preventDefault();
        }
    });
    button.addEventListener('pointerup', event => {
        if (event.pointerId !== secondPointer) return;
        event.preventDefault();
        if (document.elementFromPoint(event.clientX, event.clientY)?.closest('button') === button) {
            activateTouchAction(button);
        }
    });
    button.addEventListener('pointercancel', () => { secondPointer = null; });
    button.addEventListener('click', event => {
        if (secondPointer !== null && event.pointerId === secondPointer) {
            secondPointer = null;
            return;
        }
        secondPointer = null;
        activateTouchAction(button);
    });
}
document.getElementById('touch-close-chat').addEventListener('click', () => {
    setTouchChat(false);
    gameControl('close-chat');
});
touchChat.addEventListener('submit', event => {
    event.preventDefault();
    const text = touchMessage.value.trim();
    if (text) gameControl('say', text);
    touchMessage.value = '';
});
function positionTouchForms() {
    const viewport = window.visualViewport;
    if (!viewport) return;
    const inset = Math.max(0, innerHeight - viewport.height - viewport.offsetTop);
    if (!touchChat.hidden) touchChat.style.bottom = Math.max(4, inset) + 'px';
    if (!abilityModal.hidden) abilityModal.style.bottom = inset + 'px';
    if (activeCreationForm) {
        mobileCreation.style.top = viewport.offsetTop + 'px';
        mobileCreation.style.bottom = inset + 'px';
        const field = document.activeElement;
        if (field?.form === activeCreationForm && field.getBoundingClientRect().bottom > viewport.height + viewport.offsetTop - 8) {
            field.scrollIntoView({block:'center'});
        }
    }
}
window.visualViewport?.addEventListener('resize', positionTouchForms);
window.visualViewport?.addEventListener('scroll', positionTouchForms);
function setLoadingPhase(message, value) {
    if (failed || started) return;
    if (status.textContent !== message) status.textContent = message;
    if (value === undefined) progress.removeAttribute('value');
    else progress.value = value;
    percentage.textContent = value === undefined ? '' : value + '%';
}
function showStartupError(message) {
    if (failed) return;
    failed = true;
    updateMobileLogin();
    window.rookhavenSetAccountCreation(0, false, false, '', false);
    status.hidden = false;
    status.textContent = message;
    progress.hidden = true;
    percentage.textContent = '';
    retry.hidden = false;
}
retry.addEventListener('click', () => location.reload());
window.addEventListener('unhandledrejection', () => {
    if (!started) showStartupError('Rookhaven could not finish loading. Check your connection and retry.');
});
window.addEventListener('pageshow', event => {
    if (event.persisted) location.reload();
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
        if (document.fullscreenElement !== canvas && canvas.clientWidth && canvas.clientHeight &&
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
    if (!window.isSecureContext) throw new Error('Open the Rookhaven Play page over HTTPS and retry.');
    if (window.top !== window) throw new Error('Open the Rookhaven Play page in its own browser tab and retry.');
    if (!window.crossOriginIsolated || typeof SharedArrayBuffer !== 'function') {
        const opera = /(?:OPR\/|Opera)/i.test(navigator.userAgent);
        throw new Error(opera
            ? 'Opera could not enable the browser features Rookhaven needs. Turn off Data savings, then retry. If you use Opera Mini or the error persists, open Play in Chrome.'
            : 'This browser could not enable the features Rookhaven needs. Open Play in a current version of Chrome, Firefox, or Safari.');
    }
    if (!navigator.locks) throw new Error('This browser does not support Rookhaven profiles.');
    const request = new AbortController();
    // Give a previous page time to release the lock during navigation.
    const timeout = setTimeout(() => request.abort(), 1500);
    try {
        await navigator.locks.request('rookhaven-player-profile', { signal: request.signal }, async () => {
            clearTimeout(timeout);
            const pageHidden = new Promise(resolve => window.addEventListener('pagehide', resolve, { once: true }));
            await Promise.race([pageHidden, startClient().then(() => pageHidden)]);
        });
    } catch (error) {
        if (request.signal.aborted) throw new Error('Rookhaven is already open in another tab.');
        throw error;
    } finally {
        clearTimeout(timeout);
    }
}
async function startClient() {
    setLoadingPhase('Downloading the client…');
    let wasm;
    try {
        const response = await fetch(new URL('RookhavenBrowser.wasm', assets));
        if (!response.ok) throw new Error();
        wasm = await response.arrayBuffer();
    } catch {
        throw new Error('Unable to download the client. Check your connection and retry.');
    }
    setLoadingPhase('Verifying the client…');
    const checksum = await crypto.subtle.digest('SHA-256', wasm);
    const hex = Array.from(new Uint8Array(checksum), b => b.toString(16).padStart(2, '0')).join('');
    window.Module = {
        canvas, wasmBinary: wasm,
        locateFile: filename => new URL(filename, assets).href,
        preRun: [runtime => {
            setLoadingPhase('Starting the game…');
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
        onRuntimeInitialized() { started = true; status.hidden = true; updateMobileLogin(); canvas.focus(); },
        onAbort() { showStartupError('The client stopped. Retry to restart it.'); },
        setStatus(message) {
            const download = (message || '').match(/^Downloading data\.\.\.(?: \((\d+)\/(\d+)\))?$/);
            if (!download) return;
            if (!download[2] || Number(download[2]) === 0) setLoadingPhase('Downloading game data…');
            else {
                const value = Math.min(100, Math.floor(100 * Number(download[1]) / Number(download[2])));
                if (value === 100) setLoadingPhase('Starting the game…');
                else setLoadingPhase('Downloading game data…', value);
            }
        }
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
            "Cache-Control": ("public, max-age=31536000, immutable, no-transform"
                              if response.status in (200, 206, 304) and
                              response.headers.get("ETag") and _request.path.startswith("/play/builds/")
                              else "no-store, no-transform"),
            "X-Content-Type-Options": "nosniff",
            "Content-Security-Policy": (
                "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; "
                f"connect-src 'self' {socket_origin}; style-src 'self'; "
                "img-src 'self' data:; manifest-src 'self'; worker-src 'self' blob:; frame-ancestors 'none'"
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
        if name == "play.webmanifest":
            return web.json_response({"name": "Rookhaven", "short_name": "Rookhaven",
                                      "start_url": "/play/", "scope": "/play/",
                                      "display": "standalone", "background_color": "#101217"},
                                     content_type="application/manifest+json")
        if name == "loading-background.jpg":
            return web.FileResponse(LOADING_ART)
        if name == "loading-portrait.jpg":
            return web.FileResponse(LOADING_PORTRAIT_ART if LOADING_PORTRAIT_ART.is_file() else LOADING_ART)
        if request.path == "/play/mobile-ui/report-reply.png":
            return web.FileResponse(REPORT_REPLY_ART)
        if request.path.startswith("/play/mobile-ui/") and name in MOBILE_ICONS:
            return web.FileResponse(MOBILE_ART / name)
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
    app.router.add_get("/play/mobile-ui/{name}", serve)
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
