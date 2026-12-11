class_name Chairlift
extends Node3D
## One chairlift: a station hut at each end, steel pylons between, two cables, and chairs that
## ride up one cable and down the other, round and round. Built from its two ends (world x, z,
## bottom first) on DownhillTerrain's ground. The pylons step off a race piste if one lands on
## it, and stand taller where the ground rises between them, so the chairs clear the snow.
##
## It sits in the terrain's shift group, so it moves with the floating origin.

## Seconds a chair takes per metre, and metres between chairs.
var fltChairSpeed := 2.6
var fltChairSpacing := 24.0
## Height of a pylon (metres), and about how far apart they stand.
var fltPylonHeight := 11.0
var fltPylonSpacing := 70.0
## The two ends (world x, z), bottom first.
var vc2Bottom := Vector2.ZERO
var vc2Top := Vector2.ZERO

var _nodTerrain: DownhillTerrain
var _nodChairs: MultiMeshInstance3D
var _vc3CableArray: Array[PackedVector3Array] = [] # up, then down (local)
var _fltCableLengthArray: Array[float] = []
var _fltClock := 0.0

const CLEARANCE := 6.5 # metres from the snow to the cable (a chair hangs 1.9 m under it)


func build(nodTerrain: DownhillTerrain, vc2A: Vector2, vc2B: Vector2, resProps: Material) -> void:
	_nodTerrain = nodTerrain
	vc2Bottom = vc2A
	vc2Top = vc2B
	add_to_group(nodTerrain.shift_group)
	position = _scene(vc2A)
	var vc2Dir := (vc2B - vc2A).normalized()
	var vc2Side := Vector2(-vc2Dir.y, vc2Dir.x)
	var fltLength := vc2A.distance_to(vc2B)
	var intSpans := maxi(int(ceil(fltLength / fltPylonSpacing)), 2)
	# Where each pylon stands (world): evenly along, stepped off a piste.
	var vc2SpotArray := PackedVector2Array()
	for intI in intSpans + 1:
		var fltF := float(intI) / float(intSpans)
		var vc2P := vc2A.lerp(vc2B, fltF)
		if intI > 0 and intI < intSpans:
			vc2P = _off_piste(vc2P, vc2Dir, fltLength / float(intSpans) * 0.45)
		vc2SpotArray.append(vc2P)
	# Cable tops: a pylon's height, raised where the ground between would come too close.
	var fltTopArray := PackedFloat32Array()
	for intI in vc2SpotArray.size():
		var bolStation := intI == 0 or intI == intSpans
		fltTopArray.append(_height(vc2SpotArray[intI]) + (5.3 if bolStation else fltPylonHeight))
	for intPass in 3:
		for intI in intSpans:
			var vc2P := vc2SpotArray[intI]
			var vc2Q := vc2SpotArray[intI + 1]
			var intSamples := maxi(int(vc2P.distance_to(vc2Q) / 6.0), 2)
			var fltShort := 0.0
			for intS in range(1, intSamples):
				var fltT := float(intS) / float(intSamples)
				var fltCable := lerpf(fltTopArray[intI], fltTopArray[intI + 1], fltT)
				fltShort = maxf(fltShort, _height(vc2P.lerp(vc2Q, fltT)) + CLEARANCE - fltCable)
			if fltShort > 0.0:
				# Raise the pylon end(s) of this span (not the stations).
				if intI > 0:
					fltTopArray[intI] += fltShort
				if intI + 1 < intSpans:
					fltTopArray[intI + 1] += fltShort
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fltYaw := atan2(-vc2Dir.y, vc2Dir.x) # local +X along the lift
	var colSteel := Color(0.42, 0.45, 0.5)
	var colWheel := Color(0.25, 0.27, 0.3)
	var vc3TopArray := PackedVector3Array()
	for intI in vc2SpotArray.size():
		var vc3P := _scene(vc2SpotArray[intI]) - position
		var bolStation := intI == 0 or intI == intSpans
		var fltH := fltTopArray[intI] - _height(vc2SpotArray[intI])
		var bsis := Basis(Vector3.UP, fltYaw)
		if bolStation:
			# A hut with a roof over the bull wheel.
			Placeholders.house(st, Transform3D(bsis, vc3P + Vector3(0, -0.3, 0)), Vector3(9.0, 3.6, 7.0), 1.8, Color(0.6, 0.42, 0.28), Color(0.92, 0.94, 0.98), false)
			Placeholders.box(st, Transform3D(bsis, vc3P + Vector3(0, fltH + 0.1, 0)), Vector3(1.0, 0.3, 4.6), colWheel)
		else:
			Placeholders.box(st, Transform3D(bsis, vc3P + Vector3(0, fltH * 0.5 - 0.5, 0)), Vector3(0.7, fltH + 1.0, 0.7), colSteel)
			Placeholders.box(st, Transform3D(bsis, vc3P + Vector3(0, fltH, 0)), Vector3(0.5, 0.4, 5.0), colSteel)
		vc3TopArray.append(vc3P + Vector3(0, fltH, 0))
	# Cables: thin boxes between the pylon tops, 2 m each side of the middle.
	_vc3CableArray.clear()
	_fltCableLengthArray.clear()
	for fltSide: float in [-2.0, 2.0]:
		var vc3Off := Vector3(vc2Side.x, 0.0, vc2Side.y) * fltSide
		var vc3LineArray := PackedVector3Array()
		var fltTotal := 0.0
		for intI in vc3TopArray.size():
			vc3LineArray.append(vc3TopArray[intI] + vc3Off)
			if intI > 0:
				var vc3From := vc3LineArray[intI - 1]
				var vc3To := vc3LineArray[intI]
				var fltLen := vc3From.distance_to(vc3To)
				fltTotal += fltLen
				var vc3Fwd := (vc3To - vc3From).normalized()
				var vc3Right := vc3Fwd.cross(Vector3.UP).normalized()
				var vc3Up := vc3Right.cross(vc3Fwd)
				Placeholders.box(st, Transform3D(Basis(vc3Right, vc3Up, -vc3Fwd), (vc3From + vc3To) * 0.5), Vector3(0.06, 0.06, fltLen), Color(0.15, 0.15, 0.17))
		# Up one side (bottom to top), down the other.
		if fltSide > 0.0:
			var vc3RevArray := PackedVector3Array()
			for intI in range(vc3LineArray.size() - 1, -1, -1):
				vc3RevArray.append(vc3LineArray[intI])
			vc3LineArray = vc3RevArray
		_vc3CableArray.append(vc3LineArray)
		_fltCableLengthArray.append(fltTotal)
	st.generate_normals()
	var nodLift := MeshInstance3D.new()
	nodLift.mesh = st.commit()
	nodLift.material_override = resProps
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
	for fltLen in _fltCableLengthArray:
		intChairs += int(fltLen / fltChairSpacing)
	resMulti.instance_count = intChairs
	_nodChairs = MultiMeshInstance3D.new()
	_nodChairs.multimesh = resMulti
	_nodChairs.material_override = resProps
	add_child(_nodChairs)
	_fltClock = randf() * 1000.0
	_move_chairs(0.0)


## Metres of lift (end to end, flat).
func length() -> float:
	return vc2Bottom.distance_to(vc2Top)


func _process(fltDelta: float) -> void:
	_move_chairs(fltDelta)


## Chairs ride up one cable and down the other, evenly spaced.
func _move_chairs(fltDelta: float) -> void:
	if _nodChairs == null:
		return
	_fltClock += fltDelta * fltChairSpeed
	var resMulti := _nodChairs.multimesh
	var intK := 0
	for intLine in _vc3CableArray.size():
		var vc3LineArray := _vc3CableArray[intLine]
		var fltLen: float = _fltCableLengthArray[intLine]
		var intN := int(fltLen / fltChairSpacing)
		for intC in intN:
			if intK >= resMulti.instance_count:
				return
			var fltD := fmod(_fltClock + float(intC) * fltChairSpacing, fltLen)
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


## A pylon spot moved along the line (up to fltMax either way) until it is off the piste.
func _off_piste(vc2P: Vector2, vc2Dir: Vector2, fltMax: float) -> Vector2:
	var resSettings := _nodTerrain.settings
	if not resSettings.course:
		return vc2P
	var fltClear := resSettings.course_width * 0.5 + 4.0
	if resSettings.course_distance(vc2P.x, vc2P.y) >= fltClear:
		return vc2P
	var fltStep := 4.0
	while fltStep <= fltMax:
		for fltSign: float in [1.0, -1.0]:
			var vc2Try := vc2P + vc2Dir * fltStep * fltSign
			if resSettings.course_distance(vc2Try.x, vc2Try.y) >= fltClear:
				return vc2Try
		fltStep += 4.0
	return vc2P


func _height(vc2World: Vector2) -> float:
	return _nodTerrain.settings.height(vc2World.x, vc2World.y) - _nodTerrain.get_origin().y


## A world spot (x, z) in scene space, on the ground.
func _scene(vc2World: Vector2) -> Vector3:
	var vc3 := _nodTerrain.to_scene(Vector3(vc2World.x, 0.0, vc2World.y))
	vc3.y = _nodTerrain.get_height(vc3.x, vc3.z)
	return vc3
