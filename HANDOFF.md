# SnowTime: handoff notes (10 Dec 2026, first version)

For whoever continues this project (person or AI). Read with `README.md`, which says what
everything does. These notes are the reasons and the checks.

## Goal (from the owner)

- A Godot game: a snowboard down a never-ending mountain, saved in JyveAFK/SnowTime.
- Terrain from JyveAFK/DownhillTerrain, with a snowy-mountain look added **in that repo** as
  an option (snow, rock, snow-laden trees, ice instead of pools). Clouds from there too.
- From JyveAFK/downhillsurf: the title screen, the options, the rider and board models (the
  board made into a snowboard) and the chase camera. Its controller follows a road, so a new
  free-roaming controller, keeping: the lean as a spring with steering pull from the lean
  angle; braking that lets you carve tighter; push and tuck; the drift and slide model
  (Downhill Surf's ice settings suit snow); drag and top speed.

## Choices made here (not the owner's; ask if they should change)

- **Title screen in the game scene.** Downhill Surf's title was its own scene with a small
  world. Here the title is a card over the real mountain, with the rider cruising on
  autopilot, so Ride hands over in place with no second load. A new seed, slope or tree
  amount reloads the scene (the terrain is built from them).
- **Menu choices** replace Downhill Surf's (mountain, bends, path): Slope (12, 19, 27
  degrees), Trees, Time of day (four sun positions), Weather (clear or snowing).
- **Options trimmed** to what applies: master and wind volume, camera, detail, fullscreen,
  controls. Touch controls, tilt steering, music, speed blur and the end camera were left
  out (nothing in this game uses them yet).
- **Speed dial** is Downhill Surf's 2D dial (the 3D dial needs its own camera layer), with
  the speed, drop, distance and best air as text under it.
- **No physics bodies.** The board rides on the terrain's heights (`get_height`, sampled as
  the finest cells' triangles, softened over about a metre), so terrain collision is off.
  Trees are hit by asking the terrain for the trees near the rider.
- **Sound:** Downhill Surf's wind and drift hiss (the hiss now follows carving, braking and
  drifting). Surf and gulls are in the file but off. No music yet.
- **Fall line wander** 18 degrees, so the run winds. Hills get taller on steeper slopes.
- **Code style:** new files (`snowboarder.gd`, `main.gd`, `hud.gd`) use the owner's
  prefixed camelCase. Files copied from Downhill Surf keep their own snake_case; the
  DownhillTerrain addon is unchanged apart from the snowy option (made in that repo first).
- **FXAA, not MSAA**, because the clouds lose the depth buffer with MSAA on Forward+ (see
  DownhillTerrain's notes).

## How the ride works (the key maths)

- Per step (120 a second): gravity along the ground (g minus its part along the normal);
  drag k v² (half when tucked) plus 0.6 (v - 0.8 top)² past 80% of top speed; snow
  friction μ g n.y; brake (power + 0.9 × downhill pull) × input, so the brake can hold you on
  the steep.
- Lean spring: lean_vel += (w² (target - lean) - 2 w lean_vel) dt, w = response × (1 + 0.4
  carve). Turn rate = g tan(lean) × grip × (1 + brake_carve_steer × carve + 0.35 drift) /
  max(speed, pivot speed), capped; below the pivot speed the input also twists the board.
- Edge grip: the sideways part of the velocity decays by exp(-grip dt); a share
  (`fltCarveKeep`, less when braking or drifting) of what it loses is added to the forward
  part, so clean carves keep their speed and skids scrub it.
- Riding backwards (switch) works: the turn and push follow the sign of the forward speed.
- Leaving the ground: after moving, if the ground under the new spot is further below than
  gravity could pull the board in one step (½ g n.y dt², with a little margin), it flies.
  Landing removes the speed into the ground; more than `fltCrashImpact`, or landing more
  than about 70 degrees off the line of travel, is a fall.
- Trees: `DownhillTerrain.get_trees_near` repeats the finest-level tree placement, so the
  trunks you hit are where the drawn trees stand. Trunk radius 0.035 × tree height.

## Checked (Godot 4.5.1, headless and lavapipe)

- 90 s autopilot run, Steep: 1.6 km, 608 m down, no frames below the ground.
- 900 s autopilot runs at 5x (seed 12101418): 14.0 km ridden, 4.08 km down, top speed
  115 km/h, 201 landings, longest air 5.7 s (off the far side of a rise), 5 falls (4 hard
  landings off big drops, 1 tree), one floating-origin shift (0, -2816, -8192) with the run
  carrying on smoothly; kept cells stayed under 25 MB.
- Found and fixed: the autopilot leaned in the air, spun, and landed sideways over and over.
  It now holds still in the air.
- Screenshots on lavapipe (Forward+, clouds on): title and riding, in `docs/`. Loading takes
  about 5 minutes on software rendering (12 s headless on 4 cores).

## Follow-up (10 Dec, owner's feedback)

- The slide and jumps feel right (owner).
- Feet came off the board when tucked or leaning forward: the placeholder dropped and pitched
  its whole body, legs included, about the feet. Now the legs are two bones (thigh, shin) with
  a knee solved so the foot stays under the hip: hip bend = acos((0.9 - crouch) / 0.9), knee
  = -2x that, ankle = +x that so the boot stays flat. The torso bends at the hips.
  `tools/pose_shots.gd` checks it.
- The owner wants to set the slope and valley values by hand: the terrain settings moved from
  code into `game/mountain.tres` (`resMountain` on Main), with Custom choices on the title.

- Loading (owner): the loading camera sat in the rider and showed the ground being built.
  Now the rider is hidden while loading, the camera waits 1.2 km up facing downhill and
  tilted 35 degrees up (only sky and clouds), and the first start shows the boot splash
  full screen instead (`GameSettings.first_load`).
- Title (owner: "a single terrain, camera in close"): the title starts with
  `view_cells` 1 (DownhillTerrain's new `set_view_cells`) in thick haze, the camera 4.2 m
  out; Ride widens it to the Detail setting and the haze eases out. Headless: title ready
  in 8 s instead of 12.
- Trees blocked the way at any density (owner): trails through the forest, made in
  DownhillTerrain (see its HANDOFF), turned on in `mountain.tres`. The autopilot leans
  towards the nearer trail when trees are ahead.

- Own models (owner: "somewhere in the code to assign an imported mesh"): exports under
  "Your own models" on Main, passed to the Snowboarder before it builds. `_own_model` in
  `snowboarder.gd` wraps a scene or mesh in a "YourModel" holder (turn, scale, offset) and
  puts that inside a RiderModel or Board, so animations and edge tilt still work. Tested
  headless with a capsule rider and a box board. README has the facing and origin notes.

## Second round (10 Dec evening, owner's list)

- Time of day: "Match my clock" first and default, as in Marble (`world/daylight.gd` there):
  `LOOKS` and `CLOCK_KEYS` in main.gd, blended by the hour, re-applied every 30 s. A Night
  look was added for the clock. Saved under a new key (`time_choice`), since the order changed.
- Launch seed: HHMMSS, as Marble.
- Custom renamed Stylised (enums `STYLISED`).
- Trees: the owner said they don't look like the other noise terrains. DownhillTerrain now
  has NoisyTerrain's tree presets and impostors; the title has a Tree style choice next to the
  amount. Snow is added to every preset.
- Title: `view_radius` 500 m (new in DownhillTerrain). 109 cells, 2.5 s headless (was 237, 8 s).
- Camera: a fifth style, FAR (13 m back, 6.5 m up, looks 22 m ahead).
- Tree crashes (owner: hard to see the way in thick trees): getting up after a tree crash
  moves you to the nearest gap with no trees within 4 m and a clear 18 m downhill, a trail
  preferred. `tools/gap_test.gd`: 9 of 12 crashes in thick trees moved (23 m on average); the
  rest had no gap within the search.
- Fixed: "axis must be normalized" errors from slerp in `_place` (almost equal vectors).

## Slalom and Downhill race

- Owner's brief: Slalom (red and blue flags, weave left and right in turn, short/medium/long,
  gentle to twisty), Downhill race (pairs of flags, a very wide piste, gentle and light to
  very twisty and steep), both from high up to a finish and a stop in front of a village like
  Downhill Surf's, its scoring card, a next mountain button, and chairlifts on pylons.
- Choices made: a missed flag is +3 s; slalom flags are passed on their outside; the card
  shows the best time per mountain, mode, length and style; tree crashes in a race put you
  back on the piste (`Snowboarder.cllRejoin`), Freestyle keeps the gap search.
- `main.gd _set_course` sets DownhillTerrain's Course group from the choices. A change of
  mode, length or style rebuilds the mountain (`_built_key`).
- `race.gd`: course points (world) from the settings; the rider's place is found near the
  last one (`_locate`); a flag is judged when the rider passes its point. Props are built in
  scene space while the node is at the origin; it is in the shift group.
- The autopilot aims at `Race.aim_point` (a little outside the next slalom flag). On the
  title it rides the course again and again. It still clips trees on steep slaloms.
- Tests: autoplay slalom (600 m, seed 31) finished 17 of 21 flags with 2 tree crashes;
  downhill (1.5 km, twisty and steep) 16 of 16, no crashes.

## Trees in the inspector (owner, after round 3)

- Owner: no tree choices for the player; set the trees up in the inspector like the other
  noise terrains (own tree mesh, density). The Trees and Tree style title choices are gone.
- The DownhillTerrain node now lives in `game/main.tscn` with `start_on_ready` off (new in
  DownhillTerrain). Main fills in settings, target and view, then calls `start()`. Its
  inspector shows every terrain export, the Trees group included.
- Density stays `forest_amount` in `mountain.tres`. Detail scales the node's own values
  (`GameSettings.apply_detail`): Medium = as set.
- `--trees` became `--forest=F` for tests. Checked: menu test, gap test, and a run with a
  CylinderMesh as `tree_mesh` ("your tree_mesh").

## Round 5 (owner's next-build list)

- Race start: the rider stands still (`Snowboarder.bolHeld`) on a flat pad until W. The pad
  is new in DownhillTerrain: `course_start_flat`.
- Snow glare: `snow_roughness`, `snow_shine`, `ice_roughness` in DownhillTerrain's Snow
  group (0.9, 0.22, 0.22; the shader had 0.8, 0.35, 0.12).
- Slalom and downhill flag settings, the village and the map are exports on Main (groups
  Slalom, Downhill race, Race start and finish). Race no longer has its own exports, since
  it is made in code. The old per-style arrays became one value times `Race.STYLE_*`.
- Flags are bigger (1.4 slalom, 2.2 downhill) and a little self-lit, so they read in haze.
- Minimap: `game/minimap.gd`, drawn in code, top right, rider facing up.
- Backwards: after `fltFaceForwardDelay` going backwards the board swings round at
  `fltFaceForwardRate`, with the edge grip nearly off so it slides round on its base.
  Leaning swings it at once. Set the rate to 0 to ride switch instead.
- Shift jump: `fltJumpSpeed` 4.5 m/s, about 1.06 m high (ride_test).
- Village: a ring (two rows) round a point 30 m past the finish, gap facing up the course.
  Chalets skip the piste and lift lines.
- Lifts: `game/chairlift.gd` builds one; `game/lifts.gd` keeps them built round the rider.
  DownhillTerrain gives them: the course lift, a village lift (`course_village_lift`), and
  the Lifts group (one per `lift_spacing` square, `lift_chance`), with the trees cut
  under each (`lift_clear`, `keep_clear`). Pylons step off the piste and grow where the
  ground rises between them.
- Checked: headless slalom and downhill runs (no errors; 5 to 8 lifts round the start),
  menu test, ride test.

## Build 6 (16 Dec, owner's next-build list)

- Controls: jump is Space (was Shift), and Space is off brake. Saved keys carry a version
  (`CONTROLS_VERSION` in game_settings.gd); older saved keys are skipped once so the new
  defaults take over. Nothing is on Shift now.
- Editor warnings fixed: integer division in `apply_detail`, unused `_fltAutoSide`, `far`
  renamed `is_far` in the chase camera, `intMode` cast with `as`, unused params prefixed `_`.
- Side trees: `fltPisteTreeMargin` (10 m) on Main sets DownhillTerrain's new
  `course_tree_margin`, so the trees and the forest band start that far past the piste edge.
- Ramps, crevices, rocks: made in DownhillTerrain (see its HANDOFF). On in `mountain.tres`.
  Rocks and crevices are turned off in races unless `bolRocksAndCrevicesInRaces`.
  The rider: `_rocks()` (on the ground and in the air; over the top is fine),
  `_crevice()` (crash when on the ground over the slot), and getting up after either moves to
  a clear spot (`_clear_way` checks trees, rocks and crevices). A crevice always moves you.
- Ramp pop: the board follows a softened ground, which rounds the lip off, so a ramp alone
  barely lifted you (0.15 m/s up at 59 km/h). `fltRampPop` adds 3.5 m/s (scaled by speed)
  along the ground normal when you leave the ground on a ramp. Test: 1.5 to 2.0 s of air, 3 to 5 m
  over the snow, from 50 km/h (it varies with the frame timing).
- Course ramps: Main puts them halfway between two flags (`intSlalomRampEvery`,
  `intDownhillRampEvery`), from `Race.gate_step()` and
  `Race.first_gate()`, which place the flags too.
- Tracks (owner unsure what works; chosen here): thin grooves laid on the snow along the
  racing line, as if three riders went before. `Race.racing_line()`: slalom passes 1.6 m
  outside each flag, eased between flags with a cosine; downhill cuts to the inside of bends
  (smoothed curvature, inside the gates). Strips are SurfaceTool triangle strips, 120 m each,
  `game/tracks.gdshader` (pulled towards the camera so they never sink, fade by distance).
- Autopilot: looks further ahead for rocks the faster it goes, and jumps crevices.
- Getting up after a crevice: `_clear_way` looks for crevices every 2 m down the way (at 7 m
  steps it could step over one and ride straight back in). No clear spot: 12 m uphill.
- Tracks: grooves alone were too faint from the chase camera, so a wide, soft band of
  scraped snow (2.6 m, a little shiny) lies under them and shows 1.6 times as far.
- Checked: `tools/feature_ride_test.gd` (ramp 1.5 s air; slow into a crevice: down, up 12.7 m
  away and clear; jumping it at 55 km/h: clear; rock at 40 km/h: down), freestyle autopilot
  600 s at 5x (9.7 km, 1 crash), slalom and downhill autoplay finish with no crashes,
  ride test, menu test.

## Build 7 (21 Dec, owner's next-build list)

- R opens a card (`Hud.show_confirm`) with the ride stopped behind it. Keep riding has the
  focus, so a stray Enter or Space can't restart. Restart in the pause menu and Again on the
  finish card don't ask.
- Landing: `fltLandingGrace` (Main, passed to the Snowboarder) counts as holding drift after
  every landing. Drift starts full, since easing in takes longer than the grace, then fades
  over half a second. `tools/landing_test.gd`, landing 25 degrees off the travel at 60 km/h:
  the travel swings at 76 degrees/s at most (186 without), the camera at 34 (48 without).
- Village lights: nothing set `night_lights`, and the chalets' plain material ignored it. Main
  now sets it from `lights` in `LOOKS`, and the village has its own shader (same look by day).
- Flag places: one source, `Race.gate_step()` and `Race.first_gate()`, for flags and ramps.

## Build 8 (22 Dec, owner's next-build list)

- Faster terrain loading, all in DownhillTerrain (see "Faster cell building" in its HANDOFF). The
  mountain is the same. Headless on 4 cores: title 4.4 s to 3.6 s, full view 17.2 s to 13.4 s.
- Checked: ride, menu, gap, landing and both feature tests, and autopilot runs in all three modes,
  no crashes. The autopilot misses slalom flags at 5x speed, as it did before this build.

## Build 9 (23 Dec, owner's next-build list)

- The terrain addon is now the same as DownhillTerrain's build 9 (its PR 12, plus the rainbow trees
  fix). New here: the 60 fps target, no cracks between near and far ground, the ground ahead loads
  first. The reasons are in DownhillTerrain's HANDOFF.
- Loading: the 60 fps target also held back building behind the loading screen, where there is nothing
  to keep smooth. Main turns `target_fps` off until `_start()`, then puts back the node's own value.
  Drawn on lavapipe, launch to title: 51 s in build 8, 97 s with the target on, 61 s with this.
- Collision is off here, so the invisible-bump fix changes nothing in this game.
- Checked on 4.5.1: ride, menu, gap, landing and both feature tests, and autopilot runs in all three
  modes. On 4.8: the same tests, Freestyle and Slalom. `feature_shots` pictures of the ramp, crevice
  and rocks look the same as build 8. Not checked: a real GPU, a web export.
- The headless tests read the options saved on this machine, and the menu test changes them: ride and
  gap test results then differ (in build 8 too). Give each run an empty `XDG_DATA_HOME` to compare builds,
  and the gap test `-- --forest=0.62`, or it finds few thick trees.

## Far trees (29 Dec 2026)

Three impostor fixes from NoisyTerrain (its PRs 41 and 51), and one of this terrain's own:

- **No dark rims on small, far trees.** `Image.generate_mipmaps()` averages sRGB values, which darkens every spot where leaves meet gaps.
  The baker's `_add_mipmaps()` draws the smaller copies with `impostor/impostor_mips.gdshader`, which averages light.
- **Right light on far trees in Compatibility (web).** Their normals were read as sRGB. `imp_light()` turns each reading into light
  (`shaders/colour.gdshaderinc`).
- **Far trees lit from the right side.** In `fragment()` a MultiMesh's `MODEL_MATRIX` leaves out each tree's own turn, so the tree's axes
  now come from `vertex()`.
- **Built-in cones face outward.** `DownhillTerrain._cone()` wound its triangles the wrong way. The far conifer and tall pine showed the
  inside of their cones, and the near ones (and the broadleaf's trunk) were lit as if from the other side.

Checked on Godot 4.8 with software rendering, Forward+ and Compatibility, against the real tree model. Not checked: a real graphics card,
a web export.

## Known, not done

- The terrain's rises drop away very steeply on their far side (it was made for flying over,
  not riding), so at speed you can get very big air. Fun, but a snow-specific setting (a
  gentler `rise_drop_share`, lower `rise_height`) may suit better.
- Rock faces are ridden like snow. They could grip less, or throw you.
- The autopilot is simple (fall line, S turns, swings away from trees ahead): it still hits
  the odd tree and goes off big drops.
- No touch controls yet (Downhill Surf's HUD has them, ready to bring over).
- No music, no ride stats card (Downhill Surf has both).
