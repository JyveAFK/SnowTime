extends SceneTree
## Checks the get-up-in-a-gap after a tree crash: puts the rider among trees, crashes them,
## gets them up, and reports where they ended up (trees near, the way down clear).
## godot --headless -s tools/gap_test.gd -- --forest=0.62

func _init() -> void:
	await process_frame
	var nodMain: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(nodMain)
	var nodRider: Snowboarder = nodMain.nodRider
	while not nodMain.nodTerrain.is_ready() or nodMain.nodTerrain.is_loading():
		await process_frame
	await create_timer(1.0).timeout
	var nodTerrain: DownhillTerrain = nodMain.nodTerrain
	var intTried := 0
	var intMoved := 0
	var intClear := 0
	var fltMoveSum := 0.0
	# Spots in thick trees near the start.
	for intI in 400:
		if intTried >= 12:
			break
		var vc3Spot := Vector3(randf_range(-300, 300), 0.0, randf_range(-300, 300))
		if nodTerrain.get_trees_near(vc3Spot.x, vc3Spot.z, 6.0).size() < 4:
			continue
		intTried += 1
		nodRider.place_at(vc3Spot)
		nodRider._crash("test")
		nodRider._bolTreeCrash = true
		nodRider.fltInputPush = 1.0
		for intStep in 200:
			nodRider.step(1.0 / 60.0)
			if nodRider.mode == Snowboarder.Mode.RIDE:
				break
		var vc3Now := nodRider.global_position
		var fltMoved := Vector2(vc3Now.x - vc3Spot.x, vc3Now.z - vc3Spot.z).length()
		if fltMoved > 1.0:
			intMoved += 1
			fltMoveSum += fltMoved
		var vc3Down := nodTerrain.get_downhill_direction(vc3Now.x, vc3Now.z)
		if nodRider._clear_way(vc3Now, vc3Down):
			intClear += 1
	print("[gap] crashes in thick trees: %d, moved to a gap: %d (%.1f m on average), clear way down after: %d" % [
		intTried, intMoved, fltMoveSum / maxf(intMoved, 1.0), intClear])
	quit()
