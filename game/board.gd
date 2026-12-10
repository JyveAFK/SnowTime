@tool
class_name Board
extends Node3D
## The snowboard (Downhill Surf's longboard, made into a snowboard). Its own scene
## (board.tscn), so its look can be changed in the editor.
##
## Origin: on the snow under the middle of the board; the nose points along -Z; the deck's
## top is about 0.03 m up (the rider stands there). The board tilts onto its edge as the
## rider leans, about its long axis, up to `max_deck_tilt` degrees: a node named "Deck"
## tilts if there is one, otherwise the whole board. The rider leans further than that by
## themselves.
##
## Make it your own: add your meshes as children of the Board node (the built-in
## placeholder only appears while the node has no children of its own; reopen the scene
## after adding yours). Add particles, lights or decals freely (under Deck to tilt
## with it). Markers named FootFront and FootBack show where the bindings are (for
## reference; put them under Deck). Nodes named "Wheel..." still spin as on the longboard.
##
## If you attach your own script, keep `extends Board` (or give it `var speed` and
## `var lean`), and it is told the speed (m/s) and lean (radians) every frame.

## Board length in metres (the placeholder is built to it).
@export var length := 1.55
## Wheel radius in metres, for how fast any "Wheel..." nodes turn.
@export var wheel_radius := 0.036
## The most the board tilts onto its edge (degrees), however far the rider leans.
@export_range(0.0, 60.0) var max_deck_tilt := 32.0

var speed := 0.0
var lean := 0.0

var _deck: Node3D
var _deck_rest := Basis.IDENTITY
var _wheel_list: Array[Node3D] = []


func _ready() -> void:
	if get_child_count() == 0:
		_build_placeholder()
	_deck = _find(self, "Deck")
	if _deck != null:
		_deck_rest = _deck.transform.basis
	_wheel_list = _wheels(self)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var limit := deg_to_rad(max_deck_tilt)
	var tilt := clampf(lean, -limit, limit)
	if _deck != null:
		_deck.transform.basis = Basis(Vector3.BACK, -tilt) * _deck_rest
	else:
		rotation.z = -tilt
	if speed <= 0.01:
		return
	var turn := speed / maxf(wheel_radius, 0.005) * delta
	for n in _wheel_list:
		n.rotate_object_local(Vector3.RIGHT, -turn)


static func _find(node: Node, wanted: String) -> Node3D:
	for c in node.get_children(true):
		if c is Node3D and String(c.name) == wanted:
			return c
		var f := _find(c, wanted)
		if f != null:
			return f
	return null


func _wheels(node: Node) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in node.get_children(true):
		if c is Node3D and String(c.name).begins_with("Wheel"):
			out.append(c)
		out.append_array(_wheels(c))
	return out


func _build_placeholder() -> void:
	# Internal, so it is not saved with the scene and does not count as a child of yours.
	var root := Node3D.new()
	root.name = "Placeholder"
	add_child(root, false, Node.INTERNAL_MODE_FRONT)
	var shader: Shader = load("res://shaders/toon.gdshader")
	var top := Color(0.2, 0.45, 0.85)
	var base := Color(0.95, 0.95, 0.98)
	# The deck: a long flat middle, with the nose and tail turned up.
	var deck_node := Node3D.new()
	deck_node.name = "Deck"
	root.add_child(deck_node)
	_part(deck_node, _box(Vector3(length * 0.17, 0.014, length * 0.74)), top, shader, Vector3(0, 0.012, 0))
	_part(deck_node, _box(Vector3(length * 0.17, 0.006, length * 0.74)), base, shader, Vector3(0, 0.003, 0))
	for end: float in [-1.0, 1.0]:
		var tip := Node3D.new()
		tip.position = Vector3(0, 0.012, end * length * 0.37)
		tip.rotation = Vector3(end * 0.38, 0, 0)
		deck_node.add_child(tip)
		_part(tip, _box(Vector3(length * 0.165, 0.014, length * 0.13)), top, shader, Vector3(0, 0, end * length * 0.065))
		_part(tip, _box(Vector3(length * 0.11, 0.015, length * 0.04)), top.darkened(0.2), shader, Vector3(0, 0, end * length * 0.13))
	# Bindings: a baseplate, two straps and a highback on the heel side (the rider faces
	# +X, standing sideways, left foot forward, so the heels are on the -X side).
	for m: Array in [["FootFront", -0.25, -0.26], ["FootBack", 0.25, 0.26]]:
		var binding := Node3D.new()
		binding.position = Vector3(0, 0.02, m[1] * length / 1.55)
		binding.rotation = Vector3(0, m[2], 0)
		deck_node.add_child(binding)
		_part(binding, _box(Vector3(0.24, 0.02, 0.13)), Color(0.15, 0.15, 0.17), shader, Vector3(0, 0.01, 0))
		_part(binding, _box(Vector3(0.03, 0.03, 0.15)), Color(0.85, 0.3, 0.25), shader, Vector3(0.03, 0.08, 0))
		_part(binding, _box(Vector3(0.03, 0.03, 0.14)), Color(0.85, 0.3, 0.25), shader, Vector3(0.1, 0.05, 0))
		_part(binding, _box(Vector3(0.025, 0.2, 0.13)), Color(0.15, 0.15, 0.17), shader, Vector3(-0.11, 0.11, 0), Vector3(0, 0, 0.2))
		var mk := Marker3D.new()
		mk.name = m[0]
		mk.position = Vector3(0, 0.03, 0)
		binding.add_child(mk)


static func _part(parent: Node3D, mesh: Mesh, color: Color, shader: Shader, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("darken_in_tunnel", 1.0)
	m.set_shader_parameter("rim_strength", 0.35)
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b
