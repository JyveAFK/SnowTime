class_name Minimap
extends Control
## A small top-down map for Slalom and Downhill race, turned so the way the rider faces is up:
## the piste ahead, the flags (red and blue, grey once missed, faded once made), the next one
## ringed, and an arrow on the rim when it is off the map. Main's "Race map" group in the
## inspector turns it on and sets how far it shows.

## Metres from the middle to the rim.
var fltRange := 160.0
var nodRace: Race
var nodRider: Snowboarder

const RADIUS := 92.0
const COL_BACK := Color(0.06, 0.1, 0.2, 0.55)
const COL_RIM := Color(1, 1, 1, 0.5)
const COL_PISTE := Color(0.85, 0.92, 1.0, 0.35)
const COL_RIDER := Color(1.0, 0.85, 0.25)

var _vc2Right := Vector2.RIGHT # the rider's right and nose, world x, z
var _vc2Nose := Vector2.UP
var _vc2Rider := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(RADIUS, RADIUS) * 2.0 + Vector2(8, 8)
	size = custom_minimum_size


func _process(_fltDelta: float) -> void:
	if visible:
		queue_redraw()


## World x, z to a point on the map (the rider in the middle, facing up).
func _to_map(vc2World: Vector2) -> Vector2:
	var vc2D := vc2World - _vc2Rider
	return size * 0.5 + Vector2(vc2D.dot(_vc2Right), -vc2D.dot(_vc2Nose)) * (RADIUS / fltRange)


func _draw() -> void:
	if nodRace == null or nodRider == null or nodRace.nodTerrain == null:
		return
	var vc2Mid := size * 0.5
	draw_circle(vc2Mid, RADIUS, COL_BACK)
	var vc3World := nodRace.nodTerrain.to_world(nodRider.global_position)
	_vc2Rider = Vector2(vc3World.x, vc3World.z)
	var fltH := nodRider.fltHeading
	_vc2Nose = Vector2(-sin(fltH), -cos(fltH))
	_vc2Right = Vector2(cos(fltH), -sin(fltH))
	var fltScale := RADIUS / fltRange
	# The piste: the course line, as wide as the piste, near the rider.
	var vc2PointArray := nodRace.course_points()
	var intAt := int(nodRace.course_index())
	var intSpan := int(fltRange / 8.0) + 4
	var vc2LineArray := PackedVector2Array()
	for intI in range(maxi(intAt - intSpan, 0), mini(intAt + intSpan * 2, vc2PointArray.size())):
		var vc2P := _to_map(vc2PointArray[intI])
		if vc2P.distance_to(vc2Mid) < RADIUS + 20.0:
			vc2LineArray.append(_clip(vc2P, vc2Mid))
	if vc2LineArray.size() >= 2:
		draw_polyline(vc2LineArray, COL_PISTE, maxf(nodRace.nodTerrain.settings.course_width * fltScale, 3.0), true)
	# The flags.
	var dicNext := nodRace.next_gate()
	for dicGate: Dictionary in nodRace.gateArray:
		var colFlag: Color = dicGate.colour
		if dicGate.result < 0:
			colFlag = Race.GREY
		elif dicGate.result > 0:
			colFlag.a = 0.35
		var bolNext := is_same(dicGate, dicNext)
		for vc2Spot in _flag_spots(dicGate):
			var vc2P := _to_map(vc2Spot)
			if vc2P.distance_to(vc2Mid) > RADIUS - 3.0:
				continue
			draw_circle(vc2P, 4.5 if bolNext else 3.0, colFlag)
			if bolNext:
				draw_arc(vc2P, 8.0, 0.0, TAU, 20, Color(1, 1, 1, 0.9), 2.0, true)
	# The next flag off the map: an arrow on the rim pointing at it.
	if not dicNext.is_empty():
		var vc2To := _to_map(dicNext.centre) - vc2Mid
		if vc2To.length() > RADIUS - 6.0:
			var vc2Dir := vc2To.normalized()
			var vc2Tip := vc2Mid + vc2Dir * (RADIUS - 2.0)
			var vc2Side := Vector2(-vc2Dir.y, vc2Dir.x)
			var colArrow: Color = dicNext.colour
			draw_colored_polygon(PackedVector2Array([vc2Tip, vc2Tip - vc2Dir * 14.0 + vc2Side * 8.0, vc2Tip - vc2Dir * 14.0 - vc2Side * 8.0]), colArrow)
	# The rider: an arrow in the middle, pointing up.
	draw_colored_polygon(PackedVector2Array([vc2Mid + Vector2(0, -9), vc2Mid + Vector2(6, 7), vc2Mid + Vector2(0, 3), vc2Mid + Vector2(-6, 7)]), COL_RIDER)
	draw_arc(vc2Mid, RADIUS, 0.0, TAU, 48, COL_RIM, 2.0, true)


## Where a gate's flags stand (world x, z).
func _flag_spots(dicGate: Dictionary) -> Array[Vector2]:
	var vc2Centre: Vector2 = dicGate.centre
	var vc2Across: Vector2 = dicGate.across
	if dicGate.side != 0:
		return [vc2Centre + vc2Across * float(dicGate.side) * float(dicGate.offset)]
	var fltHalf: float = dicGate.half
	return [vc2Centre - vc2Across * fltHalf, vc2Centre + vc2Across * fltHalf]


func _clip(vc2P: Vector2, vc2Mid: Vector2) -> Vector2:
	var vc2D := vc2P - vc2Mid
	return vc2Mid + vc2D.limit_length(RADIUS - 2.0)
