extends SceneTree
## Screenshots of the new ground features, for checking how they look (needs a display).
## Freestyle (--mode=0): a ramp, a crevice and a rock field near the start, each from a held
## camera, plus one riding at a ramp. Slalom or Downhill (--mode=1 or 2): the start looking
## down the tracks, and a course ramp.
## Run: godot --path . -s tools/feature_shots.gd -- --out=DIR --mode=0 --seed=114500

var _trnCamera := Transform3D()
var _bolHold := false
var _nodMain: Node
var _strOut := "/tmp"


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var intMode := 0
	var intSeed := 114500
	for strArg in OS.get_cmdline_user_args():
		if strArg.begins_with("--out="):
			_strOut = strArg.substr(6)
		elif strArg.begins_with("--mode="):
			intMode = int(strArg.substr(7))
		elif strArg.begins_with("--seed="):
			intSeed = int(strArg.substr(7))
	var nodSettings := root.get_node("GameSettings")
	nodSettings.ride_seed = intSeed
	nodSettings.play_mode = intMode
	nodSettings.course_length = 0
	nodSettings.time_of_day = 3 # afternoon
	nodSettings.weather = 0
	nodSettings.detail = 0
	RenderingServer.frame_pre_draw.connect(func() -> void:
		if _bolHold and _nodMain != null and _nodMain.nodCamera != null:
			_nodMain.nodCamera.global_transform = _trnCamera)
	change_scene_to_file("res://game/main.tscn")
	while current_scene == null or current_scene.get("state") != 1:
		await process_frame
	_nodMain = current_scene
	_nodMain.nodHud.ride_pressed.emit()
	await _frames(10)
	var nodTerrain: DownhillTerrain = _nodMain.nodTerrain
	var resSettings := nodTerrain.settings
	var nodRider: Snowboarder = _nodMain.nodRider
	nodRider.bolAutopilot = false
	if intMode == 0:
		var vc2Ramp := _find(resSettings, 0)
		var vc2Crevice := _find(resSettings, 1)
		var vc2Rocks := _find_rocks(resSettings)
		print("ramp at %s, crevice at %s, rocks at %s" % [vc2Ramp, vc2Crevice, vc2Rocks])
		await _look_at(vc2Ramp, 16.0, 4.0, "ramp")
		await _look_at(vc2Crevice, 18.0, 7.0, "crevice")
		await _look_at(vc2Rocks, 12.0, 2.5, "rocks")
		# Riding at the ramp.
		_bolHold = false
		var vc3Down := _down(vc2Ramp)
		var vc3Spot := nodTerrain.to_scene(Vector3(vc2Ramp.x, 0.0, vc2Ramp.y)) - vc3Down * 45.0
		nodRider.place_at(vc3Spot)
		nodRider.fltHeading = atan2(-vc3Down.x, -vc3Down.z)
		nodRider.vc3Velocity = vc3Down * 14.0
		nodRider.bolHeld = false
		var fltAir := 0.0
		var intShot := 0
		var fltUntil := Time.get_ticks_msec() + 60000.0
		while Time.get_ticks_msec() < fltUntil and intShot < 1:
			await process_frame
			fltAir = maxf(fltAir, nodRider.fltAirTime if nodRider.bolAirborne else 0.0)
			if nodRider.bolAirborne and nodRider.fltAirTime > 0.25:
				await _shot("ramp_jump")
				intShot += 1
		print("air off the ramp: %.2f s" % fltAir)
	else:
		_bolHold = false
		await _settle()
		await _shot("course_start")
		# Riding down the line on autopilot for a few seconds.
		nodRider.bolAutopilot = true
		nodRider.bolHeld = false
		nodRider.fltInputPush = 1.0
		var fltRide := nodRider.fltRideTime
		while nodRider.fltRideTime < fltRide + 7.0:
			await process_frame
		await _shot("course_ride")
		nodRider.bolAutopilot = false
		var arrRamps: PackedVector2Array = resSettings.get_course_ramps()
		print("course ramps: %d" % arrRamps.size())
		if not arrRamps.is_empty():
			await _look_at(arrRamps[0], 20.0, 5.0, "course_ramp")
	quit()


func _frames(intN: int) -> void:
	for intI in intN:
		await process_frame


## Waits for the cells round the focus to be built.
func _settle() -> void:
	await _frames(20)
	var fltUntil := Time.get_ticks_msec() + 600000.0
	while Time.get_ticks_msec() < fltUntil and (_nodMain.nodTerrain.get_pending_count() > 0 or _nodMain.nodTerrain.is_loading()):
		await process_frame
	await _frames(30)


func _down(vc2World: Vector2) -> Vector3:
	var nodTerrain: DownhillTerrain = _nodMain.nodTerrain
	var vc3 := nodTerrain.to_scene(Vector3(vc2World.x, 0.0, vc2World.y))
	return nodTerrain.get_downhill_direction(vc3.x, vc3.z)


## Stands the rider beside a world spot, and holds the camera uphill of it, looking at it.
func _look_at(vc2World: Vector2, fltBack: float, fltUp: float, strName: String) -> void:
	var nodTerrain: DownhillTerrain = _nodMain.nodTerrain
	var nodRider: Snowboarder = _nodMain.nodRider
	var vc3At := nodTerrain.to_scene(Vector3(vc2World.x, 0.0, vc2World.y))
	vc3At.y = nodTerrain.get_height(vc3At.x, vc3At.z)
	var vc3Down := _down(vc2World)
	var vc3Side := vc3Down.cross(Vector3.UP)
	nodRider.place_at(vc3At - vc3Down * (fltBack * 0.5) + vc3Side * 3.0)
	nodRider.fltHeading = atan2(-vc3Down.x, -vc3Down.z)
	nodRider.vc3Velocity = Vector3.ZERO
	nodRider.bolHeld = true
	var vc3Eye := vc3At - vc3Down * fltBack + vc3Side * (fltBack * 0.3)
	vc3Eye.y = nodTerrain.get_height(vc3Eye.x, vc3Eye.z) + fltUp
	_trnCamera = Transform3D(Basis(), vc3Eye).looking_at(vc3At + Vector3(0.0, 0.5, 0.0) + vc3Down * 4.0, Vector3.UP)
	_bolHold = true
	await _settle()
	await _shot(strName)


func _shot(strName: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var strPath := "%s/%s.png" % [_strOut, strName]
	root.get_viewport().get_texture().get_image().save_png(strPath)
	print("shot: ", strPath)


## The nearest ramp (0) or crevice (1) to the start: a world spot on it.
func _find(resSettings: DownhillTerrainSettings, intKind: int) -> Vector2:
	var fltBest := INF
	var vc2Best := Vector2.ZERO
	var fltZ := -1200.0
	while fltZ < 1200.0:
		var fltX := -1200.0
		while fltX < 1200.0:
			var vc3F := resSettings.features(fltX, fltZ)
			var fltShare := vc3F.y if intKind == 0 else vc3F.z
			var fltD := Vector2(fltX, fltZ).length()
			if fltShare > 0.9 and (intKind == 1 or vc3F.x > resSettings.ramp_height * 0.6) and fltD < fltBest:
				fltBest = fltD
				vc2Best = Vector2(fltX, fltZ)
			fltX += 3.0
		fltZ += 3.0
	return vc2Best


## The middle of the busiest patch of rocks near the start.
func _find_rocks(resSettings: DownhillTerrainSettings) -> Vector2:
	var intBest := 0
	var vc2Best := Vector2.ZERO
	var fltZ := -900.0
	while fltZ < 900.0:
		var fltX := -900.0
		while fltX < 900.0:
			var intCount := resSettings.rocks_near(fltX, fltZ, 20.0).size()
			if intCount > intBest:
				intBest = intCount
				vc2Best = Vector2(fltX, fltZ)
			fltX += 30.0
		fltZ += 30.0
	return vc2Best
