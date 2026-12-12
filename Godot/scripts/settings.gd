extends Node
## Global settings + background music + gameplay tuning. Registered as the autoload "Settings":
## it exists from the start of the game and survives scene changes, so the music
## keeps playing between the menu and the levels. Settings are saved to user://.

const SAVE_PATH := "user://settings.cfg"
const MUSIC := preload("res://assets/audio/music.mp3")
const MUSIC_BUS := &"Music"
const MUSIC_BASE_DB := -6.0          # loudness of the track at 100 %

## Music volume, 0..100 (0 = muted).
var music_volume := 80.0:
	set(value):
		music_volume = clampf(value, 0.0, 100.0)
		_apply()

## Gameplay tuning (shown under "Gameplay" in the settings panel).
signal gameplay_changed
const GAMEPLAY_DEFAULTS := {
	"ink_length": 10.0,      # longest line the player can draw (m)
	"flee_radius": 2.0,      # cats run from the cursor when it is this close (m)
	"flee_speed": 5.0,       # top running speed, reached when the cursor is right on them (m/s)
}
var gameplay := GAMEPLAY_DEFAULTS.duplicate()

## Best score and best stars per level id (see Game.level_id).
var records := {}
var stars := {}
## Every level can be chosen, whatever has been finished.
var unlock_all := false
## Guide cards: 0 = always, 1 = first time only, 2 = off.
enum GuideMode { ALWAYS, FIRST_TIME, OFF }
var guide_mode := GuideMode.FIRST_TIME
var seen_guides: Array[String] = []

var _player: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keep playing while the game is paused
	_load()
	_player = AudioStreamPlayer.new()
	_player.stream = MUSIC
	_player.bus = MUSIC_BUS
	_player.volume_db = MUSIC_BASE_DB
	add_child(_player)
	_player.play()
	_apply()


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_volume", music_volume)
	for key in gameplay:
		cfg.set_value("gameplay", key, gameplay[key])
	for key in records:
		cfg.set_value("records", key, records[key])
	for key in stars:
		cfg.set_value("stars", key, stars[key])
	cfg.set_value("game", "unlock_all", unlock_all)
	cfg.set_value("game", "guide_mode", guide_mode)
	cfg.set_value("game", "seen_guides", seen_guides)
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		music_volume = cfg.get_value("audio", "music_volume", music_volume)
		for key in gameplay:
			gameplay[key] = float(cfg.get_value("gameplay", key, gameplay[key]))
		if cfg.has_section("records"):
			for key in cfg.get_section_keys("records"):
				records[key] = int(cfg.get_value("records", key, 0))
		if cfg.has_section("stars"):
			for key in cfg.get_section_keys("stars"):
				stars[key] = int(cfg.get_value("stars", key, 0))
		unlock_all = bool(cfg.get_value("game", "unlock_all", false))
		guide_mode = clampi(int(cfg.get_value("game", "guide_mode", GuideMode.FIRST_TIME)), 0, 2)
		for id in cfg.get_value("game", "seen_guides", []):
			seen_guides.append(str(id))


func get_gameplay(key: String) -> float:
	return gameplay[key]


func set_gameplay(key: String, value: float) -> void:
	gameplay[key] = value
	gameplay_changed.emit()


## Saves the score and stars if they beat the best ones; the level counts as finished.
## Returns {best, new_best}.
func record_score(key: String, score: int, star_count := 0) -> Dictionary:
	var first := not records.has(key)
	var best: int = records.get(key, 0)
	var new_best := score > best
	records[key] = maxi(best, score)
	var more_stars := star_count > int(stars.get(key, 0))
	if more_stars:
		stars[key] = star_count
	if first or new_best or more_stars:
		save()
	return {"best": maxi(best, score), "new_best": new_best}


func mark_guide_seen(id: String) -> void:
	if not seen_guides.has(id):
		seen_guides.append(id)
		save()


func reset_guides() -> void:
	seen_guides.clear()
	save()


## Forgets all scores and stars (levels become locked again unless unlock_all is on).
func reset_scores() -> void:
	records.clear()
	stars.clear()
	save()


func reset_gameplay() -> void:
	gameplay = GAMEPLAY_DEFAULTS.duplicate()
	gameplay_changed.emit()


func _apply() -> void:
	var bus := AudioServer.get_bus_index(MUSIC_BUS)
	if bus == -1:
		return
	# The slider is linear (0..100), the bus works in decibels.
	AudioServer.set_bus_volume_db(bus, linear_to_db(music_volume / 100.0))
	AudioServer.set_bus_mute(bus, music_volume <= 0.0)
