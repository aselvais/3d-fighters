extends Node
## Global state shared by the menu and the fight, plus the music player (autoload "GameState").

const MENU_MUSIC := "res://assets/music/menu.wav"
const GAME_MUSIC := "res://assets/music/game.mp3"

## Set by the menu: false = player vs CPU, true = two humans.
var two_players := false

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
