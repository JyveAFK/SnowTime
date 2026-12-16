class_name ChaseCamera
extends Camera3D
## Low chase camera (from Downhill Surf): rides a few metres behind the snowboarder at about
## head height, looks a little ahead, widens with speed and rolls with the lean (eased in
## and out). With no road to follow, "behind" is back along the way the rider is going.
##
## Five styles, cycled with C: CLOSE stays low and right behind; WIDE pulls back, rises and
## swings to the outside of tight turns so you see the turn open up; VERY_CLOSE sits just
## behind the rider's shoulders, lower, with a fixed field of view; TIGHT rides low and right
## on the rider's heels, looking past them down the mountain (a little wider in tight turns);
## FAR hangs well back and high up, looking down the slope over the rider, so you can read
## the trees, flags and turns coming up.
##
## The camera is carried along with the rider's movement before it is smoothed, so it keeps
## the same distance at any speed (the smoothing only softens the bumps and turns).
## When the rider is down in the snow (a fall, or stopped to take in the view) the camera
## orbits them, starting with a view back up the mountain (look around with A / D or a drag).
## On the title screen it circles the rider slowly, close in (`title_orbit`). While the
## mountain builds it waits up in the sky, looking at the clouds (`sky_wait`), so no
## half-built ground shows.

enum Style { CLOSE, WIDE, VERY_CLOSE, TIGHT, FAR }

@export var distance := 5.2
@export var height := 1.45
@export var look_ahead := 9.0
@export var base_fov := 64.0
@export var speed_fov := 14.0
## How much of the rider's lean the camera rolls with.
@export var roll_share := 0.3
@export var style := Style.CLOSE
@export var very_close_distance := 3.0
@export var very_close_height := 1.2
@export var very_close_fov := 68.0
@export var tight_distance := 1.9
@export var tight_height := 1.3
@export var tight_fov := 74.0
@export var far_distance := 13.0
@export var far_height := 6.5
@export var far_look_ahead := 22.0
@export var far_fov := 62.0
var rider: Snowboarder
var look_yaw := 0.0
var look_pitch := 0.0

var _look := Vector3.ZERO
var _last_want := Vector3.ZERO
var _last_look := Vector3.ZERO
var _ready_once := false
var _resync := false
var _roll := 0.0
var _roll_vel := 0.0
var _tight := 0.0
var _tight_side := 0.0
var _travel := Vector3.FORWARD
var _title_yaw := 0.0


func follow(delta: float) -> void:
	if rider == null or rider.nodTerrain == null:
		return
	if rider.mode == Snowboarder.Mode.OFF:
		_orbit(delta)
		return
	look_yaw = 0.0
	look_pitch = 0.0
	var terrain := rider.nodTerrain
	# The way the rider is going, smoothed (the turns ease the camera round).
	var dir := rider.travel_direction()
	_travel = _travel.slerp(dir, 1.0 - exp(-delta * 3.0)).normalized() if _travel.dot(dir) > -0.9 else dir
	var side := _travel.cross(Vector3.UP).normalized() # right of travel
	# How tight the turn is (for the WIDE and TIGHT styles): 1 / radius.
	var k := absf(rider.fltTurnRate) / maxf(rider.fltSpeed, 2.0)
	var tight_target := 0.0
	if style == Style.WIDE:
		tight_target = smoothstep(1.0 / 50.0, 1.0 / 14.0, k)
	elif style == Style.TIGHT:
		tight_target = smoothstep(1.0 / 30.0, 1.0 / 10.0, k) * 0.35 # just a little wider
	_tight = lerpf(_tight, tight_target, 1.0 - exp(-delta * 1.5))
	# Swing to the outside of the turn (turning right: the camera goes left).
	_tight_side = lerpf(_tight_side, signf(rider.fltTurnRate), 1.0 - exp(-delta * 1.5))
	var close_in := style == Style.VERY_CLOSE
	var heels := style == Style.TIGHT
	var is_far := style == Style.FAR
	var dist := (very_close_distance if close_in else (tight_distance if heels else (far_distance if is_far else distance))) + 3.5 * _tight
	var h := very_close_height if close_in else (tight_height if heels else (far_height if is_far else height))
	var pos := rider.global_position
	var want := pos - _travel * dist + side * (_tight_side * 2.5 * _tight) + Vector3(0, h + 2.2 * _tight, 0)
	var ahead_d := (look_ahead * 0.8 if close_in else (look_ahead * 2.2 if heels else (far_look_ahead if is_far else look_ahead))) + 6.0 * _tight
	var ahead := pos + _travel * ahead_d
	ahead.y = terrain.get_height(ahead.x, ahead.z)
	var look := pos.lerp(ahead, 0.5 if close_in else 0.55) + Vector3(0, 0.9 if close_in else 0.75, 0)
	if heels:
		# Low on the rider's heels, looking past them down the mountain.
		look = ahead + Vector3(0, 0.3, 0)
	if not _ready_once:
		global_position = want
		_look = look
		_last_want = want
		_last_look = look
		_ready_once = true
	if _resync:
		_last_want = want
		_last_look = look
		_resync = false
	# Move with the rider first (no lag however fast), then ease out what is left.
	var moved := want - _last_want
	if moved.length() < 30.0:
		global_position += moved
		_look += look - _last_look
	_last_want = want
	_last_look = look
	var kp := 1.0 - exp(-delta * 7.0)
	global_position = global_position.lerp(want, kp)
	# Never dip under the snow (on crests, and behind in hollows).
	var floor_y := terrain.get_height(global_position.x, global_position.z) + 0.6
	if global_position.y < floor_y:
		global_position.y = floor_y
	_look = _look.lerp(look, 1.0 - exp(-delta * 9.0))
	look_at(_look, Vector3.UP)
	# Roll with the lean through a soft spring: eases in, eases out, never snaps.
	var w := 3.5
	var left := delta
	while left > 0.0: # small steps, so the spring stays stable even at --fast speeds
		var dt := minf(left, 1.0 / 60.0)
		_roll_vel += (w * w * (rider.fltLean * roll_share - _roll) - 2.0 * w * _roll_vel) * dt
		_roll += _roll_vel * dt
		left -= dt
	rotate_object_local(Vector3.FORWARD, -_roll)
	var t := clampf((rider.fltSpeed - 6.0) / 14.0, 0.0, 1.0)
	var fov_target := very_close_fov if close_in else base_fov + speed_fov * t + 6.0 * _tight
	if is_far:
		fov_target = far_fov + speed_fov * 0.5 * t
	if heels:
		fov_target = tight_fov + speed_fov * 0.5 * t + 6.0 * _tight
	fov = lerpf(fov, fov_target, 1.0 - exp(-delta * 2.0))


func _orbit(delta: float) -> void:
	var pivot := rider.body_position()
	# Start downhill of the rider, looking back up the mountain; look_yaw swings round.
	var dir := _travel.rotated(Vector3.UP, look_yaw)
	var pitch := clampf(look_pitch, -0.3, 0.9)
	var want := pivot + dir * 5.5 * cos(pitch) + Vector3(0, 1.0 + 5.5 * sin(pitch), 0)
	want.y = maxf(want.y, rider.nodTerrain.get_height(want.x, want.z) + 0.8)
	var look := pivot - dir * 25.0 + Vector3(0, 4.0 - pitch * 10.0, 0)
	global_position = global_position.lerp(want, 1.0 - exp(-delta * 3.0))
	_look = _look.lerp(look, 1.0 - exp(-delta * 3.0))
	look_at(_look, Vector3.UP)
	_resync = true # pick up smoothly from here when back on the board
	_roll = lerpf(_roll, 0.0, 1.0 - exp(-delta * 3.0))
	_roll_vel = 0.0
	fov = lerpf(fov, base_fov + 4.0, 1.0 - exp(-delta * 2.0))


## The title screen: a slow circle round the rider as they ride, a little above, with the
## mountain falling away beyond. `seconds` for one turn.
func title_orbit(delta: float, seconds := 70.0, dist := 4.2, rise := 1.2) -> void:
	if rider == null or rider.nodTerrain == null:
		return
	_title_yaw += TAU / seconds * delta
	var pivot := rider.body_position()
	var dir := rider.travel_direction().rotated(Vector3.UP, PI * 0.75 + 0.6 * sin(_title_yaw))
	var want := pivot + dir * dist + Vector3(0, rise, 0)
	want.y = maxf(want.y, rider.nodTerrain.get_height(want.x, want.z) + 0.8)
	if not _ready_once:
		global_position = want
		_look = pivot
		_ready_once = true
	global_position = global_position.lerp(want, 1.0 - exp(-delta * 2.0))
	_look = _look.lerp(pivot - Vector3(0, 0.3, 0), 1.0 - exp(-delta * 4.0))
	look_at(_look, Vector3.UP)
	_resync = true
	_roll = 0.0
	_roll_vel = 0.0
	fov = lerpf(fov, base_fov, 1.0 - exp(-delta * 2.0))


## While the mountain builds: high over the start, facing downhill and tilted up at the sky
## and clouds (nothing of the ground in view), swaying slowly.
func sky_wait(delta: float) -> void:
	_title_yaw += delta
	global_position = Vector3(0.0, 1200.0, 0.0)
	# Facing downhill (the ground falls away below the view), swaying gently side to side.
	rotation = Vector3(deg_to_rad(35.0), 0.5 * sin(_title_yaw * 0.06), 0.0)
	fov = base_fov
	_ready_once = false


## The floating origin moved the world by `offset`: move everything the camera remembers too.
func shift(offset: Vector3) -> void:
	global_position += offset
	_look += offset
	_last_want += offset
	_last_look += offset


func snap() -> void:
	_ready_once = false
	_roll = 0.0
	_roll_vel = 0.0
	_tight = 0.0
