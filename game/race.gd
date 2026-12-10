class_name Race
extends Node3D
## Slalom and Downhill race: the flags, the start and finish banners, the village at the end
## and the chairlift, all placed along DownhillTerrain's course (its Course settings group),
## and the timing: the clock starts at the start banner and stops at the finish; every flag
## missed adds GameSettings.MISS_PENALTY seconds.
##
## Slalom: single flags, red on the left of the line and blue on the right, in turn. Go round
## each on its outside: pass to the left of a red flag and to the right of a blue one, so you
## weave left and right all the way down. Downhill race: pairs of flags (a gate) across a wide
## piste; pass between them.
##
## Everything is built in scene space when the course is ready and the node sits in the
## terrain's shift group, so it moves with the floating origin. The course itself is kept in
## world space (DownhillTerrainSettings.get_course_points()) for the timing.

signal started
signal gate_passed(bolMade: bool)
signal finished(dicStats: Dictionary)

enum Phase { READY, RUNNING, FINISHED }

const START_INDEX := 3 # The start banner, 24 m down the course.
const RED := Color(0.86, 0.12, 0.1)
const BLUE := Color(0.1, 0.3, 0.86)
const GREY := Color(0.55, 0.57, 0.6)

## Metres between flags (along the course) and how far each sits from the line, per style.
@export var slalomSpacingArray: Array[float] = [30.0, 26.0, 22.0, 19.0]
@export var slalomOffsetArray: Array[float] = [4.5, 5.5, 6.5, 7.5]
@export var downhillSpacingArray: Array[float] = [120.0, 100.0, 85.0, 70.0]
## Half the gap between a downhill gate's two flags.
@export var fltGateHalf := 13.0
## Seconds a lift chair takes per metre, and metres between chairs.
@export var fltChairSpeed := 2.6
@export var fltChairSpacing := 24.0

var phase := Phase.READY
var intMode := GameSettings.PlayMode.SLALOM
var fltTime := 0.0
var intMissed := 0
var intMade := 0
var gateArray: Array[Dictionary] = []
var nodTerrain: DownhillTerrain

var _vc2PointArray := PackedVector2Array()
var _intFinish := 0
var _fltIndex := 0.0 # Where the rider is along the course, in points (fractional).
var _intNextGate := 0
var _matFlag: StandardMaterial3D
var _matProps: StandardMaterial3D
var _nodChairs: MultiMeshInstance3D
var _vc3CableArray: Array[PackedVector3Array] = [] # up and down, scene space at build time
var _fltCableLength: Array[float] = []
var _fltChairClock := 0.0
var _vc3StopPoint := Vector3.ZERO # world
var _fltLastRide := 0.0 # The rider's own clock at the last update (the race runs on it).


func setup(nodTerrainIn: DownhillTerrain, intModeIn: int, intStyle: int) -> void:
	nodTerrain = nodTerrainIn
	intMode = intModeIn
	name = "Race"
	add_to_group(nodTerrain.shift_group)
	var resSettings := nodTerrain.settings
	_vc2PointArray = resSettings.get_course_points()
	_intFinish = resSettings.get_course_finish_index()
	_matFlag = StandardMaterial3D.new()
	_matFlag.vertex_color_use_as_albedo = true
	_matFlag.roughness = 0.7
	_matFlag.cull_mode = BaseMaterial3D.CULL_DISABLED
	_matProps = StandardMaterial3D.new()
	_matProps.vertex_color_use_as_albedo = true
	_matProps.roughness = 0.85
	_build_gates(intStyle)
	_build_banner(START_INDEX, 1.0, false)
	_build_banner(_intFinish, 1.6, true)
	_build_village()
	_build_lift()
	print("[SnowTime] %s course: %.1f km, %d flags, finish %.0f m down" % [GameSettings.PLAY_NAMES[intMode],
		float(_intFinish) * 8.0 / 1000.0, gateArray.size(),
		resSettings.height(_vc2PointArray[0].x, _vc2PointArray[0].y) - resSettings.height(_vc2PointArray[_intFinish].x, _vc2PointArray[_intFinish].y)])


## Back to the start: clock reset, every flag up again.
func reset() -> void:
	phase = Phase.READY
	fltTime = 0.0
	intMissed = 0
	intMade = 0
	_fltIndex = 0.0
	_intNextGate = 0
	_fltLastRide = 0.0
	for dicGate in gateArray:
		dicGate.result = 0
		_colour_gate(dicGate)


## The start, in scene space, and the heading that faces down the course.
func start_position() -> Vector3:
	return _scene(_vc2PointArray[0])


func start_heading() -> float:
	var vc2Dir := (_vc2PointArray[2] - _vc2PointArray[0]).normalized()
	return atan2(-vc2Dir.x, -vc2Dir.y)


## Where the rider ends up after the finish (scene space): the middle of the run-out.
func stop_position() -> Vector3:
	return nodTerrain.to_scene(_vc3StopPoint)


## After a crash into the trees: back on the middle of the piste, level with where you were,
## facing down it ([scene position, heading]).
func rejoin(vc3RiderScene: Vector3) -> Array:
	var vc3World := nodTerrain.to_world(vc3RiderScene)
	var intAt := clampi(int(_locate(Vector2(vc3World.x, vc3World.z), _fltIndex)), 0, _vc2PointArray.size() - 3)
	var vc2Dir := (_vc2PointArray[intAt + 2] - _vc2PointArray[intAt]).normalized()
	return [_scene(_vc2PointArray[intAt]), atan2(-vc2Dir.x, -vc2Dir.y)]


## Seconds on the clock with the penalties.
func total_time() -> float:
	return fltTime + float(intMissed) * GameSettings.MISS_PENALTY


## 0 to 1 down the course.
func progress() -> float:
	return clampf((_fltIndex - START_INDEX) / maxf(float(_intFinish - START_INDEX), 1.0), 0.0, 1.0)


## The next flag still to pass: {} when none. Keys: side (-1 left, 1 right, 0 a gate), colour.
func next_gate() -> Dictionary:
	return gateArray[_intNextGate] if _intNextGate < gateArray.size() else {}


## A point to steer at (scene space), for the autopilot: down the line, round the flags.
func aim_point(vc3RiderScene: Vector3) -> Vector3:
	var fltAhead := 4.0 if intMode == GameSettings.PlayMode.SLALOM else 5.0
	var intAt := mini(int(_fltIndex + fltAhead), _vc2PointArray.size() - 1)
	var vc2Aim := _vc2PointArray[intAt]
	var dicGate := next_gate()
	if not dicGate.is_empty() and dicGate.side != 0 and dicGate.index - _fltIndex < 6.0:
		# Slalom: aim a little outside the next flag.
		vc2Aim = dicGate.centre + dicGate.across * float(dicGate.side) * (dicGate.offset + 2.5)
	return _scene(vc2Aim)


## Call every frame with the rider: follows them down the course, checks the flags, runs the
## clock and calls the finish.
func update(fltDelta: float, nodRider: Snowboarder) -> void:
	_move_chairs(fltDelta)
	# The clock runs on the rider's simulated time, so a slow frame can't add time unfairly.
	var fltSim := maxf(nodRider.fltRideTime - _fltLastRide, 0.0)
	_fltLastRide = nodRider.fltRideTime
	var vc3World := nodTerrain.to_world(nodRider.global_position)
	var vc2Pos := Vector2(vc3World.x, vc3World.z)
	var fltWas := _fltIndex
	_fltIndex = _locate(vc2Pos, _fltIndex)
	if phase == Phase.READY and _fltIndex >= START_INDEX and fltWas < START_INDEX:
		phase = Phase.RUNNING
		fltTime = 0.0
		started.emit()
	if phase != Phase.RUNNING:
		return
	fltTime += fltSim
	while _intNextGate < gateArray.size() and _fltIndex >= float(gateArray[_intNextGate].index):
		var dicGate: Dictionary = gateArray[_intNextGate]
		var fltAcross: float = (vc2Pos - dicGate.centre).dot(dicGate.across)
		var bolMade: bool
		if dicGate.side == 0:
			bolMade = absf(fltAcross) < fltGateHalf
		else:
			# Round the outside of the flag.
			bolMade = (fltAcross - float(dicGate.side) * dicGate.offset) * float(dicGate.side) > 0.0
		dicGate.result = 1 if bolMade else -1
		_colour_gate(dicGate)
		if bolMade:
			intMade += 1
		else:
			intMissed += 1
		gate_passed.emit(bolMade)
		_intNextGate += 1
	if _fltIndex >= float(_intFinish):
		# Any flags left are missed (cut the course short).
		while _intNextGate < gateArray.size():
			gateArray[_intNextGate].result = -1
			_colour_gate(gateArray[_intNextGate])
			intMissed += 1
			_intNextGate += 1
		phase = Phase.FINISHED
		finished.emit({"time": fltTime, "missed": intMissed, "made": intMade, "gates": gateArray.size(),
			"total": total_time(), "top_kmh": nodRider.fltTopSpeed * 3.6, "crashes": nodRider.intCrashes})


## Nearest course point to a world position, searched near the last one (fractional).
func _locate(vc2Pos: Vector2, fltFrom: float) -> float:
	var intFrom := maxi(int(fltFrom) - 12, 0)
	var intTo := mini(int(fltFrom) + 40, _vc2PointArray.size() - 2)
	var fltBest := INF
	var fltAt := fltFrom
	for intI in range(intFrom, intTo + 1):
		var vc2A := _vc2PointArray[intI]
		var vc2AB := _vc2PointArray[intI + 1] - vc2A
		var fltT := clampf((vc2Pos - vc2A).dot(vc2AB) / maxf(vc2AB.length_squared(), 0.001), 0.0, 1.0)
		var fltD := vc2Pos.distance_squared_to(vc2A + vc2AB * fltT)
		if fltD < fltBest:
			fltBest = fltD
			fltAt = float(intI) + fltT
	return fltAt


func _scene(vc2World: Vector2, fltUp := 0.0) -> Vector3:
	var vc3 := nodTerrain.to_scene(Vector3(vc2World.x, 0.0, vc2World.y))
	vc3.y = nodTerrain.get_height(vc3.x, vc3.z) + fltUp
	return vc3 # (the props are built while this node is still at the scene's origin)


func _across(intI: int) -> Vector2:
	var intA := clampi(intI - 1, 0, _vc2PointArray.size() - 2)
	var vc2Dir := (_vc2PointArray[intA + 2 if intA + 2 < _vc2PointArray.size() else intA + 1] - _vc2PointArray[intA]).normalized()
	return Vector2(-vc2Dir.y, vc2Dir.x) # to the right, going down


# --- Building --------------------------------------------------------------------------------

func _build_gates(intStyle: int) -> void:
	gateArray.clear()
	var bolSlalom := intMode == GameSettings.PlayMode.SLALOM
	var fltSpacing: float = (slalomSpacingArray if bolSlalom else downhillSpacingArray)[clampi(intStyle, 0, 3)]
	var fltOffset: float = slalomOffsetArray[clampi(intStyle, 0, 3)]
	var intStep := maxi(int(round(fltSpacing / 8.0)), 2)
	var intI := START_INDEX + intStep + 2
	var intK := 0
	while intI < _intFinish - 4:
		var vc2Across := _across(intI)
		var dicGate := {"index": intI, "centre": _vc2PointArray[intI], "across": vc2Across, "result": 0,
			"side": 0, "offset": 0.0, "colour": RED if intK % 2 == 0 else BLUE, "nodes": []}
		if bolSlalom:
			# Red on the left, blue on the right, in turn.
			dicGate.side = -1 if intK % 2 == 0 else 1
			dicGate.offset = fltOffset
			dicGate.nodes.append(_flag(dicGate.centre + vc2Across * float(dicGate.side) * fltOffset, dicGate.colour, vc2Across))
		else:
			dicGate.nodes.append(_flag(dicGate.centre - vc2Across * fltGateHalf, dicGate.colour, vc2Across))
			dicGate.nodes.append(_flag(dicGate.centre + vc2Across * fltGateHalf, dicGate.colour, -vc2Across))
		gateArray.append(dicGate)
		intI += intStep
		intK += 1


## One flag: a pole with a pennant, standing at a world spot, the pennant out towards `vc2Out`.
func _flag(vc2World: Vector2, colFlag: Color, vc2Out: Vector2) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Bigger than real gates, so they read from the far camera.
	Placeholders.box(st, Transform3D(Basis(), Vector3(0, 1.2, 0)), Vector3(0.07, 2.4, 0.07), Color(0.95, 0.95, 0.95))
	Placeholders.box(st, Transform3D(Basis(), Vector3(0.55, 1.95, 0)), Vector3(1.1, 0.8, 0.03), Color.WHITE)
	st.generate_normals()
	var nodFlag := MeshInstance3D.new()
	nodFlag.mesh = st.commit()
	var resMat := _matFlag.duplicate() as StandardMaterial3D
	resMat.albedo_color = colFlag
	nodFlag.material_override = resMat
	nodFlag.position = _scene(vc2World)
	# The pennant (along local +X) points away from the line.
	nodFlag.rotation.y = atan2(-vc2Out.y, vc2Out.x)
	add_child(nodFlag)
	return nodFlag


func _colour_gate(dicGate: Dictionary) -> void:
	var colShow: Color = dicGate.colour if dicGate.result >= 0 else GREY
	for nodFlag: MeshInstance3D in dicGate.nodes:
		(nodFlag.material_override as StandardMaterial3D).albedo_color = colShow


## Two posts and a banner across the course: the start, or the (bigger, chequered) finish.
func _build_banner(intI: int, fltScale: float, bolFinish: bool) -> void:
	var vc2Across := _across(intI)
	var fltHalf := (nodTerrain.settings.course_width * 0.5 + 2.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vc3Base := _scene(_vc2PointArray[intI])
	var vc3L := _scene(_vc2PointArray[intI] - vc2Across * fltHalf) - vc3Base
	var vc3R := _scene(_vc2PointArray[intI] + vc2Across * fltHalf) - vc3Base
	var fltTop := maxf(vc3L.y, vc3R.y) + 5.0 * fltScale
	for vc3Post: Vector3 in [vc3L, vc3R]:
		var fltH := fltTop - vc3Post.y + 0.6
		Placeholders.box(st, Transform3D(Basis(), Vector3(vc3Post.x, vc3Post.y + fltH * 0.5 - 0.5, vc3Post.z)), Vector3(0.5, fltH + 1.0, 0.5), Color(0.25, 0.25, 0.3))
	# The banner: squares along it (black and white for the finish, red and white for the start).
	var intN := 16
	var vc3Along := vc3R - vc3L
	vc3Along.y = 0.0
	var fltYaw := atan2(-vc3Along.z, vc3Along.x)
	for intK in intN:
		var fltF := (float(intK) + 0.5) / float(intN)
		var vc3P := vc3L.lerp(vc3R, fltF)
		vc3P.y = fltTop
		for intRow in 2:
			var bolDark := (intK + intRow) % 2 == 0
			var colSquare := (Color(0.08, 0.08, 0.1) if bolDark else Color.WHITE) if bolFinish else (Color(0.86, 0.12, 0.1) if bolDark else Color.WHITE)
			Placeholders.box(st, Transform3D(Basis(Vector3.UP, fltYaw), vc3P + Vector3(0, 0.45 * fltScale * (float(intRow) - 0.5), 0)), Vector3(vc3Along.length() / float(intN), 0.45 * fltScale, 0.15), colSquare)
	st.generate_normals()
	var nodBanner := MeshInstance3D.new()
	nodBanner.mesh = st.commit()
	nodBanner.material_override = _matProps
	nodBanner.position = vc3Base
	add_child(nodBanner)


## The village on the run-out after the finish: chalets with snow on their roofs in an arc
## facing back up the course, a clock tower in the middle, benches, and the lift's bottom
## station (from Downhill Surf's town pieces, dressed for snow).
func _build_village() -> void:
	var resSettings := nodTerrain.settings
	var vc2From := _vc2PointArray[_intFinish]
	var vc2Dir := (_vc2PointArray[_vc2PointArray.size() - 1] - vc2From).normalized()
	var vc2Side := Vector2(-vc2Dir.y, vc2Dir.x)
	var fltRunout := resSettings.course_runout
	var vc2Stop := vc2From + vc2Dir * fltRunout * 0.45
	_vc3StopPoint = Vector3(vc2Stop.x, resSettings.height(vc2Stop.x, vc2Stop.y), vc2Stop.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = resSettings.seed + 77
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vc3Origin := _scene(vc2Stop)
	var fltFace := atan2(vc2Dir.y, -vc2Dir.x) + PI * 0.5 # buildings' fronts (+Z) face back up
	var colSnow := Color(0.92, 0.94, 0.98)
	var arrWalls := [Color(0.55, 0.38, 0.24), Color(0.62, 0.45, 0.3), Color(0.92, 0.88, 0.8), Color(0.72, 0.5, 0.34)]
	var intCount := 0
	# Two arcs of chalets beyond the stop point, a lane down the middle.
	for intRow in 2:
		var fltBack := 55.0 + float(intRow) * 30.0
		var fltAcross := -105.0
		while fltAcross <= 105.0:
			if absf(fltAcross) < 16.0:
				fltAcross += 18.0
				continue
			var vc2Spot := vc2Stop + vc2Dir * (fltBack + absf(fltAcross) * -0.18 + rng.randf_range(-4.0, 4.0)) + vc2Side * (fltAcross + rng.randf_range(-3.0, 3.0))
			var vc3Spot := _scene(vc2Spot) - vc3Origin
			var vc3Size := Vector3(rng.randf_range(8.0, 12.0), rng.randf_range(4.5, 7.0), rng.randf_range(7.0, 10.0))
			var fltYaw := fltFace + atan2(fltAcross, 120.0) * 0.6 + rng.randf_range(-0.1, 0.1)
			Placeholders.house(st, Transform3D(Basis(Vector3.UP, fltYaw), vc3Spot + Vector3(0, -0.3, 0)), vc3Size,
				rng.randf_range(2.6, 3.8), arrWalls[rng.randi() % arrWalls.size()], colSnow, true)
			intCount += 1
			fltAcross += rng.randf_range(20.0, 28.0)
	# Benches along the front, facing up the course.
	for intB in 6:
		var vc2B := vc2Stop + vc2Dir * 38.0 + vc2Side * (-50.0 + 20.0 * float(intB))
		Placeholders.bench(st, Transform3D(Basis(Vector3.UP, fltFace), _scene(vc2B) - vc3Origin))
	st.generate_normals()
	var nodHouses := MeshInstance3D.new()
	nodHouses.mesh = st.commit()
	nodHouses.material_override = _matProps
	nodHouses.position = vc3Origin
	add_child(nodHouses)
	var nodTower := MeshInstance3D.new()
	nodTower.mesh = Placeholders.clock_tower()
	nodTower.material_override = _matProps
	nodTower.position = _scene(vc2Stop + vc2Dir * 95.0, -0.4)
	nodTower.rotation.y = fltFace
	add_child(nodTower)
	print("[SnowTime] village: %d chalets and a clock tower" % intCount)


## The chairlift: a station at each end, pylons between, two cables, and chairs going round.
func _build_lift() -> void:
	var vc2EndArray := nodTerrain.settings.get_lift_ends()
	if vc2EndArray.size() < 2:
		return
	var vc2A := vc2EndArray[0]
	var vc2B := vc2EndArray[1]
	var vc2Dir := (vc2B - vc2A).normalized()
	var vc2Side := Vector2(-vc2Dir.y, vc2Dir.x)
	var fltLength := vc2A.distance_to(vc2B)
	var intSpans := maxi(int(ceil(fltLength / 75.0)), 2)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fltYaw := atan2(-vc2Dir.y, vc2Dir.x) # local +X along the lift
	var colSteel := Color(0.42, 0.45, 0.5)
	var colWheel := Color(0.25, 0.27, 0.3)
	var vc3TopArray := PackedVector3Array() # cable heights along the middle
	for intI in intSpans + 1:
		var vc2P := vc2A.lerp(vc2B, float(intI) / float(intSpans))
		var vc3P := _scene(vc2P)
		var bolStation := intI == 0 or intI == intSpans
		var fltH := 4.5 if bolStation else 11.0
		var bsis := Basis(Vector3.UP, fltYaw)
		if bolStation:
			# A hut with a roof over the bull wheel.
			Placeholders.house(st, Transform3D(bsis, vc3P + Vector3(0, -0.3, 0)), Vector3(9.0, 3.6, 7.0), 1.8, Color(0.6, 0.42, 0.28), Color(0.92, 0.94, 0.98), false)
			Placeholders.box(st, Transform3D(bsis, vc3P + Vector3(0, fltH + 0.9, 0)), Vector3(1.0, 0.3, 4.6), colWheel)
		else:
			Placeholders.box(st, Transform3D(bsis, vc3P + Vector3(0, fltH * 0.5 - 0.5, 0)), Vector3(0.7, fltH + 1.0, 0.7), colSteel)
			Placeholders.box(st, Transform3D(bsis, vc3P + Vector3(0, fltH, 0)), Vector3(0.5, 0.4, 5.0), colSteel)
		vc3TopArray.append(vc3P + Vector3(0, fltH + (0.8 if bolStation else 0.0), 0))
	# Cables: thin boxes between the pylon tops, 2 m each side of the middle.
	_vc3CableArray.clear()
	_fltCableLength.clear()
	for fltSide: float in [-2.0, 2.0]:
		var vc3Off := Vector3(vc2Side.x, 0.0, vc2Side.y) * fltSide
		var vc3LineArray := PackedVector3Array()
		var fltTotal := 0.0
		for intI in vc3TopArray.size():
			vc3LineArray.append(vc3TopArray[intI] + vc3Off)
			if intI > 0:
				var vc3From := vc3LineArray[intI - 1]
				var vc3To := vc3LineArray[intI]
				var vc3Mid := (vc3From + vc3To) * 0.5
				var fltLen := vc3From.distance_to(vc3To)
				fltTotal += fltLen
				var vc3Fwd := (vc3To - vc3From).normalized()
				var vc3Right := vc3Fwd.cross(Vector3.UP).normalized()
				var vc3Up := vc3Right.cross(vc3Fwd)
				Placeholders.box(st, Transform3D(Basis(vc3Right, vc3Up, -vc3Fwd), vc3Mid), Vector3(0.06, 0.06, fltLen), Color(0.15, 0.15, 0.17))
		# Up one side (bottom to top), down the other.
		if fltSide > 0.0:
			var vc3Rev := PackedVector3Array()
			for intI in range(vc3LineArray.size() - 1, -1, -1):
				vc3Rev.append(vc3LineArray[intI])
			vc3LineArray = vc3Rev
		_vc3CableArray.append(vc3LineArray)
		_fltCableLength.append(fltTotal)
	st.generate_normals()
	var nodLift := MeshInstance3D.new()
	nodLift.mesh = st.commit()
	nodLift.material_override = _matProps
	add_child(nodLift)
	# The chairs.
	var stChair := SurfaceTool.new()
	stChair.begin(Mesh.PRIMITIVE_TRIANGLES)
	Placeholders.box(stChair, Transform3D(Basis(), Vector3(0, -0.9, 0)), Vector3(0.06, 1.8, 0.06), colSteel)
	Placeholders.box(stChair, Transform3D(Basis(), Vector3(0, -1.85, 0.1)), Vector3(1.9, 0.1, 0.6), Color(0.2, 0.32, 0.55))
	Placeholders.box(stChair, Transform3D(Basis(), Vector3(0, -1.5, -0.2)), Vector3(1.9, 0.6, 0.08), Color(0.2, 0.32, 0.55))
	Placeholders.box(stChair, Transform3D(Basis(), Vector3(0, -1.45, 0.45)), Vector3(1.9, 0.05, 0.05), colSteel)
	stChair.generate_normals()
	var resMulti := MultiMesh.new()
	resMulti.transform_format = MultiMesh.TRANSFORM_3D
	resMulti.mesh = stChair.commit()
	var intChairs := 0
	for fltLen in _fltCableLength:
		intChairs += int(fltLen / fltChairSpacing)
	resMulti.instance_count = intChairs
	_nodChairs = MultiMeshInstance3D.new()
	_nodChairs.multimesh = resMulti
	_nodChairs.material_override = _matProps
	add_child(_nodChairs)
	_move_chairs(0.0)
	print("[SnowTime] lift: %.0f m, %d pylons, %d chairs" % [fltLength, intSpans - 1, intChairs])


## Chairs ride up one cable and down the other, evenly spaced, round and round.
func _move_chairs(fltDelta: float) -> void:
	if _nodChairs == null:
		return
	_fltChairClock += fltDelta * fltChairSpeed
	var resMulti := _nodChairs.multimesh
	var intK := 0
	for intLine in _vc3CableArray.size():
		var vc3LineArray := _vc3CableArray[intLine]
		var fltLen: float = _fltCableLength[intLine]
		var intN := int(fltLen / fltChairSpacing)
		for intC in intN:
			if intK >= resMulti.instance_count:
				return
			var fltD := fmod(_fltChairClock + float(intC) * fltChairSpacing, fltLen)
			# Walk the cable to that distance.
			var intSeg := 0
			while intSeg < vc3LineArray.size() - 2 and fltD > vc3LineArray[intSeg].distance_to(vc3LineArray[intSeg + 1]):
				fltD -= vc3LineArray[intSeg].distance_to(vc3LineArray[intSeg + 1])
				intSeg += 1
			var vc3From := vc3LineArray[intSeg]
			var vc3To := vc3LineArray[intSeg + 1]
			var vc3At := vc3From.lerp(vc3To, clampf(fltD / maxf(vc3From.distance_to(vc3To), 0.01), 0.0, 1.0))
			var vc3Fwd := Vector3(vc3To.x - vc3From.x, 0.0, vc3To.z - vc3From.z).normalized()
			# The chair hangs straight down and faces the way it goes.
			resMulti.set_instance_transform(intK, Transform3D(Basis.looking_at(vc3Fwd, Vector3.UP), vc3At))
			intK += 1
