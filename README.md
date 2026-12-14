# Operation Sandstorm

A real-time strategy game built in Godot 4.6, in the spirit of the classic desert
RTS: pick a faction, build a base on open sand, push a column up the highway and
level the enemy headquarters before they do the same to you.

It is an original work. The look and the verb set follow the reference brief (a
readable, sun-bleached desert front with a tactical console UI); no art, audio or
content from any commercial title is used.

## What is in the game

- **Three factions** — USA, China and GLA, each with its own roster, costs and
  build times (26 unit definitions across infantry, vehicles and aircraft).
- **Full economy** — supply fields, harvesters, credit income per minute, power
  generation and brownouts that throttle construction while you are short.
- **Base building** — command center, power plants, supply depots, factories,
  airfields, defensive turrets; placement uses a walkability- and
  slope-checked ghost so structures never straddle cliffs or water.
- **RTS combat** — 9 damage classes against 4 armour classes, range and line of
  sight, turrets and infantry that fight back, projectiles and impact FX.
- **Orders** — move, attack, attack-move, guard, patrol, stop, harvest, repair
  and build, from a touch-friendly command deck.
- **Formation presets** — wedge, line and box. Each slot is snapped to a
  *distinct* walkable cell, so a squad arrives spread out instead of stacking on
  one nav cell.
- **Fog of war** — three-state visibility (hidden / seen / visible) on a stepped
  grid, with a soft-edged veil over unexplored ground.
- **Skirmish AI** — expands, harvests, builds, produces and attacks in waves,
  with four difficulty levels.
- **One layout, three screens** — desktop, phone portrait and phone landscape.
  The HUD re-flows (the order deck wraps, the minimap and info column narrow) and
  switches the render base to portrait so captions stay legible on a phone.

## Running it

Requires Godot **4.6.2** (the version CI pins).

```sh
godot --path .                       # play
godot --path . -- --auto-start       # skip the menu and drop straight in
godot --headless --path . -- --test=smoke    # headless test suite
godot --path . -- --test=capture             # render the screenshot set
```

The capture run needs a display; on a headless box use
`xvfb-run -a -s "-screen 0 1600x1000x24"`. Screenshots are written to
`screenshots/` (git-ignored — CI publishes them to the `ci-screens` branch).

## Tests

`game/tests/smoke_test.gd` is a headless suite of **132 checks** covering the
deterministic RNG, nav grid and pathing, terrain generation, all resource and
production rules, damage and armour tables, fog visibility, victory and defeat,
order handling (including patrol oscillation and formation slot distinctness),
a six-minute stability soak, and a pixel check that the 3D view is actually lit.

`game/tests/capture_test.gd` drives a scripted match and writes eleven
screenshots. Besides "the frame has content", it asserts layout regressions that
are invisible in a still image — most importantly that the command deck and every
order button sit **inside** the viewport, since an overflowing deck once pushed
the whole order row below the bottom edge and left the game unplayable while every
screenshot still looked plausible.

## Layout

```
main.tscn                 Boot node -> game/boot.gd
game/boot.gd              entry point; parses --test / --auto-start
game/shell.gd             app shell, menu, sky background
game/match.gd             match controller: sim + view + HUD wiring
game/core/                data, deterministic RNG, nav grid, terrain, world sim
game/view/                3D renderer, procedural meshes, FX textures, camera
game/ui/                  HUD, minimap, theme, icons
game/tests/               headless suite + screenshot runner
legacy/                   frozen first 2D prototype (ignored by Godot)
```

## CI

`.github/workflows/godot.yml` imports the project, runs the smoke suite, renders
the screenshots and uploads them. `.github/workflows/probe.yml` posts a sticky
status comment on the PR with the pass/fail counts. Both fail the build when the
suite is red.
