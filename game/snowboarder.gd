class_name Snowboarder
extends Node3D
## The rider and the snowboard, free to go anywhere on the mountain (no road to follow).
## Not a physics body: the ride is worked out here, on the ground's height from the terrain.
##
## Speed comes from the slope (gravity along the ground), less air drag, less the snow's own
## friction, less the brake. Steering is leaning: the lean is a spring that eases towards
## where you push it, and the lean angle sets how hard the board turns (a carve holds when
## g * tan(lean) matches speed^2 / radius, so the turn rate is g * tan(lean) / speed).
## The edge grips sideways, so the board's travel swings round with its nose; whatever
## sideways speed the edge takes off goes mostly back into the run when carving cleanly.
##
## Brake (S) scrubs the board sideways and digs the edge in, so you can carve tighter while
## you slow down. W pushes when slow (a skate with the back foot) and tucks when moving
## (less drag, a little past the soft top speed). Holding drift lets the board break loose:
## it turns into the slide, grips less and leans a little deeper (snow uses the ice settings
## from Downhill Surf; frozen pools are slipperier still).
##
## The ground can fall away faster than gravity pulls you down (ledge drops, the far side of a
## rise, crests at speed): then you fly, and land on whatever is below. Land very hard, or hit
## a tree fast, and you go down in the snow: W gets you up. Stop for a while with no input and
## the rider steps off to take in the view (W hops back on).
##
## Space hops a small jump. Sliding backwards (after a knock off a tree, say), the board swings
## round to face the way you're going; lean to swing it round your way, straight away.

signal crashed
## Moved to an open gap after a crash into the trees (`bolGapAfterTree`).
signal moved_to_gap
signal stepped_off
signal hopped_on

enum Mode { RIDE, OFF }

@export_group("Speed")
## Soft top speed (km/h): the air drags much harder as you near it. Tucking runs a little
## past it.
@export var fltTopSpeedKmh := 75.0
## Air drag (per metre), and the share of it left while tucked.
@export var fltDrag := 0.0042
@export var fltTuckDrag := 0.5
## Snow friction (a share of the weight): how quickly you slow on the flat.
@export var fltSnowFriction := 0.035
## The same on ice (frozen pools).
@export var fltIceFriction := 0.008
@export var fltBrakePower := 4.5
@export var fltPushPower := 2.4
## Below this speed (m/s) W pushes; above it W tucks.
@export var fltPushSpeed := 4.5
@export var fltMaxSpeed := 45.0
## Speed (m/s) up off the snow when you jump (Space). 4.5 is about a metre high.
@export var fltJumpSpeed := 4.5

@export_group("Lean and steering")
## Furthest lean (radians).
@export var fltMaxLean := 0.85
## How fast the lean follows (higher is snappier). It is a spring, so it eases in and out.
@export var fltLeanResponse := 6.0
## Fastest the board can turn (radians per second), however hard you lean at low speed.
@export var fltMaxTurnRate := 2.6
## Below this speed (m/s) the turn rate stops growing: you pivot the board instead.
@export var fltPivotSpeed := 3.0
## How quickly the edge kills sideways speed (per second): higher grips harder.
@export var fltEdgeGrip := 5.0
## Share of the sideways speed the edge takes off that goes back into the run when carving
## (the rest is scrubbed off as spray).
@export var fltCarveKeep := 0.8
## Braking lets you turn tighter: extra lean (radians) and steering at full brake.
@export var fltBrakeCarveLean := 0.22
@export var fltBrakeCarveSteer := 0.6
## How far (radians) the board swings sideways to scrub speed at full brake.
@export var fltBrakeSkid := 0.9
## Sliding backwards: how fast the board swings round to face the way you're going (radians
## per second; 0 = never, ride switch), and after how many seconds going backwards. Leaning
## swings it round at once, the way you lean.
@export var fltFaceForwardRate := 3.4
@export var fltFaceForwardDelay := 0.35

@export_group("Drift and slide")
## Slide angle (radians) at full drift: snow (Downhill Surf's ice setting) and ice.
@export var fltDriftSlipSnow := 0.55
@export var fltDriftSlipIce := 0.8
## Share of the lean's grip kept while drifting.
@export var fltDriftGripSnow := 0.6
@export var fltDriftGripIce := 0.4
## Speed scrubbed off by a full slide (m/s^2).
@export var fltDriftScrubSnow := 0.35
@export var fltDriftScrubIce := 0.2
## Edge grip kept on ice when not drifting.
@export var fltIceGrip := 0.4

@export_group("Air and crashes")
## Landing harder than this (m/s into the ground) puts you down in the snow.
@export var fltCrashImpact := 11.0
## Hitting a tree faster than this (m/s) puts you down.
@export var fltTreeCrashSpeed := 7.0
## Leaving the lip of a snow ramp: this much speed (m/s) up off it as well (at 54 km/h; less
## when slower), as if the kicker threw you, since the ground the board follows rounds the lip
## off. 0 = just the ramp's shape.
@export var fltRampPop := 3.5
## Hitting a rock faster than this (m/s) puts you down. Jump over them, or ride round.
@export var fltRockCrashSpeed := 6.0
## Seconds after every landing that ride as if drift (Ctrl) was held: the board slides, so your
## travel eases round to where the board points instead of snapping to it. 0 = off.
@export_range(0.0, 1.0, 0.05, "suffix:s") var fltLandingGrace := 0.2
## Seconds stopped, with no input, before the rider steps off to take in the view.
@export var fltStepOffAfter := 4.0
## After hitting a tree, get up in the nearest open gap in the trees (a trail if one is
## close), facing down a clear way, instead of where you fell (Freestyle sets this).
@export var bolGapAfterTree := true
## How far round the crash to look for that gap, in metres.
@export var fltGapSearch := 60.0
## Instead of the gap search: a function that gives the spot to get up at (scene space) and
## the heading there, as [Vector3, float] (or [] to stay). A race puts you back on its piste.
var cllRejoin: Callable
## Metres from the rider to the middle of a tree trunk that counts as a hit (plus the trunk).
@export var fltRiderRadius := 0.35

const GRAVITY := 9.81
const DECK_HEIGHT := 0.03
## Physics steps per second (the ride is stepped in small fixed steps).
const STEP_RATE := 120.0

var nodTerrain: DownhillTerrain
var mode := Mode.RIDE
var bolRiding := false
## Autopilot steers at this point (scene space) instead of S turns, when bolAutoAim is on.
var bolAutoAim := false
var vc3AutoAim := Vector3.ZERO
## Autopilot: rides itself down the fall line in gentle S turns, round the trees (title
## screen, demo). Any input takes over when bolAutoYields is set.
var bolAutopilot := false
var fltAutoSpeed := 12.0

# Inputs, -1..1 for lean, 0..1 for the rest.
var fltInputLean := 0.0
var fltInputBrake := 0.0
var fltInputPush := 0.0
var fltInputDrift := 0.0
## Set to jump at the next step on the snow (it clears itself).
var bolInputJump := false
## Held at a race start: stood still until W (push) is pressed.
var bolHeld := false

var vc3Velocity := Vector3.ZERO
## Radians: the board's nose points along -Z turned by this about +Y.
var fltHeading := 0.0
var fltLean := 0.0
var fltSpeed := 0.0
var bolAirborne := false
var fltAirTime := 0.0
var bolTucked := false
var bolPushing := false
var fltDrift := 0.0
## Radians the board is turned off its line of travel (drift and brake skid; + right).
var fltSlip := 0.0
var fltIce := 0.0
## 0..1: how much snow the edge is throwing (carving hard, braking, drifting).
var fltSpray := 0.0
var fltTurnRate := 0.0
var fltOffTime := 0.0
var bolCrashed := false
var fltRideTime := 0.0
var fltTopSpeed := 0.0
var fltDistance := 0.0
var fltDrop := 0.0
var intCrashes := 0
## Why the last fall happened (for the log and tests).
var strCrashReason := ""
var fltLongestAir := 0.0

var _vc3Normal := Vector3.UP
var _vc3ShownUp := Vector3.UP
var _fltLeanVel := 0.0
var _fltPushPhase := 0.0
var _bolPushWas := false
var _bolTreeCrash := false
var _bolCreviceCrash := false
var _fltStill := 0.0
var _fltStepAccum := 0.0
var _fltStartY := 0.0
var _fltAutoClock := 0.0
var _nodLean: Node3D
var _nodModel: RiderModel
var _nodBoard: Board
var _sprayArray: Array[SnowSpray] = []
var _fltWind := 0.0
var _fltGridStep := 2.0
var _fltBackTime := 0.0
var _fltJumpCool := 0.0
var _fltLandClock := 0.0 # Seconds left of the landing grace.
## True while the board swings round from going backwards.
var bolSwinging := false


@export_group("Your own models")
## Your own rider: a scene (an imported .glb / .gltf / .blend counts) or a plain Mesh. Empty
## = game/rider_model.tscn. Origin at the feet, standing on the board, 1 unit = 1 metre.
## If it has an AnimationPlayer, the clip names in game/rider_model.gd are played for you.
@export var resRiderScene: PackedScene
@export var resRiderMesh: Mesh
## Turn (degrees about up), scale and offset (metres) applied to your rider, to line it up:
## a regular-stance rider stands sideways, facing +X with the left foot towards the nose (-Z),
## so a model made facing -Z wants -90 here.
@export var fltRiderYaw := 0.0
@export var fltRiderScale := 1.0
@export var vc3RiderOffset := Vector3.ZERO
## Your own board: a scene or a plain Mesh. Empty = game/board.tscn. Origin on the snow under
## the middle of the board, nose along -Z, 1 unit = 1 metre. Put the deck under a node named
## "Deck" if only that should tilt onto the edge (otherwise the whole board tilts).
@export var resBoardScene: PackedScene
@export var resBoardMesh: Mesh
@export var fltBoardYaw := 0.0
@export var fltBoardScale := 1.0
## How high the rider's feet stand above the board's origin (the deck's top).
@export var fltDeckHeight := DECK_HEIGHT


func setup(nodTerrainIn: DownhillTerrain) -> void:
	nodTerrain = nodTerrainIn
	_fltGridStep = nodTerrain.settings.cell_size / float(1 << nodTerrain.max_lod) / float(nodTerrain.cell_resolution)
	if _nodLean == null:
		_build_model()
	add_to_group(nodTerrain.shift_group)


## Put the rider on the ground at a scene position, facing downhill, stopped.
func place_at(vc3Spot: Vector3) -> void:
	var vc3Down := nodTerrain.get_downhill_direction(vc3Spot.x, vc3Spot.z)
	fltHeading = atan2(-vc3Down.x, -vc3Down.z)
	global_position = Vector3(vc3Spot.x, ground_height(vc3Spot.x, vc3Spot.z), vc3Spot.z)
	vc3Velocity = _nose() * 3.0
	fltLean = 0.0
	_fltLeanVel = 0.0
	bolAirborne = false
	mode = Mode.RIDE
	bolCrashed = false
	fltDrift = 0.0
	fltSlip = 0.0
	bolSwinging = false
	_fltBackTime = 0.0
	_fltLandClock = 0.0
	bolInputJump = false
	_vc3Normal = ground_normal(global_position.x, global_position.z)
	_vc3ShownUp = _vc3Normal
	reset_stats()
	_place()


func reset_stats() -> void:
	fltRideTime = 0.0
	fltTopSpeed = 0.0
	fltDistance = 0.0
	fltDrop = 0.0
	intCrashes = 0
	fltLongestAir = 0.0
	_fltStartY = nodTerrain.to_world(global_position).y if nodTerrain != null else 0.0


func step(fltDelta: float) -> void:
	if nodTerrain == null or not nodTerrain.is_ready():
		return
	if bolAutopilot:
		_autopilot(fltDelta)
	_fltStepAccum += fltDelta
	var fltDt := 1.0 / STEP_RATE
	var intSteps := 0
	while _fltStepAccum >= fltDt and intSteps < 12:
		_fltStepAccum -= fltDt
		intSteps += 1
		if not bolRiding:
			continue
		fltRideTime += fltDt
		if mode == Mode.RIDE:
			_physics(fltDt)
		else:
			_off(fltDt)
	if intSteps >= 12:
		_fltStepAccum = 0.0
	fltDrop = _fltStartY - nodTerrain.to_world(global_position).y
	_place()


# --- The ground ----------------------------------------------------------------------------

## The ground's height as drawn close up: the finest cells' triangles, so the board sits on
## the snow you see.
func surface_height(fltX: float, fltZ: float) -> float:
	var vc3Origin := nodTerrain.get_origin()
	var fltStep := _fltGridStep
	var fltU := (fltX + vc3Origin.x) / fltStep
	var fltV := (fltZ + vc3Origin.z) / fltStep
	var fltI := floorf(fltU)
	var fltJ := floorf(fltV)
	fltU -= fltI
	fltV -= fltJ
	var fltX0 := fltI * fltStep - vc3Origin.x
	var fltZ0 := fltJ * fltStep - vc3Origin.z
	var fltH10 := nodTerrain.get_height(fltX0 + fltStep, fltZ0)
	var fltH01 := nodTerrain.get_height(fltX0, fltZ0 + fltStep)
	# The same split as the cell mesh: (0,0)-(1,0)-(0,1) and (1,0)-(1,1)-(0,1).
	if fltU + fltV <= 1.0:
		var fltH00 := nodTerrain.get_height(fltX0, fltZ0)
		return fltH00 + (fltH10 - fltH00) * fltU + (fltH01 - fltH00) * fltV
	var fltH11 := nodTerrain.get_height(fltX0 + fltStep, fltZ0 + fltStep)
	return fltH11 + (fltH01 - fltH11) * (1.0 - fltU) + (fltH10 - fltH11) * (1.0 - fltV)


## The ground the board rides on: the drawn surface, softened over about a metre so the
## edges between its triangles don't jolt the board or throw it in the air.
func ground_height(fltX: float, fltZ: float) -> float:
	var fltR := 0.9
	return (2.0 * surface_height(fltX, fltZ) + surface_height(fltX + fltR, fltZ + fltR) + surface_height(fltX - fltR, fltZ + fltR)
		+ surface_height(fltX + fltR, fltZ - fltR) + surface_height(fltX - fltR, fltZ - fltR)) / 6.0


## The ground's up direction, smoothed over about a board length (the triangles' own normals
## would jolt the board at every edge).
func ground_normal(fltX: float, fltZ: float) -> Vector3:
	var fltR := 1.2
	var fltDx := surface_height(fltX + fltR, fltZ) - surface_height(fltX - fltR, fltZ)
	var fltDz := surface_height(fltX, fltZ + fltR) - surface_height(fltX, fltZ - fltR)
	return Vector3(-fltDx, 2.0 * fltR, -fltDz).normalized()


func _nose() -> Vector3:
	return Vector3(-sin(fltHeading), 0.0, -cos(fltHeading))


# --- Riding ----------------------------------------------------------------------------------

func _physics(fltDt: float) -> void:
	var vc3Pos := global_position
	if bolAirborne:
		_air(fltDt, vc3Pos)
		return
	_fltJumpCool -= fltDt
	if bolHeld:
		# Waiting at the start: still, on the snow, until W.
		vc3Velocity = Vector3.ZERO
		fltSpeed = 0.0
		fltSpray = 0.0
		_fltStill = 0.0
		global_position.y = ground_height(vc3Pos.x, vc3Pos.z)
		if fltInputPush > 0.1:
			bolHeld = false
		else:
			bolInputJump = false
			return
	if bolInputJump:
		bolInputJump = false
		if _fltJumpCool <= 0.0:
			_fltJumpCool = 0.6
			vc3Velocity += _vc3Normal * fltJumpSpeed
			global_position = vc3Pos + _vc3Normal * 0.05
			bolAirborne = true
			fltAirTime = 0.0
			return
	var vc3N := _vc3Normal
	var vc3Gravity := Vector3(0.0, -GRAVITY, 0.0)
	var vc3Along := vc3Gravity - vc3N * vc3Gravity.dot(vc3N) # gravity along the ground
	# The board's nose and right side, on the ground.
	var vc3Nose := _nose()
	vc3Nose = (vc3Nose - vc3N * vc3Nose.dot(vc3N)).normalized()
	var vc3Right := vc3Nose.cross(vc3N)
	var fltFwd := vc3Velocity.dot(vc3Nose)
	var fltSide := vc3Velocity.dot(vc3Right)
	fltSpeed = vc3Velocity.length()
	var fltDir := 1.0 if fltFwd >= 0.0 else -1.0 # riding switch (backwards) works too
	fltIce = nodTerrain.get_ice(vc3Pos.x, vc3Pos.z)

	# W: push when slow, tuck when moving (a little overlap so it doesn't flicker).
	var bolW := fltInputPush > 0.1
	if bolW:
		bolTucked = fltSpeed > fltPushSpeed - 0.8 if bolTucked else fltSpeed > fltPushSpeed
	else:
		bolTucked = false
	bolPushing = bolW and not bolTucked
	if bolPushing and not _bolPushWas:
		_fltPushPhase = 0.0
	_bolPushWas = bolPushing

	# Drift: eases in and out with the key (not while pushing or stopped). Just landed counts
	# as holding it.
	var fltDriftHeld := 1.0 if _fltLandClock > 0.0 else fltInputDrift
	_fltLandClock = maxf(_fltLandClock - fltDt, 0.0)
	var fltDriftWant := fltDriftHeld if fltSpeed > 4.0 else 0.0
	fltDrift = move_toward(fltDrift, fltDriftWant, fltDt * (3.0 if fltDriftWant > fltDrift else 2.0))
	var fltGrip := 1.0 - fltDrift * (1.0 - lerpf(fltDriftGripSnow, fltDriftGripIce, fltIce))
	var fltCarve := clampf(fltInputBrake, 0.0, 1.0) * clampf(fltSpeed / 4.0, 0.0, 1.0)

	# Speed along the line of travel.
	var fltTop := fltTopSpeedKmh / 3.6 * (1.12 if bolTucked else 1.0)
	var vc3Travel := vc3Velocity / fltSpeed if fltSpeed > 0.05 else vc3Nose * fltDir
	var fltAcc := -fltDrag * (fltTuckDrag if bolTucked else 1.0) * fltSpeed * fltSpeed
	var fltOver := maxf(fltSpeed - 0.8 * fltTop, 0.0)
	fltAcc -= 0.6 * fltOver * fltOver
	var fltFriction := lerpf(fltSnowFriction, fltIceFriction, fltIce) * GRAVITY * vc3N.y
	fltAcc -= fltFriction if fltSpeed > 0.05 else 0.0
	# Braking: strong enough to hold you even on the steep, scrubbing as the board skids.
	var fltDownhill := maxf(vc3Along.dot(vc3Travel), 0.0)
	fltAcc -= (fltBrakePower + 0.9 * fltDownhill) * fltInputBrake * lerpf(1.0, 0.45, fltIce)
	fltAcc -= lerpf(fltDriftScrubSnow, fltDriftScrubIce, fltIce) * fltDrift * clampf(fltSpeed / 10.0, 0.0, 1.0)
	var fltNewSpeed := maxf(fltSpeed + fltAcc * fltDt, 0.0)
	if fltSpeed > 0.05:
		vc3Velocity *= fltNewSpeed / fltSpeed
	vc3Velocity += vc3Along * fltDt
	if bolPushing:
		_fltPushPhase += fltDt / 0.85
		# Each push: a strong kick, then the foot comes back.
		vc3Velocity += vc3Nose * fltDir * fltPushPower * (1.4 if fmod(_fltPushPhase, 1.0) < 0.45 else 0.3) * fltDt

	# Leaning: a spring towards where you push it (deeper when braking or drifting).
	var fltLeanMax := fltMaxLean + fltBrakeCarveLean * fltCarve + 0.12 * fltDrift
	var fltTarget := clampf(fltInputLean * fltLeanMax * (0.8 + 0.2 * fltBrakeCarveSteer * fltCarve + 0.35 * fltDrift), -fltLeanMax, fltLeanMax)
	if fltSpeed < 1.0:
		fltTarget *= fltSpeed # standing still: no lean, the board pivots instead
	var fltW := fltLeanResponse * (1.0 + 0.4 * fltCarve)
	_fltLeanVel += (fltW * fltW * (fltTarget - fltLean) - 2.0 * fltW * _fltLeanVel) * fltDt
	fltLean = clampf(fltLean + _fltLeanVel * fltDt, -fltLeanMax, fltLeanMax)

	# Steering pull from the lean: the turn that balances it, g tan(lean) / v.
	fltSpeed = vc3Velocity.length()
	var fltPull := GRAVITY * tan(fltLean) * fltGrip * (1.0 + fltBrakeCarveSteer * fltCarve + 0.35 * fltDrift)
	var fltRate := fltPull / maxf(fltSpeed, fltPivotSpeed)
	if fltSpeed < fltPivotSpeed:
		# Slow: twist the board round on the spot.
		fltRate += fltInputLean * 1.4 * (1.0 - fltSpeed / fltPivotSpeed)
	fltTurnRate = clampf(fltRate, -fltMaxTurnRate, fltMaxTurnRate) * fltDir
	# Going backwards: swing round to face the way you're going (lean picks the way round).
	_fltBackTime = _fltBackTime + fltDt if fltFwd < -1.0 and fltSpeed > 1.5 else 0.0
	var bolLeanSwing := _fltBackTime > 0.0 and absf(fltInputLean) > 0.2 and not bolAutopilot
	bolSwinging = fltFaceForwardRate > 0.0 and (bolSwinging or _fltBackTime > fltFaceForwardDelay or bolLeanSwing) and fltSpeed > 1.0
	if bolSwinging:
		var vc3Flat := Vector3(vc3Velocity.x, 0.0, vc3Velocity.z)
		var fltWant := atan2(-vc3Flat.x, -vc3Flat.z)
		var fltOff := wrapf(fltWant - fltHeading, -PI, PI)
		if absf(fltOff) < 0.15:
			bolSwinging = false
		else:
			var fltWay := signf(fltOff)
			if bolLeanSwing or absf(fltInputLean) > 0.2:
				fltWay = -signf(fltInputLean) # lean right turns right (the heading goes down)
			fltTurnRate = -fltWay * fltFaceForwardRate
	fltHeading -= fltTurnRate * fltDt

	# The edge grips: sideways speed dies away, mostly turned back into the run when carving.
	vc3Nose = _nose()
	vc3Nose = (vc3Nose - vc3N * vc3Nose.dot(vc3N)).normalized()
	vc3Right = vc3Nose.cross(vc3N)
	fltFwd = vc3Velocity.dot(vc3Nose)
	fltSide = vc3Velocity.dot(vc3Right)
	var fltEdge := fltEdgeGrip * (1.0 + 1.4 * fltCarve) * lerpf(1.0, fltIceGrip, fltIce) * (1.0 - 0.55 * fltDrift)
	if bolSwinging:
		fltEdge *= 0.08 # sliding round flat on the base
	var fltSideNew := fltSide * exp(-fltDt * fltEdge)
	var fltKeep := fltCarveKeep * (1.0 - 0.6 * fltCarve) * (1.0 - 0.5 * fltDrift)
	var fltLost := absf(fltSide) - absf(fltSideNew)
	var fltFwdNew := fltFwd + (1.0 if fltFwd >= 0.0 else -1.0) * fltLost * fltKeep
	vc3Velocity = vc3Nose * fltFwdNew + vc3Right * fltSideNew
	if fltSpeed < 0.2 and fltInputPush < 0.1:
		vc3Velocity *= exp(-fltDt * 3.0)
	vc3Velocity = vc3Velocity.limit_length(fltMaxSpeed)

	# The board turns off its line in a drift, and sideways to scrub when braking.
	var fltSlipWant := fltDrift * lerpf(fltDriftSlipSnow, fltDriftSlipIce, fltIce) * clampf(fltLean / fltMaxLean, -1.0, 1.0) * clampf(fltSpeed / 10.0, 0.0, 1.0)
	var fltSkidSide := signf(fltLean) if absf(fltLean) > 0.05 else 1.0
	fltSlipWant += fltSkidSide * fltInputBrake * fltBrakeSkid * clampf(fltSpeed / 6.0, 0.0, 1.0)
	fltSlip = lerpf(fltSlip, fltSlipWant, 1.0 - exp(-fltDt * 5.0))
	fltSpray = clampf(maxf(maxf(fltDrift, fltInputBrake), absf(fltLean) / fltMaxLean * 0.6 * (1.0 - fltKeep * 0.5)) * clampf(fltSpeed / 8.0, 0.0, 1.0), 0.0, 1.0)

	# Move, then follow the ground (or leave it, if it falls away faster than gravity pulls).
	var vc3Next := vc3Pos + vc3Velocity * fltDt
	var fltGround := ground_height(vc3Next.x, vc3Next.z)
	var fltGap := vc3Next.y - fltGround
	fltDistance += (vc3Next - vc3Pos).length()
	# Gravity can only pull the board down so far in one step: if the ground drops further,
	# it has fallen away and the board flies.
	if fltGap > 0.5 * GRAVITY * vc3N.y * fltDt * fltDt * 1.3 + 0.002 and fltSpeed > 4.0:
		bolAirborne = true
		fltAirTime = 0.0
		global_position = vc3Next
		if fltRampPop > 0.0 and nodTerrain.get_ramp(vc3Pos.x, vc3Pos.z) > 0.3:
			vc3Velocity += vc3N * fltRampPop * clampf(fltSpeed / 15.0, 0.4, 1.3)
	else:
		vc3Next.y = fltGround
		global_position = vc3Next
		var vc3NewN := ground_normal(vc3Next.x, vc3Next.z)
		var fltKeepSpeed := vc3Velocity.length()
		vc3Velocity -= vc3NewN * vc3Velocity.dot(vc3NewN)
		if vc3Velocity.length() > 0.001:
			vc3Velocity = vc3Velocity.normalized() * fltKeepSpeed
		_vc3Normal = vc3NewN
	_trees()
	if mode == Mode.RIDE:
		_rocks()
	if mode == Mode.RIDE:
		_crevice()
	fltSpeed = vc3Velocity.length()
	fltTopSpeed = maxf(fltTopSpeed, fltSpeed)
	# Stopped, with nothing pressed, for a while: step off and take in the view.
	var bolIdle := absf(fltInputLean) < 0.1 and fltInputPush < 0.1 and fltInputBrake < 0.1
	_fltStill = _fltStill + fltDt if fltSpeed < 0.3 and bolIdle and not bolAutopilot else 0.0
	if _fltStill > fltStepOffAfter:
		_go_off(false)


func _air(fltDt: float, vc3Pos: Vector3) -> void:
	fltAirTime += fltDt
	fltLongestAir = maxf(fltLongestAir, fltAirTime)
	fltSpeed = vc3Velocity.length()
	vc3Velocity.y -= GRAVITY * fltDt
	vc3Velocity *= 1.0 - fltDrag * fltSpeed * fltDt
	# A little spin in the air from the lean; the lean itself eases back.
	fltHeading -= fltInputLean * 1.6 * fltDt
	fltLean = lerpf(fltLean, 0.0, 1.0 - exp(-fltDt * 3.0))
	_fltLeanVel = 0.0
	fltSlip = lerpf(fltSlip, 0.0, 1.0 - exp(-fltDt * 3.0))
	fltSpray = 0.0
	bolTucked = fltInputPush > 0.1
	var vc3Next := vc3Pos + vc3Velocity * fltDt
	fltDistance += (vc3Next - vc3Pos).length()
	var fltGround := ground_height(vc3Next.x, vc3Next.z)
	if vc3Next.y > fltGround:
		global_position = vc3Next
		_rocks()
		return
	# Landing: the speed into the ground is lost, the rest carries on along it.
	vc3Next.y = fltGround
	global_position = vc3Next
	var vc3N := ground_normal(vc3Next.x, vc3Next.z)
	var fltInto := -vc3Velocity.dot(vc3N)
	vc3Velocity += vc3N * maxf(fltInto, 0.0)
	_vc3Normal = vc3N
	bolAirborne = false
	# Landed far off the line of travel (more than about 70 degrees, either way round): down.
	var vc3Flat := Vector3(vc3Velocity.x, 0.0, vc3Velocity.z)
	var fltOff := 0.0
	if vc3Flat.length() > 3.0:
		fltOff = absf(_nose().dot(vc3Flat.normalized()))
	if fltInto > fltCrashImpact or (vc3Flat.length() > 6.0 and fltOff < 0.35):
		_crash("hard landing (%.1f m/s into the snow)" % fltInto if fltInto > fltCrashImpact else "landed sideways")
	else:
		# The board straightens to the nearer of nose or tail along the travel.
		vc3Velocity *= lerpf(1.0, 0.85, clampf(fltInto / fltCrashImpact, 0.0, 1.0))
		# Touch down already sliding (drift takes a third of a second to ease in, too late here).
		if fltLandingGrace > 0.0 and vc3Velocity.length() > 4.0:
			_fltLandClock = fltLandingGrace
			fltDrift = 1.0


func _trees() -> void:
	var vc3Pos := global_position
	for vc3Tree in nodTerrain.get_trees_near(vc3Pos.x, vc3Pos.z, 2.5):
		var fltTrunk := 0.035 * vc3Tree.z + fltRiderRadius
		var vc2Away := Vector2(vc3Pos.x - vc3Tree.x, vc3Pos.z - vc3Tree.y)
		var fltDist := vc2Away.length()
		if fltDist >= fltTrunk:
			continue
		vc2Away = vc2Away / maxf(fltDist, 0.001) if fltDist > 0.001 else Vector2(1.0, 0.0)
		var vc3Away := Vector3(vc2Away.x, 0.0, vc2Away.y)
		global_position = Vector3(vc3Tree.x, vc3Pos.y, vc3Tree.y) + vc3Away * fltTrunk
		global_position.y = ground_height(global_position.x, global_position.z)
		var fltInto := -vc3Velocity.dot(vc3Away)
		if fltInto > fltTreeCrashSpeed:
			_crash("hit a tree at %.0f km/h" % (fltInto * 3.6))
			_bolTreeCrash = true
			return
		if fltInto > 0.0:
			vc3Velocity += vc3Away * fltInto * 1.3 # a glancing knock off the trunk
			vc3Velocity *= 0.8


## Rocks: bump off them, or go down if you hit one hard. Over the top of one (jumping) is fine.
func _rocks() -> void:
	var vc3Pos := global_position
	for vc4Rock in nodTerrain.get_rocks_near(vc3Pos.x, vc3Pos.z, fltRiderRadius + 0.5):
		var fltReach := vc4Rock.z + fltRiderRadius
		var vc2Away := Vector2(vc3Pos.x - vc4Rock.x, vc3Pos.z - vc4Rock.y)
		var fltDist := vc2Away.length()
		if fltDist >= fltReach:
			continue
		# The rock stands about 0.6 of its height out of the snow.
		var fltTop := ground_height(vc4Rock.x, vc4Rock.y) + vc4Rock.w * 0.55
		if vc3Pos.y > fltTop:
			continue
		vc2Away = vc2Away / fltDist if fltDist > 0.001 else Vector2(1.0, 0.0)
		var vc3Away := Vector3(vc2Away.x, 0.0, vc2Away.y)
		global_position = Vector3(vc4Rock.x, vc3Pos.y, vc4Rock.y) + vc3Away * fltReach
		if not bolAirborne:
			global_position.y = ground_height(global_position.x, global_position.z)
		var fltInto := -vc3Velocity.dot(vc3Away)
		if fltInto > fltRockCrashSpeed:
			_crash("hit a rock at %.0f km/h" % (fltInto * 3.6))
			_bolTreeCrash = true # get up clear of it, as after a tree
			return
		if fltInto > 0.0:
			vc3Velocity += vc3Away * fltInto * 1.3 # a glancing knock off the stone
			vc3Velocity *= 0.75


## Riding into a crevice (not over it): down you go, and you get up beside it.
func _crevice() -> void:
	var vc3Pos := global_position
	if nodTerrain.get_crevice(vc3Pos.x, vc3Pos.z) > 0.6:
		_crash("fell into a crevice")
		_bolCreviceCrash = true


func _crash(strWhy: String) -> void:
	strCrashReason = strWhy
	intCrashes += 1
	_go_off(true)
	crashed.emit()


func _go_off(bolCrash: bool) -> void:
	mode = Mode.OFF
	bolCrashed = bolCrash
	fltOffTime = 0.0
	vc3Velocity = Vector3.ZERO
	fltSpeed = 0.0
	fltDrift = 0.0
	_fltLandClock = 0.0
	bolTucked = false
	bolPushing = false
	bolAirborne = false
	_fltStill = 0.0
	if not bolCrash:
		stepped_off.emit()


func _off(fltDt: float) -> void:
	fltOffTime += fltDt
	fltLean = lerpf(fltLean, 0.0, 1.0 - exp(-fltDt * 4.0))
	fltSlip = lerpf(fltSlip, 0.0, 1.0 - exp(-fltDt * 4.0))
	fltSpray = 0.0
	if not bolAirborne:
		global_position.y = ground_height(global_position.x, global_position.z)
	if (fltInputPush > 0.1 or bolAutopilot) and fltOffTime > (1.2 if bolCrashed else 0.4):
		# Up again: face downhill-ish (the nearer way round) and push off.
		mode = Mode.RIDE
		bolCrashed = false
		var bolMoved := false
		if (_bolTreeCrash or _bolCreviceCrash) and cllRejoin.is_valid():
			var arrSpot: Array = cllRejoin.call(global_position)
			if not arrSpot.is_empty():
				_set_spot(arrSpot[0])
				var fltRejoinHeading: float = arrSpot[1]
				fltHeading = fltRejoinHeading
				vc3Velocity = _nose() * 2.5
				bolPushing = true
				_fltPushPhase = 0.0
				_bolTreeCrash = false
				_bolCreviceCrash = false
				hopped_on.emit()
				return
		if (_bolTreeCrash and bolGapAfterTree) or _bolCreviceCrash:
			bolMoved = _move_to_gap()
			if not bolMoved and _bolCreviceCrash:
				# No clear spot found: climb out on the uphill side.
				var vc3Up := -nodTerrain.get_downhill_direction(global_position.x, global_position.z)
				_set_spot(global_position + vc3Up * 12.0)
		_bolTreeCrash = false
		_bolCreviceCrash = false
		var vc3Down := nodTerrain.get_downhill_direction(global_position.x, global_position.z)
		var fltDownHeading := atan2(-vc3Down.x, -vc3Down.z)
		fltHeading = fltDownHeading if bolMoved else lerp_angle(fltHeading, fltDownHeading, 0.6)
		vc3Velocity = _nose() * 2.5
		bolPushing = true
		_fltPushPhase = 0.0
		hopped_on.emit()


## Finds the nearest open spot round the rider with a clear way down: no trees within a few
## metres, none on the next stretch downhill, a trail preferred. Moves there (true) or stays.
func _move_to_gap() -> bool:
	var vc3Pos := global_position
	var vc3Down := nodTerrain.get_downhill_direction(vc3Pos.x, vc3Pos.z)
	var fltBest := INF
	var vc3Best := vc3Pos
	var fltRing := 4.0
	while fltRing <= fltGapSearch:
		var intSteps := maxi(8, int(TAU * fltRing / 4.0))
		for intI in intSteps:
			var fltA := TAU * float(intI) / float(intSteps)
			var vc3Try := vc3Pos + Vector3(cos(fltA), 0.0, sin(fltA)) * fltRing
			if not _clear_way(vc3Try, vc3Down):
				continue
			# Nearer is better; uphill a little worse (you lose ground); a trail much better.
			var fltScore := fltRing - 0.3 * (vc3Try - vc3Pos).dot(vc3Down)
			var settings := nodTerrain.settings
			if settings.trails:
				var vc3World := nodTerrain.to_world(vc3Try)
				if settings.on_trail(vc3World.x, vc3World.z):
					fltScore -= 15.0
			if fltScore < fltBest:
				fltBest = fltScore
				vc3Best = vc3Try
		if fltBest < fltRing - 10.0:
			break # a trail spot this close won't be beaten further out
		fltRing += 3.0
	if fltBest == INF:
		return false
	_set_spot(vc3Best)
	return true


## Moves the rider (getting up) to a spot on the ground, and tells the camera.
func _set_spot(vc3Spot: Vector3) -> void:
	global_position = Vector3(vc3Spot.x, ground_height(vc3Spot.x, vc3Spot.z), vc3Spot.z)
	_vc3Normal = ground_normal(global_position.x, global_position.z)
	_vc3ShownUp = _vc3Normal
	_place()
	moved_to_gap.emit()


## No trees, rocks or crevices within a few metres of a spot, nor along the first 18 m downhill of it.
func _clear_way(vc3Spot: Vector3, vc3Down: Vector3) -> bool:
	for fltAhead: float in [0.0, 7.0, 14.0]:
		var vc3Ahead := vc3Spot + vc3Down * fltAhead
		if not nodTerrain.get_trees_near(vc3Ahead.x, vc3Ahead.z, 4.0).is_empty():
			return false
		if not nodTerrain.get_rocks_near(vc3Ahead.x, vc3Ahead.z, 3.0).is_empty():
			return false
	# Crevices are narrow: look every 2 m down the way.
	for intStep in 9:
		var vc3Ahead := vc3Spot + vc3Down * (2.0 * float(intStep))
		if nodTerrain.get_crevice(vc3Ahead.x, vc3Ahead.z) > 0.0:
			return false
	return true


# --- Autopilot --------------------------------------------------------------------------------

func _autopilot(fltDelta: float) -> void:
	_fltAutoClock += fltDelta
	var vc3Pos := global_position
	var vc3Down := nodTerrain.get_downhill_direction(vc3Pos.x, vc3Pos.z)
	# Gentle S turns across the fall line, or straight at the aim (a race course).
	var fltWant := atan2(-vc3Down.x, -vc3Down.z) + sin(_fltAutoClock * 0.45) * 0.55
	if bolAutoAim:
		var vc3To := vc3AutoAim - vc3Pos
		fltWant = atan2(-vc3To.x, -vc3To.z)
	# Look ahead for trees and swing away from them.
	var vc3Ahead := vc3Pos + _nose() * 9.0
	var fltAvoid := 0.0
	for vc3Tree in nodTerrain.get_trees_near(vc3Ahead.x, vc3Ahead.z, 7.0):
		var vc3To := Vector3(vc3Tree.x - vc3Pos.x, 0.0, vc3Tree.y - vc3Pos.z)
		var fltAcross := vc3To.dot(_nose().cross(Vector3.UP))
		var fltClose := 1.0 - clampf(vc3To.length() / 14.0, 0.0, 1.0)
		fltAvoid -= signf(fltAcross + 0.001) * fltClose
	# Rocks: further ahead the faster you go (they are low, so there's less warning).
	var fltRockLook := maxf(fltSpeed * 0.9, 8.0)
	for fltAt: float in [fltRockLook * 0.5, fltRockLook]:
		var vc3Look := vc3Pos + _nose() * fltAt
		for vc4Rock in nodTerrain.get_rocks_near(vc3Look.x, vc3Look.z, fltAt * 0.25 + 2.0):
			var vc3To := Vector3(vc4Rock.x - vc3Pos.x, 0.0, vc4Rock.y - vc3Pos.z)
			var fltAcross := vc3To.dot(_nose().cross(Vector3.UP))
			var fltClose := 1.0 - clampf(vc3To.length() / (fltRockLook * 1.4), 0.0, 1.0)
			fltAvoid -= signf(fltAcross + 0.001) * fltClose * 1.5
	# A crevice just ahead: jump it.
	if not bolAirborne and fltSpeed > 7.0:
		var vc3Hop := vc3Pos + vc3Velocity.normalized() * clampf(fltSpeed * 0.3, 3.0, 8.0)
		if nodTerrain.get_crevice(vc3Hop.x, vc3Hop.z) > 0.2:
			bolInputJump = true
	# In the trees, keep to a trail if there is one near: lean towards the side where the
	# trail's middle is closer.
	var resSettings := nodTerrain.settings
	if resSettings.trails and fltAvoid != 0.0 and not bolAutoAim:
		var vc3Side := _nose().cross(Vector3.UP) * 5.0
		var vc3L := nodTerrain.to_world(vc3Ahead - vc3Side)
		var vc3R := nodTerrain.to_world(vc3Ahead + vc3Side)
		var fltL := resSettings.trail_distance(vc3L.x, vc3L.z)
		var fltR := resSettings.trail_distance(vc3R.x, vc3R.z)
		if minf(fltL, fltR) < resSettings.trail_spacing * 0.25:
			fltWant -= clampf((fltL - fltR) * 0.08, -0.6, 0.6)
	var fltDiff := wrapf(fltWant - fltHeading, -PI, PI)
	fltInputLean = clampf(-fltDiff * 2.2 + fltAvoid * 1.2, -1.0, 1.0)
	fltInputBrake = clampf((fltSpeed - fltAutoSpeed) / 6.0, 0.0, 1.0)
	fltInputPush = 1.0 if fltSpeed < 3.0 else 0.0
	fltInputDrift = 0.0
	if bolAirborne:
		fltInputLean = 0.0 # no spinning in the air: land straight


# --- Placing the model ----------------------------------------------------------------------

func _place() -> void:
	if _nodLean == null:
		return
	# Stand on the ground's (smoothed) up, nose along the heading, turned by the slip.
	var vc3WantUp := (_vc3Normal if not bolAirborne else Vector3.UP).normalized()
	# (slerp's own axis is not quite unit length when the two are almost the same: just snap.)
	_vc3ShownUp = vc3WantUp if _vc3ShownUp.dot(vc3WantUp) > 0.99995 else _vc3ShownUp.normalized().slerp(vc3WantUp, 0.2).normalized()
	var vc3Up := _vc3ShownUp
	var vc3Nose := Vector3(-sin(fltHeading + fltSlip * -1.0), 0.0, -cos(fltHeading + fltSlip * -1.0))
	vc3Nose = (vc3Nose - vc3Up * vc3Nose.dot(vc3Up)).normalized()
	var vc3Right := vc3Nose.cross(vc3Up)
	global_basis = Basis(vc3Right, vc3Up, -vc3Nose)
	_nodLean.rotation = Vector3(0.0, 0.0, -fltLean)
	_nodBoard.speed = fltSpeed
	_nodBoard.lean = fltLean if mode == Mode.RIDE else 0.0
	for nodSpray in _sprayArray:
		nodSpray.set_strength(fltSpray if mode == Mode.RIDE and not bolAirborne else 0.0)
	# The riding wind, for hair (and anything else that wants it).
	var vc3WindDir := global_basis.z
	var fltGust := clampf(fltSpeed / 18.0, 0.0, 1.0) if mode == Mode.RIDE else 0.0
	_fltWind = lerpf(_fltWind, fltGust, 0.1)
	RenderingServer.global_shader_parameter_set("rider_wind", Vector4(vc3WindDir.x, vc3WindDir.y, vc3WindDir.z, _fltWind))
	if mode == Mode.OFF:
		# Stood (or sat, after a fall) in the snow beside the board, facing downhill.
		var vc3Spot := global_transform * Vector3(0.0, 0.0, 0.0) + global_basis.x * 0.9
		var fltGround := clampf(surface_height(vc3Spot.x, vc3Spot.z) - global_position.y, -0.6, 0.4)
		_nodModel.position = Vector3(0.9, fltGround, 0.0)
		_nodModel.rotation = Vector3.ZERO
		_nodModel.stance = 0.0
	else:
		_nodModel.position = Vector3(0.0, fltDeckHeight, 0.0)
		_nodModel.rotation = Vector3.ZERO
		_nodModel.stance = 1.0
	_nodModel.lean = fltLean / fltMaxLean
	_nodModel.speed = fltSpeed
	_nodModel.tuck = 1.0 if bolTucked else 0.0
	_nodModel.brake = fltInputBrake if mode == Mode.RIDE else 0.0
	_nodModel.push = 1.0 if bolPushing else 0.0
	_nodModel.push_phase = fmod(_fltPushPhase, 1.0)
	_nodModel.off = mode == Mode.OFF
	_nodModel.ending = false
	_nodModel.fallen = bolCrashed
	_nodModel.off_time = fltOffTime


## Where the rider's head is (for the camera to look at, on or off the board).
func body_position() -> Vector3:
	if _nodModel == null:
		return global_position + Vector3(0.0, 1.24, 0.0)
	return _nodModel.global_position + Vector3(0.0, 1.24, 0.0)


## The way the rider is going, flat (the board's nose when stopped).
func travel_direction() -> Vector3:
	var vc3Flat := Vector3(vc3Velocity.x, 0.0, vc3Velocity.z)
	if vc3Flat.length() > 1.0:
		return vc3Flat.normalized()
	return _nose()


func _build_model() -> void:
	_nodLean = Node3D.new()
	_nodLean.name = "Lean"
	add_child(_nodLean)
	# The board: yours (scene or mesh) or the built-in one, inside a Board so it tilts.
	var nodBoard: Node3D = _own_model(resBoardScene, resBoardMesh, fltBoardYaw, fltBoardScale, Vector3.ZERO)
	if nodBoard == null:
		nodBoard = (load("res://game/board.tscn") as PackedScene).instantiate()
	if not nodBoard is Board:
		var nodHolder := Board.new()
		nodHolder.add_child(nodBoard)
		nodBoard = nodHolder
	_nodBoard = nodBoard
	add_child(_nodBoard)
	_sprayArray.clear()
	for fltZ: float in [-0.55, 0.55]:
		var nodSpray := SnowSpray.new()
		nodSpray.position = Vector3(0.0, 0.03, fltZ) # off the edge, front and back
		add_child(nodSpray)
		_sprayArray.append(nodSpray)
	# The rider: yours or the built-in one. Anything that isn't a RiderModel is put inside
	# one, so its AnimationPlayer (if any) is still driven.
	var nodRider: Node3D = _own_model(resRiderScene, resRiderMesh, fltRiderYaw, fltRiderScale, vc3RiderOffset)
	if nodRider == null:
		nodRider = (load("res://game/rider_model.tscn") as PackedScene).instantiate()
	if nodRider is RiderModel:
		_nodModel = nodRider
	else:
		_nodModel = RiderModel.new()
		_nodModel.add_child(nodRider)
	_nodLean.add_child(_nodModel)


## Your scene or mesh, turned, scaled and moved to line up (null when neither is set).
func _own_model(resScene: PackedScene, resMesh: Mesh, fltYaw: float, fltScale: float, vc3Offset: Vector3) -> Node3D:
	var nodModel: Node3D = null
	if resScene != null:
		nodModel = resScene.instantiate() as Node3D
	elif resMesh != null:
		var nodMesh := MeshInstance3D.new()
		nodMesh.mesh = resMesh
		nodModel = nodMesh
	if nodModel == null:
		return null
	if nodModel is RiderModel or nodModel is Board:
		return nodModel # already set up: used as it is
	# Wrapped, so the turn and scale don't fight the model's own transform.
	var nodHolder := Node3D.new()
	nodHolder.name = "YourModel"
	nodHolder.add_child(nodModel)
	nodHolder.rotation_degrees.y = fltYaw
	nodHolder.scale = Vector3.ONE * fltScale
	nodHolder.position = vc3Offset
	return nodHolder
