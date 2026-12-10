extends SceneTree
## Writes game/mountain.tres, the terrain settings every run starts from, with SnowTime's
## defaults. Only needed to start it again from scratch: edit the file in the inspector.
## Run: godot --headless --path . -s tools/build_mountain.gd


func _init() -> void:
	var resSettings := DownhillTerrainSettings.new()
	resSettings.ensure_defaults()
	resSettings.tilt_degrees = 19.0
	resSettings.wander_degrees = 18.0
	resSettings.detail_height = 500.0
	resSettings.forest_amount = 0.45
	resSettings.snowy = true
	resSettings.freeze_pools = true
	resSettings.trails = true
	print("save mountain: ", ResourceSaver.save(resSettings, "res://game/mountain.tres"))
	quit()
