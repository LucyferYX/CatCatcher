extends Control
## Level picker: one cell per level with its stars and best score. Locked levels are greyed out.
## open() shows it; "Back" or Esc closes it. Choosing a level starts it (Game.start).
## Used as an overlay in the main menu, pause menu and end card (see how they create it).

signal closed

const STAR_FULL := preload("res://assets/ui/star_full.png")
const STAR_EMPTY := preload("res://assets/ui/star_empty.png")
const CELL := Vector2(140, 140)


func _ready() -> void:
	hide()
	%BackButton.pressed.connect(close)


func open() -> void:
	_rebuild()
	show()
	for c in %Grid.get_children():      # keyboard focus on the level to play next
		if not (c as Button).disabled:
			c.grab_focus()
			if c.get_index() == maxi(Game.continue_index(), 0):
				break


func close() -> void:
	hide()
	closed.emit()


func _rebuild() -> void:
	for c in %Grid.get_children():
		%Grid.remove_child(c)
		c.queue_free()
	for i in Game.LEVELS.size():
		%Grid.add_child(_make_cell(i))
	%Hint.text = "All levels are unlocked." if Settings.unlock_all \
			else "Finish a level to unlock the next one."


func _make_cell(i: int) -> Button:
	var cfg: Dictionary = Game.LEVELS[i]
	var unlocked := Game.is_unlocked(i)
	var id := Game.level_id(i)
	var b := Button.new()
	b.custom_minimum_size = CELL
	b.disabled = not unlocked
	b.pressed.connect(func() -> void: Game.start(i))

	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 6
	v.offset_right = -6
	v.offset_top = 4
	v.offset_bottom = -4
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)

	v.add_child(_label(str(i + 1), 34))
	v.add_child(_label(cfg.name if unlocked else "Locked", 18))
	var q: int = cfg.qubits
	var info := _label("%d ghosts · %d qubit%s" % [1 << q, q, "" if q == 1 else "s"] if unlocked else "", 14)
	info.modulate.a = 0.7
	v.add_child(info)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var got: int = Settings.stars.get(id, 0)
	for s in 3:
		var star := TextureRect.new()
		star.texture = STAR_FULL if s < got else STAR_EMPTY
		star.custom_minimum_size = Vector2(24, 24)
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(star)
	row.visible = unlocked
	v.add_child(row)

	var best := _label("Best %d" % Settings.records[id] if Settings.records.has(id) else "", 14)
	best.modulate = Color(1, 0.85, 0.45, 1)
	v.add_child(best)
	return b


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	return l


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):     # Esc
		close()
		get_viewport().set_input_as_handled()
