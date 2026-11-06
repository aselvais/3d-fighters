extends Node3D
## Title screen: choose 1 player (vs CPU) or 2 players. The fighters idle in the arena behind it.

const GOLD := Color(1.0, 0.82, 0.3)

@onready var cam: Camera3D = $Camera3D
@onready var f1: Fighter = $Fighter1
@onready var f2: Fighter = $Fighter2

var _angle := 0.0


func _ready() -> void:
	f1.opponent = f2
	f2.opponent = f1
	Engine.time_scale = 1.0
	GameState.play_music(GameState.MENU_MUSIC, -6.0)
	_build_ui()


func _process(delta: float) -> void:
	# Slow sweep across the front of the arena.
	_angle += delta * 0.2
	var yaw := sin(_angle) * 0.7
	cam.global_position = Vector3(sin(yaw) * 5.2, 1.6, cos(yaw) * 5.2)
	cam.look_at(Vector3(0, 1.2, 0))


func _start(two_players: bool) -> void:
	GameState.two_players = two_players
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.02, 0.05, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var title := _label("DUSK FIGHTERS", 96, GOLD)
	box.add_child(title)
	box.add_child(_label("A 3D fighting game", 26, Color(1, 1, 1, 0.85)))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 30)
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
	var footer := _label(footer_text, 18, Color(1, 1, 1, 0.7))
	footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -50
	footer.offset_bottom = -20
	root.add_child(footer)


func _touch_text() -> String:
	var mode: String = GameState.TouchMode.keys()[GameState.touch_mode]
	return "TOUCH CONTROLS: %s" % mode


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
	b.custom_minimum_size = Vector2(380, 58)
	b.add_theme_font_size_override("font_size", 28)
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
	s.set_corner_radius_all(6)
	return s
