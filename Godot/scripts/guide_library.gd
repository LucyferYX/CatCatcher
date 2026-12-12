extends Control
## Every guide card seen so far, to read again. Unseen cards show as "???".
## open() shows it; "Back" or Esc closes it. Used as an overlay (main menu, pause menu).

signal closed


func _ready() -> void:
	hide()
	%BackButton.pressed.connect(close)


func open() -> void:
	for c in %Grid.get_children():
		%Grid.remove_child(c)
		c.queue_free()
	var seen := 0
	for id in Guides.ORDER:
		var known: bool = Settings.seen_guides.has(id)
		seen += 1 if known else 0
		var b := Button.new()
		b.custom_minimum_size = Vector2(230, 44)
		b.text = Guides.CARDS[id].title if known else "???"
		b.disabled = not known
		b.pressed.connect(func() -> void: Guides.show_card(id, null, true))
		%Grid.add_child(b)
	%Hint.text = "%d of %d cards seen." % [seen, Guides.ORDER.size()]
	show()


func close() -> void:
	hide()
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):     # Esc
		close()
		get_viewport().set_input_as_handled()
