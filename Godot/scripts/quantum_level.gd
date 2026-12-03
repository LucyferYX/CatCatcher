@tool
extends Node3D
## Level flow: intro cutscene -> play -> end.
## The intro is an AnimationPlayer "IntroAnimation" with an animation "intro" that
## animates the camera, `cat_progress` and the HUD fade, and calls the methods below
## (open_hut_door, close_hut_door, split_cat, close_gate, show_start).
## Without that animation a simple scripted intro runs instead (camera stays put).
## Space skips the intro.
## @tool only so that scrubbing cat_progress in the editor moves the cat; nothing else
## runs in the editor. GameView = the in-game camera pose (the intro should end there).

enum State { INTRO, PLAYING, ENDED }

@export var ghost_count := 4
@export var coherence_time := 90.0     # seconds on the clock
@export var walk_speed := 1.8          # scripted intro only (metres per second)
@export var start_sound: AudioStream

## 0..1 along the route up to the gate. Animate this in the intro.
@export_range(0.0, 1.0) var cat_progress := 0.0:
	set(v):
		cat_progress = v
		_place_cat()

var state := State.INTRO
var time_left := 0.0
var ghosts: Array[Node3D] = []

var _split_done := false
var _started := false
var _intro_tween: Tween
var _gate_offset := 0.0                # metres along the route where the gate is
var _last_cat_pos := Vector3.ZERO

@onready var _route: Path3D = $Field/CatRoute
@onready var _pen = $Field/Pen
@onready var _hut = $Field/Ground/witch_hut
@onready var _cat: Node3D = $IntroCat
@onready var _cat_sprite: Sprite3D = $IntroCat/Sprite3D
@onready var _anim: AnimationPlayer = get_node_or_null("IntroAnimation")
@onready var _hud: Control = $HUD/TopLeft
@onready var _skip_hint: Control = %SkipHint
@onready var _start_label: Label = %StartLabel
@onready var _time_label: Label = %TimeLabel
@onready var _ink_ring: Range = %InkRing


func _ready() -> void:
	_gate_offset = _route.curve.get_closest_offset(_route.to_local(_pen.gate_position()))
	_last_cat_pos = _cat.global_position
	if Engine.is_editor_hint():
		_place_cat()
		return
	randomize()
	time_left = coherence_time
	_update_clock()
	_hud.modulate.a = 0.0
	_start_label.hide()
	_skip_hint.show()
	_pen.auto_open = false          # one-way gate: only the intro opens/closes it
	_pen.open_gate(0.0)
	_last_cat_pos = _cat.global_position
	_place_cat()
	if _anim and _anim.has_animation("intro"):
		_anim.play("intro")
		_anim.animation_finished.connect(func(_n): show_start())
	else:
		_scripted_intro()


func _scripted_intro() -> void:
	var walk := _gate_offset / walk_speed
	_intro_tween = create_tween()
	_intro_tween.tween_callback(open_hut_door)
	_intro_tween.tween_interval(0.6)
	_intro_tween.tween_property(self, "cat_progress", 1.0, walk)
	_intro_tween.parallel().tween_callback(close_hut_door).set_delay(walk * 0.5)
	_intro_tween.tween_callback(split_cat)
	_intro_tween.tween_interval(1.0)
	_intro_tween.tween_callback(close_gate)
	_intro_tween.tween_property(_hud, "modulate:a", 1.0, 0.5)
	_intro_tween.tween_callback(show_start)


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if state == State.INTRO and not _started and event is InputEventKey and event.pressed \
			and not event.echo and event.physical_keycode == KEY_SPACE:
		_skip_intro()
		get_viewport().set_input_as_handled()


func _skip_intro() -> void:
	if _intro_tween:
		_intro_tween.kill()
	if _anim and _anim.is_playing():
		_anim.seek(_anim.current_animation_length, true)   # jump camera etc. to the end pose
		_anim.pause()
	cat_progress = 1.0
	close_hut_door(true)
	split_cat(true)
	close_gate(0.0)
	_hud.modulate.a = 1.0
	show_start()


# ---------------------------------------------------------------- intro steps

func open_hut_door() -> void:
	_hut.open_door()


func close_hut_door(instant := false) -> void:
	_hut.close_door(instant)


func close_gate(time := 0.5) -> void:
	_pen.close_gate(time)


## The cat passes the Hadamard gate: it becomes equal ghosts that spread out.
func split_cat(instant := false) -> void:
	if _split_done:
		return
	_split_done = true
	_cat.hide()
	var spots := _spawn_spots(ghost_count)
	var alpha := 0.2 + 0.8 * sqrt(1.0 / ghost_count)      # fainter = less likely
	for i in ghost_count:
		var g := Node3D.new()
		g.name = "Ghost%d" % i
		g.set_script(preload("res://scripts/cat_wander.gd"))
		g.set("speed", 0.6)
		g.set("wander_radius", 1.2)
		var s := _cat_sprite.duplicate() as Sprite3D
		s.name = "Sprite3D"
		s.modulate.a = alpha
		g.add_child(s)
		add_child(g)
		g.global_position = _cat.global_position
		g.set_process(false)              # stays put until the game starts
		ghosts.append(g)
		if instant:
			g.global_position = spots[i]
		else:
			var t := g.create_tween()
			t.tween_property(g, "global_position", spots[i], 0.9) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Starting places: spread evenly around the field, each nudged a bit at random.
func _spawn_spots(n: int) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var turn := randf() * TAU
	for i in n:
		var a := turn + (i + randf_range(-0.3, 0.3)) * TAU / n
		var r := randf_range(0.35, 0.7)
		spots.append(_pen.disc_to_world(Vector2(sin(a), cos(a)) * r))
	return spots


func show_start() -> void:
	if _started:
		return
	_started = true
	state = State.PLAYING
	_skip_hint.hide()
	if _hud.modulate.a < 1.0:              # in case the intro didn't fade the HUD in
		create_tween().tween_property(_hud, "modulate:a", 1.0, 0.3)
	for g in ghosts:
		g.set("home", g.global_position)       # wander around its starting place
		g.call("_pick_target")
		g.set_process(true)
	if start_sound:
		var p := AudioStreamPlayer.new()
		p.stream = start_sound
		add_child(p)
		p.play()
	_start_label.show()
	_start_label.pivot_offset = _start_label.size / 2.0
	_start_label.scale = Vector2(0.4, 0.4)
	_start_label.modulate.a = 1.0
	var t := create_tween()
	t.tween_property(_start_label, "scale", Vector2.ONE, 0.35) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(0.6)
	t.tween_property(_start_label, "modulate:a", 0.0, 0.4)
	t.tween_callback(_start_label.hide)


# ---------------------------------------------------------------- play

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or state != State.PLAYING:
		return
	time_left = maxf(time_left - delta, 0.0)
	_update_clock()
	if time_left <= 0.0:
		_end(false)


func _end(won: bool) -> void:
	state = State.ENDED
	for g in ghosts:
		g.set_process(false)
	_start_label.text = "Caught!" if won else "Time's up!"
	_start_label.modulate.a = 1.0
	_start_label.scale = Vector2.ONE
	_start_label.show()


func _update_clock() -> void:
	var s := ceili(time_left)
	_time_label.text = "%d:%02d" % [s / 60, s % 60]
	_ink_ring.value = 100.0 * time_left / coherence_time


func _place_cat() -> void:
	if not is_node_ready():
		return
	var p := _route.to_global(_route.curve.sample_baked(cat_progress * _gate_offset))
	var step := p - _last_cat_pos
	_last_cat_pos = p
	_cat.global_position = p
	var cam := get_viewport().get_camera_3d()
	if cam and step.length() > 0.0001:   # picture faces right; flip when walking to the screen's left
		_cat_sprite.flip_h = step.dot(cam.global_basis.x) < 0
