extends Node3D
## Draws the player's line on the ground while the left mouse button is held.
## The line has a maximum length (its oldest part disappears). When the line
## crosses itself, the enclosed area is sent out as a polygon (x/z coordinates).

signal loop_closed(polygon: PackedVector2Array)

@export var max_length := 10.0         # metres of line at most (limits the loop size)
@export var min_step := 0.15
@export var width := 0.14              # bright band width (m); the glow reaches ~4x further
@export var tail_taper := 0.35         # the oldest end is this thin (x width)
@export var flash_band := Color(1.0, 0.8, 0.3)       # closed-loop flash colours
@export var flash_core := Color(1.0, 0.97, 0.85)
@export var flash_glow := Color(1.0, 0.7, 0.25)

## Optional check for where drawing is allowed: func(point: Vector3) -> bool.
## Leaving the allowed area ends the line.
var can_draw: Callable
var enabled := false
var points: Array[Vector3] = []
var total_drawn := 0.0                 # metres of ink drawn in total (a statistic)

var _drawing := false
const SHADER := preload("res://ui/ink_line.gdshader")
const MAX_PTS := 256                   # must match the shader
const GLOW_REACH := 4.0                # must match the shader's glow_reach

var _trail: MeshInstance3D
var _flash: MeshInstance3D
var _flash_poly := PackedVector2Array()
var _flash_t := 0.0
const FLASH_TIME := 0.7


func _ready() -> void:
	_trail = _make_quad()
	_flash = _make_quad()
	var m := _flash.material_override as ShaderMaterial
	m.set_shader_parameter("closed", true)
	m.set_shader_parameter("band_color", flash_band)
	m.set_shader_parameter("core_color", flash_core)
	m.set_shader_parameter("glow_color", flash_glow)


## A flat 1x1 quad with the ink shader; it is moved and stretched to cover the line.
func _make_quad() -> MeshInstance3D:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("width", width)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


## Length of the line on the ground right now (metres).
func length() -> float:
	var total := 0.0
	for i in range(points.size() - 1):
		total += points[i].distance_to(points[i + 1])
	return total


## 1 = the full line is available, 0 = the line is at its maximum length.
func ink_left() -> float:
	return clampf(1.0 - length() / max_length, 0.0, 1.0) if max_length > 0.0 else 0.0


func set_enabled(value: bool) -> void:
	enabled = value
	if not value:
		_drawing = false
		points.clear()


## Where a screen position hits the ground (y = 0), or null.
func ground_point(screen: Vector2) -> Variant:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return null
	return Plane(Vector3.UP, 0.0).intersects_ray(cam.project_ray_origin(screen), cam.project_ray_normal(screen))


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drawing = event.pressed
		points.clear()
		if _drawing:
			_try_add(event.position)
	elif event is InputEventMouseMotion and _drawing:
		_try_add(event.position)


func _try_add(screen: Vector2) -> void:
	var hit = ground_point(screen)
	if hit != null:
		add_point(hit)


func add_point(p: Vector3) -> void:
	p.y = 0.0
	if can_draw.is_valid() and not can_draw.call(p):
		_drawing = false                 # left the field: the line ends
		points.clear()
		return
	if not points.is_empty() and points[-1].distance_to(p) < min_step:
		return
	if points.size() >= 3:
		var a := _flat(points[-1])
		var b := _flat(p)
		# the new segment against all older segments (not the one it touches)
		for i in range(points.size() - 2):
			var hit = Geometry2D.segment_intersects_segment(a, b, _flat(points[i]), _flat(points[i + 1]))
			if hit != null:
				var poly := PackedVector2Array([hit])
				for j in range(i + 1, points.size()):
					poly.append(_flat(points[j]))
				total_drawn += points[-1].distance_to(p)
				points.clear()
				points.append(p)
				_flash_poly = poly
				_flash_t = FLASH_TIME
				loop_closed.emit(poly)
				return
	if not points.is_empty():
		total_drawn += points[-1].distance_to(p)
	points.append(p)
	_trim()


func _trim() -> void:
	var total := 0.0
	for i in range(points.size() - 1):
		total += points[i].distance_to(points[i + 1])
	while total > max_length and points.size() > 2:
		total -= points[0].distance_to(points[1])
		points.remove_at(0)


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _process(delta: float) -> void:
	var factors: Array[float] = []
	var n := points.size()
	for i in n:                                   # older end thinner
		factors.append(lerpf(tail_taper, 1.0, smoothstep(0.0, 0.35, float(i) / float(n - 1))) if n > 1 else 1.0)
	_show(_trail, points, factors, 1.0)

	if _flash_t > 0.0:
		_flash_t -= delta
		var pts: Array[Vector3] = []
		var ones: Array[float] = []
		for v in _flash_poly:
			pts.append(Vector3(v.x, 0.0, v.y))
			ones.append(1.0)
		var k := clampf(_flash_t / FLASH_TIME, 0.0, 1.0)
		(_flash.material_override as ShaderMaterial).set_shader_parameter("opacity", k)
		_show(_flash, pts, ones, lerpf(0.4, 1.0, k))   # shrinks while it fades
	else:
		_flash.visible = false


## Sends the points to the shader and stretches the quad over them (plus the glow).
func _show(mi: MeshInstance3D, pts: Array[Vector3], factors: Array[float], scale: float) -> void:
	var n := mini(pts.size(), MAX_PTS)
	if n == 0:
		mi.visible = false
		return
	var data := PackedVector3Array()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in n:
		var p := pts[pts.size() - n + i]          # keep the newest points if there are too many
		data.append(Vector3(p.x, p.z, factors[pts.size() - n + i] * scale))
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	var margin := width * 0.5 * (1.0 + GLOW_REACH) * scale + 0.05
	lo -= Vector2(margin, margin)
	hi += Vector2(margin, margin)
	var mat := mi.material_override as ShaderMaterial
	mat.set_shader_parameter("pts", data)
	mat.set_shader_parameter("count", n)
	mi.position = Vector3((lo.x + hi.x) / 2.0, 0.03, (lo.y + hi.y) / 2.0)
	mi.scale = Vector3(hi.x - lo.x, 1.0, hi.y - lo.y)
	mi.visible = true
