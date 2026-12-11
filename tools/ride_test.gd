extends SceneTree
## Headless check of the round 5 riding bits: a race waits still at the start until W, Shift
## jumps, and sliding backwards swings the board round to face the way you're going.
## Run: godot --headless --path . -s tools/ride_test.gd


func _init() -> void:
	_run()


func _frames(intN: int) -> void:
	# About intN frames at 60 per second (headless frames can be much shorter).
	await create_timer(float(intN) / 60.0).timeout


func _run() -> void:
	await process_frame
	var nodSettings := root.get_node("GameSettings")
	nodSettings.ride_seed = 4242
	nodSettings.play_mode = 1 # slalom
	nodSettings.course_length = 0
	change_scene_to_file("res://game/main.tscn")
	var fltEnd := Time.get_ticks_msec() + 200000.0
	while Time.get_ticks_msec() < fltEnd and (current_scene == null or current_scene.get("state") != 1):
		await process_frame
	var nodMain := current_scene
	nodMain.nodHud.ride_pressed.emit()
	var nodRider: Snowboarder = nodMain.nodRider
	var vc3Start := nodRider.global_position
	await _frames(120)
	print("held at the start: ", nodRider.bolHeld, ", moved %.2f m, speed %.2f" % [nodRider.global_position.distance_to(vc3Start), nodRider.fltSpeed])
	var vc3N := nodRider.ground_normal(vc3Start.x, vc3Start.z)
	print("start ground slope: %.1f degrees" % rad_to_deg(acos(vc3N.y)))
	Input.action_press("push")
	await _frames(30)
	Input.action_release("push")
	print("off after W: held ", nodRider.bolHeld, ", speed %.1f m/s, race %s" % [nodRider.fltSpeed, nodMain.nodRace.phase])
	await _frames(90)
	# Jump.
	var fltY := nodRider.global_position.y - nodRider.ground_height(nodRider.global_position.x, nodRider.global_position.z)
	nodRider.bolInputJump = true # (what Shift does)
	var fltTop := 0.0
	var bolAir := false
	var fltUntil := Time.get_ticks_msec() + 2000.0
	while Time.get_ticks_msec() < fltUntil:
		await process_frame
		bolAir = bolAir or nodRider.bolAirborne
		fltTop = maxf(fltTop, nodRider.global_position.y - nodRider.ground_height(nodRider.global_position.x, nodRider.global_position.z))
	print("jump: in the air ", bolAir, ", highest %.2f m over the snow, still riding %s" % [fltTop, nodRider.mode == Snowboarder.Mode.RIDE])
	# Backwards: turn the board round against the travel.
	var vc3Down: Vector3 = nodMain.nodTerrain.get_downhill_direction(nodRider.global_position.x, nodRider.global_position.z)
	nodRider.fltHeading = atan2(vc3Down.x, vc3Down.z) # nose uphill
	nodRider.vc3Velocity = vc3Down * 10.0 # going downhill: backwards
	var fltOff := 0.0
	await _frames(150)
	var vc3V := nodRider.vc3Velocity
	fltOff = rad_to_deg(absf(wrapf(atan2(-vc3V.x, -vc3V.z) - nodRider.fltHeading, -PI, PI)))
	print("after going backwards 2.5 s: board %.0f degrees off the travel, speed %.1f m/s" % [fltOff, nodRider.fltSpeed])
	quit()
