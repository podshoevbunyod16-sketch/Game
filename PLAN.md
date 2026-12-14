# Operation Sandstorm — design notes

The long-form design brief lives here; the README covers how to run and test the
project. This file records the decisions that shaped the build, so they are not
re-litigated by accident.

## Premise

A field commander directing a desert front. The feel is a sun-bleached highway
war: tan sand, dark asphalt, ivory masonry, olive and charcoal machines, red
hostiles, hot gold blasts and a cool cyan order channel. Everything is original
tactical-console styling inspired by the genre — no copied art or content.

## Win and lose

Destroy the enemy command center before yours falls, or before the operation
clock runs out. Skirmish is the shipping mode; the campaign beats that were
considered earlier are out of scope for this build.

## Signature mechanic

Formation orders. A squad's destination fans out into cyan ground positions and
the column drives, marches or flies to them while engaging on the way. Slots are
resolved against the nav grid's used-cell map, so six units get six distinct
cells rather than piling onto whichever cell `nearest_walkable` snapped them to.

## Core loop

Select a group → move and fight for ground → turn credits into troops or
structures → take an installation → absorb a more dangerous response.

## Rendering decisions (do not casually undo)

- The procedural meshes author **sRGB** hex colours, so `vertex_color_is_srgb`
  must stay **true** on every material. It was briefly set false in an earlier
  debugging pass and made the whole scene far too dark.
- Lighting is compensated deliberately: sun scaled to `0.44`, ACES
  `tonemap_exposure` `0.55`, fill `0.35`. The 3D view samples at 0% near-white
  with these values. Retuning lights because one surface looks flat will break
  the terrain read.
- The fog veil is a dim slate (`0.07, 0.085, 0.10, 0.76`) with a soft
  `edge_softness` smoothstep. An earlier, darker veil read as a light "pool" and
  was misdiagnosed as a lighting bug for several iterations — it was the fog.
- A flat-grey probe (albedo 0.35 rendering to 171) is the quickest way to prove
  the lighting path is sane, and it is how the sRGB mistake was found. Keep that
  trick in mind before touching exposure again.

## HUD decisions

- Command buttons use `Button.text` plus icon alignment rather than a hand
  anchored icon/caption stack. The stack needed an explicit rect, silently
  rendered nothing when it did not resolve, and a 13-character cut truncated
  every real name.
- The bottom deck is clamped to its true content minimum whenever that minimum
  changes, capped at 60% of the screen. A `Control` only ever grows to satisfy
  its minimum; without the re-clamp a tall build menu left the deck permanently
  tall and pushed the order row off-screen.
- Rows are flow containers, not `HBoxContainer`, so wide rows wrap on a phone.
- The render base flips between 1280×720 and 720×1280 so portrait text is not
  squashed to 56%.

## Out of scope

Campaign scripting, multiplayer, save games, and the earlier 2D isometric
prototype (frozen in `legacy/`).
