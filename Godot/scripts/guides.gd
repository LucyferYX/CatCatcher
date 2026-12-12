extends Node
## Guide cards that explain the quantum ideas. Registered as the autoload "Guides".
## Guides.show_card(id, target) pauses the game, highlights the target and waits until the
## player closes the card. Settings.guide_mode decides whether it appears at all:
## always / first time only (default) / off. Cards are listed in ORDER (also used by the
## guide library). Write the texts in plain words. In a text, *term* shows cyan and **key phrase** gold.

signal card_shown(id: String)

const OVERLAY := preload("res://scenes/guide_overlay.tscn")

const ORDER := ["cat", "hadamard", "superposition", "loop", "qubits", "peek", "phase", "merge", "scaling", "shuffle", "trap", "twocats", "hidden", "tangle", "trio"]

const CARDS := {
	"cat": {
		"title": "The cat",
		"body": "This cat stands for a *qubit*, the **smallest piece of quantum information**. Right now it is in one clear place, so we know exactly where it is.",
	},
	"hadamard": {
		"title": "The Hadamard gate",
		"body": "Gates change a quantum state. The *Hadamard gate* takes a cat that is in one place and spreads it over **every possible place at once**. Watch the cat split.",
	},
	"superposition": {
		"title": "Superposition",
		"body": "These ghosts are not several cats. They are one cat that is in all these places at once, until somebody looks: a *superposition*. The **percentage** tells how likely it is to find the cat in that place.",
	},
	"loop": {
		"title": "Measuring",
		"body": "Hold the mouse button and draw a line, then cross it to close a loop. This looks inside the loop: a *measurement*. If the cat is there, you catch it. If not, the ghosts inside vanish and the others become more likely. **Looking always changes the cat.** The ring shows how much line you have left.",
	},
	"qubits": {
		"title": "Qubits",
		"body": "One *qubit* gives 2 possible places. Every extra qubit **doubles** that: 2 qubits give 4 ghosts, 3 qubits give 8. The cards on the left list every place as a code of 0s and 1s, one digit per qubit.",
	},
	"peek": {
		"title": "Peek",
		"body": "*Peek* measures **just one qubit**: half of the ghosts vanish at once, but the cat is not caught. It counts like a loop, so use it when drawing is hard.",
	},
	"phase": {
		"title": "Phase mark",
		"body": "Behind every percentage hides a sign, plus or minus, called the *phase*. The *phase mark* flips the sign of some ghosts: a **minus** appears above them. The odds do not change, but the sign matters for the next step. Press it again to undo.",
	},
	"merge": {
		"title": "Merge",
		"body": "*Merge* is the Hadamard gate again. Ghosts with the same sign add up, ghosts with opposite signs cancel out: this is *interference*. Without a mark the pair ends up on the **0 side**, with a mark on the **1 side**. Merge counts as 2 loops.",
	},
	"scaling": {
		"title": "Eight ghosts",
		"body": "Every qubit **doubles** the number of ghosts, so a search gets hard quickly. Peek and Merge cut the ghosts in half, so use them to keep the number small.",
	},
	"trap": {
		"title": "Cat trap",
		"body": "A tasty treat lies in one of the places. You cannot see where, but the *cat trap* can: it **boosts the odds** of the ghost on the treat and lowers the others. This is a *Grover step*, a real quantum search trick. From a fresh split, one step gives about 78 %, two steps about 95 %. A third step makes it **worse** again, so do not overdo it. Use it before you draw loops.",
	},
	"twocats": {
		"title": "Two cats",
		"body": "Each cat has its **own ghosts and its own odds**: they do not affect each other. One loop can look for both cats at once. Peek, Merge and the other power-ups act on the **selected cat**: the one with the arrow in the list. Switch with *Tab*.",
	},
	"hidden": {
		"title": "Hidden signs",
		"body": "The orange cat **hides its signs**. Its percentages look just like the black cat's, but it may carry minus signs you cannot see. *Merge* shows the difference: the hidden signs decide which side the ghosts end up on. Percentages never show the whole state, the *phase* is real too.",
	},
	"tangle": {
		"title": "Entanglement",
		"body": "The two cats are *entangled*: they share **one state**. The glowing lines join the ghosts that go together: if one cat is at a ghost, the other cat is at the ghost at the other end of the line. Looking at one cat tells you where the other is, so one loop can **settle both**. The first look is still a coin flip, though: you cannot choose the outcome.",
	},
	"trio": {
		"title": "Three cats, uneven odds",
		"body": "All three cats are entangled, so one look decides **all three**. They no longer split with the Hadamard gate: a *rotation gate* makes the ghosts **unequally likely**, so loop the likely ones first. Watch the lines when the cat shuffles: after a shuffle, ghosts that went together may no longer do.",
	},
	"shuffle": {
		"title": "The cat shuffles",
		"body": "Watch out for the exclamation marks! The cat flips one qubit (an *X gate*): ghosts **swap their odds** in pairs. Real quantum computers get errors like this all the time.",
	},
}


## Shows a card and waits until it is closed. target: Control, Node3D, Vector3 or null.
## force = true ignores the settings (used by the guide library).
func show_card(id: String, target = null, force := false) -> void:
	if not CARDS.has(id):
		return
	if not force:
		if Settings.guide_mode == Settings.GuideMode.OFF:
			return
		if Settings.guide_mode == Settings.GuideMode.FIRST_TIME and Settings.seen_guides.has(id):
			return
	var overlay := OVERLAY.instantiate()
	add_child(overlay)
	card_shown.emit(id)
	await overlay.run(CARDS[id], target)
	Settings.mark_guide_seen(id)
	overlay.queue_free()
