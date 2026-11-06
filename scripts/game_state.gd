extends Node
## Global state shared by the menu and the fight, plus the music player (autoload "GameState").

const MENU_MUSIC := "res://assets/music/menu.wav"
const GAME_MUSIC := "res://assets/music/game.mp3"

## Set by the menu: false = player vs CPU, true = two humans.
var two_players := false

var _music: AudioStreamPlayer
var _music_path := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = AudioStreamPlayer.new()
	add_child(_music)
	# Loop the track whatever its import settings say.
	_music.finished.connect(_music.play)


func play_music(path: String, volume_db := -6.0) -> void:
	if path == _music_path and _music.playing:
		return
	_music_path = path
	_music.stream = load(path)
	_music.volume_db = volume_db
	_music.play()
