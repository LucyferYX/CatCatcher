extends CanvasLayer
## One guide card: the game pauses, everything except the target is blurred and darkened,
## and a card explains it. Used through the Guides autoload (Guides.show_card).
## Space, Enter, Esc or "Got it" closes it.

signal dismissed

const PAD := 10.0                      # must match the shader's pad
const POINT_BOX := 140.0               # highlight size around a single 3D point (pixels)
const THING_HALF := Vector3(0.65, 0.0, 0.65)   # a 3D node counts as a box this wide (half, metres)
const THING_HEIGHT := 1.1              # ... and this tall
const HIGHLIGHT := Color("61e6ff")     # colour of important words
const GOLD := Color("ffd966")

var _armed := false                    # ignores keys for a moment, so a key press that
var _was_paused := false               # opened the card can't close it at once


func _ready() -> void:
	hide()
	%GotItButton.pressed.connect(_dismiss)
	%SkipButton.pressed.connect(func() -> void:
		Settings.guide_mode = Settings.GuideMode.OFF
		Settings.save()
		_dismiss())


## card: {title, body}. target: a Control, a Node3D, a world position (Vector3) or null.
func run(card: Dictionary, target) -> void:
	_was_paused = get_tree().paused
	get_tree().paused = true
	%Title.text = card.title
	%Body.text = _markup(card.body)
	var rect := _target_rect(target)
	var dim := $Dim as ColorRect
	var m := dim.material as ShaderMaterial
	m.set_shader_parameter("hole", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	m.set_shader_parameter("fade", 0.0)
	var panel := $Card as Control
	panel.modulate.a = 0.0
	show()
	await get_tree().process_frame               # let the card get its size
	_place_card(rect)
	panel.pivot_offset = panel.size / 2.0
	panel.scale = Vector2(0.94, 0.94)
	var t := create_tween().set_parallel()
	t.tween_method(func(v: float) -> void: m.set_shader_parameter("fade", v), 0.0, 1.0, 0.25)
	t.tween_property(panel, "modulate:a", 1.0, 0.25)
	t.tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_armed = false
	await get_tree().create_timer(0.3).timeout
	_armed = true
	await dismissed
	get_tree().paused = _was_paused


## *term* -> cyan, **key phrase** -> gold (the card texts use this).
func _markup(text: String) -> String:
	var gold := RegEx.create_from_string("\\*\\*(.+?)\\*\\*")
	var cyan := RegEx.create_from_string("\\*(.+?)\\*")
	text = gold.sub(text, "[color=#%s]$1[/color]" % GOLD.to_html(false), true)
	return cyan.sub(text, "[color=#%s]$1[/color]" % HIGHLIGHT.to_html(false), true)


## Screen rectangle of the thing being explained (empty rectangle = nothing highlighted).
## target: a Control, a Node3D (a box around it), a world point (Vector3) or a list of world points
## (the rectangle around all of them).
func _target_rect(target) -> Rect2:
	if target is Control:
		return (target as Control).get_global_rect() if (target as Control).is_visible_in_tree() else Rect2()
	var points: Array[Vector3] = []
	if target is Node3D:
		var c := (target as Node3D).global_position
		for dy in [0.0, THING_HEIGHT]:
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					points.append(c + Vector3(sx * THING_HALF.x, dy, sz * THING_HALF.z))
	elif target is Vector3:
		points.append(target)
	elif target is Array:
		for p in target:
			points.append(p)
	var cam := get_viewport().get_camera_3d()
	if cam == null or points.is_empty():
		return Rect2()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for w in points:
		if cam.is_position_behind(w):
			return Rect2()
		var p := cam.unproject_position(w)
		lo = lo.min(p)
		hi = hi.max(p)
	var rect := Rect2(lo, hi - lo)
	if rect.size.x < POINT_BOX:                  # never smaller than a minimum box
		rect = rect.grow_individual((POINT_BOX - rect.size.x) / 2.0, 0, (POINT_BOX - rect.size.x) / 2.0, 0)
	if rect.size.y < POINT_BOX:
		rect = rect.grow_individual(0, (POINT_BOX - rect.size.y) / 2.0, 0, (POINT_BOX - rect.size.y) / 2.0)
	return rect


## The card goes next to the highlighted thing (above it near the bottom of the screen).
func _place_card(rect: Rect2) -> void:
	var panel := $Card as Control
	var view := get_viewport().get_visible_rect().size
	var size := panel.size
	var pos := (view - size) / 2.0
	if rect.size.x > 0.0:
		var c := rect.get_center()
		var gap := PAD + 24.0
		if c.y > view.y * 0.6:
			pos = Vector2(c.x - size.x / 2.0, rect.position.y - gap - size.y)
		elif c.x < view.x * 0.5:
			pos = Vector2(rect.end.x + gap, c.y - size.y / 2.0)
		else:
			pos = Vector2(rect.position.x - gap - size.x, c.y - size.y / 2.0)
	pos.x = clampf(pos.x, 16.0, maxf(view.x - size.x - 16.0, 16.0))
	pos.y = clampf(pos.y, 16.0, maxf(view.y - size.y - 16.0, 16.0))
	panel.position = pos


func _dismiss() -> void:
	if not _armed:
		return
	_armed = false
	hide()
	dismissed.emit()


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
		_dismiss()
		get_viewport().set_input_as_handled()
