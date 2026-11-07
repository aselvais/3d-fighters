extends Node
## Global state shared by the menu and the fight, plus the music player (autoload "GameState").

const MENU_MUSIC := "res://assets/music/menu.wav"
const GAME_MUSIC := "res://assets/music/game.mp3"

## Set by the menu: false = player vs CPU, true = two humans.
var two_players := false

## Playable characters. "hip" is the model's hip height in its own units
## (used to scale it to fighter size); the rest are Fighter stats.
const CHARACTERS := [
	{"name": "Sora", "style": "Balanced", "model": "res://assets/models/asian_fighter.glb",
		"hip": 0.48, "walk": 2.4, "back": 1.8, "power": 1.0, "scale": 1.0},
	{"name": "Lena", "style": "Quick", "model": "res://assets/models/fighter_outfit.glb",
		"hip": 0.556, "walk": 2.7, "back": 2.0, "power": 0.92, "scale": 1.0},
	{"name": "Grimhorn", "style": "Heavy hitter", "model": "res://assets/models/skull_warrior.glb",
		"hip": 0.46, "walk": 2.2, "back": 1.7, "power": 1.12, "scale": 1.05},
	{"name": "Ironbull", "style": "Tank", "model": "res://assets/models/armored_brute.glb",
		"hip": 0.48, "walk": 2.0, "back": 1.5, "power": 1.2, "scale": 1.1},
	# For these, "hip" is chosen to give a believable overall height
	# (short-legged characters would be giants if scaled by their hips).
	{"name": "Gizmo", "style": "Trickster", "model": "res://assets/models/steam_mouse.glb",
		"hip": 0.625, "walk": 2.8, "back": 2.1, "power": 0.9, "scale": 1.0},
	{"name": "Mire", "style": "Brute", "model": "res://assets/models/ghoul.glb",
		"hip": 0.45, "walk": 2.0, "back": 1.5, "power": 1.18, "scale": 1.08},
	{"name": "Bramble", "style": "Wildcard", "model": "res://assets/models/bramble.glb",
		"hip": 0.56, "walk": 2.3, "back": 1.8, "power": 1.05, "scale": 1.0},
	{"name": "Yuki", "style": "Speedster", "model": "res://assets/models/schoolgirl.glb",
		"hip": 0.53, "walk": 2.8, "back": 2.1, "power": 0.9, "scale": 1.0},
	{"name": "Vera", "style": "Technical", "model": "res://assets/models/officer.glb",
		"hip": 0.5, "walk": 2.4, "back": 1.9, "power": 1.05, "scale": 1.0},
	{"name": "Snark", "style": "Agile", "model": "res://assets/models/imp_demon.glb",
		"hip": 0.61, "walk": 2.7, "back": 2.1, "power": 0.95, "scale": 1.0},
]
## Set by the character select screen: indexes into CHARACTERS.
var p1_character := 0
var p2_character := 1


## Sets up a fighter as one of the CHARACTERS.
func apply_character(f: Fighter, index: int) -> void:
	var c: Dictionary = CHARACTERS[index]
	f.fighter_name = c["name"]
	f.walk_speed = c["walk"]
	f.back_speed = c["back"]
	f.power = c["power"]
	f.body_scale = c["scale"]
	f.model_hip_height = c["hip"]
	f.model_scene = load(c["model"])

## On-screen controls for player 1. AUTO shows them on touchscreen devices.
enum TouchMode { AUTO, ON, OFF }
const SETTINGS_PATH := "user://settings.cfg"
var touch_mode := TouchMode.AUTO

var _music: AudioStreamPlayer
var _music_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = AudioStreamPlayer.new()
	add_child(_music)
	# Loop the track whatever its import settings say.
	_music.finished.connect(_music.play)
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		touch_mode = clampi(cfg.get_value("controls", "touch_mode", TouchMode.AUTO), 0, 2) as TouchMode


func touch_controls_enabled() -> bool:
	match touch_mode:
		TouchMode.ON:
			return true
		TouchMode.OFF:
			return false
	return DisplayServer.is_touchscreen_available()


func cycle_touch_mode() -> void:
	touch_mode = ((touch_mode + 1) % 3) as TouchMode
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("controls", "touch_mode", touch_mode)
	cfg.save(SETTINGS_PATH)


func play_music(path: String, volume_db := -6.0) -> void:
	if path == _music_path and _music.playing:
		return
	_music_path = path
	_music.stream = load(path)
	_music.volume_db = volume_db
	_music.play()
