extends Control
## Start menu: continue / pick a level, or explore the meadow.

const LEVEL_SELECT := preload("res://scenes/level_select.tscn")

const GUIDE_LIBRARY := preload("res://scenes/guide_library.tscn")

var _levels: Control
var _library: Control


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # walk mode hides the mouse; show it again
	get_tree().paused = false
	_levels = LEVEL_SELECT.instantiate()
	add_child(_levels)
	_library = GUIDE_LIBRARY.instantiate()
	add_child(_library)


## Plays the first unfinished level; when everything is finished, opens the level select.
func _on_play_pressed() -> void:
	var i := Game.continue_index()
	if i >= 0:
		Game.start(i)
	else:
		_on_levels_pressed()


func _on_levels_pressed() -> void:
	$CenterContainer.hide()          # swap the menu panel for the level select
	_levels.open()
	await _levels.closed
	$CenterContainer.show()


func _on_guide_pressed() -> void:
	$CenterContainer.hide()
	_library.open()
	await _library.closed
	$CenterContainer.show()


func _on_explore_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/walk_mode.tscn")


func _on_settings_pressed() -> void:
	$CenterContainer.hide()          # swap the menu panel for the settings panel
	%SettingsMenu.open()
	await %SettingsMenu.closed
	$CenterContainer.show()


func _on_quit_pressed() -> void:
	get_tree().quit()
