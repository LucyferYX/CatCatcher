@tool
extends Node3D
## Placeholder fenced field: an oval of posts joined by straight rails, with one gate.
## The gate opens by itself when the player walks up to it (turn off with `auto_open`).
## The node sits in the middle of the field. All parts are rebuilt from the
## exported values, so the size and gate can be tuned in the Inspector.

@export var size := Vector2(10.4, 7.6):          # oval width (x) and depth (z), metres
	set(v): size = v; _rebuild()
## Where the gate sits on the oval: 0 = straight back (-z), 90 = right side (+x).
@export_range(-180, 180) var gate_angle_deg := 35.0:
	set(v): gate_angle_deg = v; _rebuild()
@export var gate_width := 1.3:
	set(v): gate_width = v; _rebuild()
@export var fence_height := 0.75:
	set(v): fence_height = v; _rebuild()
@export var post_spacing := 1.1:
	set(v): post_spacing = v; _rebuild()
@export var gate_open := false:                  # start state of the gate leaf
	set(v): gate_open = v; _rebuild()
@export var wood := Color(0.45, 0.3, 0.18):
	set(v): wood = v; _rebuild()
@export var gate_color := Color(0.55, 0.35, 0.95):
	set(v): gate_color = v; _rebuild()

## Opens when a walking character (CharacterBody3D) comes this close (depth, width, metres).
@export var trigger_size := Vector2(3.0, 1.8):
	set(v): trigger_size = v; _rebuild()
## Off in the quantum level: there the gate is one-way and only the script opens/closes it.
var auto_open := true

const GATE_HEIGHT := 1.7
const OPEN_DEG := 100.0

var _parts: Node3D
var _leaf: Node3D
var _tween: Tween
var _bodies_near := 0


func _ready() -> void:
	_rebuild()


## Point on the oval (local x/z) at parameter t (radians, 0 = back).
func _oval(t: float) -> Vector2:
	return Vector2(size.x / 2.0 * sin(t), -size.y / 2.0 * cos(t))


## World position of the gate centre.
func gate_position() -> Vector3:
	var p := _oval(deg_to_rad(gate_angle_deg))
	return to_global(Vector3(p.x, 0.0, p.y))


## Corners of the gate in world space (both posts, ground and top, with the "H"): for highlighting it.
func gate_points() -> Array[Vector3]:
	var tg := deg_to_rad(gate_angle_deg)
	var speed := (_oval(tg + 0.001) - _oval(tg - 0.001)).length() / 0.002
	var half := (gate_width / 2.0) / speed
	var pts: Array[Vector3] = []
	for g in [_oval(tg - half), _oval(tg + half)]:
		pts.append(to_global(Vector3(g.x, 0.0, g.y)))
		pts.append(to_global(Vector3(g.x, GATE_HEIGHT + 0.6, g.y)))
	return pts


## True if the world point lies inside the oval, at least `margin` metres from the fence.
func contains(p: Vector3, margin := 0.4) -> bool:
	var l := to_local(p)
	var a := size.x / 2.0 - margin
	var b := size.y / 2.0 - margin
	return (l.x * l.x) / (a * a) + (l.z * l.z) / (b * b) <= 1.0


## Maps u in the unit disc (length <= 1) to a world point inside the oval.
func disc_to_world(u: Vector2, margin := 0.4) -> Vector3:
	return to_global(Vector3(u.x * (size.x / 2.0 - margin), 0.0, u.y * (size.y / 2.0 - margin)))


func open_gate(time := 0.5) -> void:
	_swing_leaf(deg_to_rad(OPEN_DEG), time)


func close_gate(time := 0.5) -> void:
	_swing_leaf(0.0, time)


func _on_body_entered(body: Node3D) -> void:
	if auto_open and body is CharacterBody3D:
		_bodies_near += 1
		open_gate()


func _on_body_exited(body: Node3D) -> void:
	if auto_open and body is CharacterBody3D:
		_bodies_near = maxi(_bodies_near - 1, 0)
		if _bodies_near == 0:
			close_gate()


func _swing_leaf(angle: float, time: float) -> void:
	if _leaf == null:
		return
	if _tween:
		_tween.kill()
	if time <= 0.0:
		_leaf.rotation.y = angle
		return
	_tween = create_tween()
	_tween.tween_property(_leaf, "rotation:y", angle, time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _parts:
		_parts.free()
	_parts = Node3D.new()
	_parts.name = "_Parts"
	add_child(_parts)        # no owner: rebuilt on load, never saved into the scene

	var wood_mat := StandardMaterial3D.new()
	wood_mat.albedo_color = wood
	var gate_mat := StandardMaterial3D.new()
	gate_mat.albedo_color = gate_color
	gate_mat.emission_enabled = true
	gate_mat.emission = gate_color
	gate_mat.emission_energy_multiplier = 0.4

	# Gate opening: the stretch of the oval around the gate angle, gate_width long.
	var tg := deg_to_rad(gate_angle_deg)
	var speed := (_oval(tg + 0.001) - _oval(tg - 0.001)).length() / 0.002   # metres per radian
	var half := (gate_width / 2.0) / speed
	var g0 := _oval(tg - half)
	var g1 := _oval(tg + half)

	# Posts from one gate post all the way round to the other one.
	var span := TAU - 2.0 * half
	var length := 0.0
	var steps := 200
	for i in steps:
		length += _oval(tg + half + span * i / steps).distance_to(_oval(tg + half + span * (i + 1) / steps))
	var n := maxi(3, int(round(length / post_spacing)))
	var body := StaticBody3D.new()
	_parts.add_child(body)
	var prev := g1
	for i in range(1, n + 1):
		var p := _oval(tg + half + span * i / n)
		_post(p, wood_mat)
		_rail(prev, p, wood_mat, body)
		prev = p

	# Gate: two tall posts, a crossbar with an "H", and a swinging leaf.
	var along := g1 - g0
	var yaw := -atan2(along.y, along.x)
	var mid := (g0 + g1) / 2.0
	for g in [g0, g1]:
		_box(Vector3(g.x, GATE_HEIGHT / 2.0, g.y), Vector3(0.14, GATE_HEIGHT, 0.14), gate_mat, _parts)
	var bar := _box(Vector3(mid.x, GATE_HEIGHT, mid.y), Vector3(along.length() + 0.3, 0.16, 0.16), gate_mat, _parts)
	bar.rotation.y = yaw
	for side in [0.0, PI]:
		var h := Label3D.new()
		h.text = "H"
		h.font_size = 96
		h.pixel_size = 0.004
		h.outline_size = 16
		h.position = Vector3(mid.x, GATE_HEIGHT + 0.3, mid.y)
		h.rotation.y = yaw + side
		_parts.add_child(h)

	var hinge := Node3D.new()                     # on the first gate post, facing along the fence
	hinge.position = Vector3(g0.x, 0.0, g0.y)
	hinge.rotation.y = yaw
	_parts.add_child(hinge)
	_leaf = Node3D.new()                          # the part that swings
	hinge.add_child(_leaf)
	var w := along.length() - 0.16
	for y in [0.25, 0.6]:
		_box(Vector3(0.08 + w / 2.0, y, 0.0), Vector3(w, 0.08, 0.05), wood_mat, _leaf)
	for x in [0.05, w / 2.0, w - 0.05]:
		_box(Vector3(0.08 + x, 0.4, 0.0), Vector3(0.06, 0.6, 0.05), wood_mat, _leaf)
	var leaf_body := AnimatableBody3D.new()      # solid leaf that swings with the gate
	leaf_body.sync_to_physics = false
	var leaf_col := CollisionShape3D.new()
	var leaf_shape := BoxShape3D.new()
	leaf_shape.size = Vector3(w, 0.75, 0.1)
	leaf_col.shape = leaf_shape
	leaf_col.position = Vector3(0.08 + w / 2.0, 0.4, 0.0)
	leaf_body.add_child(leaf_col)
	_leaf.add_child(leaf_body)
	_leaf.rotation.y = deg_to_rad(OPEN_DEG) if gate_open else 0.0

	# Trigger zone across the gate, reaching both outside and inside.
	_bodies_near = 0
	var area := Area3D.new()
	var zone := CollisionShape3D.new()
	var zone_box := BoxShape3D.new()
	zone_box.size = Vector3(trigger_size.y, 2.0, trigger_size.x)
	zone.shape = zone_box
	area.add_child(zone)
	area.position = Vector3(mid.x, 1.0, mid.y)
	area.rotation.y = yaw
	_parts.add_child(area)
	if not Engine.is_editor_hint():
		area.body_entered.connect(_on_body_entered)
		area.body_exited.connect(_on_body_exited)


func _post(p: Vector2, mat: Material) -> void:
	_box(Vector3(p.x, fence_height / 2.0, p.y), Vector3(0.1, fence_height, 0.1), mat, _parts)


func _rail(a: Vector2, b: Vector2, mat: Material, body: StaticBody3D) -> void:
	var mid := (a + b) / 2.0
	var yaw := -atan2(b.y - a.y, b.x - a.x)
	var length := a.distance_to(b) + 0.06          # tiny overlap so the corners close
	for y in [fence_height * 0.35, fence_height * 0.8]:
		var rail := _box(Vector3(mid.x, y, mid.y), Vector3(length, 0.07, 0.05), mat, _parts)
		rail.rotation.y = yaw
	var col := CollisionShape3D.new()             # one wall per rail, so the walker can't cross
	var shape := BoxShape3D.new()
	shape.size = Vector3(length, fence_height, 0.15)
	col.shape = shape
	col.position = Vector3(mid.x, fence_height / 2.0, mid.y)
	col.rotation.y = yaw
	body.add_child(col)


func _box(pos: Vector3, box_size: Vector3, mat: Material, parent: Node3D) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	parent.add_child(m)
	return m
