extends SceneTree
## Renders the rider on the board in a few poses (stood, tucked, braking, leaning into a
## turn while tucked), side-on and from behind, to check the feet stay on the board.
## Run with a display: godot --path . -s tools/pose_shots.gd -- --out=DIR


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	var strOut := "user://pose_shots"
	for strArg in OS.get_cmdline_user_args():
		if strArg.begins_with("--out="):
			strOut = strArg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(strOut)
	var nodRoot := Node3D.new()
	root.add_child(nodRoot)
	var nodEnv := WorldEnvironment.new()
	nodEnv.environment = Environment.new()
	nodEnv.environment.background_mode = Environment.BG_COLOR
	nodEnv.environment.background_color = Color(0.75, 0.82, 0.92)
	nodEnv.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	nodEnv.environment.ambient_light_color = Color(0.7, 0.75, 0.85)
	nodRoot.add_child(nodEnv)
	var nodSun := DirectionalLight3D.new()
	nodSun.rotation_degrees = Vector3(-45, 30, 0)
	nodRoot.add_child(nodSun)
	var nodBoard: Board = load("res://game/board.tscn").instantiate()
	nodRoot.add_child(nodBoard)
	var nodLean := Node3D.new()
	nodRoot.add_child(nodLean)
	var nodModel: RiderModel = load("res://game/rider_model.tscn").instantiate()
	nodModel.position = Vector3(0, Snowboarder.DECK_HEIGHT, 0)
	nodLean.add_child(nodModel)
	var nodCamera := Camera3D.new()
	nodRoot.add_child(nodCamera)
	nodCamera.current = true
	# name, tuck, brake, lean (-1..1), push
	var arrPoses := [["stood", 0.0, 0.0, 0.0, 0.0], ["tuck", 1.0, 0.0, 0.0, 0.0], ["brake", 0.0, 1.0, 0.0, 0.0],
		["tuck_lean", 1.0, 0.0, 0.9, 0.0], ["brake_lean", 0.0, 1.0, -1.0, 0.0], ["push", 0.0, 0.0, 0.0, 1.0]]
	for arrPose in arrPoses:
		nodModel.tuck = arrPose[1]
		nodModel.brake = arrPose[2]
		nodModel.lean = arrPose[3]
		nodModel.push = arrPose[4]
		nodModel.push_phase = 0.25
		nodLean.rotation = Vector3(0, 0, -arrPose[3] * 0.85)
		nodBoard.lean = arrPose[3] * 0.85
		for arrView in [["side", Vector3(3.2, 1.0, 0.0)], ["back", Vector3(0.0, 1.0, 3.2)]]:
			nodCamera.position = arrView[1]
			nodCamera.look_at(Vector3(0, 0.7, 0))
			for i in 4:
				await process_frame
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [strOut, arrPose[0], arrView[0]])
	print("pose shots saved to ", strOut)
	quit()
