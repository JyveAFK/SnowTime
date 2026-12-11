class_name Lifts
extends Node3D
## Keeps chairlifts built round the rider as they go down the mountain: every lift that
## DownhillTerrainSettings.lifts_near() gives within fltBuildRadius (the course's lift up to
## the start and the one from its village, and the lifts across the mountain from the Lifts
## group in game/mountain.tres), one per check so it never stalls a frame, and lets go of
## lifts left far behind.

var fltBuildRadius := 1800.0
var fltChairSpeed := 2.6
var fltChairSpacing := 24.0
var fltPylonHeight := 11.0

var _nodTerrain: DownhillTerrain
var _dicBuilt := {} # key -> Chairlift
var _fltCheck := 0.0
var _matProps: StandardMaterial3D


func setup(nodTerrain: DownhillTerrain) -> void:
	_nodTerrain = nodTerrain
	name = "Lifts"
	_matProps = StandardMaterial3D.new()
	_matProps.vertex_color_use_as_albedo = true
	_matProps.roughness = 0.85


## Builds what is near now, all at once (at the start, while the screen is still loading).
func fill(vc3RiderScene: Vector3) -> void:
	while _check(vc3RiderScene):
		pass


func update(fltDelta: float, vc3RiderScene: Vector3) -> void:
	_fltCheck -= fltDelta
	if _fltCheck > 0.0:
		return
	_fltCheck = 0.5
	_check(vc3RiderScene)


## Builds one missing lift (true if it did) and lets go of far ones.
func _check(vc3RiderScene: Vector3) -> bool:
	if _nodTerrain == null:
		return false
	var vc3World := _nodTerrain.to_world(vc3RiderScene)
	var vc2Rider := Vector2(vc3World.x, vc3World.z)
	for strKey: String in _dicBuilt.keys():
		var nodLift: Chairlift = _dicBuilt[strKey]
		if Geometry2D.get_closest_point_to_segment(vc2Rider, nodLift.vc2Bottom, nodLift.vc2Top).distance_to(vc2Rider) > fltBuildRadius + 700.0:
			nodLift.queue_free()
			_dicBuilt.erase(strKey)
	for dicLift in _nodTerrain.settings.lifts_near(vc2Rider.x, vc2Rider.y, fltBuildRadius):
		if _dicBuilt.has(dicLift.key):
			continue
		var nodLift := Chairlift.new()
		nodLift.name = "Lift %s" % dicLift.key
		nodLift.fltChairSpeed = fltChairSpeed
		nodLift.fltChairSpacing = fltChairSpacing
		nodLift.fltPylonHeight = fltPylonHeight
		add_child(nodLift)
		nodLift.build(_nodTerrain, dicLift.a, dicLift.b, _matProps)
		_dicBuilt[dicLift.key] = nodLift
		print("[SnowTime] lift %s: %.0f m" % [dicLift.key, nodLift.length()])
		return true
	return false


## How many lifts stand now.
func count() -> int:
	return _dicBuilt.size()
