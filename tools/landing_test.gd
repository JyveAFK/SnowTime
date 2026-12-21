extends SceneTree
## Headless check of the landing grace: lands with the board turned off the line of travel,
## with the grace off and on, and prints how sharply the travel and the camera swing round.
## Also checks that R asks before it restarts, and that ramps stand halfway between flags.
## Run: godot --headless --path . -s tools/landing_test.gd

const FRAME := 1.0 / 60.0


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var nodSettings := root.get_node("GameSettings")
	nodSettings.ride_seed = 4242
	nodSettings.play_mode = 1 # slalom
	nodSettings.course_length = 0
	change_scene_to_file("res://game/main.tscn")
	while current_scene == null or current_scene.get("state") != 1:
		await process_frame
	var nodMain := current_scene
	nodMain.nodHud.ride_pressed.emit()
	_ramps(nodMain)
	await _confirm(nodMain)
	nodMain.set_process(false) # stepped by hand from here, so every run is the same
	for fltTurn: float in [10.0, 25.0, 45.0]:
		for fltGrace: float in [0.0, 0.2, 0.4]:
			_land(nodMain, fltTurn, fltGrace)
	quit()


## The flags either side of each course ramp should be the same distance off (in points).
func _ramps(nodMain: Node) -> void:
	var resSettings: DownhillTerrainSettings = nodMain.nodTerrain.settings
	var fltAt := resSettings.course_ramp_first / Race.POINT_STEP
	var intGood := 0
	var intAll := 0
	while fltAt < float(nodMain.nodRace.gateArray[-1].index):
		var fltBefore := -INF
		var fltAfter := INF
		for dicGate: Dictionary in nodMain.nodRace.gateArray:
			if float(dicGate.index) <= fltAt:
				fltBefore = float(dicGate.index)
			else:
				fltAfter = minf(fltAfter, float(dicGate.index))
		intAll += 1
		if is_equal_approx(fltAt - fltBefore, fltAfter - fltAt):
			intGood += 1
		fltAt += resSettings.course_ramp_spacing / Race.POINT_STEP
	print("ramps halfway between two flags: %d of %d" % [intGood, intAll])


func _press(intKey: Key) -> void:
	var evtKey := InputEventKey.new()
	evtKey.keycode = intKey
	evtKey.physical_keycode = intKey
	evtKey.pressed = true
	Input.parse_input_event(evtKey)
	await process_frame
	await process_frame
	evtKey = evtKey.duplicate()
	evtKey.pressed = false
	Input.parse_input_event(evtKey)
	await process_frame


func _confirm(nodMain: Node) -> void:
	var nodRider: Snowboarder = nodMain.nodRider
	nodRider.bolHeld = false
	nodRider.vc3Velocity = nodRider._nose() * 12.0
	await create_timer(1.0).timeout
	var vc3Was := nodRider.global_position
	await _press(KEY_R)
	print("R asks first: ", nodMain.state == 3 and nodMain.nodHud._nodConfirm.visible, ", ride waits: ", nodRider.global_position.distance_to(vc3Was) < 3.0)
	await _press(KEY_ESCAPE)
	print("Esc keeps riding: ", nodMain.state == 2 and not nodMain.nodHud.is_menu_open(), ", not at the start: ", not nodRider.bolHeld)
	await _press(KEY_R)
	await _press(KEY_ENTER)
	print("Enter keeps riding (the first button): ", nodMain.state == 2 and not nodRider.bolHeld)
	await _press(KEY_R)
	nodMain.nodHud.restart_pressed.emit()
	print("Restart goes back to the start: ", nodMain.state == 2 and nodRider.bolHeld and not nodMain.nodHud.is_menu_open())


func _land(nodMain: Node, fltTurn: float, fltGrace: float) -> void:
	var nodRider: Snowboarder = nodMain.nodRider
	nodRider.fltLandingGrace = fltGrace
	nodRider.place_at(nodMain.nodRace.start_position() + nodMain.nodTerrain.get_downhill_direction(0.0, 0.0) * 60.0)
	nodRider.bolHeld = false
	nodRider.fltInputLean = 0.0
	nodRider.vc3Velocity = nodRider._nose() * 14.0
	nodRider.step(FRAME)
	nodMain.nodCamera.snap()
	for intI in 30:
		nodRider.step(FRAME)
		nodMain.nodCamera.follow(FRAME)
	nodRider.bolInputJump = true
	nodRider.step(FRAME)
	nodRider.fltHeading += deg_to_rad(fltTurn) # turned in the air
	while nodRider.bolAirborne:
		nodRider.step(FRAME)
		nodMain.nodCamera.follow(FRAME)
	var fltTravel := _yaw(nodRider.travel_direction())
	var fltCamera := _yaw(-nodMain.nodCamera.global_basis.z)
	var fltRate := 0.0
	var fltCameraRate := 0.0
	var fltSpeed := nodRider.fltSpeed
	for intI in 90:
		nodRider.step(FRAME)
		nodMain.nodCamera.follow(FRAME)
		var fltNow := _yaw(nodRider.travel_direction())
		fltRate = maxf(fltRate, absf(wrapf(fltNow - fltTravel, -PI, PI)) / FRAME)
		fltTravel = fltNow
		fltNow = _yaw(-nodMain.nodCamera.global_basis.z)
		fltCameraRate = maxf(fltCameraRate, absf(wrapf(fltNow - fltCamera, -PI, PI)) / FRAME)
		fltCamera = fltNow
	print("landed %.0f degrees off, grace %.1f s: travel swings up to %.0f degrees/s, camera %.0f; speed %.1f to %.1f m/s, drift left %.2f, crashes %d" % [
		fltTurn, fltGrace, rad_to_deg(fltRate), rad_to_deg(fltCameraRate), fltSpeed, nodRider.fltSpeed, nodRider.fltDrift, nodRider.intCrashes])


func _yaw(vc3Dir: Vector3) -> float:
	return atan2(-vc3Dir.x, -vc3Dir.z)
