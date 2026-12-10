@tool
class_name RiderModel
extends Node3D
## The snowboarder. Its own scene (rider_model.tscn), so the mesh and animations can be
## changed in the editor. (From Downhill Surf's longboard rider, dressed for the snow and
## stood sideways on the board.)
##
## Origin: at the feet, standing on the board (the Snowboarder puts it there). The board's
## nose points along -Z. On the board the rider stands sideways, left foot forward (regular):
## the body faces +X with the head turned to look down the board (-Z). Off the board
## (`stance` 0) the rider faces -Z like anyone standing.
##
## Make it your own: add your character as a child of the RiderModel node (the built-in
## blocky figure only appears while the node has no children of its own). If your character
## has an AnimationPlayer anywhere inside it, these animations are used (any that are missing
## are simply skipped; names are matched without caring about case or a "Library/" prefix):
##
##   Loops (set them to loop, or they are set to loop for you):
##     ride_idle   standing on the board, knees soft, arms relaxed
##     lean_left   leaning into a left bend (full lean); blended with ride_idle and lean_right
##     lean_right  leaning into a right bend (full lean)
##     tuck        crouched low for speed
##     brake       weight back, braking
##     push        one push with the back foot, about 0.85 s, looping
##     stand_idle  standing in the snow beside the board, looking at the view
##     sit_idle    sitting in the snow (also after a fall)
##   One-shots:
##     step_off    stepping off the board into the snow (then stand_idle)
##     fall        going down in the snow after a crash (then sit_idle)
##     sit_down    from standing to sitting (then sit_idle)
##     hop_on      stepping back onto the board (then ride_idle)
##     celebrate   the ride is over: stepped off at the seaside (wave, smile, jump for joy;
##                 then stand_idle). Played instead of step_off at the end.
##
## When the rider is off the board, the Rider moves this node to the spot beside the board
## (and turns it to face back up the road), so animate stand/sit in place.
##
## Or drive it all yourself: attach your own script that `extends RiderModel` and override
## `_pose(delta)`; the values below are set every frame before it is called.

## -1..1: how far into a bend the rider leans (-1 full left, +1 full right).
var lean := 0.0
var speed := 0.0
## 0..1 each.
var tuck := 0.0
var brake := 0.0
var push := 0.0
## 0..1 through the current push.
var push_phase := 0.0
## True while stood (or sat) in the snow beside the board.
var off := false
## True when off because of a fall (sits straight away, `fall` instead of `step_off`).
var fallen := false
## 1 = stood sideways on the board (the placeholder's body turns to +X), 0 = facing -Z.
## Your own model is not turned: build it sideways (or forwards) as you like.
var stance := 1.0
## Which way the body turns on the board, in radians (-PI/2 = regular, left foot forward).
@export var stance_yaw := -PI * 0.5
## How far the head turns back towards the nose (share of the body's turn).
@export var head_look := 0.8
## Seconds since stepping off.
var off_time := 0.0
## True after the finish: stepping off is the end of the ride (celebrate).
var ending := false
## Seconds after stepping off when the rider sits down.
@export var sit_after := 2.2
## At the end, the rider waves this long before settling (and sits later).
@export var celebrate_time := 4.0

var _anim: AnimationPlayer
var _tree: AnimationTree
var _names := {}
var _was_off := false
var _sat := false
var _t := 0.0

# The placeholder figure.
var _stance_node: Node3D
var _torso: Node3D
## The placeholder's hip height and the length of its thigh and of its shin.
const HIP_HEIGHT := 0.9
const LEG_SEGMENT := 0.45
var _head: Node3D
var _body: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _hair: Node3D


func _ready() -> void:
	if get_child_count() == 0:
		_build_placeholder()
	elif not Engine.is_editor_hint():
		_anim = _find_player(self)
		if _anim != null:
			_build_tree()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	_pose(delta)
	_was_off = off


## Called every frame with the inputs above set. Override it to drive your own model.
func _pose(_delta: float) -> void:
	if _body != null:
		_pose_placeholder()
	elif _tree != null:
		_pose_tree()


# --- Animations ---------------------------------------------------------------------------

func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var p := _find_player(c)
		if p != null:
			return p
	return null


func _build_tree() -> void:
	for full: String in _anim.get_animation_list():
		var short := full.get_slice("/", full.get_slice_count("/") - 1).to_lower()
		_names[short] = full
	for loop: String in ["ride_idle", "lean_left", "lean_right", "tuck", "brake", "push", "stand_idle", "sit_idle"]:
		if _names.has(loop):
			_anim.get_animation(_names[loop]).loop_mode = Animation.LOOP_LINEAR
	var bt := AnimationNodeBlendTree.new()
	var lean_space := AnimationNodeBlendSpace1D.new()
	lean_space.min_space = -1.0
	lean_space.max_space = 1.0
	for p: Array in [["lean_left", -1.0], ["ride_idle", 0.0], ["lean_right", 1.0]]:
		if _names.has(p[0]):
			lean_space.add_blend_point(_clip(p[0]), p[1])
	var last := "lean"
	bt.add_node("lean", lean_space)
	# Each overlay blends its clip over what came before, by its own amount.
	for o: String in ["brake", "tuck", "push"]:
		if not _names.has(o):
			continue
		bt.add_node(o + "_clip", _clip(o))
		bt.add_node(o, AnimationNodeBlend2.new())
		bt.connect_node(o, 0, last)
		bt.connect_node(o, 1, o + "_clip")
		last = o
	if _names.has("hop_on"):
		bt.add_node("hop_on_clip", _clip("hop_on"))
		bt.add_node("hop_on", _one_shot())
		bt.connect_node("hop_on", 0, last)
		bt.connect_node("hop_on", 1, "hop_on_clip")
		last = "hop_on"
	# Off the board: stand, then sit.
	var off_last := ""
	if _names.has("stand_idle") or _names.has("sit_idle"):
		var stand := "stand_idle" if _names.has("stand_idle") else "sit_idle"
		bt.add_node("stand_clip", _clip(stand))
		off_last = "stand_clip"
		if _names.has("sit_idle") and stand != "sit_idle":
			bt.add_node("sit_clip", _clip("sit_idle"))
			bt.add_node("sit", AnimationNodeBlend2.new())
			bt.connect_node("sit", 0, off_last)
			bt.connect_node("sit", 1, "sit_clip")
			off_last = "sit"
		for shot: String in ["sit_down", "step_off", "fall", "celebrate"]:
			if _names.has(shot):
				bt.add_node(shot + "_clip", _clip(shot))
				bt.add_node(shot, _one_shot())
				bt.connect_node(shot, 0, off_last)
				bt.connect_node(shot, 1, shot + "_clip")
				off_last = shot
		bt.add_node("off", AnimationNodeBlend2.new())
		bt.connect_node("off", 0, last)
		bt.connect_node("off", 1, off_last)
		last = "off"
	bt.connect_node("output", 0, last)
	_tree = AnimationTree.new()
	_tree.name = "RiderAnimationTree"
	_anim.add_sibling(_tree)
	_tree.anim_player = _tree.get_path_to(_anim)
	_tree.tree_root = bt
	_tree.active = true


func _clip(short: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = _names[short]
	return a


func _one_shot() -> AnimationNodeOneShot:
	var o := AnimationNodeOneShot.new()
	o.fadein_time = 0.15
	o.fadeout_time = 0.25
	return o


func _tree_set(param: String, value: Variant) -> void:
	var path := "parameters/%s" % param
	if _tree.get(path) != null:
		_tree.set(path, value)


func _fire(shot: String) -> void:
	if _names.has(shot):
		_tree_set(shot + "/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func _pose_tree() -> void:
	_tree_set("lean/blend_position", clampf(lean, -1.0, 1.0))
	_tree_set("brake/blend_amount", brake)
	_tree_set("tuck/blend_amount", tuck)
	_tree_set("push/blend_amount", push)
	var sitting := off and off_time > _sit_time()
	_tree_set("off/blend_amount", 1.0 if off else 0.0)
	_tree_set("sit/blend_amount", 1.0 if sitting else 0.0)
	if off and not _was_off:
		_sat = false
		_fire("celebrate" if ending and _names.has("celebrate") else ("fall" if fallen and _names.has("fall") else "step_off"))
	elif not off and _was_off:
		_fire("hop_on")
	if sitting and not _sat:
		_sat = true
		_fire("sit_down")


# --- The placeholder figure ---------------------------------------------------------------

## When the rider sits down after stepping off (at the end they stay standing, taking in
## the view).
func _sit_time() -> float:
	if fallen:
		return 0.0
	return 1e9 if ending else sit_after


func _pose_placeholder() -> void:
	var sway := sin(_t * 1.7) * 0.06
	_stance_node.rotation.y = stance_yaw * stance
	_head.rotation.y = -stance_yaw * stance * head_look
	var foot_l := lerpf(-0.1, -0.24, stance)
	var foot_r := lerpf(0.1, 0.24, stance)
	_leg_l.position.x = foot_l
	var l := lean * 0.78 # back to radians for the old poses
	if off:
		var st := _sit_time()
		var sit := smoothstep(st, st + 1.0, off_time)
		# At the end: a little hop for joy, then a big wave overhead.
		var joy := 1.0 - smoothstep(celebrate_time - 0.6, celebrate_time, off_time) if ending else 0.0
		var hop := absf(sin(off_time / 0.45 * PI)) * 0.2 if ending and off_time < 0.9 else 0.0 # two little hops
		_body.position = Vector3(0.0, -sit * 0.62 + hop, 0.0)
		_torso.rotation = Vector3.ZERO
		_set_leg(_leg_l, sit * 1.45 + hop * 1.2, 0.0)
		_set_leg(_leg_r, sit * 1.35 + hop * 1.2, 0.0)
		_leg_r.position.x = foot_r
		var rest := sin(_t * 0.8) * 0.03
		_arm_l.rotation = Vector3(sit * 0.5, 0.0, -0.18 - sit * 0.35 + rest)
		_arm_r.rotation = Vector3(sit * 0.5, 0.0, 0.18 + sit * 0.35 - rest)
		if joy > 0.0:
			# Right arm up and waving side to side; the left a little out.
			var wave := sin(off_time * 9.0) * 0.35
			_arm_r.rotation = _arm_r.rotation.lerp(Vector3(0.0, 0.0, 2.7 + wave), joy)
			_arm_l.rotation = _arm_l.rotation.lerp(Vector3(0.0, 0.0, -0.55), joy)
		_hair.rotation.x = -(0.1 + sin(_t * 1.3) * 0.04)
		return
	# Crouching drops the hips only; the knees bend so the feet stay planted on the board
	# (a two-bone leg: thigh and shin of LEG_SEGMENT each), and the upper body bends forward
	# at the hips.
	var crouch := 0.08 + brake * 0.12 + absf(l) * 0.1 + tuck * 0.28
	_body.position = Vector3(0.0, -crouch, 0.0)
	_torso.rotation = Vector3(-0.12 - brake * 0.25 - tuck * 0.55, 0.0, 0.0)
	if tuck > 0.5:
		_arm_l.rotation = Vector3(0.9, 0.0, -0.25)
		_arm_r.rotation = Vector3(0.9, 0.0, 0.25)
	else:
		_arm_l.rotation = Vector3(0.0, 0.0, -1.05 - l * 0.6 + sway)
		_arm_r.rotation = Vector3(0.0, 0.0, 1.05 - l * 0.6 - sway)
	var bend := acos(clampf((HIP_HEIGHT - crouch) / (2.0 * LEG_SEGMENT), -1.0, 1.0))
	_set_leg(_leg_l, bend, -2.0 * bend, bend)
	if push > 0.5:
		# Pushing: the back foot is out of its binding, beside the board, swinging along it.
		var kick := sin(push_phase * TAU) * 0.55 - 0.15
		_set_leg(_leg_r, bend - kick, -2.0 * bend, bend)
		_leg_r.position.x = 0.14
	else:
		_set_leg(_leg_r, bend, -2.0 * bend, bend)
		_leg_r.position.x = foot_r
	_hair.rotation.x = -(0.25 + speed * 0.03 + sin(_t * 9.0) * 0.05)


## Hip turn, knee bend and ankle turn (radians, about X; + swings forward).
func _set_leg(hip: Node3D, at_hip: float, at_knee: float, at_ankle := 0.0) -> void:
	hip.rotation = Vector3(at_hip, 0.0, 0.0)
	var knee := hip.get_child(0) as Node3D
	knee.rotation = Vector3(at_knee, 0.0, 0.0)
	(knee.get_child(0) as Node3D).rotation = Vector3(at_ankle, 0.0, 0.0)


func _build_placeholder() -> void:
	var shader: Shader = load("res://shaders/toon.gdshader")
	_stance_node = Node3D.new()
	_stance_node.name = "Placeholder"
	# Internal, so it is not saved with the scene and does not count as a child of yours.
	add_child(_stance_node, false, Node.INTERNAL_MODE_FRONT)
	_body = Node3D.new()
	_body.name = "Body"
	_stance_node.add_child(_body)
	# The upper body pivots at the hips.
	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0, HIP_HEIGHT, 0)
	_body.add_child(_torso)
	var skin := Color(1.0, 0.84, 0.72)
	var top := Color(0.92, 0.36, 0.22) # jacket
	var shorts := Color(0.16, 0.22, 0.36) # snow pants
	var shoe := Color(0.18, 0.18, 0.2) # boots
	var glove := Color(0.12, 0.12, 0.14)
	var seg := LEG_SEGMENT
	for x: float in [-0.1, 0.1]:
		# Each leg: hip -> thigh -> knee -> shin -> ankle -> boot, so the knees can bend
		# with the feet kept on the board.
		var hip := Node3D.new()
		hip.position = Vector3(x, HIP_HEIGHT, 0.0)
		_body.add_child(hip)
		var knee := Node3D.new()
		knee.position = Vector3(0, -seg, 0)
		hip.add_child(knee)
		var ankle := Node3D.new()
		ankle.position = Vector3(0, -seg, 0)
		knee.add_child(ankle)
		Board._part(hip, _capsule(0.08, seg + 0.08), shorts, shader, Vector3(0, -seg * 0.5, 0))
		Board._part(knee, _capsule(0.07, seg + 0.06), shorts, shader, Vector3(0, -seg * 0.5, 0))
		Board._part(ankle, _box(Vector3(0.12, 0.14, 0.26)), shoe, shader, Vector3(0, 0.07, 0.02))
		if x < 0.0:
			_leg_l = hip
		else:
			_leg_r = hip
	var t := _torso
	var y0 := HIP_HEIGHT
	Board._part(t, _capsule(0.19, 0.64), top, shader, Vector3(0, 1.08 - y0, 0.02), Vector3(-0.15, 0, 0))
	Board._part(t, _box(Vector3(0.3, 0.1, 0.2)), top.darkened(0.25), shader, Vector3(0, 0.82 - y0, 0.02)) # jacket hem
	Board._part(t, _box(Vector3(0.26, 0.3, 0.12)), Color(0.2, 0.55, 0.62), shader, Vector3(0, 1.12 - y0, 0.21), Vector3(-0.15, 0, 0)) # backpack
	var head := Node3D.new()
	head.position = Vector3(0, 1.5 - y0, -0.02)
	t.add_child(head)
	_head = head
	Board._part(head, _sphere(0.115), skin, shader, Vector3.ZERO)
	Board._part(head, _sphere(0.128), Color(0.95, 0.85, 0.3), shader, Vector3(0, 0.035, 0.01)) # beanie
	Board._part(head, _sphere(0.045), Color(0.98, 0.98, 1.0), shader, Vector3(0, 0.17, 0.01)) # bobble
	Board._part(head, _box(Vector3(0.2, 0.06, 0.06)), Color(0.15, 0.2, 0.3), shader, Vector3(0, 0.01, -0.095)) # goggles
	Board._part(head, _box(Vector3(0.17, 0.045, 0.02)), Color(0.95, 0.6, 0.3), shader, Vector3(0, 0.01, -0.128)) # lens
	_hair = Node3D.new()
	_hair.position = Vector3(0, -0.02, 0.1)
	head.add_child(_hair)
	Board._part(_hair, _box(Vector3(0.2, 0.16, 0.05)), Color(0.45, 0.28, 0.18), shader, Vector3(0, -0.08, 0.0))
	for side: float in [-1.0, 1.0]:
		var shoulder := Node3D.new()
		shoulder.position = Vector3(0.17 * side, 1.3 - y0, 0.02)
		t.add_child(shoulder)
		Board._part(shoulder, _capsule(0.065, 0.55), top, shader, Vector3(0, -0.25, 0))
		Board._part(shoulder, _sphere(0.06), glove, shader, Vector3(0, -0.53, 0))
		if side < 0.0:
			_arm_l = shoulder
		else:
			_arm_r = shoulder
	if not Engine.is_editor_hint():
		_pose_placeholder()


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 12
	c.rings = 4
	return c


static func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m


static func _box(size: Vector3) -> BoxMesh:
	return Board._box(size)
