class_name Race
extends Node3D
## Slalom and Downhill race: the flags, the start and finish banners and the village round
## the finish, all placed along DownhillTerrain's course (its Course settings group),
## and the timing: the clock starts at the start banner and stops at the finish; every flag
## missed adds GameSettings.MISS_PENALTY seconds.
##
## Slalom: single flags, red on the left of the line and blue on the right, in turn. Go round
## each on its outside: pass to the left of a red flag and to the right of a blue one, so you
## weave left and right all the way down. Downhill race: pairs of flags (a gate) across a wide
## piste; pass between them.
##
## The flag spacing, offsets, gate width and flag size come from Main's "Slalom" and
## "Downhill race" groups in the inspector; the course style scales them (STYLE_*).
## The chairlifts are game/lifts.gd's.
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

## How the course style (0 gentle .. 3 wild) scales the inspector's numbers: slalom flag
## spacing and offset, downhill gate spacing and width.
const STYLE_SLALOM_SPACING := [1.2, 1.0, 0.85, 0.72]
const STYLE_SLALOM_OFFSET := [0.8, 1.0, 1.2, 1.4]
const STYLE_GATE_SPACING := [1.2, 1.0, 0.85, 0.7]
const STYLE_GATE_WIDTH := [1.2, 1.0, 0.9, 0.8]

## Metres between the course's points (DownhillTerrain's course step).
const POINT_STEP := 8.0

## Slalom: metres between flags along the course, and how far each flag sits from the line.
## Further apart and closer in is easier and faster; closer together and further out is
## harder and slower.
var fltSlalomSpacing := 26.0
var fltSlalomOffset := 5.5
## Downhill race: the gap between a gate's two flags, and metres between gates.
var fltGateWidth := 26.0
var fltGateSpacing := 100.0
## Flag size (1 = a real gate's: a 2.4 m pole, a 1.1 m pennant).
var fltSlalomFlagSize := 1.4
var fltDownhillFlagSize := 2.2
## The village round the finish: how far past the finish line its middle is, and its radius.
var fltVillageAhead := 30.0
var fltVillageRadius := 80.0

## Tracks in the snow along the racing line: on or off, how many grooves, how dark (0 to 1)
## and how far off (metres) they fade out. Set from Main ("Piste, ramps and tracks").
var bolTracks := true
var intTrackCount := 3
var fltTrackStrength := 0.7
var fltTrackFade := 150.0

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
var _fltGateHalf := 13.0
var _matFlag: StandardMaterial3D
var _matProps: StandardMaterial3D
var _matVillage: ShaderMaterial
var _vc3StopPoint := Vector3.ZERO # world
var _fltLastRide := 0.0 # The rider's own clock at the last update (the race runs on it).


func setup(nodTerrainIn: DownhillTerrain, intModeIn: int, intStyle: int) -> void:
	nodTerrain = nodTerrainIn
	intMode = intModeIn as GameSettings.PlayMode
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
	_matVillage = ShaderMaterial.new()
	_matVillage.shader = load("res://shaders/village.gdshader")
	_build_gates(intStyle)
	if bolTracks:
		_build_tracks()
	_build_banner(START_INDEX, 1.0, false)
	_build_banner(_intFinish, 1.6, true)
	_build_village()
	print("[SnowTime] %s course: %.1f km, %d flags, finish %.0f m down" % [GameSettings.PLAY_NAMES[intMode],
		float(_intFinish) * POINT_STEP / 1000.0, gateArray.size(),
		resSettings.height(_vc2PointArray[0].x, _vc2PointArray[0].y) - resSettings.height(_vc2PointArray[_intFinish].x, _vc2PointArray[_intFinish].y)])


## Course points from one flag (or gate) to the next, for the inspector's spacing in metres
## and the course style. Main places the ramps from this too, so they stay between the flags.
static func gate_step(bolSlalom: bool, intStyle: int, fltSpacing: float) -> int:
	var fltScale: float = STYLE_SLALOM_SPACING[intStyle] if bolSlalom else STYLE_GATE_SPACING[intStyle]
	return maxi(int(round(fltSpacing * fltScale / POINT_STEP)), 2)


## The course point the first flag (or gate) stands at.
static func first_gate(intStep: int) -> int:
	return START_INDEX + intStep + 2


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


## The course's points (world x, z), every 8 m from the start through the run-out.
func course_points() -> PackedVector2Array:
	return _vc2PointArray


## Where the rider is along the course, in points (fractional).
func course_index() -> float:
	return _fltIndex


## A point to steer at (scene space), for the autopilot: down the line, round the flags.
func aim_point(_vc3RiderScene: Vector3) -> Vector3:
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
func update(_fltDelta: float, nodRider: Snowboarder) -> void:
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
			bolMade = absf(fltAcross) < _fltGateHalf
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
	intStyle = clampi(intStyle, 0, 3)
	var bolSlalom := intMode == GameSettings.PlayMode.SLALOM
	var fltOffset: float = fltSlalomOffset * STYLE_SLALOM_OFFSET[intStyle]
	_fltGateHalf = fltGateWidth * STYLE_GATE_WIDTH[intStyle] * 0.5
	var fltSize := fltSlalomFlagSize if bolSlalom else fltDownhillFlagSize
	var intStep := gate_step(bolSlalom, intStyle, fltSlalomSpacing if bolSlalom else fltGateSpacing)
	var intI := first_gate(intStep)
	var intK := 0
	while intI < _intFinish - 4:
		var vc2Across := _across(intI)
		var dicGate := {"index": intI, "centre": _vc2PointArray[intI], "across": vc2Across, "result": 0,
			"side": 0, "offset": 0.0, "half": _fltGateHalf, "colour": RED if intK % 2 == 0 else BLUE, "nodes": []}
		if bolSlalom:
			# Red on the left, blue on the right, in turn.
			dicGate.side = -1 if intK % 2 == 0 else 1
			dicGate.offset = fltOffset
			dicGate.nodes.append(_flag(dicGate.centre + vc2Across * float(dicGate.side) * fltOffset, dicGate.colour, vc2Across, fltSize))
		else:
			dicGate.nodes.append(_flag(dicGate.centre - vc2Across * _fltGateHalf, dicGate.colour, vc2Across, fltSize))
			dicGate.nodes.append(_flag(dicGate.centre + vc2Across * _fltGateHalf, dicGate.colour, -vc2Across, fltSize))
		gateArray.append(dicGate)
		intI += intStep
		intK += 1


## The racing line (world x, z), one point per course point from the start to the finish:
## round the outside of each slalom flag, or through the downhill gates cutting the inside of
## the bends. Between flags it eases from one side to the other.
func racing_line() -> PackedVector2Array:
	var intEnd := mini(_intFinish + 2, _vc2PointArray.size() - 1)
	var fltSideArray := PackedFloat32Array()
	fltSideArray.resize(intEnd + 1)
	if intMode == GameSettings.PlayMode.SLALOM:
		# Pinned at each flag (a little outside it), eased in between with a cosine.
		var intLast := 0
		var fltLast := 0.0
		for dicGate in gateArray:
			var intAt: int = dicGate.index
			var fltAt: float = float(dicGate.side) * (dicGate.offset + 1.6)
			for intI in range(intLast, mini(intAt, intEnd) + 1):
				var fltT := float(intI - intLast) / maxf(float(intAt - intLast), 1.0)
				fltSideArray[intI] = lerpf(fltLast, fltAt, 0.5 - 0.5 * cos(PI * fltT))
			intLast = intAt
			fltLast = fltAt
		for intI in range(intLast, intEnd + 1):
			var fltT := clampf(float(intI - intLast) / 4.0, 0.0, 1.0)
			fltSideArray[intI] = lerpf(fltLast, 0.0, 0.5 - 0.5 * cos(PI * fltT))
	else:
		# Downhill: to the inside of each bend, more on sharper ones, inside the gates.
		var fltMost := maxf(_fltGateHalf - 4.0, 0.0)
		for intI in range(1, intEnd):
			var vc2In := (_vc2PointArray[intI] - _vc2PointArray[intI - 1]).normalized()
			var vc2Out := (_vc2PointArray[intI + 1] - _vc2PointArray[intI]).normalized()
			var fltBend := vc2In.cross(vc2Out) # + = bending right... measured per 8 m
			fltSideArray[intI] = clampf(fltBend * 260.0, -fltMost, fltMost)
		# Smooth it out (a few passes of a running average), and ease in at the start.
		for intPass in 6:
			var fltCopy := fltSideArray.duplicate()
			for intI in range(1, intEnd):
				fltSideArray[intI] = (fltCopy[intI - 1] + 2.0 * fltCopy[intI] + fltCopy[intI + 1]) * 0.25
		for intI in range(0, mini(START_INDEX + 6, intEnd + 1)):
			fltSideArray[intI] *= float(intI) / float(START_INDEX + 6)
	var vc2LineArray := PackedVector2Array()
	for intI in intEnd + 1:
		vc2LineArray.append(_vc2PointArray[intI] + _across(intI) * fltSideArray[intI])
	return vc2LineArray


## Tracks in the snow along the racing line, as if a few riders had gone down before: thin
## grooves a board wide, each wandering a little off the line, built in strips (scene space).
func _build_tracks() -> void:
	var vc2LineArray := racing_line()
	if vc2LineArray.size() < 4:
		return
	# Every metre along the line (Catmull-Rom through the course points).
	var vc2DenseArray := PackedVector2Array()
	for intI in vc2LineArray.size() - 1:
		var vc2P0 := vc2LineArray[maxi(intI - 1, 0)]
		var vc2P1 := vc2LineArray[intI]
		var vc2P2 := vc2LineArray[intI + 1]
		var vc2P3 := vc2LineArray[mini(intI + 2, vc2LineArray.size() - 1)]
		var intSteps := maxi(int(vc2P1.distance_to(vc2P2)), 1)
		for intK in intSteps:
			var fltT := float(intK) / float(intSteps)
			var fltT2 := fltT * fltT
			var fltT3 := fltT2 * fltT
			vc2DenseArray.append(0.5 * ((2.0 * vc2P1) + (vc2P2 - vc2P0) * fltT + (2.0 * vc2P0 - 5.0 * vc2P1 + 4.0 * vc2P2 - vc2P3) * fltT2 + (3.0 * vc2P1 - vc2P0 - 3.0 * vc2P2 + vc2P3) * fltT3))
	vc2DenseArray.append(vc2LineArray[vc2LineArray.size() - 1])
	var resShader := load("res://game/tracks.gdshader") as Shader
	var resMat := ShaderMaterial.new()
	resMat.shader = resShader
	resMat.set_shader_parameter("strength", fltTrackStrength)
	resMat.set_shader_parameter("fade_distance", fltTrackFade)
	var resBandMat := ShaderMaterial.new()
	resBandMat.shader = resShader
	resBandMat.set_shader_parameter("band", true)
	resBandMat.set_shader_parameter("strength", fltTrackStrength)
	resBandMat.set_shader_parameter("fade_distance", fltTrackFade * 1.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = nodTerrain.settings.seed * 7 + intMode
	const CHUNK := 120
	# The wide scraped band first (drawn under the grooves), then one groove per rider.
	for intTrack in range(-1, intTrackCount):
		var bolBand := intTrack < 0
		# Each rider: a little off the line, wandering slowly, with a board 26 to 32 cm wide.
		var fltOff := 0.0 if intTrack <= 0 else rng.randf_range(-0.9, 0.9)
		var fltWobble := 0.0 if bolBand else rng.randf_range(0.15, 0.45)
		var fltWave := rng.randf_range(18.0, 40.0)
		var fltPhase := rng.randf_range(0.0, TAU)
		var fltHalf := 1.3 if bolBand else rng.randf_range(0.13, 0.16)
		var intStart := 0
		while intStart < vc2DenseArray.size() - 1:
			var intStop := mini(intStart + CHUNK, vc2DenseArray.size() - 1)
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for intI in range(intStart, intStop + 1):
				var vc2Here := vc2DenseArray[intI]
				var vc2Dir := (vc2DenseArray[mini(intI + 1, vc2DenseArray.size() - 1)] - vc2DenseArray[maxi(intI - 1, 0)]).normalized()
				var vc2Side := Vector2(-vc2Dir.y, vc2Dir.x)
				var fltShift := fltOff + fltWobble * sin(float(intI) / fltWave * TAU + fltPhase)
				var vc2Mid := vc2Here + vc2Side * fltShift
				for fltU: float in [0.0, 1.0]:
					var vc2At := vc2Mid + vc2Side * (fltU - 0.5) * 2.0 * fltHalf
					var vc3At := _scene(vc2At, 0.02 if bolBand else 0.03)
					st.set_uv(Vector2(fltU, float(intI)))
					st.set_normal(_ground_up(vc3At))
					st.add_vertex(vc3At)
			var nodStrip := MeshInstance3D.new()
			nodStrip.name = "TrackBand" if bolBand else "Track"
			nodStrip.mesh = st.commit()
			nodStrip.material_override = resBandMat if bolBand else resMat
			nodStrip.sorting_offset = -1.0 if bolBand else 0.0
			nodStrip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(nodStrip)
			intStart = intStop


## The ground's up direction at a scene position (over about a metre).
func _ground_up(vc3At: Vector3) -> Vector3:
	var fltDx := nodTerrain.get_height(vc3At.x + 1.0, vc3At.z) - nodTerrain.get_height(vc3At.x - 1.0, vc3At.z)
	var fltDz := nodTerrain.get_height(vc3At.x, vc3At.z + 1.0) - nodTerrain.get_height(vc3At.x, vc3At.z - 1.0)
	return Vector3(-fltDx, 2.0, -fltDz).normalized()


## One flag: a pole with a pennant, standing at a world spot, the pennant out towards `vc2Out`.
func _flag(vc2World: Vector2, colFlag: Color, vc2Out: Vector2, fltSize: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# fltSize 1 = a real gate; bigger reads better from the far camera.
	var fltPole := 0.07 * maxf(fltSize, 1.0)
	Placeholders.box(st, Transform3D(Basis(), Vector3(0, 1.2, 0) * fltSize), Vector3(fltPole, 2.4 * fltSize, fltPole), Color(0.95, 0.95, 0.95))
	Placeholders.box(st, Transform3D(Basis(), Vector3(0.55, 1.95, 0) * fltSize), Vector3(1.1 * fltSize, 0.8 * fltSize, 0.03 * maxf(fltSize, 1.0)), Color.WHITE)
	st.generate_normals()
	var nodFlag := MeshInstance3D.new()
	nodFlag.mesh = st.commit()
	var resMat := _matFlag.duplicate() as StandardMaterial3D
	resMat.albedo_color = colFlag
	resMat.emission_enabled = true
	resMat.emission = colFlag * 0.35
	nodFlag.material_override = resMat
	nodFlag.position = _scene(vc2World)
	# The pennant (along local +X) points away from the line.
	nodFlag.rotation.y = atan2(-vc2Out.y, vc2Out.x)
	add_child(nodFlag)
	return nodFlag


func _colour_gate(dicGate: Dictionary) -> void:
	var colShow: Color = dicGate.colour if dicGate.result >= 0 else GREY
	for nodFlag: MeshInstance3D in dicGate.nodes:
		var resMat := nodFlag.material_override as StandardMaterial3D
		resMat.albedo_color = colShow
		resMat.emission = colShow * (0.35 if dicGate.result >= 0 else 0.0)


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


## The village round the finish: chalets with snow on their roofs in a ring round the finish
## area, open up the course so you ride in through the gap, a second ring behind, a clock
## tower and benches inside (from Downhill Surf's town pieces, dressed for snow). Any spot on
## a lift's line or the piste is left free. The windows and clock faces light up at night
## (shaders/village.gdshader).
func _build_village() -> void:
	var resSettings := nodTerrain.settings
	var vc2Finish := _vc2PointArray[_intFinish]
	var vc2Dir := (_vc2PointArray[_vc2PointArray.size() - 1] - vc2Finish).normalized()
	var vc2Side := Vector2(-vc2Dir.y, vc2Dir.x)
	var vc2Centre := vc2Finish + vc2Dir * fltVillageAhead
	# You stop a little past the middle.
	var vc2Stop := vc2Centre + vc2Dir * fltVillageRadius * 0.2
	_vc3StopPoint = Vector3(vc2Stop.x, resSettings.height(vc2Stop.x, vc2Stop.y), vc2Stop.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = resSettings.seed + 77
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vc3Origin := _scene(vc2Centre)
	var colSnow := Color(0.92, 0.94, 0.98)
	var arrWalls := [Color(0.55, 0.38, 0.24), Color(0.62, 0.45, 0.3), Color(0.92, 0.88, 0.8), Color(0.72, 0.5, 0.34)]
	var intCount := 0
	# Angle 0 is straight on down the run-out; the gap (where the course comes in) is at PI.
	var fltGap := deg_to_rad(48.0)
	for intRing in 2:
		var fltR := fltVillageRadius + float(intRing) * 30.0
		var fltA := -PI + fltGap + (0.0 if intRing == 0 else 0.12)
		while fltA < PI - fltGap:
			var vc2Out := vc2Dir * cos(fltA) + vc2Side * sin(fltA)
			var vc2Spot := vc2Centre + vc2Out * (fltR + rng.randf_range(-4.0, 4.0))
			var vc3Size := Vector3(rng.randf_range(8.0, 12.0), rng.randf_range(4.5, 7.0), rng.randf_range(7.0, 10.0))
			if resSettings.lift_distance(vc2Spot.x, vc2Spot.y) > 14.0 and resSettings.course_distance(vc2Spot.x, vc2Spot.y) > resSettings.course_width * 0.5 + 8.0:
				# Fronts (+Z) face the middle.
				var fltYaw := atan2(-vc2Out.x, -vc2Out.y) + rng.randf_range(-0.08, 0.08)
				var vc3Spot := _scene(vc2Spot) - vc3Origin
				Placeholders.house(st, Transform3D(Basis(Vector3.UP, fltYaw), vc3Spot + Vector3(0, -0.3, 0)), vc3Size,
					rng.randf_range(2.6, 3.8), arrWalls[rng.randi() % arrWalls.size()], colSnow, true)
				intCount += 1
			fltA += (vc3Size.x + rng.randf_range(7.0, 12.0)) / fltR
	# Benches inside the ring, facing the middle.
	for intB in 8:
		var fltA := -PI + fltGap + (TAU - 2.0 * fltGap) * (float(intB) + 0.5) / 8.0
		var vc2Out := vc2Dir * cos(fltA) + vc2Side * sin(fltA)
		var vc2B := vc2Centre + vc2Out * (fltVillageRadius - 16.0)
		Placeholders.bench(st, Transform3D(Basis(Vector3.UP, atan2(-vc2Out.x, -vc2Out.y)), _scene(vc2B) - vc3Origin))
	st.generate_normals()
	var nodHouses := MeshInstance3D.new()
	nodHouses.mesh = st.commit()
	nodHouses.material_override = _matVillage
	nodHouses.position = vc3Origin
	add_child(nodHouses)
	# The clock tower inside the ring, off to one side of where you stop, facing the finish.
	var vc2TowerOut := (vc2Dir * 0.5 + vc2Side * 0.87).normalized()
	var nodTower := MeshInstance3D.new()
	nodTower.mesh = Placeholders.clock_tower()
	nodTower.material_override = _matVillage
	nodTower.position = _scene(vc2Centre + vc2TowerOut * fltVillageRadius * 0.6, -0.4)
	nodTower.rotation.y = atan2(-vc2TowerOut.x, -vc2TowerOut.y)
	add_child(nodTower)
	print("[SnowTime] village: %d chalets in a ring round the finish and a clock tower" % intCount)
