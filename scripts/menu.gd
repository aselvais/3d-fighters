extends Node3D
## Title screen: choose 1 player (vs CPU) or 2 players. The menu sits on the
## left; both fighters stand on the right in a chest-up close-up, idly looking
## around as if waiting for the fight to start.

const GOLD := Color(1.0, 0.82, 0.3)

const PORTRAITS := [
	{"scene": preload("res://assets/models/skull_warrior.glb"), "pos": Vector3(-0.02, 0, 0), "yaw": 14.0, "head": 1.36},
	{"scene": preload("res://assets/models/armored_brute.glb"), "pos": Vector3(0.46, 0, -0.25), "yaw": -14.0, "head": 1.4},
]
## Camera framing: looks straight ahead at this point, from this far away.
const LOOK_AT := Vector3(0.02, 1.4, 0.0)
const CAM_DISTANCE := 1.25

@onready var cam: Camera3D = $Camera3D

var _idlers: Array[HeadIdle] = []
var _time := 0.0


func _ready() -> void:
	Engine.time_scale = 1.0
	GameState.play_music(GameState.MENU_MUSIC, -6.0)
	cam.fov = 35.0
	_build_portraits()
	_build_ui()


func _process(delta: float) -> void:
	# A barely noticeable drift keeps the shot alive.
	_time += delta
	cam.position = LOOK_AT + Vector3(sin(_time * 0.21) * 0.03, sin(_time * 0.17) * 0.015, CAM_DISTANCE)
	cam.look_at(LOOK_AT + Vector3(sin(_time * 0.21) * 0.015, 0, 0))
	for idler in _idlers:
		idler.update(delta)


func _start(two_players: bool) -> void:
	GameState.two_players = two_players
	get_tree().change_scene_to_file("res://scenes/select.tscn")


# ---------------------------------------------------------------- portraits

func _build_portraits() -> void:
	for i in PORTRAITS.size():
		var p: Dictionary = PORTRAITS[i]
		var model := (p["scene"] as PackedScene).instantiate() as Node3D
		add_child(model)
		var skels := model.find_children("*", "Skeleton3D", true, false)
		if skels.is_empty():
			continue
		var idler := HeadIdle.new(skels[0], model, i)
		# Scale so the head bone sits at the given height, then place and turn slightly inward.
		var s: float = p["head"] / maxf(idler.head_height(), 0.01)
		model.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(p["yaw"])).scaled(Vector3.ONE * s), p["pos"])
		_idlers.append(idler)

	# Soft front light so the faces read well against the dusk sky.
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.88, 0.78)
	key.light_energy = 0.6
	key.rotation_degrees = Vector3(-15, 25, 0)
	add_child(key)


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	# Dark fade on the left behind the menu, clear over the fighters.
	var grad := Gradient.new()
	grad.set_color(0, Color(0.05, 0.02, 0.05, 0.75))
	grad.set_color(1, Color(0.05, 0.02, 0.05, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0.45, 0)
	tex.fill_to = Vector2(1, 0)
	var shade := TextureRect.new()
	shade.texture = tex
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.anchor_bottom = 1.0
	shade.anchor_right = 0.5
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)

	var box := VBoxContainer.new()
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = 48
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 8)
	root.add_child(box)

	var title := _label("DUSK\nFIGHTERS", 54, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(title)
	var sub := _label("A 3D fighting game", 16, Color(1, 1, 1, 0.85))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(sub)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 18)
	box.add_child(spacer)

	var one := _button(box, "1 PLAYER  ·  VS CPU")
	one.pressed.connect(_start.bind(false))
	var two := _button(box, "2 PLAYERS")
	two.pressed.connect(_start.bind(true))
	var touch := _button(box, "")
	touch.text = _touch_text()
	touch.pressed.connect(func() -> void:
		GameState.cycle_touch_mode()
		touch.text = _touch_text())
	var quit := _button(box, "QUIT")
	quit.pressed.connect(get_tree().quit)
	one.grab_focus()

	var footer_text := "Arrow keys or mouse to choose  ·  Enter to select"
	if DisplayServer.is_touchscreen_available():
		footer_text = "Tap to choose"
	var footer := _label(footer_text, 14, Color(1, 1, 1, 0.7))
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_left = 48
	footer.offset_top = -40
	footer.offset_bottom = -16
	root.add_child(footer)


func _touch_text() -> String:
	var mode: String = GameState.TouchMode.keys()[GameState.touch_mode]
	return "TOUCH: %s" % mode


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


func _button(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(230, 36)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_color", GOLD)
	b.add_theme_color_override("font_focus_color", GOLD)
	b.add_theme_stylebox_override("normal", _box(Color(0.12, 0.05, 0.05, 0.8), Color(0.4, 0.3, 0.2)))
	b.add_theme_stylebox_override("hover", _box(Color(0.3, 0.08, 0.06, 0.9), GOLD))
	b.add_theme_stylebox_override("focus", _box(Color(0.3, 0.08, 0.06, 0.9), GOLD))
	b.add_theme_stylebox_override("pressed", _box(Color(0.5, 0.12, 0.08, 0.95), GOLD))
	# Hovering with the mouse moves keyboard focus too, so only one button lights up.
	b.mouse_entered.connect(b.grab_focus)
	parent.add_child(b)
	return b


func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(4)
	s.content_margin_left = 12
	return s
