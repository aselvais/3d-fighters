class_name TouchControls
extends Control
## On-screen controls for player 1: an 8-way d-pad on the left, attack buttons on
## the right. They press the same input actions as the keyboard, so the fighter
## code doesn't know the difference. Works with several fingers at once, and with
## the mouse for testing on desktop.

signal menu_pressed

const PREFIX := "p1_"
const MOUSE_ID := -100  # touch index used for the mouse pointer
const PUNCH := Color(0.85, 0.2, 0.15)
const KICK := Color(0.2, 0.45, 0.85)
const THROW := Color(0.75, 0.55, 0.15)

# Button name -> actions it holds down while touched.
const BUTTONS := {
	"lp": ["lp"], "rp": ["rp"], "lk": ["lk"], "rk": ["rk"], "throw": ["lp", "lk"],
}
const LABELS := {"lp": "LP", "rp": "RP", "lk": "LK", "rk": "RK", "throw": "THROW"}

var _font: Font
var _pad_center := Vector2.ZERO
var _pad_radius := 0.0
var _buttons := {}  # name -> {"pos": Vector2, "r": float}
var _menu_rect := Rect2()

var _pad_touch := -1  # touch index steering the d-pad, -1 when free
var _pad_point := Vector2.ZERO
var _dirs := {"left": false, "right": false, "up": false, "down": false}
var _button_touches := {}  # touch index -> button name
var _held_counts := {}  # action -> number of fingers holding it


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	resized.connect(_layout)
	_layout()


func _exit_tree() -> void:
	release_all()


## Lets go of every action, e.g. when the overlay is hidden or the scene changes.
func release_all() -> void:
	for action in _held_counts:
		Input.action_release(PREFIX + action)
	_held_counts.clear()
	_button_touches.clear()
	_pad_touch = -1
	for d in _dirs:
		if _dirs[d]:
			Input.action_release(PREFIX + d)
		_dirs[d] = false
	queue_redraw()


func _layout() -> void:
	var s := size
	var unit := minf(s.y, s.x * 0.6)  # stays sensible in portrait too
	var margin := maxf(24.0, s.x * 0.035)
	_pad_radius = unit * 0.17
	_pad_center = Vector2(margin + _pad_radius * 1.1, s.y - margin - _pad_radius * 1.1)
	var r := unit * 0.075
	var c := Vector2(s.x - margin - r * 2.6, s.y - margin - r * 2.6)
	var step := r * 1.2
	_buttons = {
		"lp": {"pos": c + Vector2(-step, -step), "r": r},
		"rp": {"pos": c + Vector2(step, -step), "r": r},
		"lk": {"pos": c + Vector2(-step, step), "r": r},
		"rk": {"pos": c + Vector2(step, step), "r": r},
		"throw": {"pos": c + Vector2(-step * 2.9, -step * 0.2), "r": r * 0.72},
	}
	var mw := unit * 0.16
	_menu_rect = Rect2(Vector2(s.x / 2.0 - mw / 2.0, 108.0), Vector2(mw, unit * 0.065))
	queue_redraw()


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# Touches also arrive as fake mouse events; swallow those so they don't drag the camera.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if _pointer(event.index, event.position, event.pressed):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _drag(event.index, event.position):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if _pointer(MOUSE_ID, event.position, event.pressed):
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		if _drag(MOUSE_ID, event.position):
			get_viewport().set_input_as_handled()


## Returns true when the touch belongs to the overlay.
func _pointer(index: int, pos: Vector2, pressed: bool) -> bool:
	if pressed:
		if _menu_rect.grow(8.0).has_point(pos):
			menu_pressed.emit()
			return true
		if _pad_touch == -1 and pos.distance_to(_pad_center) < _pad_radius * 1.6:
			_pad_touch = index
			_pad_point = pos
			_update_dirs()
			return true
		var hit := _button_at(pos)
		if hit != "":
			_button_touches[index] = hit
			for a in BUTTONS[hit]:
				_hold(a, true)
			queue_redraw()
			return true
		return false
	if index == _pad_touch:
		_pad_touch = -1
		_update_dirs()
		return true
	if _button_touches.has(index):
		for a in BUTTONS[_button_touches[index]]:
			_hold(a, false)
		_button_touches.erase(index)
		queue_redraw()
		return true
	return false


func _drag(index: int, pos: Vector2) -> bool:
	if index == _pad_touch:
		_pad_point = pos
		_update_dirs()
		return true
	return _button_touches.has(index)


func _button_at(pos: Vector2) -> String:
	for b in _buttons:
		var info: Dictionary = _buttons[b]
		if pos.distance_to(info["pos"]) < float(info["r"]) * 1.12:
			return b
	return ""


func _hold(action: String, on: bool) -> void:
	var n: int = _held_counts.get(action, 0) + (1 if on else -1)
	if n <= 0:
		_held_counts.erase(action)
		Input.action_release(PREFIX + action)
	else:
		if not _held_counts.has(action):
			Input.action_press(PREFIX + action)
		_held_counts[action] = n


func _update_dirs() -> void:
	var want := {"left": false, "right": false, "up": false, "down": false}
	if _pad_touch != -1:
		var v := _pad_point - _pad_center
		if v.length() > _pad_radius * 0.25:
			# 8-way: each axis counts once the finger leans ~22° toward it.
			var d := v.normalized()
			want["left"] = d.x < -0.38
			want["right"] = d.x > 0.38
			want["up"] = d.y < -0.38
			want["down"] = d.y > 0.38
	for k in want:
		if want[k] != _dirs[k]:
			_dirs[k] = want[k]
			if want[k]:
				Input.action_press(PREFIX + k)
			else:
				Input.action_release(PREFIX + k)
	queue_redraw()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if _pad_radius <= 0.0:
		return
	# D-pad base and arrows.
	draw_circle(_pad_center, _pad_radius, Color(0, 0, 0, 0.3))
	draw_arc(_pad_center, _pad_radius, 0, TAU, 48, Color(1, 1, 1, 0.35), 3.0, true)
	var arrows := {"right": Vector2.RIGHT, "left": Vector2.LEFT, "up": Vector2.UP, "down": Vector2.DOWN}
	for k in arrows:
		var dir: Vector2 = arrows[k]
		var tip := _pad_center + dir * _pad_radius * 0.82
		var base := _pad_center + dir * _pad_radius * 0.52
		var side := dir.orthogonal() * _pad_radius * 0.2
		var col := Color(1.0, 0.82, 0.3, 0.95) if _dirs[k] else Color(1, 1, 1, 0.55)
		draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), col)
	var knob := _pad_center
	if _pad_touch != -1:
		knob += (_pad_point - _pad_center).limit_length(_pad_radius * 0.6)
	draw_circle(knob, _pad_radius * 0.3, Color(1, 1, 1, 0.45 if _pad_touch != -1 else 0.2))

	# Attack buttons.
	var pressed := {}
	for idx in _button_touches:
		pressed[_button_touches[idx]] = true
	for b in _buttons:
		var info: Dictionary = _buttons[b]
		var pos: Vector2 = info["pos"]
		var r: float = info["r"]
		var col := THROW if b == "throw" else (PUNCH if b.ends_with("p") else KICK)
		var on: bool = pressed.has(b)
		draw_circle(pos, r, Color(col, 0.85 if on else 0.4))
		draw_arc(pos, r, 0, TAU, 40, Color(1.0, 0.82, 0.3) if on else Color(1, 1, 1, 0.5), 3.0, true)
		_text(LABELS[b], pos, int(r * (0.42 if b == "throw" else 0.6)))

	# Menu button.
	draw_rect(_menu_rect, Color(0, 0, 0, 0.4))
	draw_rect(_menu_rect, Color(1, 1, 1, 0.5), false, 2.0)
	_text("MENU", _menu_rect.get_center(), int(_menu_rect.size.y * 0.5))


func _text(t: String, center: Vector2, font_size: int) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := center + Vector2(-w / 2.0, font_size * 0.35)
	draw_string_outline(_font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1))
