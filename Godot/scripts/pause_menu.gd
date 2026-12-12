extends CanvasLayer
## Pause menu, used in both game modes. Esc opens/closes it.
## While it is open the game is paused (cats, timer, player all stop).

const LEVEL_SELECT := preload("res://scenes/level_select.tscn")

var _mouse_before: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
const GUIDE_LIBRARY := preload("res://scenes/guide_library.tscn")

var _levels: Control
var _library: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keeps reacting while the rest of the game is paused
	hide()
	_levels = LEVEL_SELECT.instantiate()
	add_child(_levels)
	_library = GUIDE_LIBRARY.instantiate()
	add_child(_library)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_ESCAPE:
		if visible:
			_on_resume_pressed()
		else:
			_open()
		get_viewport().set_input_as_handled()


func _open() -> void:
	_mouse_before = Input.mouse_mode            # walk mode hides the mouse; remember that
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	show()


func _on_resume_pressed() -> void:
	hide()
	get_tree().paused = false
	Input.mouse_mode = _mouse_before


func _on_settings_pressed() -> void:
	$CenterContainer.hide()          # swap the pause panel for the settings panel
	%SettingsMenu.open()
	await %SettingsMenu.closed
	$CenterContainer.show()


func _on_levels_pressed() -> void:
	$CenterContainer.hide()          # swap the pause panel for the level select
	_levels.open()
	await _levels.closed
	$CenterContainer.show()


func _on_guide_pressed() -> void:
	$CenterContainer.hide()
	_library.open()
	await _library.closed
	$CenterContainer.show()


func _on_restart_pressed() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # walk mode captures it again on start
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
