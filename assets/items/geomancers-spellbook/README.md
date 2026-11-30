# Geomancer's Spellbook

Approved artwork: PixelLab Pro candidate08 from job
`eb392c35-d985-40da-9c1d-1d5c85781af8`, asset
`c5235eb9-0901-5b77-846f-cbc7a286294e`. Marcus approved this sprite on2026-11-30.
The supplied32x32 PNG is unchanged; binary alpha and transparent margins pass.
The three reference sprites were existing spellbooks SID8900,8902 and8918.
Full generation provenance and candidate hashes are in `source/pixellab.json`.

| Mapping | Value |
|---|---:|
| Server item |12878|
| Client item |11915|
| Sprite |46273|
| DAT/OTB prototype |2175|

The prototype is the ordinary wearable Spellbook: single static sprite,
pickupable/movable, non-container, non-stackable. Both copies use the native
shield equipment type. The new item uses the existing spellbook action.

Server counterpart: `Rookhaven-player-commands`, branch
`codex/geomancer-ranger-loot`. Base stats are defense14, magic level+1, weight18oz,
level20 in either hand. Dwarf Geomancer drops it at300/100000 base chance.
Its ordinary Spellbook drop remains500/100000. Ordinary rarity rules apply.

`manifest.json` records input/output hashes and preserves all46272 old SPR
payloads,12326 DAT records and12778 OTB records. Original files are backed up in
this checkout's `out/geomancer-spellbook-20261130/originals/`.

Status: implemented and locally tested, not published. These DAT/SPR files must
ship with the paired server OTB/XML and a newly built protected client package.
Current live client pins/checksums/version are intentionally not overwritten by
local QA. Follow the normal paired release and final-package checksum procedure
before DEV installation; do not deploy only the server half.

Native server evidence is in the primary client's
`out/caster-offhand-20261130/integration-04/`:49 item/equip/loot checks, ordinary
wire use of new/existing spellbooks with equal spell lists, database-backed
logout/relogin, no server errors and all owned processes stopped. New item
graphics are also inspected in the native client's UIItem renderer using these
actual DAT/SPR files. The preview is separate from the wire gameplay test.
