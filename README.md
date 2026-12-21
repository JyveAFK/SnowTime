# SnowTime

Snowboard down a snowy mountain that never ends. Built in Godot 4.5 (tested on 4.5.1),
Forward+, all GDScript and shaders, with no imported assets.

Open the project and press Play. The load screen (the boot splash) stays up while the first
mountain builds, then the title screen: the rider cruises down on their own while the camera
circles close in. The title draws only a small patch of the mountain in thick haze, so it is
ready quickly (`intTitleViewCells`, `fltTitleFog` on Main); press **Ride** and the controls
are yours from where the rider is, while the rest of the mountain streams in and the haze
clears. Later loads (a new mountain, restart) wait with the camera up in the sky, looking
at the clouds, so no half-built ground shows.

![The title screen: the rider cruises down behind the menu](docs/title.jpg)
![Carving down the mountain](docs/ride.jpg)

| Control | Keyboard / pad |
| --- | --- |
| Lean (steer) | A / D, arrow keys, left stick (how far you push it) |
| Brake (and carve tighter) | S, Down, pad A / right trigger |
| Push off (slow) / tuck (fast) | W, Up, pad X |
| Jump | Space, pad B |
| Drift (hold) | Ctrl, pad LB / RB |
| Camera: close / wide in tight turns / very close / tight / far and high | C, pad Y |
| Menu | Esc, pad Start |
| Restart (asks first) / new mountain | R / N |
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
  lean spins you in the air. Space hops a small jump (`fltJumpSpeed`, about a metre).
- **Landing.** For a moment after every landing the board slides, as if you held Ctrl, so you
  and the camera ease round to where the board points instead of snapping to it. Set how long
  with `fltLandingGrace` on Main (0.2 s; 0 = off).
- **Sliding backwards.** After a knock off a tree, say: the board swings round to face the
  way you're going (`fltFaceForwardRate`, after `fltFaceForwardDelay`). Lean and it swings
  round at once, the way you lean.
- **Ramps.** Snow ramps (kickers) throw you into the air. The board follows the ground
  rounded off over a metre or so, which blunts a lip, so leaving one adds a kick up off it
  (`fltRampPop`, 3.5 m/s at 54 km/h).
- **Rocks and crevices (Freestyle).** Rocks stick out of the snow. Ride round them, or jump
  over: hit one faster than `fltRockCrashSpeed` and you go down, slower and you glance off.
  Crevices are deep cracks across the slope. Ride into one and you fall in; you get up
  beside it. Jump over (Space) at speed and you clear it.
![Rocks sticking out of the snow](docs/rocks.jpg)
![A crevice: ride round it or jump it](docs/crevice.jpg)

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

### Shaping the mountain yourself (`game/mountain.tres`)

Every run starts from `game/mountain.tres`, a `DownhillTerrainSettings` resource (also set
as `resMountain` on the Main node). Open it in the inspector to change anything about the
mountain:

- **Slope:** `tilt_degrees` (how steep the fall line is) and `downhill_heading`.
- **The valley:** `wander_degrees` (how far the fall line swings from side to side, so the
  run winds like a long valley; 0 = dead straight) and `wander_scale` (metres between the
  swings: bigger = longer, gentler bends).
- **Ledges, Rises, Hills, Pools, Ground:** shelves and drops, the climbs that fall away on
  their far side (`rise_height`, `rise_drop_share` set how big the jumps get), hill height
  and roughness, frozen pools, tree cover.
- **Snow:** `snowy`, `freeze_pools`, `snow_rock_steepness`.
- **Ramps** (on): snow ramps along the fall line. `ramp_spacing` and `ramp_chance` (how
  many), `ramp_length`, `ramp_width`, `ramp_height`. They only go where the ground falls
  away, so there is speed going in and somewhere to land.
- **Crevices** (on, Freestyle): deep cracks roughly across the slope. `crevice_spacing`,
  `crevice_chance`, `crevice_length`, `crevice_width`, `crevice_depth`, `crevice_angle`.
  They keep off the trails, so there is always a way down through the trees.
- **Rocks** (on, Freestyle): rocks sticking out of the snow, thick in rock fields, the odd
  one elsewhere. `rock_spacing`, `rock_chance`, `rock_field_chance`, `rock_field_scale`,
  `rock_field_amount`, `rock_size_min`, `rock_size_max`.
- **Trails** (on): tree-free trails winding down through the forest, in lanes of two paths
  that split apart and join again, so there is always a quicker way through the woods.
  `trail_spacing` (between lanes), `trail_width`, `trail_swing` and `trail_bend_length`
  (how much and how tightly they wind), `trail_split` (how often the pair splits),
  `trail_wobble`. Untick `trails` for unbroken forest.

DownhillTerrain's README describes each setting. How much forest is `forest_amount` (in the
Ground group). On the title screen, **Slope** has a **Stylised** choice that keeps this
file's tilt; the other choices set `tilt_degrees` (with `detail_height`) on top of it. The
seed always comes from the Mountain box. `tools/build_mountain.gd` writes the file afresh
with SnowTime's defaults.

### Trees (the DownhillTerrain node in `game/main.tscn`)

The trees are set up in the inspector, not by the player. Select **DownhillTerrain** under
Main. Its **Trees** group is the same as in DownhillTerrain's own demo and NoisyTerrain:

- **Tree Mesh:** your own tree (about 1 unit tall, base at the origin; its materials are
  used, and the distant cards and impostors are baked from it).
- **Tree Preset:** the built-in tree when Tree Mesh is empty (conifer, palm, broadleaf, tall
  pine, each with snow on top).
- **Tree Height**, **Tree Grid** (how many tree spots per cell), **Tree Max Cell Size**,
  **Tree Model Cell Size**, **Tree Draw**, **Bake Tree Cards**, **Tree Detail Boost**,
  **Forest Floor Color**, **Snow Forest Floor Color**, **Tree Grow Rate**, and the **Tree
  impostors** group.

The rest of the node (view cells, cell resolution, the cache) is set there too. The
Detail option scales that: Medium is as set in the inspector, Low draws less far with fewer
trees, High a little more. The settings, target and view are filled in by Main, which then
starts the node (`start_on_ready` is off).

Title screen choices: **Mountain** (the seed; each launch starts on the time, HHMMSS),
**Slope** (Gentle 12°, Steep 19°, Extreme 27°: steeper mountains get taller hills too;
Stylised keeps `mountain.tres`), **Time of day**
(Match my clock, the default, follows your local time as Marble does, and moves on while
you ride; or morning, midday, afternoon, sunset, night) and **Weather** (snowing: falling
snow, greyer sky, thicker haze). Time and weather change live; a different mountain, slope
or play mode reloads the scene and rides straight away. At sunset and at night the village's
windows and clock faces light up.

The title only draws fine ground within 500 m of the rider (`fltTitleViewRadius` on Main;
DownhillTerrain's `view_radius`), so it is ready in a few seconds.

Hit a tree hard and you get up in the nearest open gap with a clear way down (a trail if
one is near), instead of stuck in the thick of the forest (`bolGapAfterTree` and
`fltGapSearch` on the Snowboarder). `tools/gap_test.gd` checks it.

## Slalom and Downhill race

Pick **Play** on the title screen: **Freestyle** (the endless mountain), **Slalom** or
**Downhill race**. The two races add **Course** (short, medium, long) and **Turns**.

- **Slalom:** red flags on the left of the line and blue on the right, in turn. Pass to
  the left of each red flag and the right of each blue one, so you weave all the way down.
  Short, medium and long are 600, 1100 and 1800 m. Turns go from Gentle (flags further
  apart, a straight piste) to Turny (closer, further out, a winding piste). The slope is
  the Slope choice.
- **Downhill race:** pairs of flags (gates) across a wide piste; keep between them.
  1.5, 3 and 5 km. Turns also set the slope: Gentle and light (12°), Rolling (17°), Twisty
  and steep (22°), Wild (27°).
- You wait, stood still on a flat start, until you push off with W. The clock starts at the
  red and white banner and stops under the chequered one. Each flag
  missed adds 3 s. The top of the screen shows the time, the flags and which side to pass the
  next one. A map in the top right corner turns with you: the piste, the flags, the next one
  ringed, and an arrow on its rim when the next flag is further off.
![Slalom: the flags down the piste and the map in the corner](docs/slalom_map.jpg)
![The village in a ring round the finish](docs/village.jpg)

- The village rings the finish: chalets with snow on their roofs in a circle round it, open
  up the course so you ride in through the gap, a clock tower and benches inside. You brake
  to a stop in the middle. The card shows your time, penalties, flags,
  top speed, falls and your best time on that course (kept in `user://records.cfg`), with
  **Next mountain**, **Again** and **Title**. R restarts the race, once you say yes.
- A chairlift runs beside the course from the village to the top, and another from the
  village up the other side. More lifts cross the mountain, over the piste too (`lifts` in
  `game/mountain.tres`, also in Freestyle).
- Hit a tree in a race and you get up back on the piste, level with where you fell.
- Board tracks run down the racing line, as if a few riders had been down before you:
  round the outside of each slalom flag, and through the downhill gates cutting the inside
  of the bends. Follow them for a good line. They are thin grooves laid on the snow
  (`Race._build_tracks`, `game/tracks.gdshader`), not part of the ground.
- Snow ramps stand on the piste beside the line, halfway between two flags, so taking one is
  your choice.
![Tracks down the slalom line](docs/slalom_tracks.jpg)
- The piste, the forest along it, the flat run-out and the cut for the lift are made by
  DownhillTerrain's Course settings (see its README). The flags, timing, village and lift
  are `game/race.gd`, the lifts `game/lifts.gd` and `game/chairlift.gd`; the buildings come from Downhill Surf's `placeholders.gd`, the card's
  icons from its `glyph.gd`.

### Race settings (Main, in the inspector)

Select Main in `game/main.tscn`:

- **Slalom:** `fltSlalomSpacing` (metres between flags), `fltSlalomOffset` (how far each
  flag stands from the line) and `fltSlalomFlagSize`. Further apart and closer in is easier
  and faster; closer together and further out is harder and slower.
- **Downhill race:** `fltGateWidth` (the gap between a gate's two flags), `fltGateSpacing`
  (metres between gates) and `fltDownhillFlagSize` (1 = a real gate; 2.2 reads from far).
- The course style (Turns) scales the spacing, offset and gate width a little each way
  (`Race.STYLE_*` in `game/race.gd`).
- **Race start and finish:** the village's `fltVillageAhead` and `fltVillageRadius`, and the
  map: `bolMinimap` (off hides it), `fltMinimapRange`, `fltMinimapDownhillScale`.
- **Piste, ramps and tracks:** `fltPisteTreeMargin` (open snow between the piste and the
  trees, 10 m, so the camera isn't stuck in the branches when you ride the edge). Course
  ramps: `intSlalomRampEvery` and `intDownhillRampEvery` (one every this many flag gaps,
  halfway between two; 0 = none), `fltSlalomRampOffset`, `fltDownhillRampOffset` (metres
  from the middle; the sides take turns). Tracks: `bolTracks`, `intTrackCount`,
  `fltTrackStrength`, `fltTrackFade`.
- **Freestyle:** `bolRocksAndCrevicesInRaces` keeps the rocks and crevices in the races too
  (off the piste). Off by default.
- **Chairlifts:** how far round the rider they are built (`fltLiftRadius`), chair speed and
  spacing, pylon height. How many lifts cross the mountain, how long and at what angle is
  the Lifts group in `game/mountain.tres`.

## Options

Saved to `user://settings.cfg`: master and wind volumes, camera style, detail (how far the
mountain is drawn and how many trees, from the next run), fullscreen, and every control.
When the default keys change (jump moved from Shift to Space), keys saved before are
dropped once, so the new defaults take over.

## Testing from the command line

`godot --path . -- --autoplay --seconds=120` rides on autopilot (down the fall line in S
turns, swinging round trees and keeping to the trails in the forest) with no title screen, prints the run every 5 s and quits.
Also `--fast=N` (time scale), `--seed=N`, `--slope=0..3`, `--forest=0..1` (forest_amount),
`--time=0..5`, `--camera=0..4`, `--mode=0..2` (freestyle, slalom, downhill race),
`--length=0..2`, `--style=0..3`, `--noclouds`, and
`--shots=DIR --shot-every=S` (a title shot, then screenshots while riding; needs a
display). Headless runs skip the clouds. `godot --headless --path . -s tools/menu_test.gd`
walks the menus: title, ride, pause, options, resume, title, and a new mountain.
`godot --headless --path . -s tools/ride_test.gd` checks the race start wait, a jump and
the swing round from going backwards.
`godot --headless --path . -s tools/feature_ride_test.gd` rides off a ramp, into and over a
crevice, and into a rock. `tools/feature_test.gd` counts the ramps, crevices and rocks near
the start, and `tools/feature_shots.gd` takes pictures of them (needs a display).

## Clouds and anti-aliasing

The clouds are DownhillTerrain's raymarched clouds (Forward+). With MSAA on under Forward+
they could not see the scene's depth in testing, so the project uses FXAA instead.

## Make it your own

- Rider: `game/rider_model.tscn` (same slots and animation names as Downhill Surf's rider,
  plus a `fall` one-shot). The placeholder stands sideways, left foot forward
  (`stance_yaw`, `head_look`). Its legs bend at the knee so the feet stay in the bindings
  however low it crouches; the upper body bends forward at the hips.
- Board: `game/board.tscn` (`length`, `max_deck_tilt`; a node named `Deck` tilts onto the
  edge).
- Ride feel: the exports on `Snowboarder` (grouped: speed, lean and steering, drift and
  slide, air and crashes).
- Terrain: `game/mountain.tres` (see *Shaping the mountain yourself*).
- Poses: `tools/pose_shots.gd` renders the rider on the board stood, tucked, braking,
  leaning and pushing, side-on and from behind (needs a display).

### Your own rider and board

Select the `Main` node in `game/main.tscn`. Under **Your own models**, drop in a scene
(`.glb`, `.gltf`, `.blend` or any `.tscn`) or a mesh for the rider and for the board.
Leave them empty to keep the built-in ones.

- Units are metres. The built-in rider is about 1.75 m tall and the board 1.55 m long.
  Use `fltRiderScale` and `fltBoardScale` if yours come in at another size.
- Rider origin: at the feet, between them. The board's nose points along -Z. Stood on
  the board, a regular rider faces +X with the left foot towards the nose. A model built
  facing -Z (most are) wants `fltRiderYaw` = -90. Goofy: +90.
- Use `vc3RiderOffset` to nudge the rider if its origin is not at the feet (a capsule
  mesh, for example, has its origin in the middle: offset it up by half its height).
- Board origin: on the snow under the middle of the board, nose along -Z. Turn it with
  `fltBoardYaw` if it points another way.
- `fltDeckHeight`: how high the feet stand above the board's origin (0.03 m for the
  built-in board). Raise it for a thicker board.
- Animations: if your rider has an AnimationPlayer anywhere inside, clips named
  `ride_idle`, `lean_left`, `lean_right`, `tuck`, `brake`, `push`, `stand_idle`,
  `sit_idle`, `step_off`, `fall`, `sit_down`, `hop_on` and `celebrate` are played. Missing
  ones are skipped. The full list is at the top of `game/rider_model.gd`.
- The board tilts onto its edge. Name a child `Deck` to tilt only that part.
- For full control, make a scene whose root uses `rider_model.gd` (or `board.gd`). It is
  then used as it is, with no turn, scale or offset.
