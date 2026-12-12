extends Control
## Settings panel, shared by the main menu and the pause menu.
## open() shows it; "Back" or Esc closes it (and saves). Values live in the Settings autoload.
## Needs these nodes marked "Access as Unique Name": MusicSlider, MusicValue, BackButton.
## The "Gameplay" rows are built from GAMEPLAY_ROWS below.

signal closed

## key in Settings.gameplay, label, min, max, step, unit
const GAMEPLAY_ROWS := [
	["ink_length", "Ink (line)", 4.0, 20.0, 0.5, " m"],
	["flee_radius", "Flee radius", 0.0, 5.0, 0.1, " m"],
	["flee_speed", "Flee speed", 0.5, 6.0, 0.1, " m/s"],
]
const LABEL_W := 110.0
const VALUE_W := 76.0

@onready var _slider: HSlider = %MusicSlider
@onready var _value: Label = %MusicValue
var _rows := {}                        # key -> [slider, value label, unit]
var _unlock_all: CheckButton
var _guide_mode: OptionButton
var _reset_token := 0


func _ready() -> void:
	hide()
	_slider.min_value = 0
	_slider.max_value = 100
	_slider.step = 1
	_slider.value_changed.connect(_on_music_changed)
	%BackButton.pressed.connect(close)
	# line the Music row up with the gameplay rows
	(_slider.get_parent().get_child(0) as Control).custom_minimum_size.x = LABEL_W
	_value.custom_minimum_size.x = VALUE_W
	_build_gameplay_rows()


func _build_gameplay_rows() -> void:
	var box := %BackButton.get_parent() as VBoxContainer
	box.add_theme_constant_override("separation", 6)
	var at: int = %BackButton.get_index()
	var header := Label.new()
	header.text = "Gameplay"
	header.add_theme_font_size_override("font_size", 24)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(header)
	box.move_child(header, at)
	at += 1
	for r in GAMEPLAY_ROWS:
		var row := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = r[1]
		name_label.custom_minimum_size.x = LABEL_W
		var slider := HSlider.new()
		slider.min_value = r[2]
		slider.max_value = r[3]
		slider.step = r[4]
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_FILL
		var value_label := Label.new()
		value_label.custom_minimum_size.x = VALUE_W
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(name_label)
		row.add_child(slider)
		row.add_child(value_label)
		box.add_child(row)
		box.move_child(row, at)
		at += 1
		var key: String = r[0]
		_rows[key] = [slider, value_label, r[5]]
		slider.value_changed.connect(func(v: float) -> void:
			Settings.set_gameplay(key, v)
			_show_value(key, v))
	var reset := Button.new()
	reset.text = "Reset to defaults"
	reset.pressed.connect(func() -> void:
		Settings.reset_gameplay()
		_sync_gameplay())
	box.add_child(reset)
	box.move_child(reset, at)
	at += 1
	_build_progress_rows(box, at)


func _build_progress_rows(box: VBoxContainer, at: int) -> void:
	var header := Label.new()
	header.text = "Progress"
	header.add_theme_font_size_override("font_size", 24)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(header)
	box.move_child(header, at)
	_unlock_all = CheckButton.new()
	_unlock_all.text = "Unlock all levels"
	_unlock_all.toggled.connect(func(on: bool) -> void: Settings.unlock_all = on)
	box.add_child(_unlock_all)
	box.move_child(_unlock_all, at + 1)
	var guide_row := HBoxContainer.new()
	var guide_label := Label.new()
	guide_label.text = "Guide cards"
	guide_label.custom_minimum_size.x = LABEL_W
	_guide_mode = OptionButton.new()
	_guide_mode.add_item("Always", Settings.GuideMode.ALWAYS)
	_guide_mode.add_item("First time only", Settings.GuideMode.FIRST_TIME)
	_guide_mode.add_item("Off", Settings.GuideMode.OFF)
	_guide_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_mode.item_selected.connect(func(i: int) -> void: Settings.guide_mode = _guide_mode.get_item_id(i))
	guide_row.add_child(guide_label)
	guide_row.add_child(_guide_mode)
	box.add_child(guide_row)
	box.move_child(guide_row, at + 2)
	var resets := HBoxContainer.new()         # two small buttons side by side (saves height)
	resets.add_theme_constant_override("separation", 8)
	box.add_child(resets)
	box.move_child(resets, at + 3)
	var seen := Button.new()
	seen.text = "Show guides again"
	seen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seen.pressed.connect(func() -> void:
		Settings.reset_guides()
		seen.text = "Guides reset"
		await get_tree().create_timer(1.5).timeout
		seen.text = "Show guides again")
	resets.add_child(seen)
	var wipe := Button.new()                 # two clicks, so it can't happen by accident
	wipe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wipe.text = "Reset scores"
	wipe.pressed.connect(func() -> void:
		_reset_token += 1
		var mine := _reset_token
		if wipe.text == "Click again":
			Settings.reset_scores()
			wipe.text = "Scores reset"
			await get_tree().create_timer(1.5).timeout
		else:
			wipe.text = "Click again"
			await get_tree().create_timer(3.0).timeout
		if mine == _reset_token:
			wipe.text = "Reset scores")
	resets.add_child(wipe)


func open() -> void:
	_slider.value = Settings.music_volume
	_value.text = str(int(_slider.value))
	_sync_gameplay()
	_unlock_all.set_pressed_no_signal(Settings.unlock_all)
	_guide_mode.select(_guide_mode.get_item_index(Settings.guide_mode))
	show()


func close() -> void:
	Settings.save()
	hide()
	closed.emit()


func _sync_gameplay() -> void:
	for key in _rows:
		var v: float = Settings.get_gameplay(key)
		(_rows[key][0] as HSlider).set_value_no_signal(v)
		_show_value(key, v)


func _show_value(key: String, v: float) -> void:
	var text := ("%d" % v) if is_equal_approx(v, roundf(v)) else ("%.1f" % v)
	(_rows[key][1] as Label).text = text + _rows[key][2]


func _on_music_changed(value: float) -> void:
	Settings.music_volume = value
	_value.text = str(int(value))


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):   # Esc
		close()
		get_viewport().set_input_as_handled()
