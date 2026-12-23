extends Node3D
## SnowTime: snowboard down a mountain that never ends.
##
## The mountain is DownhillTerrain with its snowy look (snow, rock, snow-laden trees, frozen
## pools), streamed in cells round a focus point that runs ahead of the rider, so the ground
## ahead is built first and the cells left behind are let go. Its floating origin shifts the
## whole world back near zero as you go (sideways and down), so the ride can go on forever.
## The clouds and haze follow the slope down (DownhillTerrainAtmosphere).
##
## The title screen is the same world: the rider cruises down on autopilot while the camera
## circles them. Ride hands over the controls where they are; a different mountain (seed,
## slope or play mode) reloads the scene and starts riding at once.
##
## Command line (after --): --autoplay (ride on autopilot, no title), --seconds=N (quit after
## N seconds of riding, printing the run), --fast=N (time scale), --seed=N, --forest=0..1 (forest_amount, for tests), --slope=0..3 (3 = stylised),
## --time=0..5 (0 = match my clock), --camera=0..4, --mode=0..2 (freestyle,
## slalom, downhill race), --length=0..2, --style=0..3,
## --shots=DIR (a shot of the title, then screenshots every few seconds of riding on
## autopilot, with --shot-every=S; needs a display), --noclouds.

enum State { LOADING, TITLE, RIDING, MENU }

## The terrain settings every run starts from (DownhillTerrainSettings: slope, the valley's
## wander, ledges, rises, hills, frozen pools, snow, how much forest: forest_amount under
## Ground). Edit game/mountain.tres in the inspector. The title screen's Slope then sets the
## tilt on a copy ("Stylised" keeps this file's), and its Mountain sets the seed. The trees
## themselves (your own mesh, style, grid, height) are on the DownhillTerrain node below Main.
@export var resMountain: DownhillTerrainSettings
## The title screen draws only the nearest big cells (a quick start), in thick haze, with
## the camera close in; Ride widens the view to the Detail setting.
@export var intTitleViewCells := 1
## On the title only the ground within this many metres of the rider gets fine cells (the
## rest stays coarse, hidden in the haze), so it is ready quickly.
@export var fltTitleViewRadius := 500.0
@export var fltTitleFog := 0.0022
@export_group("Your own models")
## Your own rider and board, instead of the built-in ones: drop an imported model (a .glb,
## .gltf or .blend scene, or any PackedScene) or a Mesh in here. Line them up with the turn,
## scale and offset. See "Your own rider and board" in the README for which way they face
## and where their origins go.
@export var resRiderScene: PackedScene
@export var resRiderMesh: Mesh
@export var fltRiderYaw := 0.0
@export var fltRiderScale := 1.0
@export var vc3RiderOffset := Vector3.ZERO
@export var resBoardScene: PackedScene
@export var resBoardMesh: Mesh
@export var fltBoardYaw := 0.0
@export var fltBoardScale := 1.0
## How high the rider's feet stand above the board's origin.
@export var fltDeckHeight := 0.03
@export_group("Landing")
## Seconds after every landing that ride as if you held drift (Ctrl), so the board and camera
## ease round to your new line instead of snapping to it. 0 = off.
@export_range(0.0, 1.0, 0.05, "suffix:s") var fltLandingGrace := 0.2
@export_group("Slalom")
## Metres between flags along the course, and how far each flag stands from the line (the
## course style scales both: see Race.STYLE_*). Further apart and closer in is easier and
## faster; closer together and further out is harder and slower.
@export_range(10.0, 80.0, 0.5, "suffix:m") var fltSlalomSpacing := 26.0
@export_range(1.0, 15.0, 0.1, "suffix:m") var fltSlalomOffset := 5.5
## Flag size: 1 = a real slalom gate (a 2.4 m pole).
@export_range(0.5, 4.0, 0.05) var fltSlalomFlagSize := 1.4
@export_group("Downhill race")
## The gap between a gate's two flags, and metres between gates (the course style scales both).
@export_range(6.0, 60.0, 0.5, "suffix:m") var fltGateWidth := 26.0
@export_range(30.0, 300.0, 1.0, "suffix:m") var fltGateSpacing := 100.0
## Flag size: 1 = a real gate (a 2.4 m pole). Bigger reads better from far off.
@export_range(0.5, 5.0, 0.05) var fltDownhillFlagSize := 2.2
@export_group("Race start and finish")
## The village round the finish: how far past the finish line its middle is, and its radius.
@export_range(0.0, 200.0, 1.0, "suffix:m") var fltVillageAhead := 30.0
@export_range(40.0, 200.0, 1.0, "suffix:m") var fltVillageRadius := 80.0
## The top-down map in the corner (Slalom and Downhill race): on or off, and how many metres
## from its middle to its rim (the downhill race shows fltMinimapDownhillScale times further).
@export var bolMinimap := true
@export_range(40.0, 600.0, 5.0, "suffix:m") var fltMinimapRange := 140.0
@export_range(1.0, 4.0, 0.1) var fltMinimapDownhillScale := 2.4
@export_group("Piste, ramps and tracks")
## Open snow (metres) between the piste's edge and the trees along it, so the camera has room
## when you ride along the edge. About one tree's width.
@export_range(0.0, 40.0, 0.5, "suffix:m") var fltPisteTreeMargin := 10.0
## Snow ramps on the piste, beside the line (so they are a choice): one every this many
## flag or gate gaps, halfway between two (0 = none), and metres from the piste's middle.
@export_range(0, 20) var intSlalomRampEvery := 5
@export_range(0, 20) var intDownhillRampEvery := 2
@export_range(0.0, 30.0, 0.5, "suffix:m") var fltSlalomRampOffset := 11.0
@export_range(0.0, 40.0, 0.5, "suffix:m") var fltDownhillRampOffset := 10.0
## Tracks in the snow along the racing line (round the slalom flags, through the downhill
## gates), as if riders had been down before you: a wide band of scraped snow with board
## grooves in it. On or off, how many grooves, how strong, and how far off the grooves fade
## out (the band shows 1.6 times as far).
@export var bolTracks := true
@export_range(1, 6) var intTrackCount := 3
@export_range(0.0, 1.0) var fltTrackStrength := 0.7
@export_range(20.0, 400.0, 5.0, "suffix:m") var fltTrackFade := 150.0
@export_group("Freestyle")
## Rocks and crevices are set in game/mountain.tres (Rocks and Crevices groups) and show in
## Freestyle. Turn this on to keep them in Slalom and the Downhill race too (off the piste).
@export var bolRocksAndCrevicesInRaces := false
@export_group("Chairlifts")
## Lifts are built round the rider within this many metres: the course's lift and its village
## lift in a race, and the lifts across the mountain everywhere (turn those on, and set how
## many, in game/mountain.tres: the Lifts group).
@export_range(300.0, 5000.0, 50.0, "suffix:m") var fltLiftRadius := 1800.0
## Seconds a chair takes per metre, metres between chairs, and pylon height.
@export var fltChairSpeed := 2.6
@export var fltChairSpacing := 24.0
@export var fltPylonHeight := 11.0
@export_group("")
## How far ahead of the rider the terrain's focus runs, in seconds of travel (capped).
@export var fltFocusSeconds := 2.5
@export var fltFocusMax := 70.0
## Lean from a stick: a soft curve, so a small push leans a little (keys still lean fully).
@export_range(1.0, 3.0) var fltStickResponse := 1.6

var state := State.LOADING
var nodTerrain: DownhillTerrain
var nodRider: Snowboarder
var nodCamera: ChaseCamera
var nodClouds: DownhillCloudRenderer
var nodAtmosphere: DownhillTerrainAtmosphere
var nodHud: Hud
var nodAudio: RideAudio
## The race (Slalom or Downhill race), or null in Freestyle.
var nodRace: Race
var nodLifts: Lifts
var nodMinimap: Minimap

var _nodFocus: Node3D
var _nodSun: DirectionalLight3D
var _nodWorld: WorldEnvironment
var _nodSnow: CPUParticles3D
var _dicBuilt := {}
var _vc2LookDrag := Vector2.ZERO
var _bolAutoplay := false
var _fltQuitAfter := -1.0
var _strShotsDir := ""
var _fltShotEvery := 6.0
var _fltNextShot := 2.0
var _intShot := 0
var _fltReport := 0.0
var _intShifts := 0
var _intLanded := 0
var _bolWasAir := false
var _fltLoadClock := 0.0
var _intTargetFps := 60 # The terrain's own target_fps, held back while loading.
var _fltTitleShot := 0.0
var _bolLoadShot := false
var _intViewCells := 5
var _fltFogNow := -1.0
var _fltFogTarget := 0.00005
var _fltClockCheck := 0.0
var _fltForestTest := -1.0
var _fltSinceFinish := -1.0 # Seconds since the finish line (-1: not finished).
var _bolCardShown := false
var _dicFinish := {}


func _ready() -> void:
	for strArg in OS.get_cmdline_user_args():
		if strArg == "--autoplay":
			_bolAutoplay = true
		elif strArg.begins_with("--seconds="):
			_fltQuitAfter = float(strArg.trim_prefix("--seconds="))
		elif strArg.begins_with("--fast="):
			Engine.time_scale = float(strArg.trim_prefix("--fast="))
		elif strArg.begins_with("--seed="):
			GameSettings.ride_seed = int(strArg.trim_prefix("--seed="))
		elif strArg.begins_with("--slope="):
			GameSettings.slope = clampi(int(strArg.trim_prefix("--slope=")), 0, GameSettings.SLOPE_NAMES.size() - 1)
		elif strArg.begins_with("--forest="):
			_fltForestTest = float(strArg.trim_prefix("--forest="))
		elif strArg.begins_with("--mode="):
			GameSettings.play_mode = clampi(int(strArg.trim_prefix("--mode=")), 0, GameSettings.PLAY_NAMES.size() - 1)
		elif strArg.begins_with("--length="):
			GameSettings.course_length = clampi(int(strArg.trim_prefix("--length=")), 0, 2)
		elif strArg.begins_with("--style="):
			GameSettings.course_style = clampi(int(strArg.trim_prefix("--style=")), 0, 3)
		elif strArg.begins_with("--time="):
			GameSettings.time_of_day = clampi(int(strArg.trim_prefix("--time=")), 0, GameSettings.TIME_NAMES.size() - 1)
		elif strArg.begins_with("--camera="):
			GameSettings.camera_style = clampi(int(strArg.trim_prefix("--camera=")), 0, GameSettings.CAMERA_NAMES.size() - 1)
		elif strArg.begins_with("--shots="):
			_strShotsDir = strArg.trim_prefix("--shots=")
			DirAccess.make_dir_recursive_absolute(_strShotsDir)
		elif strArg.begins_with("--shot-every="):
			_fltShotEvery = float(strArg.trim_prefix("--shot-every="))
	_nodSun = $Sun
	_nodWorld = $WorldEnvironment
	_build_world()
	nodHud = Hud.new()
	add_child(nodHud)
	nodHud.ride_pressed.connect(_on_ride_pressed)
	nodHud.resume_pressed.connect(_resume)
	nodHud.restart_pressed.connect(_restart)
	nodHud.new_mountain_pressed.connect(func() -> void:
		GameSettings.ride_seed += 1
		_reload(true))
	nodHud.title_pressed.connect(_to_title)
	nodHud.next_mountain_pressed.connect(func() -> void:
		GameSettings.ride_seed += 1
		_reload(true))
	nodHud.set_loading(true, "Building the mountain…", GameSettings.first_load)
	nodHud.show_title(false)
	nodRider.visible = false
	nodAudio = RideAudio.new()
	add_child(nodAudio)
	GameSettings.changed.connect(_apply_look)
	_apply_look()
	nodTerrain.progress.connect(func(intDone: int, intTotal: int) -> void:
		if state == State.LOADING:
			nodHud.set_loading(true, "Building the mountain… %d%%" % int(100.0 * intDone / maxf(intTotal, 1.0)), GameSettings.first_load))
	nodTerrain.origin_shifted.connect(_on_origin_shifted)


## Terrain, clouds, haze, rider and camera, from the choices in GameSettings.
func _build_world() -> void:
	if resMountain == null:
		resMountain = load("res://game/mountain.tres")
	var resSettings := resMountain.duplicate(true) as DownhillTerrainSettings
	resSettings.ensure_defaults()
	resSettings.seed = GameSettings.ride_seed
	if GameSettings.slope != GameSettings.Slope.STYLISED:
		resSettings.tilt_degrees = GameSettings.SLOPE_DEGREES[GameSettings.slope]
		# Steeper mountains need taller hills to still have hills (see DownhillTerrain's README).
		resSettings.detail_height = lerpf(420.0, 620.0, clampf((resSettings.tilt_degrees - 12.0) / 15.0, 0.0, 1.0))
	if _fltForestTest >= 0.0:
		resSettings.forest_amount = _fltForestTest
	if GameSettings.is_race():
		_set_course(resSettings)
		if not bolRocksAndCrevicesInRaces:
			resSettings.rocks = false
			resSettings.crevices = false
	_dicBuilt = _built_key()

	_nodFocus = Node3D.new()
	_nodFocus.name = "TerrainFocus"
	add_child(_nodFocus)

	# The terrain node is in main.tscn, so its trees (your own tree_mesh, the built-in style,
	# grid, heights, impostors) and the rest are set in the inspector. It waits
	# (start_on_ready off) for the settings and focus from here.
	nodTerrain = get_node_or_null("DownhillTerrain") as DownhillTerrain
	if nodTerrain == null:
		nodTerrain = DownhillTerrain.new()
		nodTerrain.name = "DownhillTerrain"
		nodTerrain.start_on_ready = false
		# The board rides on the terrain's heights, not physics, so no collision is built.
		nodTerrain.collision = false
		# Endless descent: let go of cells soon after they fall behind.
		nodTerrain.keep_distance_factor = 1.5
		nodTerrain.cache_memory_mb = 60.0
		add_child(nodTerrain)
	nodTerrain.settings = resSettings
	nodTerrain.target = _nodFocus
	GameSettings.apply_detail(nodTerrain)
	_intViewCells = nodTerrain.view_cells
	# Straight into a ride: the full view now. The title: a small patch first.
	var bolStraightOn := GameSettings.ride_on_load or _bolAutoplay
	nodTerrain.view_cells = _intViewCells if bolStraightOn else mini(intTitleViewCells, _intViewCells)
	nodTerrain.view_radius = 0.0 if bolStraightOn else fltTitleViewRadius
	# Nothing to keep smooth behind the loading screen: build at full speed, then _start() puts it back.
	_intTargetFps = nodTerrain.target_fps
	nodTerrain.target_fps = 0
	nodTerrain.start()

	if DisplayServer.get_name() != "headless" and not OS.get_cmdline_user_args().has("--noclouds"):
		nodClouds = DownhillCloudRenderer.new()
		nodClouds.name = "Clouds"
		nodClouds.resCloudData = load("res://addons/downhill_terrain/clouds/baked/cloud_data.res")
		add_child(nodClouds)
		nodClouds.nodSun = _nodSun

	nodAtmosphere = DownhillTerrainAtmosphere.new()
	nodAtmosphere.name = "Atmosphere"
	nodAtmosphere.terrain = nodTerrain
	nodAtmosphere.clouds = nodClouds
	nodAtmosphere.world_environment = _nodWorld
	add_child(nodAtmosphere)

	nodRider = Snowboarder.new()
	nodRider.name = "Snowboarder"
	nodRider.resRiderScene = resRiderScene
	nodRider.resRiderMesh = resRiderMesh
	nodRider.fltRiderYaw = fltRiderYaw
	nodRider.fltRiderScale = fltRiderScale
	nodRider.vc3RiderOffset = vc3RiderOffset
	nodRider.resBoardScene = resBoardScene
	nodRider.resBoardMesh = resBoardMesh
	nodRider.fltBoardYaw = fltBoardYaw
	nodRider.fltBoardScale = fltBoardScale
	nodRider.fltDeckHeight = fltDeckHeight
	nodRider.fltLandingGrace = fltLandingGrace
	add_child(nodRider)
	nodRider.setup(nodTerrain)
	nodRider.crashed.connect(func() -> void: print("[SnowTime] down in the snow: %s (%d so far)" % [nodRider.strCrashReason, nodRider.intCrashes]))
	nodRider.moved_to_gap.connect(func() -> void:
		print("[SnowTime] up again in a gap in the trees")
		if nodCamera != null:
			nodCamera.snap())

	nodCamera = ChaseCamera.new()
	nodCamera.name = "ChaseCamera"
	nodCamera.rider = nodRider
	nodCamera.near = 0.15
	nodCamera.far = 40000.0
	add_child(nodCamera)
	nodCamera.current = true
	nodCamera.style = GameSettings.camera_style as ChaseCamera.Style
	if nodClouds != null:
		nodClouds.nodCamera = nodCamera
	print("[SnowTime] mountain %d: %s slope (%.0f degrees, valley wander %.0f degrees), forest %.2f, %s detail" % [
		GameSettings.ride_seed, GameSettings.SLOPE_NAMES[GameSettings.slope], resSettings.tilt_degrees, resSettings.wander_degrees,
		resSettings.forest_amount, GameSettings.DETAIL_NAMES[GameSettings.detail]])


## The sky for each time of day: sun elevation and azimuth (degrees from downhill), sun
## colour and energy, sky top and horizon, the sky's own brightness, and how far the village
## lights are on (0 to 1). NIGHT's "sun" is the moon. CLOCK blends these by the local time
## (CLOCK_KEYS), as Marble's "Match my clock" does.
const LOOKS := {
	GameSettings.TimeOfDay.MORNING: {"elev": 14.0, "azim": 120.0, "sun": Color(1.0, 0.86, 0.7), "energy": 1.0,
		"top": Color(0.36, 0.52, 0.8), "horizon": Color(0.86, 0.82, 0.84), "sky": 1.0, "lights": 0.0},
	GameSettings.TimeOfDay.MIDDAY: {"elev": 52.0, "azim": 150.0, "sun": Color(1.0, 0.98, 0.94), "energy": 1.15,
		"top": Color(0.3, 0.5, 0.84), "horizon": Color(0.74, 0.82, 0.92), "sky": 1.0, "lights": 0.0},
	GameSettings.TimeOfDay.AFTERNOON: {"elev": 30.0, "azim": 210.0, "sun": Color(1.0, 0.94, 0.84), "energy": 1.2,
		"top": Color(0.32, 0.5, 0.82), "horizon": Color(0.8, 0.84, 0.9), "sky": 1.0, "lights": 0.0},
	GameSettings.TimeOfDay.SUNSET: {"elev": 5.0, "azim": 235.0, "sun": Color(1.0, 0.62, 0.38), "energy": 0.9,
		"top": Color(0.3, 0.36, 0.62), "horizon": Color(0.98, 0.7, 0.52), "sky": 0.9, "lights": 0.75},
	GameSettings.TimeOfDay.NIGHT: {"elev": 40.0, "azim": 190.0, "sun": Color(0.62, 0.72, 1.0), "energy": 0.32,
		"top": Color(0.02, 0.04, 0.12), "horizon": Color(0.1, 0.14, 0.26), "sky": 0.35, "lights": 1.0},
}
## Match my clock: [hour, look] over the day, blended in between.
const CLOCK_KEYS := [[0.0, GameSettings.TimeOfDay.NIGHT], [5.0, GameSettings.TimeOfDay.NIGHT],
	[7.0, GameSettings.TimeOfDay.MORNING], [10.5, GameSettings.TimeOfDay.MIDDAY], [14.0, GameSettings.TimeOfDay.MIDDAY],
	[16.0, GameSettings.TimeOfDay.AFTERNOON], [18.0, GameSettings.TimeOfDay.SUNSET], [19.3, GameSettings.TimeOfDay.SUNSET],
	[20.8, GameSettings.TimeOfDay.NIGHT], [24.0, GameSettings.TimeOfDay.NIGHT]]


## The look for a time-of-day choice (for CLOCK, the blend for `fltHour`, or now).
static func look_for(intChoice: int, fltHour := -1.0) -> Dictionary:
	if intChoice != GameSettings.TimeOfDay.CLOCK:
		return LOOKS.get(intChoice, LOOKS[GameSettings.TimeOfDay.MIDDAY])
	if fltHour < 0.0:
		var dicNow := Time.get_time_dict_from_system()
		fltHour = float(dicNow.hour) + float(dicNow.minute) / 60.0
	for intI in CLOCK_KEYS.size() - 1:
		var arrA: Array = CLOCK_KEYS[intI]
		var arrB: Array = CLOCK_KEYS[intI + 1]
		if fltHour >= float(arrA[0]) and fltHour <= float(arrB[0]):
			var fltF := (fltHour - float(arrA[0])) / maxf(float(arrB[0]) - float(arrA[0]), 0.001)
			return _blend_look(LOOKS[arrA[1]], LOOKS[arrB[1]], smoothstep(0.0, 1.0, fltF))
	return LOOKS[GameSettings.TimeOfDay.NIGHT]


static func _blend_look(dicA: Dictionary, dicB: Dictionary, fltF: float) -> Dictionary:
	var dicOut := {}
	for strKey: String in dicA:
		if dicA[strKey] is Color:
			dicOut[strKey] = (dicA[strKey] as Color).lerp(dicB[strKey], fltF)
		elif strKey == "azim":
			dicOut[strKey] = rad_to_deg(lerp_angle(deg_to_rad(dicA[strKey]), deg_to_rad(dicB[strKey]), fltF))
		else:
			dicOut[strKey] = lerpf(dicA[strKey], dicB[strKey], fltF)
	return dicOut


## What the mountain was built from: a change to any of these needs a new mountain.
func _built_key() -> Dictionary:
	var dicKey := {"seed": GameSettings.ride_seed, "slope": GameSettings.slope, "mode": GameSettings.play_mode}
	if GameSettings.is_race():
		dicKey.length = GameSettings.course_length
		dicKey.style = GameSettings.course_style
	return dicKey


## The race course on the terrain settings, from the play mode, length and style.
## Slalom: a narrow piste on the chosen slope, swinging more as the style gets twistier.
## Downhill race: a wide piste whose style sets the slope too, from gentle and light to wild.
func _set_course(resSettings: DownhillTerrainSettings) -> void:
	var intStyle := clampi(GameSettings.course_style, 0, 3)
	resSettings.course = true
	resSettings.course_start = Vector2.ZERO
	if GameSettings.play_mode == GameSettings.PlayMode.SLALOM:
		resSettings.course_length = GameSettings.SLALOM_LENGTHS[GameSettings.course_length]
		resSettings.course_width = 34.0
		resSettings.course_swing = [8.0, 16.0, 26.0, 36.0][intStyle]
		resSettings.course_swing_length = [420.0, 320.0, 240.0, 180.0][intStyle]
		resSettings.course_forest_band = 30.0
	else:
		resSettings.course_length = GameSettings.DOWNHILL_LENGTHS[GameSettings.course_length]
		resSettings.course_width = 64.0
		resSettings.course_swing = [15.0, 35.0, 60.0, 85.0][intStyle]
		resSettings.course_swing_length = [520.0, 380.0, 280.0, 210.0][intStyle]
		resSettings.course_forest_band = 34.0
		resSettings.tilt_degrees = [12.0, 17.0, 22.0, 27.0][intStyle]
		resSettings.detail_height = lerpf(420.0, 620.0, clampf((resSettings.tilt_degrees - 12.0) / 15.0, 0.0, 1.0))
	resSettings.course_tree_margin = fltPisteTreeMargin
	# Ramps halfway between two flags (or gates), every few gaps (Race says where the flags are).
	var bolSlalom := GameSettings.play_mode == GameSettings.PlayMode.SLALOM
	var intEvery := intSlalomRampEvery if bolSlalom else intDownhillRampEvery
	resSettings.course_ramp_spacing = 0.0
	if intEvery > 0:
		var intStep := Race.gate_step(bolSlalom, intStyle, fltSlalomSpacing if bolSlalom else fltGateSpacing)
		resSettings.course_ramp_spacing = float(intStep * intEvery) * Race.POINT_STEP
		resSettings.course_ramp_first = (float(Race.first_gate(intStep)) + float(intStep) * (float(intEvery) - 0.5)) * Race.POINT_STEP
		resSettings.course_ramp_offset = fltSlalomRampOffset if bolSlalom else fltDownhillRampOffset


## Time of day and weather (live), and the camera style.
func _apply_look() -> void:
	var dicLook := look_for(GameSettings.time_of_day)
	_nodSun.rotation_degrees = Vector3(-float(dicLook.elev), float(dicLook.azim), 0.0)
	_nodSun.light_color = dicLook.sun
	_nodSun.light_energy = dicLook.energy
	var resSky := _nodWorld.environment.sky.sky_material as ProceduralSkyMaterial
	var bolSnowing := GameSettings.weather == GameSettings.Weather.SNOWING
	var colTop: Color = dicLook.top
	var colHorizon: Color = dicLook.horizon
	if bolSnowing:
		# Overcast: greyer, by the same share whatever the light (so night stays dark).
		var fltGrey := colHorizon.get_luminance()
		colTop = colTop.lerp(Color(fltGrey, fltGrey * 1.03, fltGrey * 1.08), 0.6)
		colHorizon = colHorizon.lerp(Color(fltGrey, fltGrey * 1.02, fltGrey * 1.05) * 1.1, 0.6)
		_nodSun.light_energy *= 0.55
	resSky.sky_top_color = colTop
	resSky.sky_horizon_color = colHorizon
	resSky.ground_horizon_color = colHorizon
	resSky.energy_multiplier = dicLook.sky
	RenderingServer.global_shader_parameter_set("night_lights", dicLook.lights)
	_nodWorld.environment.ambient_light_energy = lerpf(0.35, 1.0, clampf(float(dicLook.sky), 0.0, 1.0))
	if nodAtmosphere != null:
		_fltFogTarget = 0.00035 if bolSnowing else 0.00005
	_set_snowfall(900 if bolSnowing else 0)
	if nodCamera != null:
		nodCamera.style = GameSettings.camera_style as ChaseCamera.Style


## Snow drifting down round the camera (from Downhill Surf; `intAmount` flakes, 0 = none).
func _set_snowfall(intAmount: int) -> void:
	if _nodSnow == null:
		_nodSnow = CPUParticles3D.new()
		var resFlake := SphereMesh.new() # round flakes (a few faces each)
		resFlake.radius = 0.05
		resFlake.height = 0.1
		resFlake.radial_segments = 6
		resFlake.rings = 3
		var resMat := StandardMaterial3D.new()
		resMat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		resMat.vertex_color_use_as_albedo = true
		resMat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		resFlake.material = resMat
		_nodSnow.mesh = resFlake
		_nodSnow.local_coords = false
		_nodSnow.lifetime = 4.0
		_nodSnow.preprocess = 4.0
		_nodSnow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_nodSnow.emission_box_extents = Vector3(18.0, 6.0, 18.0)
		_nodSnow.direction = Vector3(0.3, -1.0, 0.1)
		_nodSnow.spread = 25.0
		_nodSnow.initial_velocity_min = 0.8
		_nodSnow.initial_velocity_max = 1.6
		_nodSnow.gravity = Vector3(0, -0.6, 0)
		_nodSnow.scale_amount_min = 0.6
		_nodSnow.scale_amount_max = 1.5
		_nodSnow.color = Color(1, 1, 1, 0.85)
		_nodSnow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_nodSnow.position = Vector3(0, 6.0, -10.0)
		nodCamera.add_child(_nodSnow)
	_nodSnow.emitting = intAmount > 0
	_nodSnow.visible = intAmount > 0
	if intAmount > 0:
		_nodSnow.amount = intAmount


func _on_origin_shifted(vc3Offset: Vector3) -> void:
	# The terrain has moved the rider and the focus (shift group, target); the camera keeps
	# its own memory of where things were.
	nodCamera.shift(vc3Offset)
	_intShifts += 1
	print("[SnowTime] floating origin shifted by %s (now at %s)" % [vc3Offset, nodTerrain.get_origin()])


# --- States ----------------------------------------------------------------------------------

func _start() -> void:
	# The mountain is ready: put the rider at the top, then the title (or straight on).
	GameSettings.first_load = false
	nodRider.bolGapAfterTree = not GameSettings.is_race() # Freestyle only
	if GameSettings.is_race():
		nodRace = Race.new()
		nodRace.fltSlalomSpacing = fltSlalomSpacing
		nodRace.fltSlalomOffset = fltSlalomOffset
		nodRace.fltSlalomFlagSize = fltSlalomFlagSize
		nodRace.fltGateWidth = fltGateWidth
		nodRace.fltGateSpacing = fltGateSpacing
		nodRace.fltDownhillFlagSize = fltDownhillFlagSize
		nodRace.fltVillageAhead = fltVillageAhead
		nodRace.fltVillageRadius = fltVillageRadius
		nodRace.bolTracks = bolTracks
		nodRace.intTrackCount = intTrackCount
		nodRace.fltTrackStrength = fltTrackStrength
		nodRace.fltTrackFade = fltTrackFade
		add_child(nodRace)
		nodRace.setup(nodTerrain, GameSettings.play_mode, GameSettings.course_style)
		nodRace.finished.connect(_on_race_finished)
		nodRider.cllRejoin = nodRace.rejoin
		nodRace.gate_passed.connect(func(bolMade: bool) -> void:
			if state == State.RIDING:
				nodHud.flash_gate(bolMade))
		if bolMinimap:
			nodMinimap = Minimap.new()
			nodMinimap.nodRace = nodRace
			nodMinimap.nodRider = nodRider
			nodMinimap.fltRange = fltMinimapRange * (fltMinimapDownhillScale if GameSettings.play_mode == GameSettings.PlayMode.DOWNHILL else 1.0)
			nodHud.add_minimap(nodMinimap)
		_to_race_start()
	else:
		nodRider.place_at(Vector3.ZERO)
	nodLifts = Lifts.new()
	nodLifts.fltBuildRadius = fltLiftRadius
	nodLifts.fltChairSpeed = fltChairSpeed
	nodLifts.fltChairSpacing = fltChairSpacing
	nodLifts.fltPylonHeight = fltPylonHeight
	add_child(nodLifts)
	nodLifts.setup(nodTerrain)
	nodLifts.fill(nodRider.global_position)
	nodRider.visible = true
	nodRider.bolRiding = true
	nodCamera.snap()
	nodTerrain.target_fps = _intTargetFps
	nodHud.set_loading(false)
	if GameSettings.ride_on_load or _bolAutoplay:
		GameSettings.ride_on_load = false
		_begin_ride()
	else:
		state = State.TITLE
		nodRider.bolAutopilot = true
		nodRider.fltAutoSpeed = 9.0
		nodHud.show_title(true)
		nodHud.show_riding(false)
	print("[SnowTime] mountain ready in %.1f s" % _fltLoadClock)


func _on_ride_pressed() -> void:
	GameSettings.save_settings()
	if _built_key() != _dicBuilt:
		_reload(true)
		return
	_begin_ride()


func _begin_ride() -> void:
	state = State.RIDING
	nodRider.bolAutopilot = _bolAutoplay
	nodRider.fltAutoSpeed = 16.0
	if nodRace != null:
		_to_race_start()
		nodRider.fltAutoSpeed = 22.0 if GameSettings.play_mode == GameSettings.PlayMode.DOWNHILL else 10.0
	nodRider.reset_stats()
	if nodTerrain.view_cells != _intViewCells or nodTerrain.view_radius > 0.0:
		nodTerrain.view_radius = 0.0
		nodTerrain.set_view_cells(_intViewCells) # the whole mountain now
	nodHud.show_title(false)
	nodHud.show_riding(true)
	nodCamera.snap()


## Back to the top of the course: flags up, clock reset, the rider stood at the start.
func _to_race_start() -> void:
	nodRace.reset()
	nodRider.place_at(nodRace.start_position())
	nodRider.fltHeading = nodRace.start_heading()
	nodRider.vc3Velocity = Vector3.ZERO
	nodRider.bolHeld = true # stood still on the start's flat until W
	nodRider.reset_stats()
	_fltSinceFinish = -1.0
	_bolCardShown = false
	nodHud.hide_finish()
	nodCamera.snap()


func _on_race_finished(dicStats: Dictionary) -> void:
	_fltSinceFinish = 0.0
	if state != State.RIDING:
		return
	var strKey := "%s-%d-%d-%d" % [GameSettings.PLAY_NAMES[GameSettings.play_mode], _dicBuilt.seed, GameSettings.course_length, GameSettings.course_style]
	dicStats.best = GameSettings.best_time(strKey)
	dicStats.new_best = GameSettings.record_time(strKey, dicStats.total)
	dicStats.seed = _dicBuilt.seed
	_dicFinish = dicStats
	print("[SnowTime] finished: %.2f s + %d missed = %.2f s, %d / %d flags, top %.0f km/h, %d crashes%s" % [
		dicStats.time, dicStats.missed, dicStats.total, dicStats.made, dicStats.gates, dicStats.top_kmh, dicStats.crashes,
		" (new best)" if dicStats.new_best else ""])


## After the finish: brake to a stop on the run-out in front of the village, then the card.
func _after_finish(fltDelta: float) -> void:
	_fltSinceFinish += fltDelta
	if state == State.RIDING and not _bolAutoplay:
		nodRider.bolAutopilot = false
		var vc3To := nodRace.stop_position() - nodRider.global_position
		var fltWant := atan2(-vc3To.x, -vc3To.z)
		nodRider.fltInputLean = clampf(-wrapf(fltWant - nodRider.fltHeading, -PI, PI) * 1.5, -0.6, 0.6)
		nodRider.fltInputBrake = clampf(0.25 + _fltSinceFinish * 0.25, 0.0, 1.0)
		nodRider.fltInputPush = 0.0
		nodRider.fltInputDrift = 0.0
	if not _bolCardShown and (nodRider.fltSpeed < 1.0 or _fltSinceFinish > 7.0) and state == State.RIDING:
		_bolCardShown = true
		nodHud.show_finish(_dicFinish)
		if _fltQuitAfter > 0.0:
			_fltQuitAfter = nodRider.fltRideTime + 2.5 # test runs: done
		if _strShotsDir != "":
			get_tree().create_timer(1.6).timeout.connect(func() -> void:
				get_viewport().get_texture().get_image().save_png("%s/finish.png" % _strShotsDir))


func _reload(bolRide: bool) -> void:
	GameSettings.ride_on_load = bolRide
	GameSettings.save_settings()
	get_tree().paused = false
	get_tree().reload_current_scene()


## Restart: a race goes back to its start at once; Freestyle builds the mountain again.
func _restart() -> void:
	if nodRace != null:
		nodHud.close_menu()
		get_tree().paused = false
		state = State.RIDING
		_to_race_start()
		nodRider.bolAutopilot = _bolAutoplay
		nodHud.show_riding(true)
		return
	_reload(true)


## R: the ride waits while a card asks if you're sure.
func _ask_restart() -> void:
	if state != State.RIDING:
		return
	state = State.MENU
	nodHud.show_confirm()


func _pause() -> void:
	if state != State.RIDING:
		return
	state = State.MENU
	nodHud.show_menu("%s · Mountain %d · %s slope · %s · %s" % [GameSettings.PLAY_NAMES[_dicBuilt.mode], _dicBuilt.seed, GameSettings.SLOPE_NAMES[_dicBuilt.slope],
		GameSettings.TIME_NAMES[GameSettings.time_of_day], GameSettings.WEATHER_NAMES[GameSettings.weather]])


func _resume() -> void:
	if state != State.MENU:
		return
	nodHud.close_menu()
	state = State.RIDING
	_apply_look()


func _to_title() -> void:
	nodHud.close_menu()
	nodHud.hide_finish()
	if nodRace != null:
		_to_race_start()
	state = State.TITLE
	nodRider.bolAutopilot = true
	nodRider.fltAutoSpeed = 9.0
	nodHud.show_riding(false)
	nodHud.show_title(true)
	nodCamera.snap()


# --- Input and the frame --------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	# Looking around while down in the snow: drag with any mouse button, or a finger.
	if nodRider != null and nodRider.mode == Snowboarder.Mode.OFF:
		if event is InputEventMouseMotion and event.button_mask != 0:
			_vc2LookDrag += event.relative * 0.005
		elif event is InputEventScreenDrag:
			_vc2LookDrag += event.relative * 0.006
	if event.is_action_pressed("pause"):
		if state == State.RIDING:
			_pause()
		elif state == State.MENU and not nodHud.back():
			_resume()
		elif state == State.TITLE:
			nodHud.back()
		return
	if event.is_action_pressed("camera") and state == State.RIDING:
		nodCamera.style = ((nodCamera.style + 1) % GameSettings.CAMERA_NAMES.size()) as ChaseCamera.Style
		GameSettings.camera_style = nodCamera.style
		GameSettings.save_settings()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_F3:
			nodHud.bolDebugVisible = not nodHud.bolDebugVisible
		KEY_M:
			nodAudio.set_muted(not nodAudio.muted)
		KEY_R:
			_ask_restart()
		KEY_N:
			if state == State.RIDING:
				GameSettings.ride_seed += 1
				_reload(true)


func _stick_curve(fltValue: float) -> float:
	return signf(fltValue) * pow(absf(fltValue), fltStickResponse)


func _process(fltDelta: float) -> void:
	_update_fog(fltDelta)
	if GameSettings.time_of_day == GameSettings.TimeOfDay.CLOCK:
		# Match my clock: the light moves on with the time.
		_fltClockCheck += fltDelta
		if _fltClockCheck > 30.0:
			_fltClockCheck = 0.0
			_apply_look()
	if state == State.LOADING:
		nodCamera.sky_wait(fltDelta)
		_fltLoadClock += fltDelta
		if _strShotsDir != "" and _fltLoadClock > 3.0 and not _bolLoadShot:
			_bolLoadShot = true
			get_viewport().get_texture().get_image().save_png("%s/loading.png" % _strShotsDir)
		if nodTerrain.is_ready() and not nodTerrain.is_loading() and _fltLoadClock > 0.5:
			_start()
		return
	if state == State.MENU:
		nodAudio.update(fltDelta, 0.0, false)
		return
	if state == State.RIDING and not nodRider.bolAutopilot:
		var fltLean := clampf(_stick_curve(Input.get_axis("lean_left", "lean_right")), -1.0, 1.0)
		nodRider.fltInputLean = fltLean
		nodRider.fltInputBrake = clampf(Input.get_action_strength("brake"), 0.0, 1.0)
		nodRider.fltInputPush = clampf(Input.get_action_strength("push"), 0.0, 1.0)
		nodRider.fltInputDrift = clampf(Input.get_action_strength("drift"), 0.0, 1.0)
		if Input.is_action_just_pressed("jump"):
			nodRider.bolInputJump = true
		if nodRider.mode == Snowboarder.Mode.OFF:
			nodCamera.look_yaw += fltLean * 1.4 * fltDelta + _vc2LookDrag.x
			nodCamera.look_pitch -= _vc2LookDrag.y
	_vc2LookDrag = Vector2.ZERO
	if nodRace != null:
		if nodRider.bolAutopilot:
			nodRider.bolAutoAim = true
			nodRider.vc3AutoAim = nodRace.aim_point(nodRider.global_position)
		nodRace.update(fltDelta, nodRider)
		if nodRace.phase == Race.Phase.FINISHED:
			if state == State.TITLE:
				if nodRider.fltSpeed < 2.0 or _fltSinceFinish > 8.0:
					_to_race_start() # the title rides the course again and again
				else:
					_fltSinceFinish += fltDelta
					nodRider.fltAutoSpeed = 2.0 # slow down on the run-out
			else:
				_after_finish(fltDelta)
	nodRider.step(fltDelta)
	if nodLifts != null:
		nodLifts.update(fltDelta, nodRider.global_position)
	# The terrain's focus runs ahead of the rider, so the ground ahead is built first.
	var fltAhead := minf(nodRider.fltSpeed * fltFocusSeconds, fltFocusMax)
	_nodFocus.global_position = nodRider.global_position + nodRider.travel_direction() * fltAhead
	if state == State.TITLE:
		nodCamera.title_orbit(fltDelta)
		if _strShotsDir != "":
			# Test shots: the title screen once it has settled, then ride on autopilot.
			_fltTitleShot += fltDelta
			if _fltTitleShot > 6.0:
				get_viewport().get_texture().get_image().save_png("%s/title.png" % _strShotsDir)
				_bolAutoplay = true
				_begin_ride()
	else:
		nodCamera.follow(fltDelta)
	nodAudio.update(fltDelta, nodRider.fltSpeed if nodRider.mode == Snowboarder.Mode.RIDE else 0.0, false, 0.0, nodRider.fltSpray, nodRider.fltIce)
	if state == State.RIDING:
		nodHud.update_ride(nodRider)
		if nodRace != null:
			nodHud.update_race(nodRace)
		if nodHud.bolDebugVisible:
			nodHud.set_debug(_debug_text())
		_watch(fltDelta)


## Thick haze on the title (only a small patch is drawn), easing out to the weather's own
## once riding, while the rest of the mountain streams in.
func _update_fog(fltDelta: float) -> void:
	if nodAtmosphere == null:
		return
	var fltWant := _fltFogTarget
	if state == State.TITLE or (state == State.LOADING and nodTerrain.view_cells < _intViewCells):
		fltWant = maxf(fltTitleFog, _fltFogTarget)
	if _fltFogNow < 0.0:
		_fltFogNow = fltWant
	_fltFogNow = lerpf(_fltFogNow, fltWant, 1.0 - exp(-fltDelta * 0.6))
	nodAtmosphere.distance_fog = _fltFogNow


func _debug_text() -> String:
	var vc3World := nodTerrain.to_world(nodRider.global_position)
	return "world %.0f, %.0f, %.0f   origin %s   shifts %d\ncells %d (kept %d, %.0f MB), building %d\n%s%s  lean %.2f  turn %.2f  slip %.2f  ice %.1f  drift %.1f\nfps %d" % [
		vc3World.x, vc3World.y, vc3World.z, nodTerrain.get_origin(), _intShifts,
		nodTerrain.get_cell_count(), nodTerrain.get_cached_count(), nodTerrain.get_cache_mb(), nodTerrain.get_pending_count(),
		"AIR " if nodRider.bolAirborne else "", "DOWN" if nodRider.mode == Snowboarder.Mode.OFF else "riding",
		nodRider.fltLean, nodRider.fltTurnRate, nodRider.fltSlip, nodRider.fltIce, nodRider.fltDrift, Engine.get_frames_per_second()]


## Test runs from the command line: a report every few seconds, screenshots, and quitting.
func _watch(fltDelta: float) -> void:
	if nodRider.bolAirborne != _bolWasAir:
		if not nodRider.bolAirborne:
			_intLanded += 1
		_bolWasAir = nodRider.bolAirborne
	_fltReport += fltDelta
	if _fltReport >= 5.0 and (_fltQuitAfter > 0.0 or _bolAutoplay):
		_fltReport = 0.0
		var fltBelow := nodRider.global_position.y - nodRider.surface_height(nodRider.global_position.x, nodRider.global_position.z)
		print("[SnowTime] t %.0f s  speed %.0f km/h  drop %.0f m  distance %.2f km  air landings %d  longest air %.1f s  crashes %d  above ground %.2f m  cells %d kept %d (%.0f MB)  shifts %d" % [
			nodRider.fltRideTime, nodRider.fltSpeed * 3.6, nodRider.fltDrop, nodRider.fltDistance / 1000.0, _intLanded,
			nodRider.fltLongestAir, nodRider.intCrashes, fltBelow, nodTerrain.get_cell_count(), nodTerrain.get_cached_count(),
			nodTerrain.get_cache_mb(), _intShifts])
	if _strShotsDir != "" and nodRider.fltRideTime >= _fltNextShot:
		_fltNextShot += _fltShotEvery
		var image := get_viewport().get_texture().get_image()
		image.save_png("%s/ride_%02d.png" % [_strShotsDir, _intShot])
		_intShot += 1
	if _fltQuitAfter > 0.0 and nodRider.fltRideTime >= _fltQuitAfter:
		print("[SnowTime] run done: %.0f s, top speed %.0f km/h, %.0f m down, %.2f km ridden, %d landings, longest air %.1f s, %d crashes, %d origin shifts" % [
			nodRider.fltRideTime, nodRider.fltTopSpeed * 3.6, nodRider.fltDrop, nodRider.fltDistance / 1000.0, _intLanded,
			nodRider.fltLongestAir, nodRider.intCrashes, _intShifts])
		get_tree().quit()
