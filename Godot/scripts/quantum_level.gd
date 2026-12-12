@tool
extends Node3D
## Level flow: intro cutscene -> play -> end.
## The intro is an AnimationPlayer "IntroAnimation" with an animation "intro" that
## animates the camera, `cat_progress` and the HUD fade, and calls the methods below
## (open_hut_door, close_hut_door, split_cat, close_gate, show_start, show_guide).
## close_hut_door shows the "cat" card and split_cat the "hadamard" card by themselves.
## Without that animation a simple scripted intro runs instead (camera stays put).
## Space skips the intro.
## @tool only so that scrubbing cat_progress in the editor moves the cat; nothing else
## runs in the editor. GameView = the in-game camera pose (the intro should end there).

enum State { INTRO, PLAYING, ENDED }

@export var qubits := 2              # ghosts = 2^qubits (2 -> 4 ghosts)
@export var walk_speed := 1.8          # scripted intro only (metres per second)
@export var start_sound: AudioStream
@export var peek_enabled := true
@export var peek_cooldown := 8.0       # seconds
@export var merge_enabled := true      # Phase mark + Merge
@export var merge_cooldown := 8.0
@export var trap_enabled := false      # Cat trap: a Grover step towards a hidden treat
@export var trap_cooldown := 3.0
## The cat's own move: now and then it shuffles its ghosts (X gate on one qubit).
@export var cat_shuffle := false
@export var shuffle_every := Vector2(12.0, 20.0)   # seconds between shuffles (random in this range)
@export var shuffle_warning := 1.0     # seconds of warning before it happens

## 0..1 along the route up to the gate. Animate this in the intro.
@export_range(0.0, 1.0) var cat_progress := 0.0:
	set(v):
		cat_progress = v
		_place_cat()

var state := State.INTRO
var elapsed := 0.0                     # seconds since START (no limit; faster = better score)
var power_ups_used := 0
var cats: Array = []                   # QuantumCat objects; one for now, more in later levels
var ghosts: Array[Node3D] = []         # all ghosts of all cats
var rng := RandomNumberGenerator.new()
var loops := 0                         # measurements made (empty loops don't count)
var peeks := 0
var merges := 0
var traps := 0
var _trap_wait := 0.0
var _treat := -1                       # ghost (basis state) on the hidden treat
var _trap_button: Button
var _merge_wait := 0.0
var cat_specs: Array = [{"name": "Black cat", "color": "d9d9e6"}]   # see Game.LEVELS ("cats")
var _selected := 0                     # cat the power-ups act on
var _headers: Array[Label] = []        # name above each cat's cards (only with several cats)
var _intro_cats: Array[Node3D] = []    # the cat walking out of the hut, plus followers
var _links: Array = []                 # entangled pairs: {a, b, lines} (lines: one per ghost pair)
var _cat_button: Button
var _mark_button: Button
var _merge_button: Button
var _peek_wait := 0.0                  # cooldown left
var _shuffle_wait := 0.0
var _shuffling := false
var _peek_button: Button

var _split_done := false
var _guides_shown: Array = []          # guide cards already shown in this run of the level
var _in_guides := false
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
@onready var _card_row: Container = $HUD/TopLeft/VBoxContainer/Cats

const QuantumCat := preload("res://scripts/quantum_cat.gd")
const QuantumState := preload("res://scripts/quantum/quantum_state.gd")
const LoopDrawer := preload("res://scripts/loop_drawer.gd")
const GOOD := Color(0.55, 1.0, 0.6)
const MISS := Color(1.0, 0.6, 0.55)
const GOLD := Color(1.0, 0.85, 0.35)
const END_CARD := preload("res://scenes/end_card.tscn")
## Score: start value, minus per loop after the first, minus per second; never below the floor.
const SCORE_START := 1000
const LOOP_COST := 100
const SECOND_COST := 5
const SCORE_FLOOR := 100
const TRAP_COST := 1                   # a trap counts as this many loops
const MERGE_COST := 2                  # a merge counts as this many loops
## Guide cards: during the cutscene, then the basics, then the ones of the level (see Game.LEVELS).
const CUTSCENE_GUIDES := ["cat", "hadamard"]
const BASIC_GUIDES := ["superposition", "loop"]
const LINK_COLORS := [Color(0.38, 0.9, 1.0), Color(1.0, 0.85, 0.35), Color(1.0, 0.55, 0.8), Color(0.55, 1.0, 0.55)]
const PEEK_COST := 1                   # a peek counts as this many loops (score and stars)

var _drawer: Node3D
var _end_card: CanvasLayer


func _ready() -> void:
	_gate_offset = _route.curve.get_closest_offset(_route.to_local(_pen.gate_position()))
	_last_cat_pos = _cat.global_position
	if Engine.is_editor_hint():
		_place_cat()
		return
	randomize()
	rng.randomize()
	_apply_level()
	for c in _card_row.get_children():     # placeholder cards from the editor
		_card_row.remove_child(c)
		c.queue_free()
	_make_cats()
	_make_links()
	_drawer = LoopDrawer.new()
	add_child(_drawer)
	_drawer.can_draw = func(p: Vector3) -> bool: return _pen.contains(p, -0.2)   # inside the fence only
	_drawer.loop_closed.connect(_on_loop_closed)
	_apply_settings()
	Settings.gameplay_changed.connect(_apply_settings)
	_ink_ring.value = 100.0
	elapsed = 0.0
	_end_card = END_CARD.instantiate()
	add_child(_end_card)
	_make_power_up_bar()
	_treat = rng.randi_range(0, (1 << qubits) - 1)
	_shuffle_wait = rng.randf_range(shuffle_every.x, shuffle_every.y)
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


## Takes the settings of the chosen level (if started from the level select).
func _apply_level() -> void:
	var cfg: Dictionary = Game.level()
	if cfg.is_empty():
		return                          # level scene run directly: keep the exported values
	qubits = cfg.qubits
	peek_enabled = cfg.peek
	merge_enabled = cfg.merge
	trap_enabled = cfg.get("trap", false)
	cat_shuffle = cfg.shuffle
	cat_specs = cfg.get("cats", cat_specs)
	var label := get_node_or_null("HUD/TopLeft/VBoxContainer/Top/Info/LevelLabel") as Label
	if label:
		label.text = "LEVEL %d" % (Game.current + 1)


## One QuantumCat per entry of cat_specs, each with its own row of HUD cards, and the
## cats walking behind the first one in the intro.
func _make_cats() -> void:
	var parent := _card_row.get_parent()
	var nodes: Array[Node] = []
	var multi := cat_specs.size() > 1
	var joint := QuantumState.new(qubits * cat_specs.size())     # one state for all cats
	_intro_cats = [_cat]
	for i in cat_specs.size():
		var spec: Dictionary = cat_specs[i]
		var row: Container = _card_row
		if i > 0:
			row = _card_row.duplicate()
			for c in row.get_children():
				row.remove_child(c)
				c.queue_free()
			parent.add_child(row)
		var qc = QuantumCat.new(qubits, row, joint, i * qubits)
		qc.peers = cats
		qc.cat_name = spec.get("name", "Cat")
		qc.hide_signs = spec.get("hidden_sign", false)
		if spec.has("sprite"):
			qc.sprite = load(spec.sprite)
		cats.append(qc)
		if multi:
			var header := Label.new()
			header.add_theme_font_size_override("font_size", 16)
			header.add_theme_color_override("font_color", Color(spec.get("color", "ffffff")))
			header.set_meta("name", qc.cat_name)
			parent.add_child(header)
			_headers.append(header)
			nodes.append(header)
		nodes.append(row)
		if i > 0:                                 # a follower walks behind the first cat
			var follower := _cat.duplicate() as Node3D
			follower.hide()
			add_child(follower)
			if qc.sprite:
				(follower.get_node("Sprite3D") as Sprite3D).texture = qc.sprite
			_intro_cats.append(follower)
	var at := _card_row.get_index()
	for node in nodes:
		parent.move_child(node, at)
		at += 1
	_update_headers()


## Glowing lines between the ghosts of entangled cats that go together.
func _make_links() -> void:
	for ci in cats.size():
		if not cat_specs[ci].has("link"):
			continue
		var pair := {"a": cats[cat_specs[ci].link], "b": cats[ci], "lines": []}
		for k in cats[ci].size() * cats[ci].size():
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(0.38, 0.9, 1.0, 0.6)
			var box := BoxMesh.new()
			box.size = Vector3(0.05, 0.05, 1.0)
			var line := MeshInstance3D.new()
			line.mesh = box
			line.material_override = mat
			line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			line.visible = false
			add_child(line)
			pair.lines.append(line)
		_links.append(pair)


## Shows a line for every pair of ghosts (one of each cat) that can still happen together,
## as long as the two cats really are entangled. Read from the joint state, so it stays
## right after shuffles.
func _update_links() -> void:
	for pair in _links:
		var a = pair.a
		var b = pair.b
		var n: int = a.size()
		var joint: Array[float] = []
		joint.resize(n * n)
		joint.fill(0.0)
		for idx in a.state.size():
			var p: float = a.state.probability(idx)
			if p > 1e-9:
				joint[a.local(idx) * n + b.local(idx)] += p
		var entangled: bool = not a.caught and not b.caught and a.found < 0 and b.found < 0
		if entangled:
			entangled = false
			for i in n:
				for j in n:
					if absf(joint[i * n + j] - a.probability(i) * b.probability(j)) > 0.01:
						entangled = true
		for i in n:
			for j in n:
				var line: MeshInstance3D = pair.lines[i * n + j]
				var jp := joint[i * n + j]
				if not entangled or jp <= QuantumCat.GONE:
					line.visible = false
					continue
				var pa: Vector3 = a.ghosts[i].global_position + Vector3(0, 0.4, 0)
				var pb: Vector3 = b.ghosts[j].global_position + Vector3(0, 0.4, 0)
				var d := pa.distance_to(pb)
				if d < 0.1:
					line.visible = false
					continue
				line.visible = true
				line.global_position = (pa + pb) * 0.5
				line.look_at(pb, Vector3.UP)
				line.scale = Vector3(1.0, 1.0, d)
				var c: Color = LINK_COLORS[i % LINK_COLORS.size()]      # one colour per ghost of the first cat
				c.a = 0.3 + 0.55 * sqrt(jp)
				(line.material_override as StandardMaterial3D).albedo_color = c


func _hide_links() -> void:
	for pair in _links:
		for line in pair.lines:
			line.visible = false


func _update_headers() -> void:
	for i in _headers.size():
		var on := i == _selected
		_headers[i].text = ("> " if on else "") + str(_headers[i].get_meta("name"))
		_headers[i].modulate.a = 1.0 if on else 0.55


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
	elif state == State.PLAYING and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_Q:
		peek()
		get_viewport().set_input_as_handled()
	elif state == State.PLAYING and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_E:
		phase_mark()
		get_viewport().set_input_as_handled()
	elif state == State.PLAYING and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_TAB:
		switch_cat()
		get_viewport().set_input_as_handled()
	elif state == State.PLAYING and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_T:
		trap()
		get_viewport().set_input_as_handled()
	elif state == State.PLAYING and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_R:
		merge()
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
	if not instant:                       # the cat is out and walking: explain it
		await _guide("cat", _cat)


## For the intro animation: shows a guide card at this moment (method track "show_guide").
func show_guide(id: String) -> void:
	await _guide(id, _guide_target(id))


func close_gate(time := 0.5) -> void:
	_pen.close_gate(time)


## The cat passes the Hadamard gate: one ghost per basis state, all equally likely.
func split_cat(instant := false) -> void:
	if _split_done:
		return
	_split_done = true
	if not instant:
		await _guide("hadamard", _guide_target("hadamard"))
	for c in _intro_cats:
		c.hide()
	for ci in cats.size():
		_split_cat_number(ci, instant)
	for qc in cats:
		qc.refresh(false)


## One cat passes the gate: its ghosts spread out from the gate, each cat in its own ring.
func _split_cat_number(ci: int, instant: bool) -> void:
	var qc = cats[ci]
	var spec: Dictionary = cat_specs[ci]
	if spec.has("link"):                   # entangled with an earlier cat: they end up in the same place
		qc.entangle_with(cats[spec.link])
	elif spec.has("p"):                    # an uneven split (rotation gate instead of Hadamard)
		qc.split_uneven(spec.p)
	else:
		qc.split()
	if qc.hide_signs:                      # a hidden phase pattern: Z on a random set of qubits
		qc.sign_pattern(rng.randi_range(1, (1 << qubits) - 1))
	var n: int = qc.size()
	var ring_lo := 0.3 + 0.28 * ci
	var spots := _spawn_spots(n, ring_lo, ring_lo + 0.25)
	for i in n:
		var g := Node3D.new()
		g.name = "Ghost%d_%s" % [ci, qc.label(i)]
		g.set_script(preload("res://scripts/cat_wander.gd"))
		g.set("speed", 0.6)
		g.set("wander_radius", 1.2)
		var s := _cat_sprite.duplicate() as Sprite3D
		s.name = "Sprite3D"
		if qc.sprite:
			s.texture = qc.sprite
		g.add_child(s)
		add_child(g)
		g.global_position = _pen.gate_position()
		g.set_process(false)              # stays put until the game starts
		qc.add_ghost(g)
		ghosts.append(g)
		if instant:
			g.global_position = spots[i]
		else:
			var t := g.create_tween()
			t.tween_property(g, "global_position", spots[i], 0.9) \
					.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	qc.refresh(false)


## Starting places: spread evenly around the field, each nudged a bit at random.
func _spawn_spots(n: int, r_lo := 0.35, r_hi := 0.7) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var turn := randf() * TAU
	for i in n:
		var a := turn + (i + randf_range(-0.3, 0.3)) * TAU / n
		var r := randf_range(r_lo, r_hi)
		spots.append(_pen.disc_to_world(Vector2(sin(a), cos(a)) * r))
	return spots


func show_start() -> void:
	if _started:
		return
	_started = true
	_skip_hint.hide()
	if _hud.modulate.a < 1.0:              # in case the intro didn't fade the HUD in
		var fade := create_tween()
		fade.tween_property(_hud, "modulate:a", 1.0, 0.3)
		await fade.finished
	await _play_guides()                   # cards that were not shown in the cutscene
	state = State.PLAYING
	_drawer.set_enabled(true)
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


# ---------------------------------------------------------------- guide cards

## Shows a guide card (once per run of the level) and waits until it is closed.
func _guide(id: String, target = null) -> void:
	if id in _guides_shown:
		return
	_guides_shown.append(id)
	var before := _in_guides
	_in_guides = true
	await Guides.show_card(id, target)
	_in_guides = before


## Cutscene cards that were skipped, the basics, and the ones of this level, in order.
func _play_guides() -> void:
	_update_power_ups()                    # so the buttons can be highlighted
	var ids: Array = CUTSCENE_GUIDES + BASIC_GUIDES + Game.level().get("guides", [])
	for id in ids:
		await _guide(id, _guide_target(id))


func _guide_target(id: String):
	match id:
		"cat":
			return _cat if _cat.visible else null
		"hadamard":
			return _pen.gate_points()
		"superposition", "qubits", "scaling":
			return _card_row
		"loop":
			return _ink_ring
		"peek":
			return _peek_button
		"phase":
			return _mark_button
		"merge":
			return _merge_button
		"trap":
			return _trap_button
		"twocats":
			return _hud
		"tangle", "trio":
			var pts: Array[Vector3] = []
			for g in ghosts:
				pts.append(g.global_position)
			return pts
		"hidden":
			return _merge_button
	return null


# ---------------------------------------------------------------- play

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or state != State.PLAYING:
		return
	elapsed += delta
	_update_clock()
	_ink_ring.value = 100.0 * _drawer.ink_left()
	_update_links()
	_peek_wait = maxf(_peek_wait - delta, 0.0)
	_merge_wait = maxf(_merge_wait - delta, 0.0)
	_trap_wait = maxf(_trap_wait - delta, 0.0)
	_update_power_ups()
	if cat_shuffle and not _shuffling:
		_shuffle_wait -= delta
		if _shuffle_wait <= 0.0:
			_cat_shuffle()
	var cursor = _drawer.ground_point(get_viewport().get_mouse_position())
	for qc in cats:
		if qc.caught:
			continue
		for i in qc.ghosts.size():
			if qc.probability(i) > QuantumCat.GONE:
				_flee(qc.ghosts[i], cursor, delta, 0.8 if i == qc.found else 1.2)


## A loop = one measurement per cat that has ghosts inside it.
func _on_loop_closed(poly: PackedVector2Array) -> void:
	if state != State.PLAYING:
		return
	var where := _centroid(poly)
	var measured := false
	for qc in cats:
		if qc.caught:
			continue
		var inside: Array = []
		for i in qc.ghosts.size():
			var g: Node3D = qc.ghosts[i]
			if qc.probability(i) > QuantumCat.GONE 					and Geometry2D.is_point_in_polygon(Vector2(g.global_position.x, g.global_position.z), poly):
				inside.append(i)
		if inside.is_empty():
			continue
		if not measured:
			measured = true
			loops += 1
		var p_in: float = qc.subset_probability(inside)
		var hit: bool = qc.measure(inside, rng)
		var k: int = qc.found_index()
		if hit and k >= 0 and k in inside:            # the loop holds the last possibility
			_catch(qc, k)
			_toast(where, "Caught!", GOLD)
		elif hit:
			_toast(where, "Inside! (%s)" % QuantumCat.percent(p_in), GOOD)
		else:
			_toast(where, "Not here (%s)" % QuantumCat.percent(p_in), MISS)
			_check_all_found()
	if not measured:
		_toast(where, "Empty loop", Color(1, 1, 1, 0.8))
		return
	if cats.all(func(c): return c.caught):
		_end(true)


## Entangled cats become solid together: look at every cat after anything happened.
func _check_all_found() -> void:
	for qc in cats:
		_check_found(qc)


## Only one possibility left: the cat is solid (but still has to be caught).
func _check_found(qc) -> void:
	var k: int = qc.found_index()
	if k >= 0 and qc.found < 0:
		qc.found = k
		qc.set_note(k, "Found!")
		_toast(qc.ghosts[k].global_position, "Found it!", GOLD)


# ---------------------------------------------------------------- power-ups

## Placeholder bar at the bottom of the screen.
func _make_power_up_bar() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.position.y -= 16
	$HUD.add_child(bar)
	_peek_button = Button.new()
	_peek_button.custom_minimum_size = Vector2(140, 48)
	_peek_button.focus_mode = Control.FOCUS_NONE     # Space must not press it
	_peek_button.pressed.connect(peek)
	_peek_button.visible = peek_enabled
	bar.add_child(_peek_button)
	_mark_button = _make_button(bar, phase_mark)
	_merge_button = _make_button(bar, merge)
	_mark_button.visible = merge_enabled
	_merge_button.visible = merge_enabled
	_trap_button = _make_button(bar, trap)
	_trap_button.visible = trap_enabled
	_cat_button = _make_button(bar, switch_cat)
	_cat_button.visible = cats.size() > 1
	_cat_button.custom_minimum_size = Vector2(190, 48)
	bar.modulate.a = 0.0                   # shown together with the HUD
	_update_power_ups()


func _make_button(bar: Container, action: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(140, 48)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	bar.add_child(b)
	return b


func _update_power_ups() -> void:
	if _peek_button == null:
		return
	_peek_button.get_parent().modulate.a = _hud.modulate.a
	var live := state == State.PLAYING or _in_guides
	var can_peek := live and _peek_wait <= 0.0 and _active_cat() != null
	_peek_button.disabled = not can_peek
	_peek_button.text = "Peek [Q]" if _peek_wait <= 0.0 else "Peek %ds" % ceili(_peek_wait)
	var open := live and _target_qubit() >= 0
	_mark_button.disabled = not open
	var ac = _active_cat()
	_mark_button.text = "Unmark [E]" if ac != null and ac.marked_qubit >= 0 else "Phase mark [E]"
	_merge_button.disabled = not (open and _merge_wait <= 0.0)
	_merge_button.text = "Merge [R]" if _merge_wait <= 0.0 else "Merge %ds" % ceili(_merge_wait)
	_trap_button.disabled = not (live and _trap_wait <= 0.0 and _active_cat() != null)
	_trap_button.text = "Cat trap [T]" if _trap_wait <= 0.0 else "Cat trap %ds" % ceili(_trap_wait)
	if cats.size() > 1:
		_cat_button.text = "Cat: %s [Tab]" % (ac.cat_name if ac != null else "-")
		_cat_button.disabled = not live


## The cat the power-ups act on: the selected one, or the next one that is still split.
func _active_cat():
	var n := cats.size()
	for k in n:
		var i := (_selected + k) % n
		if not cats[i].caught and cats[i].found < 0:
			if i != _selected:
				_selected = i
				_update_headers()
			return cats[i]
	return null


## Tab: select the next cat that is still split.
func switch_cat() -> void:
	var n := cats.size()
	for k in range(1, n + 1):
		var i := (_selected + k) % n
		if not cats[i].caught and cats[i].found < 0:
			_selected = i
			break
	_update_headers()
	_update_power_ups()


## Peek: measure the most uncertain qubit of the cat. Half of the ghosts (by that
## qubit's value) vanish. No drawing needed, but it costs like a loop.
func peek() -> void:
	var qc = _active_cat()
	if not peek_enabled or state != State.PLAYING or _peek_wait > 0.0 or qc == null:
		return
	var best := -1
	var best_gap := 1.0
	for q in qubits:
		var gap := absf(qc.qubit_probability(q) - 0.5)
		if gap < 0.5 - QuantumCat.GONE and gap < best_gap:   # skip qubits that are already certain
			best_gap = gap
			best = q
	if best < 0:
		return
	var value: int = qc.measure_qubit(best, rng)
	peeks += 1
	power_ups_used += 1
	_peek_wait = peek_cooldown
	var ket := ""                          # e.g. |x1>: qubit 0 is 1, the other is unknown
	for q in range(qubits - 1, -1, -1):
		ket += str(value) if q == best else "x"
	_toast(_ghost_centre(qc), "Peek: |%s>" % ket, GOOD)
	_check_all_found()
	_update_power_ups()


## The qubit the gates act on: the marked one, otherwise the most uncertain one of the
## first cat that is still split. -1 if every qubit is already certain.
func _target_qubit() -> int:
	var qc = _active_cat()
	if qc == null:
		return -1
	if qc.marked_qubit >= 0:
		return qc.marked_qubit
	var best := -1
	var best_gap := 1.0
	for q in qubits:
		var gap := absf(qc.qubit_probability(q) - 0.5)
		if gap < 0.5 - QuantumCat.GONE and gap < best_gap:
			best_gap = gap
			best = q
	return best


## Phase mark (Z gate): the odds stay the same, but the marked ghosts get a minus sign
## (shown purple). Press again to undo it. Merge then makes the signs matter.
func phase_mark() -> void:
	var qc = _active_cat()
	var q := _target_qubit()
	if not merge_enabled or state != State.PLAYING or qc == null or q < 0:
		return
	qc.apply_z(q)
	qc.marked_qubit = -1 if qc.marked_qubit >= 0 else q
	_toast(_ghost_centre(qc), "Marked" if qc.marked_qubit >= 0 else "Unmarked", Color(0.8, 0.65, 1.0))
	_update_power_ups()


## Merge (H gate on the same qubit): ghost pairs recombine. With the same sign they add
## up, with opposite signs they cancel. Unmarked, the pair ends up on the "0" side;
## marked, on the "1" side. Costs like a loop.
func merge() -> void:
	var qc = _active_cat()
	var q := _target_qubit()
	if not merge_enabled or state != State.PLAYING or _merge_wait > 0.0 or qc == null or q < 0:
		return
	qc.apply_h(q)
	merges += 1
	power_ups_used += 1
	_merge_wait = merge_cooldown
	qc.marked_qubit = -1
	_toast(_ghost_centre(qc), "Merge!", GOOD)
	_check_all_found()
	_update_power_ups()


## Cat trap: one Grover step towards the hidden treat. The treat's ghost becomes more likely
## (and the others less), but the player is not told which one it is. Costs like a loop.
func trap() -> void:
	var qc = _active_cat()
	if not trap_enabled or state != State.PLAYING or _trap_wait > 0.0 or qc == null or _treat < 0:
		return
	qc.apply_grover(_treat)
	traps += 1
	power_ups_used += 1
	_trap_wait = trap_cooldown
	_toast(_ghost_centre(qc), "Cat trap!", GOLD)
	_check_all_found()
	_update_power_ups()


## Middle of a cat's visible ghosts.
func _ghost_centre(qc) -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for i in qc.ghosts.size():
		if qc.probability(i) > QuantumCat.GONE:
			c += qc.ghosts[i].global_position
			n += 1
	return c / maxi(n, 1)


# ---------------------------------------------------------------- cat moves

## The cat swaps the odds of ghost pairs (X gate on one qubit), after a short warning.
## Only when it changes something, i.e. after the player has learned something.
func _cat_shuffle() -> void:
	_shuffle_wait = rng.randf_range(shuffle_every.x, shuffle_every.y)
	var options: Array = []
	for qc in cats:
		if qc.caught:
			continue
		for q in qubits:
			if qc.x_changes(q):
				options.append([qc, q])
	if options.is_empty():
		_shuffle_wait = 2.0                  # nothing to mess up yet: check again soon
		return
	var pick: Array = options[rng.randi_range(0, options.size() - 1)]
	var qc = pick[0]
	var q: int = pick[1]
	_shuffling = true
	for i in qc.ghosts.size():                 # warning: "!" over every ghost
		if qc.probability(i) > QuantumCat.GONE:
			_toast(qc.ghosts[i].global_position, "!", GOLD)
	await get_tree().create_timer(shuffle_warning, false).timeout
	_shuffling = false
	if state != State.PLAYING or qc.caught:
		return
	qc.apply_x(q)
	var ket := ""                          # e.g. |X->: the X gate hit the left qubit
	for b in range(qubits - 1, -1, -1):
		ket += "X" if b == q else "-"
	_toast(_ghost_centre(qc), "Shuffle! (%s)" % ket, MISS)


func _catch(qc, k: int) -> void:
	qc.caught = true
	qc.found = k
	qc.ghosts[k].set_process(false)
	qc.set_note(k, "Caught!")


## Cats wander, but run from the cursor when it comes close: the closer, the faster
## (up to flee_speed). They stay inside the fence. Only their position changes, never the odds.
func _flee(g: Node3D, cursor, delta: float, wander_radius: float) -> void:
	var radius: float = Settings.get_gameplay("flee_radius")
	var dist := INF
	if cursor != null:
		dist = Vector2(g.global_position.x - cursor.x, g.global_position.z - cursor.z).length()
	if dist >= radius:
		if not g.is_processing():                  # back to wandering around where it is now
			g.set("home", g.global_position)
			g.set("wander_radius", wander_radius)
			g.call("_pick_target")
			g.set_process(true)
		return
	g.set_process(false)
	var closeness := 1.0 - dist / radius           # 0 at the edge of the radius, 1 on top of it
	var speed: float = Settings.get_gameplay("flee_speed") * (0.3 + 0.7 * closeness)
	var away: Vector3 = g.global_position - cursor
	away.y = 0.0
	var dir := away.normalized() if away.length() > 0.01 else Vector3.RIGHT
	if not _pen.contains(g.global_position + dir * 0.6, 0.6):   # fence ahead: swerve toward the middle
		var to_mid: Vector3 = _pen.global_position - g.global_position
		to_mid.y = 0.0
		dir = (dir + to_mid.normalized() * 1.5).normalized()
	g.global_position += dir * speed * delta
	var cam := get_viewport().get_camera_3d()
	if cam:
		(g.get_node("Sprite3D") as Sprite3D).flip_h = dir.dot(cam.global_basis.x) < 0


## Short text that rises and fades where something happened.
func _toast(at: Vector3, text: String, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 72
	l.pixel_size = 0.006
	l.outline_size = 16
	l.modulate = color
	add_child(l)
	l.global_position = at + Vector3(0, 1.2, 0)
	var t := l.create_tween().set_parallel()
	t.tween_property(l, "position:y", l.position.y + 0.8, 1.6)
	t.tween_property(l, "modulate:a", 0.0, 1.0).set_delay(0.6)
	t.tween_property(l, "outline_modulate:a", 0.0, 1.0).set_delay(0.6)   # the outline fades separately
	t.chain().tween_callback(l.queue_free)


func _apply_settings() -> void:
	_drawer.max_length = Settings.get_gameplay("ink_length")


func _centroid(poly: PackedVector2Array) -> Vector3:
	var c := Vector2.ZERO
	for v in poly:
		c += v
	c /= maxf(poly.size(), 1)
	return Vector3(c.x, 0.0, c.y)


func _end(won: bool) -> void:
	state = State.ENDED
	_hide_links()
	_drawer.set_enabled(false)
	for g in ghosts:
		g.set_process(false)
	if not won:
		return
	await get_tree().create_timer(1.2).timeout      # let the "Caught!" text show first
	var score := maxi(SCORE_FLOOR, SCORE_START - LOOP_COST * maxi(_effort() - 1, 0) - SECOND_COST * floori(elapsed))
	var rec: Dictionary = Settings.record_score(Game.level_id(), score, _stars())
	_end_card.open({
		"stars": _stars(),
		"score": score,
		"best": rec.best,
		"new_best": rec.new_best,
		"loops": loops,
		"time": elapsed,
		"ink": _drawer.total_drawn,
		"powerups": power_ups_used,
	})


## Loops plus the cost of peeks.
func _effort() -> int:
	return loops + PEEK_COST * peeks + MERGE_COST * merges + TRAP_COST * traps


## Stars come from loops (and power-ups) only. Halving the ghosts each time needs about
## `qubits` loops per cat.
func _stars() -> int:
	var par: int = Game.level().get("par", qubits * cats.size())
	if _effort() <= par:
		return 3
	if _effort() <= par + 2:
		return 2
	return 1


func _update_clock() -> void:
	var s := floori(elapsed)
	_time_label.text = "%d:%02d" % [s / 60, s % 60]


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
	for i in range(1, _intro_cats.size()):          # followers walk 1.1 m behind each other
		var behind := cat_progress * _gate_offset - 1.1 * i
		_intro_cats[i].visible = behind > 0.0 and _intro_cats[0].visible
		_intro_cats[i].global_position = _route.to_global(_route.curve.sample_baked(maxf(behind, 0.0)))
		(_intro_cats[i].get_node("Sprite3D") as Sprite3D).flip_h = _cat_sprite.flip_h
