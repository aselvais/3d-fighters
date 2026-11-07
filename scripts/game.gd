extends Node3D
## Match flow (rounds, timer, KO), camera, hit effects, HUD and input setup.

enum Phase { INTRO, FIGHT, ROUND_OVER, MATCH_OVER }

const BINDINGS := {
	"p1_left": [KEY_A], "p1_right": [KEY_D], "p1_up": [KEY_W], "p1_down": [KEY_S],
	"p1_lp": [KEY_U], "p1_rp": [KEY_I], "p1_lk": [KEY_J], "p1_rk": [KEY_K],
	"p2_left": [KEY_LEFT], "p2_right": [KEY_RIGHT], "p2_up": [KEY_UP], "p2_down": [KEY_DOWN],
	"p2_lp": [KEY_KP_4], "p2_rp": [KEY_KP_5], "p2_lk": [KEY_KP_1], "p2_rk": [KEY_KP_2],
}
const PAD := {
	"left": JOY_BUTTON_DPAD_LEFT, "right": JOY_BUTTON_DPAD_RIGHT, "up": JOY_BUTTON_DPAD_UP,
	"down": JOY_BUTTON_DPAD_DOWN, "lp": JOY_BUTTON_X, "rp": JOY_BUTTON_Y, "lk": JOY_BUTTON_A, "rk": JOY_BUTTON_B,
}

@export var round_time := 60
@export var rounds_to_win := 2
@export var start_distance := 3.2

@onready var p1: Fighter = $Fighter1
@onready var p2: Fighter = $Fighter2
@onready var cam: Camera3D = $Camera3D

var phase: Phase = Phase.INTRO
var round_num := 1
var wins := [0, 0]
var time_left := 0.0
var _shake := 0.0
var _round_token := 0

# Mouse orbit: hold left button and drag to rotate, right-click to reset.
const ORBIT_SENSITIVITY := 0.006
const PITCH_MIN := -0.3
const PITCH_MAX := 1.1
const PUNCH_SFX := ["res://assets/sfx/Fist Punch 1.mp3", "res://assets/sfx/Fist Punch 2.mp3"]
const KICK_SFX := [
	"res://assets/sfx/Bollywood Punch 01.mp3", "res://assets/sfx/Bollywood Punch 02.mp3",
	"res://assets/sfx/Bollywood Punch 03.mp3", "res://assets/sfx/Bollywood Punch 04.mp3",
	"res://assets/sfx/Bollywood Punch 05.mp3",
]
var _punch_sounds: Array[AudioStream] = []
var _kick_sounds: Array[AudioStream] = []
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_next := 0

var _orbit_yaw := 0.0
var _orbit_pitch := 0.0
var _dragging := false

var _bars: Array[Dictionary] = []
var _timer_label: Label
var _center_label: Label
var _sub_label: Label
var _help_label: Label
var _touch: TouchControls


func _enter_tree() -> void:
	_setup_input()


func _ready() -> void:
	GameState.apply_character(p1, GameState.p1_character)
	GameState.apply_character(p2, GameState.p2_character)
	p1.opponent = p2
	p2.opponent = p1
	for f: Fighter in [p1, p2]:
		f.knocked_out.connect(_on_knocked_out)
		f.got_hit.connect(_on_got_hit)
		f.combo_named.connect(_on_combo_named)
		f.throw_broken.connect(_on_throw_broken)
	p2.is_cpu = not GameState.two_players
	_setup_audio()
	_build_hud()
	_start_round()


func _setup_audio() -> void:
	GameState.play_music(GameState.GAME_MUSIC, -9.0)
	for path: String in PUNCH_SFX:
		_punch_sounds.append(load(path))
	for path: String in KICK_SFX:
		_kick_sounds.append(load(path))
	for i in 8:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_sfx_players.append(player)


func _play_hit_sfx(move: String, blocked: bool) -> void:
	var heavy := move.contains("kick") or move.contains("knee") or move == "sweep" or move == "throw_slam"
	var pool := _kick_sounds if heavy else _punch_sounds
	if pool.is_empty():
		return
	var player := _sfx_players[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx_players.size()
	player.stream = pool.pick_random()
	# Blocked hits sound lighter and quieter.
	player.pitch_scale = randf_range(0.92, 1.08) * (1.3 if blocked else 1.0)
	player.volume_db = -12.0 if blocked else -2.0
	player.play()


func _setup_input() -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.4)
		for key in BINDINGS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
		var pad := InputEventJoypadButton.new()
		pad.device = 0 if action.begins_with("p1") else 1
		pad.button_index = PAD[action.substr(3)]
		InputMap.action_add_event(action, pad)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_orbit_yaw = 0.0
			_orbit_pitch = 0.0
	elif event is InputEventMouseMotion and _dragging:
		_orbit_yaw -= event.relative.x * ORBIT_SENSITIVITY
		_orbit_pitch = clampf(_orbit_pitch + event.relative.y * ORBIT_SENSITIVITY, PITCH_MIN, PITCH_MAX)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F1:
				p2.is_cpu = not p2.is_cpu
			KEY_F2:
				p1.is_cpu = not p1.is_cpu
			KEY_ESCAPE:
				_go_to_menu()
				return
	var tapped: bool = event is InputEventScreenTouch and event.pressed
	if _touch != null and event is InputEventMouseButton and event.pressed:
		tapped = true
	if phase == Phase.MATCH_OVER and (event.is_action_pressed("ui_accept") or tapped):
		_rematch()


func _go_to_menu() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _rematch() -> void:
	wins = [0, 0]
	round_num = 1
	_start_round()


# ---------------------------------------------------------------- rounds

func _wait(seconds: float) -> void:
	# A child Timer (not a tree timer) so pending waits die quietly if we leave for the menu.
	var t := Timer.new()
	t.one_shot = true
	t.ignore_time_scale = true
	add_child(t)
	t.start(seconds)
	await t.timeout
	t.queue_free()


func _start_round() -> void:
	_round_token += 1
	var token := _round_token
	phase = Phase.INTRO
	Engine.time_scale = 1.0
	time_left = round_time
	p1.reset_for_round(-start_distance / 2.0, 1)
	p2.reset_for_round(start_distance / 2.0, -1)
	p1.controls_enabled = false
	p2.controls_enabled = false
	var final: bool = wins[0] == rounds_to_win - 1 and wins[1] == rounds_to_win - 1
	_show_center("FINAL ROUND" if final else "ROUND %d" % round_num, "")
	await _wait(1.3)
	if token != _round_token:
		return
	_show_center("FIGHT!", "")
	phase = Phase.FIGHT
	p1.controls_enabled = true
	p2.controls_enabled = true
	await _wait(0.7)
	if token == _round_token and phase == Phase.FIGHT:
		_show_center("", "")


func _on_knocked_out(f: Fighter) -> void:
	if phase != Phase.FIGHT:
		return
	_finish_round(p2 if f == p1 else p1, "K.O.")


func _finish_round(winner: Fighter, title: String) -> void:
	phase = Phase.ROUND_OVER
	_round_token += 1
	var token := _round_token
	p1.controls_enabled = false
	p2.controls_enabled = false
	_show_center(title, "")
	if title == "K.O.":
		Engine.time_scale = 0.35
	await _wait(1.4)
	if token != _round_token:
		return
	Engine.time_scale = 1.0
	var idx := -1
	if winner != null:
		idx = 0 if winner == p1 else 1
		wins[idx] += 1
		if not winner.is_down():
			winner.win()
		var perfect := winner.health == winner.max_health
		_show_center("%s WINS" % winner.fighter_name.to_upper(), "PERFECT" if perfect else "")
	else:
		_show_center("DRAW", "")
	await _wait(2.2)
	if token != _round_token:
		return
	if idx >= 0 and wins[idx] >= rounds_to_win:
		phase = Phase.MATCH_OVER
		var hint := "Tap anywhere: rematch" if _touch != null else "Enter: rematch  ·  Esc: menu"
		_show_center("%s WINS THE MATCH" % winner.fighter_name.to_upper(), hint)
	else:
		round_num += 1
		_start_round()


func _process(delta: float) -> void:
	if phase == Phase.FIGHT:
		time_left -= delta
		if time_left <= 0.0:
			time_left = 0.0
			var winner: Fighter = null
			if p1.health != p2.health:
				winner = p1 if p1.health > p2.health else p2
			_finish_round(winner, "TIME UP")
	_update_camera(delta)
	_update_hud(delta)


func _physics_process(_delta: float) -> void:
	# Keep the fighters from overlapping.
	var dx := p2.position.x - p1.position.x
	var min_d := 0.6
	if absf(dx) < min_d and absf(p1.position.y - p2.position.y) < 1.0:
		var s := signf(dx)
		if s == 0.0:
			s = float(p1.facing)
		var push := (min_d - absf(dx)) / 2.0
		p1.position.x -= s * push
		p2.position.x += s * push


# ---------------------------------------------------------------- camera & effects

func _update_camera(delta: float) -> void:
	var a := p1.global_position
	var b := p2.global_position
	var mid_x := (a.x + b.x) * 0.5
	var dist := absf(a.x - b.x)
	var focus := Vector3(mid_x, 1.05, 0.0)
	# Default side-view offset from the focus point, then orbited by the mouse.
	var offset := Vector3(0.0, 0.55 + maxf(a.y, b.y) * 0.3, clampf(3.0 + dist * 0.8, 4.4, 8.0))
	offset = offset.rotated(Vector3.RIGHT, -_orbit_pitch).rotated(Vector3.UP, _orbit_yaw)
	var target := focus + offset
	target.y = maxf(target.y, 0.3)
	var follow := 18.0 if _dragging else 6.0
	cam.global_position = cam.global_position.lerp(target, 1.0 - exp(-follow * delta))
	cam.look_at(focus)
	_shake = maxf(0.0, _shake - delta * 3.0)
	cam.h_offset = randf_range(-1.0, 1.0) * _shake * 0.12
	cam.v_offset = randf_range(-1.0, 1.0) * _shake * 0.12


func _on_got_hit(f: Fighter, at: Vector3, blocked: bool, combo: int, move: String) -> void:
	_spawn_spark(at, blocked)
	_play_hit_sfx(move, blocked)
	_shake = maxf(_shake, 0.25 if blocked else 0.6)
	if combo >= 2:
		var bar := _bars[1 if f == p1 else 0]
		bar["combo"].text = "%d HITS" % combo
		bar["combo_t"] = 1.2


func _on_combo_named(f: Fighter, combo_name: String) -> void:
	var bar := _bars[0 if f == p1 else 1]
	bar["special"].text = combo_name
	bar["special_t"] = 1.6


func _on_throw_broken(f: Fighter) -> void:
	var bar := _bars[0 if f == p1 else 1]
	bar["special"].text = "THROW ESCAPE!"
	bar["special_t"] = 1.2
	_spawn_spark(f.global_position + Vector3(0, 1.2, 0.35), true)


func _spawn_spark(at: Vector3, blocked: bool) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.24
	m.mesh = s
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.6, 0.85, 1.0) if blocked else Color(1.0, 0.8, 0.3)
	m.material_override = mat
	add_child(m)
	m.global_position = at
	var tw := create_tween().set_parallel(true)
	tw.tween_property(m, "scale", Vector3.ONE * (2.2 if blocked else 3.4), 0.18)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.18)
	tw.chain().tween_callback(m.queue_free)


# ---------------------------------------------------------------- HUD

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var hud := Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	for f: Fighter in [p1, p2]:
		var bar := {
			"frame": _rect(hud, Color(0, 0, 0, 0.65)),
			"trail": _rect(hud, Color(0.9, 0.15, 0.1)),
			"fill": _rect(hud, Color(1.0, 0.82, 0.2)),
			"name": _label(hud, f.fighter_name.to_upper(), 26),
			"combo": _label(hud, "", 34),
			"special": _label(hud, "", 26),
			"pips": [],
			"trail_ratio": 1.0,
			"combo_t": 0.0,
			"special_t": 0.0,
		}
		for i in rounds_to_win:
			bar["pips"].append(_rect(hud, Color(0.2, 0.2, 0.2)))
		_bars.append(bar)
	_timer_label = _label(hud, "60", 48)
	_center_label = _label(hud, "", 84)
	_sub_label = _label(hud, "", 30)
	_help_label = _label(hud, "", 16)
	if GameState.touch_controls_enabled():
		_touch = TouchControls.new()
		_touch.menu_pressed.connect(_go_to_menu)
		layer.add_child(_touch)
		_help_label.visible = false


func _update_hud(delta: float) -> void:
	var size := get_viewport().get_visible_rect().size
	var w := size.x * 0.38
	var h := 26.0
	var top := 40.0
	var margin := 30.0
	var fighters: Array[Fighter] = [p1, p2]
	for i in 2:
		var f := fighters[i]
		var bar := _bars[i]
		var ratio := clampf(float(f.health) / float(f.max_health), 0.0, 1.0)
		var trail: float = bar["trail_ratio"]
		trail = ratio if ratio > trail else move_toward(trail, ratio, delta * 0.4)
		bar["trail_ratio"] = trail
		var x0 := margin if i == 0 else size.x - margin - w
		_place(bar["frame"], Vector2(x0 - 3, top - 3), Vector2(w + 6, h + 6))
		if i == 0:
			_place(bar["trail"], Vector2(x0 + w * (1.0 - trail), top), Vector2(w * trail, h))
			_place(bar["fill"], Vector2(x0 + w * (1.0 - ratio), top), Vector2(w * ratio, h))
		else:
			_place(bar["trail"], Vector2(x0, top), Vector2(w * trail, h))
			_place(bar["fill"], Vector2(x0, top), Vector2(w * ratio, h))
		var name_label: Label = bar["name"]
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		var tag := " (CPU)" if f.is_cpu else ""
		name_label.text = f.fighter_name.to_upper() + tag
		_place(name_label, Vector2(x0, top + h + 4), Vector2(w, 34))
		var pips: Array = bar["pips"]
		for j in pips.size():
			var pip: ColorRect = pips[j]
			pip.color = Color(1.0, 0.82, 0.2) if wins[i] > j else Color(0.15, 0.15, 0.15, 0.8)
			var px := x0 + w - 18.0 - j * 22.0 if i == 0 else x0 + 4.0 + j * 22.0
			_place(pip, Vector2(px, top + h + 12), Vector2(14, 14))
		var combo_label: Label = bar["combo"]
		bar["combo_t"] = maxf(0.0, float(bar["combo_t"]) - delta)
		combo_label.modulate.a = clampf(float(bar["combo_t"]) * 2.0, 0.0, 1.0)
		combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		_place(combo_label, Vector2(x0, size.y * 0.3), Vector2(w, 50))
		var special_label: Label = bar["special"]
		bar["special_t"] = maxf(0.0, float(bar["special_t"]) - delta)
		special_label.modulate = Color(1.0, 0.85, 0.3, clampf(float(bar["special_t"]) * 2.0, 0.0, 1.0))
		special_label.horizontal_alignment = combo_label.horizontal_alignment
		_place(special_label, Vector2(x0, size.y * 0.3 + 48), Vector2(w, 40))

	_timer_label.text = str(ceili(time_left))
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_timer_label, Vector2(size.x / 2.0 - 60, top - 16), Vector2(120, 60))
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_center_label, Vector2(0, size.y * 0.36), Vector2(size.x, 110))
	_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_sub_label, Vector2(0, size.y * 0.36 + 110), Vector2(size.x, 50))
	_help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_help_label.text = "P1: WASD move · U I punch · J K kick · U+J / I+K throw (break: U / I) · hold back to block    |    P2: %s\nF1/F2 toggle CPU    |    drag mouse: rotate camera · right-click: reset view    |    Esc: menu" \
		% ("CPU" if p2.is_cpu else "arrows + numpad 4 5 1 2")
	_place(_help_label, Vector2(0, size.y - 52), Vector2(size.x, 48))


func _show_center(text: String, sub: String) -> void:
	_center_label.text = text
	_sub_label.text = sub


func _place(c: Control, pos: Vector2, s: Vector2) -> void:
	c.position = pos
	c.size = s


func _rect(parent: Control, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _label(parent: Control, text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", maxi(4, font_size / 6))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
