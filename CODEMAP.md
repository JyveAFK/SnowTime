# SnowTime code map

Where things are, so you can go straight to the right script. What everything does and how to
tune it is in [README.md](README.md); the reasons and the maths are in [HANDOFF.md](HANDOFF.md).

## How it fits together

- `game/main.tscn` is the only scene that runs: title, ride and races are all in it. `game/main.gd`
  builds the world, holds the state (loading, title, riding, menu) and calls everything each frame.
- `GameSettings` (an autoload) carries the player's choices. A new seed, slope or mode reloads the
  scene, and Main reads the choices again.
- Main copies `game/mountain.tres`, changes the copy to suit the choices (seed, slope, race
  course), gives it to the `DownhillTerrain` node and starts it.
- There are no physics bodies. The rider, flags and lifts ask DownhillTerrain for heights, trees,
  rocks, ramps, crevices and the course.
- The world shifts back near zero as you ride. Rider, race and lifts are in the terrain's shift
  group; Main tells the camera.

## The ride (`game/`)

| File | What it does | Connects to |
| --- | --- | --- |
| `main.gd` | World, states, input, time of day and weather looks, race course setup, test options | Everything below |
| `snowboarder.gd` | The ride: lean, carve, brake, drift, air, crashes, getting up, autopilot | DownhillTerrain, the models, `snow_spray.gd` |
| `chase_camera.gd` | Five camera styles, the title orbit, the sky view while loading | The Snowboarder |
| `rider_model.gd`, `rider_model.tscn` | The rider's look, poses and animation names | Posed by the Snowboarder |
| `board.gd`, `board.tscn` | The snowboard's look and edge tilt | Tilted by the Snowboarder |
| `snow_spray.gd` | Snow thrown off the edge | Made by the Snowboarder |
| `audio.gd` | `RideAudio`: wind and edge hiss, made in code | Main; volumes from GameSettings |

## Races and lifts (`game/`)

| File | What it does | Connects to |
| --- | --- | --- |
| `race.gd` | Flags, banners, village, tracks, timing, putting you back on the piste | The terrain's Course settings; numbers come from Main |
| `tracks.gdshader` | The grooves down the racing line | `race.gd` |
| `minimap.gd` | The race map in the corner | Race, Snowboarder; shown by the HUD |
| `lifts.gd`, `chairlift.gd` | Keeps lifts built near the rider; builds one lift | The terrain's `lifts_near()` |
| `placeholders.gd` | Built-in models; only the house, clock tower and bench are used here | `race.gd`, `chairlift.gd` |

## Menus and settings (`game/`)

| File | What it does |
| --- | --- |
| `game_settings.gd` | `GameSettings`: choices, saved options, controls, best times, the Detail setting |
| `hud.gd` | Loading, title, riding, pause and finish screens. Sends button signals to Main |
| `options_menu.gd` | The options card, opened by the HUD |
| `ui.gd`, `glyph.gd`, `speed_dial.gd` | Shared card style, drawn icons, the speedometer |

## The rest

- `game/mountain.tres`: the mountain's shape. The trees are set on the DownhillTerrain node in
  `game/main.tscn`.
- `addons/downhill_terrain/`: a copy of [DownhillTerrain](https://github.com/JyveAFK/DownhillTerrain),
  which has its own code map. Make changes there first, then copy the whole folder here.
- `shaders/`: the toon look for the rider and board (`toon.gdshader`, `toon_light.gdshaderinc`) and
  the village (`village.gdshader`). `window_light.gdshaderinc` lights windows at night for both.
- `tools/`: `ride_test.gd`, `menu_test.gd`, `gap_test.gd`, `landing_test.gd` (landing
  grace, the R card, ramps between flags), `feature_test.gd` and `feature_ride_test.gd` run
  headless. `pose_shots.gd` and `feature_shots.gd` take pictures and
  need a display. `build_mountain.gd` overwrites `mountain.tres`.

## Where to start for common jobs

- **Ride feel, jumps, landing, crashes:** `game/snowboarder.gd` (exports at the top).
- **Mountain shape, ramps, rocks, trails, lifts:** `game/mountain.tres`. For how they are made:
  `addons/downhill_terrain/downhill_terrain_settings.gd`.
- **Race numbers:** the exports on Main. **Race rules, flags, village:** `game/race.gd`. Where
  flags go along the course is `gate_step()` and `first_gate()` there; Main places the ramps from them.
- **Village lights:** `lights` in `LOOKS` (`main.gd`), `shaders/window_light.gdshaderinc`.
- **A new option:** `game_settings.gd` (value and saving), then `options_menu.gd`, or `hud.gd` for
  a title choice.
- **A new key:** `game_settings.gd` for one the player can change; `_unhandled_input` in `main.gd`
  for a fixed one such as R.
- **Sky, light, snowfall:** `LOOKS` and `_apply_look` in `main.gd`.
- **Your own rider or board:** "Your own models" on Main (see the README).
