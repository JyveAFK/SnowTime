extends SceneTree
## Counts the ramps, crevices and rocks round the start of a mountain, and checks their shapes.
## Run: godot --headless --path . -s tools/feature_test.gd -- --seed=114500


func _init() -> void:
	var intSeed := 114500
	for strArg in OS.get_cmdline_user_args():
		if strArg.begins_with("--seed="):
			intSeed = int(strArg.substr(7))
	var resSettings := (load("res://game/mountain.tres") as DownhillTerrainSettings).duplicate(true) as DownhillTerrainSettings
	resSettings.seed = intSeed
	await resSettings.prepare()
	var fltArea := 2000.0
	var intRamps := 0
	var intCrevices := 0
	var fltRampTop := 0.0
	var fltCreviceDeep := 0.0
	var fltStep := 4.0
	var dicSeen := {}
	var fltZ := -fltArea
	while fltZ < fltArea:
		var fltX := -fltArea
		while fltX < fltArea:
			var vc3F := resSettings.features(fltX, fltZ)
			if vc3F.y > 0.5:
				var vc2iKey := Vector2i(floori(fltX / resSettings.ramp_spacing), floori(fltZ / resSettings.ramp_spacing))
				if not dicSeen.has(vc2iKey):
					dicSeen[vc2iKey] = true
					intRamps += 1
				fltRampTop = maxf(fltRampTop, vc3F.x)
			if vc3F.z > 0.5:
				var vc2iKey := Vector2i(floori(fltX / resSettings.crevice_spacing), floori(fltZ / resSettings.crevice_spacing)) + Vector2i(100000, 0)
				if not dicSeen.has(vc2iKey):
					dicSeen[vc2iKey] = true
					intCrevices += 1
				fltCreviceDeep = minf(fltCreviceDeep, vc3F.x)
			fltX += fltStep
		fltZ += fltStep
	var intRocks := resSettings.rocks_near(0.0, 0.0, fltArea).size()
	print("in %.0f km x %.0f km: %d ramps (highest %.1f m), %d crevices (deepest %.1f m), %d rocks" % [
		fltArea * 2.0 / 1000.0, fltArea * 2.0 / 1000.0, intRamps, fltRampTop, intCrevices, -fltCreviceDeep, intRocks])
	quit()
