# Excavation wall art

The 104 PNGs in art are the final client pattern slots. Run seams.py to validate the source set. items.json maps server IDs to client IDs and sprite IDs in DAT order. The v0 through v15 pairs are green, blue, azure, red, copper, iron, violet sample and coal. Even suffixes on the base name denote south, odd denote left.

## Placement

chosen.json records [x, y, z, server ID, action ID, adjacent player X, Y, Z]. Use 4471 and 4472 for crystals and samples, 371 and 373 for ores. Require the same straight wall on both sides, a clear front and a reachable standing tile. Do not place on corners. Keep the Hatchling passage intact.

patterns.json maps server IDs to source review numbers. For south use x modulo 4 and for left use y modulo 4. Add 4 on odd floors for pale walls. Null slots are reserved and must never be placed. DAT requires a complete array, so these slots carry a fallback image. The unnumbered PNG is pattern zero. Array entries reference the approved shapes from the December wall review.

After changing a placement verify its real client view, mining, inventory delta and return from bare rock. Keep the server item IDs, client glow ranges and mappings synchronized.
