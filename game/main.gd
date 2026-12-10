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
## slope or trees) reloads the scene and starts riding at once.
##
## Command line (after --): --autoplay (ride on autopilot, no title), --seconds=N (quit after
## N seconds of riding, printing the run), --fast=N (time scale), --seed=N, --trees=0..3, --slope=0..3 (3 = custom),
## --shots=DIR (a shot of the title, then screenshots every few seconds of riding on
## autopilot, with --shot-every=S; needs a display), --noclouds.

enum State { LOADING, TITLE, RIDING, MENU }

## The terrain settings every run starts from (DownhillTerrainSettings: slope, the valley's
## wander, ledges, rises, hills, frozen pools, snow). Edit game/mountain.tres in the
## inspector. The title screen's Slope and Trees then set the tilt and the trees on a copy
## (each has a "Custom" choice that keeps this file's values), and its Mountain sets the seed.
@export var resMountain: DownhillTerrainSettings
## The title screen draws only the nearest big cells (a quick start), in thick haze, with
## the camera close in; Ride widens the view to the Detail setting.
@export var intTitleViewCells := 1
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
var _fltTitleShot := 0.0
var _bolLoadShot := false
var _intViewCells := 5
var _fltFogNow := -1.0
var _fltFogTarget := 0.00005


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
		elif strArg.begins_with("--trees="):
			GameSettings.trees = clampi(int(strArg.trim_prefix("--trees=")), 0, GameSettings.TREES_NAMES.size() - 1)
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
	nodHud.restart_pressed.connect(func() -> void: _reload(true))
	nodHud.new_mountain_pressed.connect(func() -> void:
		GameSettings.ride_seed += 1
		_reload(true))
	nodHud.title_pressed.connect(_to_title)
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
	if GameSettings.slope != GameSettings.Slope.CUSTOM:
		resSettings.tilt_degrees = GameSettings.SLOPE_DEGREES[GameSettings.slope]
		# Steeper mountains need taller hills to still have hills (see DownhillTerrain's README).
		resSettings.detail_height = lerpf(420.0, 620.0, clampf((resSettings.tilt_degrees - 12.0) / 15.0, 0.0, 1.0))
	if GameSettings.trees != GameSettings.Trees.CUSTOM:
		resSettings.forest_amount = GameSettings.TREES_AMOUNT[GameSettings.trees]
	_dicBuilt = {"seed": GameSettings.ride_seed, "slope": GameSettings.slope, "trees": GameSettings.trees}

	_nodFocus = Node3D.new()
	_nodFocus.name = "TerrainFocus"
	add_child(_nodFocus)

	nodTerrain = DownhillTerrain.new()
	nodTerrain.name = "DownhillTerrain"
	nodTerrain.settings = resSettings
	nodTerrain.target = _nodFocus
	# The board rides on the terrain's heights, not physics, so no collision is built.
	nodTerrain.collision = false
	# Endless descent: let go of cells soon after they fall behind.
	nodTerrain.keep_distance_factor = 1.5
	nodTerrain.cache_memory_mb = 60.0
	var intArray: Array = GameSettings.detail_terrain()
	_intViewCells = intArray[0]
	# Straight into a ride: the full view now. The title: a small patch first.
	nodTerrain.view_cells = _intViewCells if (GameSettings.ride_on_load or _bolAutoplay) else mini(intTitleViewCells, _intViewCells)
	nodTerrain.cell_resolution = intArray[1]
	nodTerrain.tree_grid = intArray[2]
	add_child(nodTerrain)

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
	add_child(nodRider)
	nodRider.setup(nodTerrain)
	nodRider.crashed.connect(func() -> void: print("[SnowTime] down in the snow: %s (%d so far)" % [nodRider.strCrashReason, nodRider.intCrashes]))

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
	print("[SnowTime] mountain %d: %s slope (%.0f degrees, valley wander %.0f degrees), %s trees, %s detail" % [
		GameSettings.ride_seed, GameSettings.SLOPE_NAMES[GameSettings.slope], resSettings.tilt_degrees, resSettings.wander_degrees,
		GameSettings.TREES_NAMES[GameSettings.trees], GameSettings.DETAIL_NAMES[GameSettings.detail]])


## Time of day and weather (live), and the camera style.
func _apply_look() -> void:
	# Sun: [elevation, azimuth from downhill, colour, energy]; the sky: [top, horizon].
	var arrSun: Array = [
		[14.0, 120.0, Color(1.0, 0.86, 0.7), 1.0, Color(0.36, 0.52, 0.8), Color(0.86, 0.82, 0.84)],
		[52.0, 150.0, Color(1.0, 0.98, 0.94), 1.15, Color(0.3, 0.5, 0.84), Color(0.74, 0.82, 0.92)],
		[30.0, 210.0, Color(1.0, 0.94, 0.84), 1.2, Color(0.32, 0.5, 0.82), Color(0.8, 0.84, 0.9)],
		[5.0, 235.0, Color(1.0, 0.62, 0.38), 0.9, Color(0.3, 0.36, 0.62), Color(0.98, 0.7, 0.52)],
	][GameSettings.time_of_day]
	_nodSun.rotation_degrees = Vector3(-arrSun[0], arrSun[1], 0.0)
	_nodSun.light_color = arrSun[2]
	_nodSun.light_energy = arrSun[3]
	var resSky := _nodWorld.environment.sky.sky_material as ProceduralSkyMaterial
	var bolSnowing := GameSettings.weather == GameSettings.Weather.SNOWING
	var colTop: Color = arrSun[4]
	var colHorizon: Color = arrSun[5]
	if bolSnowing:
		colTop = colTop.lerp(Color(0.7, 0.74, 0.8), 0.6)
		colHorizon = colHorizon.lerp(Color(0.85, 0.87, 0.9), 0.6)
		_nodSun.light_energy *= 0.55
	resSky.sky_top_color = colTop
	resSky.sky_horizon_color = colHorizon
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
	nodRider.place_at(Vector3.ZERO)
	nodRider.visible = true
	nodRider.bolRiding = true
	nodCamera.snap()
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
	if GameSettings.ride_seed != _dicBuilt.seed or GameSettings.slope != _dicBuilt.slope or GameSettings.trees != _dicBuilt.trees:
		_reload(true)
		return
	_begin_ride()


func _begin_ride() -> void:
	state = State.RIDING
	nodRider.bolAutopilot = _bolAutoplay
	nodRider.fltAutoSpeed = 16.0
	nodRider.reset_stats()
	if nodTerrain.view_cells != _intViewCells:
		nodTerrain.set_view_cells(_intViewCells) # the whole mountain now
	nodHud.show_title(false)
	nodHud.show_riding(true)
	nodCamera.snap()


func _reload(bolRide: bool) -> void:
	GameSettings.ride_on_load = bolRide
	GameSettings.save_settings()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _pause() -> void:
	if state != State.RIDING:
		return
	state = State.MENU
	nodHud.show_menu("Mountain %d · %s slope · %s · %s · %s" % [_dicBuilt.seed, GameSettings.SLOPE_NAMES[_dicBuilt.slope],
		GameSettings.TREES_NAMES[_dicBuilt.trees], GameSettings.TIME_NAMES[GameSettings.time_of_day], GameSettings.WEATHER_NAMES[GameSettings.weather]])


func _resume() -> void:
	if state != State.MENU:
		return
	nodHud.close_menu()
	state = State.RIDING
	_apply_look()


func _to_title() -> void:
	nodHud.close_menu()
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
			if state == State.RIDING:
				_reload(true)
		KEY_N:
			if state == State.RIDING:
				GameSettings.ride_seed += 1
				_reload(true)


func _stick_curve(fltValue: float) -> float:
	return signf(fltValue) * pow(absf(fltValue), fltStickResponse)


func _process(fltDelta: float) -> void:
	_update_fog(fltDelta)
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
		if nodRider.mode == Snowboarder.Mode.OFF:
			nodCamera.look_yaw += fltLean * 1.4 * fltDelta + _vc2LookDrag.x
			nodCamera.look_pitch -= _vc2LookDrag.y
	_vc2LookDrag = Vector2.ZERO
	nodRider.step(fltDelta)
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
