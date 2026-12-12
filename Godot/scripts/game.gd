extends Node
## Level list and progress. Registered as the autoload "Game".
## A level is one entry in LEVELS (the same scene, different settings).
## Scores and stars are saved through Settings, keyed by the level id.

const LEVEL_SCENE := "res://scenes/quantum_level.tscn"

## name, qubits (ghosts = 2^qubits),
## peek / merge: power-ups available (merge includes the phase mark), shuffle: the cat shuffles its ghosts,
## guides: guide cards shown at the start of the level, after the basic ones (see Guides.CARDS).
## trap: the Cat trap power-up (Grover step towards a hidden treat).
## cats: optional list for levels with several cats (each has its own `qubits` qubits):
## name, color, sprite (texture path), hidden_sign (its phase pattern is not shown).
## cats entries can also have: link (index of an earlier cat to be entangled with: both always end
## up in the same place) and p (uneven split: chance of a 1 per qubit, instead of the Hadamard).
## par: loops-and-power-ups for 3 stars (default: qubits x cats).
const LEVELS := [
	{"name": "Two Ghosts", "qubits": 1, "peek": false, "merge": false, "shuffle": false, "guides": []},
	{"name": "Four Ghosts", "qubits": 2, "peek": false, "merge": false, "shuffle": false, "guides": ["qubits"]},
	{"name": "Peek", "qubits": 2, "peek": true, "merge": false, "shuffle": false, "guides": ["peek"]},
	{"name": "Merge", "qubits": 2, "peek": true, "merge": true, "shuffle": false, "guides": ["phase", "merge"]},
	{"name": "Eight Ghosts", "qubits": 3, "peek": true, "merge": true, "shuffle": false, "guides": ["scaling"]},
	{"name": "Mischief", "qubits": 3, "peek": true, "merge": true, "shuffle": true, "guides": ["shuffle"]},
	{"name": "Cat Trap", "qubits": 3, "peek": true, "merge": true, "shuffle": false, "trap": true, "guides": ["trap"]},
	{"name": "Two Cats", "qubits": 2, "peek": true, "merge": true, "shuffle": false,
		"cats": [
			{"name": "Black cat", "color": "d9d9e6"},
			{"name": "Orange cat", "color": "ffa64d", "sprite": "res://assets/textures/CatSprite2.png", "hidden_sign": true},
		],
		"guides": ["twocats", "hidden"]},
	{"name": "Entangled", "qubits": 2, "peek": true, "merge": false, "shuffle": false, "par": 3,
		"cats": [
			{"name": "Black cat", "color": "d9d9e6"},
			{"name": "Orange cat", "color": "ffa64d", "sprite": "res://assets/textures/CatSprite2.png", "link": 0},
		],
		"guides": ["tangle"]},
	{"name": "Trio", "qubits": 2, "peek": true, "merge": false, "shuffle": true, "par": 4,
		"cats": [
			{"name": "Black cat", "color": "d9d9e6", "p": 0.3},
			{"name": "Orange cat", "color": "ffa64d", "sprite": "res://assets/textures/CatSprite2.png", "link": 0},
			{"name": "Gray cat", "color": "9aa8d0", "sprite": "res://assets/textures/CatSprite6.png", "link": 0},
		],
		"guides": ["trio"]},
]

## Index of the level being played, -1 when a level scene was started directly
## (then the scene's own settings are used).
var current := -1


func level() -> Dictionary:
	return LEVELS[current] if current >= 0 and current < LEVELS.size() else {}


## Key for saved scores.
func level_id(index := current) -> String:
	return "level_%d" % (index + 1) if index >= 0 else "dev"


func is_finished(index: int) -> bool:
	return Settings.records.has(level_id(index))


func is_unlocked(index: int) -> bool:
	return Settings.unlock_all or index == 0 or is_finished(index - 1)


func has_next() -> bool:
	return current >= 0 and current + 1 < LEVELS.size()


## First unlocked level that has not been finished yet, -1 if there is none.
func continue_index() -> int:
	for i in LEVELS.size():
		if is_unlocked(i) and not is_finished(i):
			return i
	return -1


func start(index: int) -> void:
	current = clampi(index, 0, LEVELS.size() - 1)
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(LEVEL_SCENE)
