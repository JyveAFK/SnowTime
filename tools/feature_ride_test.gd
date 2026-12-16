extends SceneTree
## Headless check of the ramps, crevices and rocks (Freestyle): riding off a ramp flies,
## rolling into a crevice puts you down and you get up beside it, jumping a crevice clears it,
## and riding into a rock puts you down.
## Run: godot --headless --path . -s tools/feature_ride_test.gd -- --seed=114500

var _nodMain: Node


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var intSeed := 114500
	for strArg in OS.get_cmdline_user_args():
		if strArg.begins_with("--seed="):
			intSeed = int(strArg.substr(7))
	var nodSettings := root.get_node("GameSettings")
	nodSettings.ride_seed = intSeed
	nodSettings.play_mode = 0
	change_scene_to_file("res://game/main.tscn")
	while current_scene == null or current_scene.get("state") != 1:
		await process_frame
	_nodMain = current_scene
	_nodMain.nodHud.ride_pressed.emit()
	await _wait(0.2)
	var resSettings: DownhillTerrainSettings = _nodMain.nodTerrain.settings
	var nodRider: Snowboarder = _nodMain.nodRider
	nodRider.bolAutopilot = false
	var vc2Ramp := _find(resSettings, 0)
	var vc2Crevice := _find(resSettings, 1)
	var vc2Rock := Vector2.ZERO
	var arrRocks := resSettings.rocks_near(300.0, -600.0, 400.0)
	for vc4Rock in arrRocks:
		if vc4Rock.z > 1.0 and vc4Rock.w > 1.2:
			vc2Rock = Vector2(vc4Rock.x, vc4Rock.y)
			break
	print("ramp %s, crevice %s, rock %s" % [vc2Ramp, vc2Crevice, vc2Rock])

	# 1. Off a ramp at 50 km/h.
	await _ride_at(vc2Ramp, 40.0, 14.0)
	var dicRun := await _watch(7.0)
	print("ramp: air %.2f s, highest %.1f m over the snow, crashes %d" % [dicRun.air, dicRun.high, dicRun.crashes])
	# 2. Rolling slowly into a crevice.
	await _ride_at(vc2Crevice, 10.0, 5.0)
	dicRun = await _watch(4.0)
	print("crevice, slow: down %s (%s)" % [dicRun.crashes > 0, nodRider.strCrashReason])
	Input.action_press("push")
	await _wait(2.0)
	Input.action_release("push")
	var vc3W: Vector3 = _nodMain.nodTerrain.to_world(nodRider.global_position)
	print("  got up %.1f m from the crevice middle, over a crevice now: %.2f" % [Vector2(vc3W.x, vc3W.z).distance_to(vc2Crevice), _nodMain.nodTerrain.get_crevice(nodRider.global_position.x, nodRider.global_position.z)])
	# 3. Jumping a crevice at 55 km/h (jump 6 m before its middle).
	await _ride_at(vc2Crevice, 30.0, 15.0)
	var fltUntil := Time.get_ticks_msec() + 4000.0
	var vc3Target := _scene(vc2Crevice)
	while Time.get_ticks_msec() < fltUntil:
		await process_frame
		if Vector2(nodRider.global_position.x - vc3Target.x, nodRider.global_position.z - vc3Target.z).length() < 9.0:
			nodRider.bolInputJump = true
			break
	dicRun = await _watch(3.0)
	print("crevice, jumped: crashes %d (%s), air %.2f s" % [dicRun.crashes, nodRider.strCrashReason if dicRun.crashes > 0 else "-", dicRun.air])
	# 4. Into a rock at 40 km/h.
	if vc2Rock != Vector2.ZERO:
		await _ride_at(vc2Rock, 20.0, 11.0)
		dicRun = await _watch(3.0)
		print("rock: down %s (%s)" % [dicRun.crashes > 0, nodRider.strCrashReason])
	quit()


func _wait(fltSeconds: float) -> void:
	await create_timer(fltSeconds).timeout


func _scene(vc2World: Vector2) -> Vector3:
	var vc3: Vector3 = _nodMain.nodTerrain.to_scene(Vector3(vc2World.x, 0.0, vc2World.y))
	return vc3


## Puts the rider `fltBack` metres uphill of a spot, riding straight at it.
func _ride_at(vc2World: Vector2, fltBack: float, fltSpeed: float) -> void:
	var nodRider: Snowboarder = _nodMain.nodRider
	var vc3At := _scene(vc2World)
	var vc3Down: Vector3 = _nodMain.nodTerrain.get_downhill_direction(vc3At.x, vc3At.z)
	nodRider.mode = Snowboarder.Mode.RIDE
	nodRider.bolCrashed = false
	nodRider.place_at(vc3At - vc3Down * fltBack)
	nodRider.fltHeading = atan2(-vc3Down.x, -vc3Down.z)
	nodRider.vc3Velocity = vc3Down * fltSpeed
	nodRider.bolHeld = false
	nodRider.reset_stats()
	await _wait(0.05)


func _watch(fltSeconds: float) -> Dictionary:
	var nodRider: Snowboarder = _nodMain.nodRider
	var fltAir := 0.0
	var fltHigh := 0.0
	var fltUntil := Time.get_ticks_msec() + fltSeconds * 1000.0
	while Time.get_ticks_msec() < fltUntil:
		await process_frame
		if nodRider.bolAirborne:
			fltAir = maxf(fltAir, nodRider.fltAirTime)
			var vc3P := nodRider.global_position
			fltHigh = maxf(fltHigh, vc3P.y - nodRider.ground_height(vc3P.x, vc3P.z))
	return {"air": fltAir, "high": fltHigh, "crashes": nodRider.intCrashes}


## The nearest ramp lip (0) or crevice middle (1) to the start.
func _find(resSettings: DownhillTerrainSettings, intKind: int) -> Vector2:
	var fltBest := INF
	var vc2Best := Vector2.ZERO
	var fltZ := -1200.0
	while fltZ < 1200.0:
		var fltX := -1200.0
		while fltX < 1200.0:
			var vc3F := resSettings.features(fltX, fltZ)
			var bolHit := (vc3F.y > 0.9 and vc3F.x > resSettings.ramp_height * 0.6) if intKind == 0 else vc3F.x < -resSettings.crevice_depth * 0.8
			var fltD := Vector2(fltX, fltZ).length()
			if bolHit and fltD < fltBest:
				fltBest = fltD
				vc2Best = Vector2(fltX, fltZ)
			fltX += 2.0
		fltZ += 2.0
	return vc2Best
