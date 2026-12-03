@tool
extends Path3D
## The cat's route from inside the hut to the field. Also draws a flat dirt strip
## along the part of the curve that lies on the ground (y close to 0).

@export var width := 0.8:
	set(v): width = v; _rebuild()
@export var color := Color(0.5, 0.38, 0.24):
	set(v): color = v; _rebuild()
@export var end_trim := 0.8:                     # metres of curve at the end left undrawn
	set(v): end_trim = v; _rebuild()

var _mesh: MeshInstance3D


func _ready() -> void:
	if not curve_changed.is_connected(_rebuild):
		curve_changed.connect(_rebuild)
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree() or curve == null:
		return
	if _mesh == null:
		_mesh = MeshInstance3D.new()
		_mesh.name = "_Strip"
		add_child(_mesh)          # no owner: rebuilt on load, never saved
	var length := curve.get_baked_length()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 0.15
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var has_prev := false
	var d := 0.0
	while d <= length - end_trim:
		var p := curve.sample_baked(d)
		var ahead := curve.sample_baked(minf(d + 0.1, length))
		var dir := Vector3(ahead.x - p.x, 0.0, ahead.z - p.z).normalized()
		if p.y > 0.05 or dir == Vector3.ZERO:   # on the porch / inside the hut: no dirt
			has_prev = false
			d += step
			continue
		var side := dir.cross(Vector3.UP) * width / 2.0
		var l := Vector3(p.x, 0.012, p.z) - side
		var r := Vector3(p.x, 0.012, p.z) + side
		if has_prev:
			for v in [prev_l, r, prev_r, prev_l, l, r]:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		prev_l = l
		prev_r = r
		has_prev = true
		d += step
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	_mesh.mesh = st.commit()
