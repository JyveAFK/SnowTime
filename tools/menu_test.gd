extends SceneTree
## Headless check of the menus: title, ride, pause, options, resume, back to the title, and a
## new mountain (which reloads the scene and rides at once).
## Run: godot --headless --path . -s tools/menu_test.gd


func _init() -> void:
	_run()


func _main() -> Node:
	return current_scene


func _wait_state(intState: int, fltSeconds: float) -> bool:
	var fltEnd := Time.get_ticks_msec() + fltSeconds * 1000.0
	while Time.get_ticks_msec() < fltEnd:
		await process_frame
		var nodMain := _main()
		if nodMain != null and nodMain.get("state") == intState:
			return true
	return false


func _run() -> void:
	await process_frame # the autoloads arrive after _init
	root.get_node("GameSettings").ride_seed = 4242
	change_scene_to_file("res://game/main.tscn")
	print("title shown: ", await _wait_state(1, 120.0))
	var nodMain := _main()
	var nodRider: Snowboarder = nodMain.nodRider
	print("autopilot on the title: ", nodRider.bolAutopilot)
	nodMain.nodHud.ride_pressed.emit()
	print("riding after Ride: ", nodMain.state == 2, ", autopilot off: ", not nodRider.bolAutopilot)
	nodMain._pause()
	print("paused: ", nodMain.state == 3, ", menu open: ", nodMain.nodHud.is_menu_open())
	nodMain.nodHud._open_options(false)
	print("options back: ", nodMain.nodHud.back(), ", menu still open: ", nodMain.nodHud.is_menu_open())
	nodMain.nodHud.resume_pressed.emit()
	print("resumed: ", nodMain.state == 2)
	nodMain.nodHud.title_pressed.emit()
	print("back on the title: ", nodMain.state == 1, ", autopilot on: ", nodRider.bolAutopilot)
	root.get_node("GameSettings").ride_seed = 4243
	nodMain.nodHud.ride_pressed.emit() # a different mountain: reloads and rides at once
	await process_frame
	await process_frame
	print("new mountain riding straight away: ", await _wait_state(2, 120.0), ", seed ", _main()._dicBuilt.seed)
	quit()
