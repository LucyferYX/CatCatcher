extends CanvasLayer
## End-of-level card: stars, score and stats, with Retry / Settings / Main menu.
## The level calls open(stats) when the cat is caught.

const STAR_FULL := preload("res://assets/ui/star_full.png")
const STAR_EMPTY := preload("res://assets/ui/star_empty.png")
const LEVEL_SELECT := preload("res://scenes/level_select.tscn")

var _levels: Control


func _ready() -> void:
	hide()
	%NextButton.pressed.connect(func() -> void: Game.start(Game.current + 1))
	%RetryButton.pressed.connect(_on_retry_pressed)
	%LevelsButton.pressed.connect(_on_levels_pressed)
	%MenuButton.pressed.connect(_on_menu_pressed)
	_levels = LEVEL_SELECT.instantiate()
	add_child(_levels)


## stats: stars, score, best, new_best, loops, time, ink, powerups
func open(stats: Dictionary) -> void:
	var stars: int = stats.stars
	var i := 0
	for s in %Stars.get_children():
		(s as TextureRect).texture = STAR_FULL if i < stars else STAR_EMPTY
		i += 1
	%Score.text = "Score  %d" % stats.score
	%Best.text = "New best!" if stats.new_best else "Best  %d" % stats.best
	%Loops.text = str(stats.loops)
	%Time.text = _clock(stats.time)
	%Ink.text = "%.1f m" % stats.ink
	%Powerups.text = str(stats.powerups)
	var last := Game.current >= 0 and not Game.has_next()
	%NextButton.visible = Game.has_next()
	%Title.text = "All levels caught!" if last else "Caught!"
	show()
	if %NextButton.visible:
		%NextButton.grab_focus()
	var panel := $CenterContainer/GlassPanel as Control
	panel.pivot_offset = panel.size / 2.0
	panel.scale = Vector2(0.85, 0.85)
	panel.modulate.a = 0.0
	var t := create_tween().set_parallel()
	t.tween_property(panel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(panel, "modulate:a", 1.0, 0.25)
	# stars pop in one after another
	i = 0
	for s in %Stars.get_children():
		var star := s as Control
		star.pivot_offset = star.custom_minimum_size / 2.0
		star.scale = Vector2.ZERO
		t.tween_property(star, "scale", Vector2.ONE, 0.3).set_delay(0.3 + 0.15 * i) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		i += 1


static func _clock(seconds: float) -> String:
	var s := floori(seconds)
	return "%d:%02d" % [s / 60, s % 60]


func _on_retry_pressed() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_levels_pressed() -> void:
	$CenterContainer.hide()          # swap the card for the level select
	_levels.open()
	await _levels.closed
	$CenterContainer.show()


func _on_menu_pressed() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
