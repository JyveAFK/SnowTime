# SnowTime

Snowboard down a snowy mountain that never ends. Built in Godot 4.5 (tested on 4.5.1),
Forward+, all GDScript and shaders, with no imported assets.

Open the project and press Play. The boot splash shows while the mountain builds (about
10 to 15 s on a desktop), then the title screen: the rider cruises down on their own while
the camera circles them. Pick the mountain and press **Ride**, and the controls are yours
from where the rider is.

![The title screen: the rider cruises down behind the menu](docs/title.jpg)
![Carving down the mountain](docs/ride.jpg)

| Control | Keyboard / pad |
| --- | --- |
| Lean (steer) | A / D, arrow keys, left stick (how far you push it) |
| Brake (and carve tighter) | S, Down, Space, pad A / right trigger |
| Push off (slow) / tuck (fast) | W, Up, pad X |
| Drift (hold) | Ctrl, pad LB / RB |
| Camera: close / wide in tight turns / very close / tight | C, pad Y |
| Menu | Esc, pad Start |
| Restart / new mountain | R / N |
| Mute / info | M / F3 |

Every control except R, N, M and F3 can be changed in Options.

## Where it comes from

| From | What |
| --- | --- |
| [DownhillTerrain](https://github.com/JyveAFK/DownhillTerrain) | `addons/downhill_terrain/`: the endless downhill terrain, with its **snowy-mountain option** (snow, rock, snow-laden trees, ice instead of pools), the volumetric clouds that follow the slope, and the depth haze. Copied in whole; the snowy option was added in that repo first. |
| [downhillsurf](https://github.com/JyveAFK/downhillsurf) | The menus (`ui.gd`, `options_menu.gd`, `game_settings.gd`), the rider and board models (`rider_model.gd`, `board.gd`, the board made into a snowboard and the rider dressed for snow and stood sideways), the chase camera (`chase_camera.gd`), the spray, the wind and hiss sounds (`audio.gd`), the speed dial, and the toon shaders. The ride itself is new (`snowboarder.gd`): the longboard followed a road, the snowboard goes anywhere. |

## The ride (`game/snowboarder.gd`)

The ride is worked out in code on the terrain's heights, not with physics bodies. Its feel
comes from Downhill Surf's longboard:

- **Lean as a spring, steering from the lean.** The lean eases towards where you push it
  (`fltLeanResponse`), and the lean angle sets how hard the board turns: a carve that
  balances the lean turns at g · tan(lean) / speed. Slow down and the same lean turns
  tighter; below `fltPivotSpeed` you twist the board round on the spot.
- **The edge grips.** Sideways speed dies away (`fltEdgeGrip`) and most of it goes back into
  the run when you carve cleanly (`fltCarveKeep`), so good carves keep their speed.
- **Braking lets you carve tighter.** S scrubs speed, swings the board sideways (a skid you
  can see, `fltBrakeSkid`), and digs the edge in: deeper lean (`fltBrakeCarveLean`) and more
  turn (`fltBrakeCarveSteer`), so you can slow and swing round a tree at once.
- **Push and tuck.** W pushes (a skate with the back foot) below `fltPushSpeed`, and tucks
  above it: half the drag, and a little past the soft top speed.
- **Drift and slide.** Hold Ctrl and the board breaks loose: it turns into the slide, grips
  less and leans a little deeper. Snow uses Downhill Surf's ice settings
  (`fltDriftSlipSnow` 0.55, `fltDriftGripSnow` 0.6, `fltDriftScrubSnow` 0.35); the frozen
  pools are slipperier still (`fltDriftSlipIce`, `fltDriftGripIce`, `fltIceGrip`, and less
  snow friction).
- **Drag and top speed.** Air drag grows with the square of the speed, and past 80% of the
  soft top speed (`fltTopSpeedKmh`, 75) it builds up steeply, so you ease into it rather than
  hit a wall. Snow friction (`fltSnowFriction`) slows you on the flat.
- **Air.** When the ground falls away faster than gravity can pull you down (a ledge drop,
  the far side of a rise, a crest at speed) you fly, and land on whatever is below. A little
  lean spins you in the air.
- **Falls.** Landing very hard (`fltCrashImpact`), landing far off your line of travel, or
  hitting a tree trunk fast (`fltTreeCrashSpeed`) puts you down in the snow. W gets you up
  again. A glancing knock off a trunk just slows you. Stop for a few seconds with nothing
  pressed and the rider steps off to take in the view (A / D or a drag looks around).

The board rides on the drawn ground: the finest cells' triangles, softened over about a
metre so it doesn't jolt over every edge (`surface_height`, `ground_height`). The trees you
can hit are the ones drawn close up (`DownhillTerrain.get_trees_near`).

## The endless mountain

`DownhillTerrain` streams the ground in cells round a focus point. Here the focus runs
ahead of the rider (`fltFocusSeconds` of travel, up to `fltFocusMax` metres), so the ground
ahead is built at full detail first. Cells left behind are dropped soon after
(`keep_distance_factor` 1.5, `cache_memory_mb` 60). The floating origin shifts the world back
near zero every 8 km sideways or 4 km down; the rider is in its shift group, and the camera
is told (`ChaseCamera.shift`). The fall line wanders (18 degrees), so the run winds like a
long valley.

Title screen choices: **Mountain** (the seed; each launch starts on the date and time),
**Slope** (Gentle 12°, Steep 19°, Extreme 27°: steeper mountains get taller hills too),
**Trees** (sparse, forest, dense), **Time of day** and **Weather** (snowing: falling snow,
paler sky, thicker haze). Time and weather change live; a different mountain, slope or
trees reloads the scene and rides straight away.

## Options

Saved to `user://settings.cfg`: master and wind volumes, camera style, detail (how far the
mountain is drawn and how many trees, from the next run), fullscreen, and every control.

## Testing from the command line

`godot --path . -- --autoplay --seconds=120` rides on autopilot (down the fall line in S
turns, swinging round trees) with no title screen, prints the run every 5 s and quits.
Also `--fast=N` (time scale), `--seed=N`, `--slope=0..2`, `--noclouds`, and
`--shots=DIR --shot-every=S` (a title shot, then screenshots while riding; needs a
display). Headless runs skip the clouds. `godot --headless --path . -s tools/menu_test.gd`
walks the menus: title, ride, pause, options, resume, title, and a new mountain.

## Clouds and anti-aliasing

The clouds are DownhillTerrain's raymarched clouds (Forward+). With MSAA on under Forward+
they could not see the scene's depth in testing, so the project uses FXAA instead.

## Make it your own

- Rider: `game/rider_model.tscn` (same slots and animation names as Downhill Surf's rider,
  plus a `fall` one-shot). The placeholder stands sideways, left foot forward
  (`stance_yaw`, `head_look`).
- Board: `game/board.tscn` (`length`, `max_deck_tilt`; a node named `Deck` tilts onto the
  edge).
- Ride feel: the exports on `Snowboarder` (grouped: speed, lean and steering, drift and
  slide, air and crashes).
- Terrain: the settings are made in `_build_world()` in `game/main.gd`.
