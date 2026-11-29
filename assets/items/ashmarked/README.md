# Ashmarked — approved weapon artwork

2026-11-29. **Marcus approved all ten weapon sprites. Not imported, implemented or deployed.**

Approved selection: crossbow revision 05 (original Before with minimal polish),
all other weapons revision 02. `approved-2026-11-29.json` records exact hashes.
The reward-room map copy still requires separate visual review and approval.

Latest: crossbow revision 05 starts directly from proposal 01 (Before), per
Marcus's instruction to only polish that original. All original ember pixels,
stock and silhouette are preserved. Only 16 dark cord pixels and 9 subdued
limb highlights change. Review `concepts/ashmarked-crossbow-polish-05.png`;
current sprite/manifest select `concepts/crossbow-05/crossbow.png`. Verified
native dimensions, binary alpha, preserved fire pixels and silhouette, and
unchanged hashes for the other nine sprites. Approved; no integration.

Previous: crossbow revision 04 moves further toward the original per Marcus's
feedback. Original ember pixels and darker stock tones are restored; revised
steel readability and neutral cord remain. At that stage sprite/manifest selected
`concepts/crossbow-04/crossbow.png`. Review:
`concepts/ashmarked-crossbow-review-04.png`. Verified 32x32, binary alpha,
unchanged silhouette and 86 exact pixel changes from revision 03. Other nine
weapons unchanged. Awaiting approval; not imported or deployed.

Previous crossbow revision: Marcus requested a middle ground between proposals 01
and 02. `concepts/crossbow-03/crossbow.png` restores restrained warm inlays in
13 pixels while preserving proposal 02's construction and neutral string.
At that stage `crossbow/sprite.png` and the manifest selected this middle variant; the other
nine sprites remain proposal 02. Compare all three in
`concepts/ashmarked-crossbow-middle-03.png`. Native size, binary alpha and identical
silhouette verified. Exact PixelLab edit; no further generation charge.

Ten original PixelLab weapon sprites for Mini-Anni: sword/greatsword, mace/maul,
axe/greataxe, bow/crossbow, wand/rod. All share soot-dark metal, charred wood,
worn bronze and a visible ember accent. These sprites do not implement fire damage.

Review board: `concepts/ashmarked-review-02.png`. Each card shows a 4x
nearest-neighbour preview and the native 32x32 image. The board is an art
presentation, not a screenshot from the game or a map editor.

Each weapon's `sprite.png` is 32x32 RGBA with binary alpha (0/255).
`manifest.json` records the selected source and its SHA256. All output sprite
hashes match their selected PixelLab export. No rescaling was applied to native
sprites. Preview enlargement is nearest-neighbour only.

## Finishing pass after Marcus's review

- Bow: replaced exactly 20 string pixels with neutral cord shades. The wood,
  ember details and silhouette are unchanged.
- Crossbow: PixelLab Pro Flash edit separates the wooden stock, steel limbs,
  neutral string and bolt groove. Ember orange remains confined to small tips.
  The alpha silhouette is preserved; the improvement is internal construction
  and material readability, not a new outer shape.
- Other eight: exact PixelLab palette edits lift selected existing highlights
  or dark shaft clusters. Shapes and fire accents are preserved. No AI redraw.
- Compared against 16 sprites exported read-only from current OTB/DAT/SPR:
  original bow, crossbow, elvish bow, arbalest, four original wands/rods, and
  Wayfarer, Deepforge Arbalest, Warden Sword, Royal Mace, Gilded Axe, Tempered
  Broadsword, Runed Warclub and Great Waraxe. See
  `concepts/polish-02/game-references.png` and its ID manifest.
- Before/after ranged board: `concepts/ashmarked-ranged-before-after-02.png`.
- Proposal 01 native images and manifest are archived in `concepts/proposal-01/`.
  Edit operations/tool receipts are in `concepts/polish-02/provenance.json`;
  per-image checks are in `concepts/polish-02/validation.json`.

Creation: two 64-candidate packs at 10 generations each, followed by three
targeted Pixen edits at 1 generation each (23 total). The finishing pass used
5 further generations for the crossbow and free exact edits for the other nine:
28 reported generations across both proposals.
`concepts/provenance.json` contains the source IDs, requests and retained objects.
Unused candidates remain as alternatives, not additional proposed rewards.

Checked: all ten native dimensions, transparent background/binary alpha, source
hashes, preserved alpha silhouettes, exact bow edit scope, and visual inspection
at 1x and enlarged against the references. Handtype
silhouettes and the balance of ember brightness are subject to user review.
Some silhouettes reach the edge of the 32px canvas; final import work must
verify appearance and alignment on real inventory/map tiles. No native-client
rendering, item behavior, quest test or map edit is claimed by this artifact.

The map copy remains untouched. RME must be connected to the approved copy
before the separate room-layout work; foreground-control restrictions remain.
