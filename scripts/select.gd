extends Node3D
## Character select: all fighters stand in a long row and the camera glides
## to the highlighted one. Player 1 picks, then player 2 (or, against the CPU,
## a random other fighter), then the fight starts.
## Keys: left/right + Enter, Esc to go back. Mouse/touch: tap a fighter to
## bring it to the middle, tap it again (or the arrows) to choose.

const GOLD := Color(1.0, 0.82, 0.3)
const SPACING := 1.05
## Same scale as in the fight: hips at this height (times the character's size).
const HIP_HEIGHT := 0.92
const LOOK_AT := Vector3(0, 0.95, 0)
const CAM_DISTANCE := 5.6

@onready var cam: Camera3D = $Camera3D

var _models: Array[Node3D] = []
var _idlers: Array[HeadIdle] = []
var _cursor := 0
var _picking := 1  # which player is choosing; 0 once both are chosen
var _picks := [-1, -1]
var _time := 0.0
var _cam_x := 0.0

var _spot: SpotLight3D
var _ring: MeshInstance3D
var _title: Label
var _names: Array[Label] = []
var _counter: Label


func _ready() -> void:
	Engine.time_scale = 1.0
	GameState.play_music(GameState.MENU_MUSIC, -6.0)
	cam.fov = 34.0
	_build_fighters()
	_build_ui()
	_cursor = GameState.p1_character
	_cam_x = _models[_cursor].position.x
	_refresh()


func _process(delta: float) -> void:
	_time += delta
	_cam_x = lerpf(_cam_x, _models[_cursor].position.x, 1.0 - exp(-5.0 * delta))
	var look := LOOK_AT + Vector3(_cam_x, 0, 0)
	cam.position = look + Vector3(sin(_time * 0.2) * 0.05, 0.05, CAM_DISTANCE)
	cam.look_at(look)
	for idler in _idlers:
		idler.update(delta)
	# The highlighted fighter steps forward and faces the camera.
	for i in _models.size():
		var m := _models[i]
		var chosen := i == _cursor or i in _picks
		var z := 0.35 if i == _cursor else (0.15 if chosen else 0.0)
		var yaw := 0.0 if i == _cursor else _rest_yaw(i)
		m.position.z = lerpf(m.position.z, z, 1.0 - exp(-8.0 * delta))
		m.rotation.y = lerp_angle(m.rotation.y, deg_to_rad(yaw), 1.0 - exp(-6.0 * delta))
	var target := _models[_cursor].position
	_ring.position = _ring.position.lerp(Vector3(target.x, 0.02, target.z), 1.0 - exp(-12.0 * delta))
	_spot.position = Vector3(_ring.position.x, 3.2, _ring.position.z + 1.2)
	_spot.look_at(_ring.position + Vector3(0, 1.0, 0))
	_place_labels()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := _fighter_at(event.position)
		if i >= 0 and _picking > 0:
			if i == _cursor:
				_confirm()
			else:
				_cursor = i
				_refresh()
	elif event.is_action_pressed("ui_cancel"):
		_back()
	elif _picking == 0:
		return
	elif event.is_action_pressed("ui_left"):
		_step(-1)
	elif event.is_action_pressed("ui_right"):
		_step(1)
	elif event.is_action_pressed("ui_accept"):
		_confirm()


func _step(dir: int) -> void:
	if _picking == 0:
		return
	_cursor = posmod(_cursor + dir, _models.size())
	_refresh()


func _confirm() -> void:
	if _picking == 0:
		return
	_picks[_picking - 1] = _cursor
	if _picking == 1 and GameState.two_players:
		_picking = 2
		_cursor = GameState.p2_character if GameState.p2_character != _picks[0] else posmod(_picks[0] + 1, _models.size())
		_refresh()
		return
	_picking = 0
	if not GameState.two_players:
		await _cpu_pick()
	_refresh()
	GameState.p1_character = _picks[0]
	GameState.p2_character = _picks[1]
	await get_tree().create_timer(1.3).timeout
	get_tree().change_scene_to_file("res://scenes/main.tscn")


## The CPU's fighter is random (never the same as the player's), revealed
## with a short roulette.
func _cpu_pick() -> void:
	var others: Array[int] = []
	for i in _models.size():
		if i != _picks[0]:
			others.append(i)
	var choice: int = others.pick_random()
	_title.text = "CPU IS CHOOSING..."
	# One lap along the row, slowing down as it lands.
	var steps := others.size() + others.find(choice)
	for s in steps:
		_cursor = others[s % others.size()]
		_refresh_labels()
		var t := float(s) / steps
		await get_tree().create_timer(0.04 + 0.22 * t * t).timeout
	_cursor = choice
	_picks[1] = choice


func _back() -> void:
	if _picking == 2:
		# Undo player 1's pick.
		_picking = 1
		_cursor = _picks[0]
		_picks[0] = -1
		_refresh()
	elif _picking == 1:
		get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _rest_yaw(i: int) -> float:
	# Turned a little toward the highlighted fighter in the middle.
	return clampf(-(i - _cursor) * 12.0, -30.0, 30.0)



# ---------------------------------------------------------------- fighters

func _build_fighters() -> void:
	var n := GameState.CHARACTERS.size()
	for i in n:
		var c: Dictionary = GameState.CHARACTERS[i]
		var model := (load(c["model"]) as PackedScene).instantiate() as Node3D
		var s: float = HIP_HEIGHT / c["hip"] * c["scale"]
		model.scale = Vector3.ONE * s
		model.position = Vector3((i - (n - 1) / 2.0) * SPACING, 0, 0)
		model.rotation.y = deg_to_rad(_rest_yaw(i))
		add_child(model)
		_models.append(model)
		var skels := model.find_children("*", "Skeleton3D", true, false)
		if not skels.is_empty():
			_idlers.append(HeadIdle.new(skels[0], model, i))

	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.88, 0.78)
	key.light_energy = 0.5
	key.rotation_degrees = Vector3(-15, 20, 0)
	add_child(key)

	_spot = SpotLight3D.new()
	_spot.light_color = Color(1.0, 0.85, 0.55)
	_spot.light_energy = 6.0
	_spot.spot_range = 6.0
	_spot.spot_angle = 18.0
	add_child(_spot)

	# Glowing ring on the floor under the highlighted fighter.
	var torus := TorusMesh.new()
	torus.inner_radius = 0.34
	torus.outer_radius = 0.4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = GOLD
	mat.emission_enabled = true
	mat.emission = GOLD
	mat.emission_energy_multiplier = 2.0
	torus.material = mat
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.scale = Vector3(1, 0.05, 1)
	add_child(_ring)


## Which fighter is under a screen position (by column), or -1.
func _fighter_at(screen_pos: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i in _models.size():
		var x := cam.unproject_position(_models[i].global_position).x
		var d := absf(screen_pos.x - x)
		var half := absf(cam.unproject_position(Vector3(SPACING / 2.0, 0, 0)).x - cam.unproject_position(Vector3.ZERO).x)
		if d < half and d < best_d:
			best = i
			best_d = d
	# Ignore clicks on the header and footer bands.
	var h := get_viewport().get_visible_rect().size.y
	if screen_pos.y < h * 0.12 or screen_pos.y > h * 0.95:
		return -1
	return best


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	_title = _label("", 40, GOLD)
	_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 18
	_title.offset_bottom = 70
	root.add_child(_title)

	for i in GameState.CHARACTERS.size():
		var c: Dictionary = GameState.CHARACTERS[i]
		var name_label := _label("", 24, Color.WHITE)
		name_label.size = Vector2(260, 64)
		root.add_child(name_label)
		_names.append(name_label)

	# Arrows for mouse and touch, and a "3 / 11" counter.
	for dir in [-1, 1]:
		var arrow := Button.new()
		arrow.text = "◀" if dir < 0 else "▶"
		arrow.flat = true
		arrow.focus_mode = Control.FOCUS_NONE
		arrow.add_theme_font_size_override("font_size", 44)
		arrow.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
		arrow.add_theme_color_override("font_hover_color", GOLD)
		arrow.add_theme_constant_override("outline_size", 6)
		arrow.add_theme_color_override("font_outline_color", Color.BLACK)
		arrow.anchor_top = 0.5
		arrow.anchor_bottom = 0.5
		arrow.anchor_left = 0.0 if dir < 0 else 1.0
		arrow.anchor_right = arrow.anchor_left
		arrow.offset_left = 8 if dir < 0 else -72
		arrow.offset_right = arrow.offset_left + 64
		arrow.offset_top = -40
		arrow.offset_bottom = 40
		arrow.pressed.connect(_step.bind(dir))
		root.add_child(arrow)
	_counter = _label("", 18, Color(1, 1, 1, 0.7))
	_counter.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_counter.offset_top = 66
	_counter.offset_bottom = 92
	root.add_child(_counter)

	var back := Button.new()
	back.text = "‹ BACK"
	back.flat = true
	back.add_theme_font_size_override("font_size", 18)
	back.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	back.add_theme_color_override("font_hover_color", GOLD)
	back.position = Vector2(16, 14)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(_back)
	root.add_child(back)

	var hint := "Tap a fighter to bring it forward, tap again to choose" if DisplayServer.is_touchscreen_available() \
		else "Left / right to browse  ·  Enter to select  ·  Click a fighter, click again to select  ·  Esc: back"
	var footer := _label(hint, 16, Color(1, 1, 1, 0.7))
	footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -36
	footer.offset_bottom = -10
	root.add_child(footer)


func _refresh() -> void:
	if _picking == 1:
		_title.text = "PLAYER 1  ·  CHOOSE YOUR FIGHTER"
	elif _picking == 2:
		_title.text = "PLAYER 2  ·  CHOOSE YOUR FIGHTER"
	else:
		var a: String = GameState.CHARACTERS[_picks[0]]["name"]
		var b: String = GameState.CHARACTERS[_picks[1]]["name"]
		_title.text = "%s  VS  %s" % [a.to_upper(), b.to_upper()]
	_refresh_labels()


func _refresh_labels() -> void:
	_counter.text = "%d / %d" % [_cursor + 1, _names.size()]
	var p2_tag := "P2" if GameState.two_players else "CPU"
	for i in _names.size():
		var lit := i == _cursor or i in _picks
		_names[i].add_theme_color_override("font_color", GOLD if lit else Color(1, 1, 1, 0.75))
		# Who picked this fighter, next to the name: "P1 · SORA".
		var c: Dictionary = GameState.CHARACTERS[i]
		var tags: Array[String] = []
		if _picks[0] == i:
			tags.append("P1")
		if _picks[1] == i:
			tags.append(p2_tag)
		tags.append(c["name"].to_upper())
		_names[i].text = "%s\n%s" % ["  ·  ".join(tags), c["style"]]


func _place_labels() -> void:
	for i in _models.size():
		var foot := cam.unproject_position(_models[i].global_position)
		_names[i].position = Vector2(foot.x - 130, foot.y + 8)


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", maxi(4, size / 6))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
