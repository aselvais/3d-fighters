@tool
class_name Fighter
extends CharacterBody3D
## A fighter built from simple shapes, with a small frame-based move set.
## Controls: left/right punch (lp/rp), left/right kick (lk/rk), hold back to block.

signal health_changed(fighter: Fighter)
signal knocked_out(fighter: Fighter)
## move: the attack that landed (e.g. "jab", "high_kick", "throw_knee", "throw_slam").
signal got_hit(fighter: Fighter, at: Vector3, blocked: bool, combo: int, move: String)
signal combo_named(fighter: Fighter, combo_name: String)
signal throw_broken(fighter: Fighter)

enum State { IDLE, WALK, CROUCH, JUMP, ATTACK, HITSTUN, BLOCKSTUN, KNOCKDOWN, GETUP, KO, WIN, THROW, THROWN }

const GRAVITY := 20.0
const HITSTOP := 5
const BUFFER_FRAMES := 8
const ARENA_HALF_WIDTH := 9.0
const BUTTONS := ["lp", "rp", "lk", "rk"]
const THROW_FRAMES := 46
const THROW_BREAK_WINDOW := 14

# Strings: "<moves so far>|<button>" -> [next move, finisher name ("" = not a finisher)].
# Strings continue on hit or block. Other follow-ups only chain on hit.
const COMBO_STRINGS := {
	"jab|lp": ["jab", ""],
	"jab|rp": ["straight", ""],
	"jab>jab|rp": ["rush_punch", "RUSH COMBO"],
	"jab>straight|rk": ["spin_kick", "TWIN FANG"],
	"low_kick|rk": ["rising_kick", "LOW-HIGH LAUNCHER"],
	"crouch_jab|rp": ["uppercut", "SNAP UPPERCUT"],
	"straight|lk": ["low_kick", ""],
	"straight>low_kick|rk": ["sweep", "THREE-STEP SWEEP"],
}

# Frame data at 60 fps.
# height: "high" whiffs on crouchers, "mid" beats crouch-guard, "low" must be crouch-guarded.
const ATTACKS := {
	"jab": {"dmg": 5, "startup": 7, "active": 3, "recovery": 11, "reach": 1.25, "height": "high", "push": 0.6},
	"straight": {"dmg": 9, "startup": 11, "active": 3, "recovery": 17, "reach": 1.4, "height": "high", "push": 1.0, "lunge": 1.6},
	"low_kick": {"dmg": 7, "startup": 12, "active": 4, "recovery": 18, "reach": 1.35, "height": "low", "push": 0.6},
	"high_kick": {"dmg": 13, "startup": 16, "active": 4, "recovery": 24, "reach": 1.5, "height": "mid", "push": 1.4, "lunge": 1.0},
	"crouch_jab": {"dmg": 4, "startup": 8, "active": 3, "recovery": 12, "reach": 1.2, "height": "mid", "push": 0.5, "crouch": true},
	"uppercut": {"dmg": 14, "startup": 15, "active": 4, "recovery": 26, "reach": 1.15, "height": "mid", "push": 0.6, "launch": true},
	"sweep": {"dmg": 11, "startup": 18, "active": 5, "recovery": 28, "reach": 1.55, "height": "low", "push": 0.5, "knockdown": true, "crouch": true},
	"jump_kick": {"dmg": 12, "startup": 6, "active": 12, "recovery": 6, "reach": 1.4, "height": "mid", "push": 1.0, "air": true},
	# String finishers
	"rush_punch": {"dmg": 12, "startup": 9, "active": 3, "recovery": 20, "reach": 1.5, "height": "mid", "push": 2.2, "lunge": 2.4},
	"spin_kick": {"dmg": 16, "startup": 14, "active": 4, "recovery": 28, "reach": 1.55, "height": "high", "push": 1.5, "knockdown": true},
	"rising_kick": {"dmg": 12, "startup": 13, "active": 4, "recovery": 26, "reach": 1.4, "height": "mid", "push": 0.5, "launch": true},
	# Throws: unblockable, miss crouching or airborne opponents. "break" = punch that escapes.
	"throw_toss": {"dmg": 20, "startup": 10, "active": 2, "recovery": 28, "reach": 1.05, "height": "throw", "push": 0.0, "throw": true, "break": "lp"},
	"throw_knee": {"dmg": 22, "startup": 10, "active": 2, "recovery": 28, "reach": 1.05, "height": "throw", "push": 0.0, "throw": true, "break": "rp"},
}

@export var fighter_name := "Fighter"
@export_range(1, 2) var player_id := 1:
	set(value):
		player_id = value
		facing = 1 if player_id == 1 else -1
		_apply_facing()
@export var is_cpu := false
@export_range(0.0, 1.0) var cpu_block_chance := 0.45

@export_group("Stats")
@export var max_health := 100
@export var walk_speed := 2.4
@export var back_speed := 1.8
@export var jump_velocity := 7.0
@export var power := 1.0

@export_group("Look")
@export var body_scale := 1.0:
	set(value):
		body_scale = value
		_rebuild()
@export var skin_color := Color(0.86, 0.66, 0.5):
	set(value):
		skin_color = value
		_rebuild()
@export var has_top := true:
	set(value):
		has_top = value
		_rebuild()
@export var top_color := Color(0.7, 0.1, 0.1):
	set(value):
		top_color = value
		_rebuild()
@export var pants_color := Color(0.1, 0.1, 0.12):
	set(value):
		pants_color = value
		_rebuild()
@export var belt_color := Color(0.9, 0.75, 0.2):
	set(value):
		belt_color = value
		_rebuild()
@export var glove_color := Color(0.6, 0.08, 0.08):
	set(value):
		glove_color = value
		_rebuild()
@export var hair_color := Color(0.08, 0.06, 0.05):
	set(value):
		hair_color = value
		_rebuild()
@export var bald := false:
	set(value):
		bald = value
		_rebuild()
@export var beard := false:
	set(value):
		beard = value
		_rebuild()
## Alpha 0 means no headband.
@export var band_color := Color(1, 1, 1, 0):
	set(value):
		band_color = value
		_rebuild()
## Optional rigged model (glTF) that replaces the built-in shapes. Its skeleton
## needs bones named hips, torso, head, upper_arm/forearm/thigh/shin .L/.R,
## standing upright, facing +Z, with arms and legs hanging straight down.
## The colour settings above are ignored when a model is set.
@export var model_scene: PackedScene:
	set(value):
		model_scene = value
		_rebuild()
## Model hip height in its own units, used to scale it to the fighter's size.
@export var model_hip_height := 0.48:
	set(value):
		model_hip_height = value
		_rebuild()

var facing := 1
var health := 100
var state: State = State.IDLE
var state_frame := 0
var stun_frames := 0
var hitstop := 0
var guard := false
var crouched := false
var controls_enabled := false
var opponent: Fighter
var combo_count := 0
var attack_id := 0
var attack_name := ""
var cur_attack: Dictionary = {}

var _has_hit := false
var _last_result := ""
var _chains := 0
var _start_button := ""
var _combo_moves: Array[String] = []
var _combo_name := ""
var _thrower: Fighter
var _throw_move := ""
var _break_button := ""
var _ai_combo_checked := -1
var _ai_break_roll := false
var _air_attacked := false
var _landed_frame := -1
var _held := {"left": false, "right": false, "down": false}
var _buffer := {"lp": 0, "rp": 0, "lk": 0, "rk": 0, "up": 0}
var _walk_phase := 0.0
var _time := 0.0
var _pose := {}
var _poses := {}

# CPU brain
var _ai_timer := 0
var _ai_plan := "wait"
var _ai_seen_attack := -1
var _ai_guarding := 0
var _ai_guard_low := false
var _ai_attack_down := false

# Rig joints
var _rig: Node3D
var _body: Node3D
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _arm_f: Node3D
var _elbow_f: Node3D
var _arm_b: Node3D
var _elbow_b: Node3D
var _leg_f: Node3D
var _knee_f: Node3D
var _leg_b: Node3D
var _knee_b: Node3D

# Rigged model: its skeleton copies the joint rotations above every frame.
const HIP_HEIGHT := 0.92
var _skel: Skeleton3D
var _skel_to_rig := Transform3D()  # skeleton space -> rig space
var _bone_joint := {}  # bone index -> joint Node3D driving it
var _joint_rest := {}  # joint Node3D -> rig-space transform with every angle at 0
var _bone_order: Array[int] = []  # parents before children


func _ready() -> void:
	_build_poses()
	facing = 1 if player_id == 1 else -1
	_rebuild()
	_ensure_collision()
	if Engine.is_editor_hint():
		return
	collision_layer = 2
	collision_mask = 1
	reset_for_round(position.x, facing)


# ---------------------------------------------------------------- public API

func reset_for_round(x: float, face: int) -> void:
	position = Vector3(x, 0.0, 0.0)
	velocity = Vector3.ZERO
	health = max_health
	facing = face
	_apply_facing()
	state = State.IDLE
	state_frame = 0
	combo_count = 0
	guard = false
	crouched = false
	hitstop = 0
	_chains = 0
	for k in _buffer:
		_buffer[k] = 0
	_pose = _poses["idle"].duplicate()
	_apply_pose(_pose)
	health_changed.emit(self)


func win() -> void:
	guard = false
	crouched = false
	_set_state(State.WIN, true)


func is_down() -> bool:
	return state in [State.KNOCKDOWN, State.GETUP, State.KO, State.THROWN]


func can_be_thrown() -> bool:
	if not is_on_floor() or _is_low_profile():
		return false
	return not state in [State.JUMP, State.KNOCKDOWN, State.GETUP, State.KO, State.WIN, State.THROW, State.THROWN]


## Called by the thrower when a grab connects.
func grabbed_by(thrower: Fighter, move: String) -> void:
	_thrower = thrower
	_throw_move = move
	_break_button = ATTACKS[move]["break"]
	_ai_break_roll = false
	guard = false
	crouched = false
	velocity = Vector3.ZERO
	_set_state(State.THROWN, true)


## Both fighters get pushed apart when a throw is escaped.
func release_from_throw(dir: float) -> void:
	stun_frames = 16
	_set_state(State.BLOCKSTUN, true)
	velocity = Vector3(dir * 3.0, 0.0, 0.0)
	position.y = 0.0


## Called by the attacker. Returns "hit", "block" or "whiff".
func receive_hit(atk: Dictionary, attacker: Fighter) -> String:
	if state in [State.GETUP, State.KO, State.WIN, State.THROW, State.THROWN]:
		return "whiff"
	if state == State.KNOCKDOWN and is_on_floor():
		return "whiff"
	var airborne := not is_on_floor()
	var height: String = atk["height"]
	if height == "high" and _is_low_profile():
		return "whiff"
	if height == "low" and airborne:
		return "whiff"

	var dir := signf(global_position.x - attacker.global_position.x)
	if dir == 0.0:
		dir = float(attacker.facing)
	var hit_y := 1.5 if height == "high" else (1.1 if height == "mid" else 0.35)
	var at := Vector3(global_position.x - dir * 0.25, global_position.y + hit_y * body_scale, 0.35)
	var dmg_base: int = atk["dmg"]
	var push: float = atk["push"]

	var blocked := false
	if guard and not airborne and state in [State.IDLE, State.WALK, State.CROUCH, State.BLOCKSTUN]:
		blocked = (height == "low") if crouched else (height != "low")
	if blocked:
		stun_frames = 8 + dmg_base / 2
		_set_state(State.BLOCKSTUN, true)
		velocity.x = dir * push * 1.4
		hitstop = HITSTOP
		got_hit.emit(self, at, true, 0, attacker.attack_name)
		return "block"

	var was_stunned := state == State.HITSTUN or (state == State.KNOCKDOWN and airborne)
	combo_count = combo_count + 1 if was_stunned else 1
	var dmg_scale := maxf(0.4, 1.0 - 0.15 * (combo_count - 1))
	var dmg := maxi(1, roundi(dmg_base * attacker.power * dmg_scale))
	health = maxi(0, health - dmg)
	hitstop = HITSTOP
	guard = false
	health_changed.emit(self)

	if health <= 0:
		_knockdown(dir, 5.5, 3.5)
		knocked_out.emit(self)
	elif atk.get("launch", false):
		_knockdown(dir, 7.5, 1.0)
	elif atk.get("knockdown", false) or airborne:
		_knockdown(dir, 4.0 if airborne else 3.0, 1.6)
	else:
		stun_frames = 12 + dmg_base
		_set_state(State.HITSTUN, true)
		velocity.x = dir * push * 2.0
	got_hit.emit(self, at, false, combo_count, attacker.attack_name)
	return "hit"


# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_time += delta
	_read_buttons()
	if hitstop > 0:
		hitstop -= 1
		return
	state_frame += 1
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	match state:
		State.IDLE, State.WALK, State.CROUCH:
			_ground_control(delta)
		State.JUMP:
			_jump_control()
		State.ATTACK:
			_attack_update(delta)
		State.HITSTUN, State.BLOCKSTUN:
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			if state_frame >= stun_frames:
				_set_state(State.IDLE)
		State.KNOCKDOWN:
			_knockdown_update(delta)
		State.GETUP:
			velocity.x = 0.0
			if state_frame >= 24:
				_set_state(State.IDLE)
		State.KO, State.WIN:
			velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
		State.THROW:
			velocity = Vector3.ZERO
			if state_frame >= THROW_FRAMES + 10:
				_set_state(State.IDLE)
		State.THROWN:
			_thrown_update()

	velocity.z = 0.0
	move_and_slide()
	position.z = 0.0
	position.x = clampf(position.x, -ARENA_HALF_WIDTH, ARENA_HALF_WIDTH)
	_update_pose()


func _set_state(s: State, force := false) -> void:
	if s == state and not force:
		return
	state = s
	state_frame = 0
	if s in [State.IDLE, State.WALK, State.CROUCH, State.JUMP]:
		combo_count = 0


func _read_buttons() -> void:
	# Buffered presses don't expire during hit-freeze, so combo inputs aren't lost.
	if hitstop == 0:
		for k in _buffer:
			if _buffer[k] > 0:
				_buffer[k] -= 1
	_held = {"left": false, "right": false, "down": false}
	if not controls_enabled:
		return
	if is_cpu:
		_ai_think()
		return
	var p := "p%d_" % player_id
	_held["left"] = Input.is_action_pressed(p + "left")
	_held["right"] = Input.is_action_pressed(p + "right")
	_held["down"] = Input.is_action_pressed(p + "down")
	for b in BUTTONS:
		if Input.is_action_just_pressed(p + b):
			_buffer[b] = BUFFER_FRAMES
	if Input.is_action_just_pressed(p + "up"):
		_buffer["up"] = BUFFER_FRAMES


func _holding_back() -> bool:
	return (_held["left"] and facing == 1) or (_held["right"] and facing == -1)


func _holding_forward() -> bool:
	return (_held["right"] and facing == 1) or (_held["left"] and facing == -1)


func _pick_attack() -> String:
	var low: bool = _held["down"]
	if not low and _buffer["lp"] > 0 and _buffer["lk"] > 0:
		return "throw_toss"
	if not low and _buffer["rp"] > 0 and _buffer["rk"] > 0:
		return "throw_knee"
	if _buffer["lp"] > 0:
		return "crouch_jab" if low else "jab"
	if _buffer["rp"] > 0:
		return "uppercut" if low else "straight"
	if _buffer["lk"] > 0:
		return "low_kick"
	if _buffer["rk"] > 0:
		return "sweep" if low else "high_kick"
	return ""


func _ground_control(delta: float) -> void:
	_face_opponent()
	if not is_on_floor():
		_set_state(State.JUMP)
		return
	var back := _holding_back()
	var fwd := _holding_forward()
	crouched = _held["down"]
	guard = back

	var atk := _pick_attack()
	if atk != "":
		_chains = 0
		_start_attack(atk)
		return

	if _buffer["up"] > 0 and not crouched:
		_buffer["up"] = 0
		guard = false
		_air_attacked = false
		velocity.y = jump_velocity
		velocity.x = facing * 2.6 if fwd else (-facing * 2.2 if back else 0.0)
		_set_state(State.JUMP)
		return

	if crouched:
		velocity.x = 0.0
		_set_state(State.CROUCH)
	elif fwd or back:
		velocity.x = facing * (walk_speed if fwd else -back_speed)
		_walk_phase += delta * (9.0 if fwd else -8.0)
		_set_state(State.WALK)
	else:
		velocity.x = 0.0
		_set_state(State.IDLE)


func _jump_control() -> void:
	guard = false
	crouched = false
	if is_on_floor() and state_frame > 2:
		_set_state(State.IDLE)
		return
	if not _air_attacked and _pick_attack() != "":
		_air_attacked = true
		_chains = 0
		_start_attack("jump_kick")


func _start_attack(move: String, finisher := "") -> void:
	_start_button = ""
	for b in BUTTONS:
		if _buffer[b] > 0 and _start_button == "":
			_start_button = b
		_buffer[b] = 0
	if _chains == 0:
		_combo_moves.clear()
	_combo_moves.append(move)
	_combo_name = finisher
	attack_name = move
	cur_attack = ATTACKS[move]
	_has_hit = false
	_last_result = ""
	attack_id += 1
	guard = false
	crouched = cur_attack.get("crouch", false) or move == "uppercut"
	if not cur_attack.get("air", false):
		velocity.x = facing * float(cur_attack.get("lunge", 0.0))
	_set_state(State.ATTACK, true)


func _attack_update(delta: float) -> void:
	var startup: int = cur_attack["startup"]
	var active: int = cur_attack["active"]
	var recovery: int = cur_attack["recovery"]
	var is_air: bool = cur_attack.get("air", false)
	if is_air:
		if is_on_floor() and state_frame > 2:
			_set_state(State.IDLE)
			return
	else:
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
	if attack_name == "uppercut":
		crouched = state_frame < startup

	# Pressing the second throw button a few frames late still turns a jab or kick into a throw.
	if state_frame <= 3 and _combo_moves.size() == 1 and not _held["down"]:
		var pair := {"lp": "lk", "lk": "lp", "rp": "rk", "rk": "rp"}
		if pair.has(_start_button) and _buffer[pair[_start_button]] > 0:
			_start_attack("throw_toss" if _start_button in ["lp", "lk"] else "throw_knee")
			return

	var is_throw: bool = cur_attack.get("throw", false)
	if state_frame >= startup and state_frame < startup + active and not _has_hit:
		if is_throw:
			_try_throw()
			if state != State.ATTACK:
				return
		else:
			_try_hit()

	# Chain into the next move of a string (on hit or block), or any move on hit.
	if _has_hit and not is_air and not is_throw and _chains < 3 and state_frame >= startup + active:
		var nxt := _pick_chain()
		if nxt.size() > 0:
			_chains += 1
			_start_attack(nxt[0], nxt[1])
			return

	if state_frame >= startup + active + recovery:
		_set_state(State.IDLE if is_on_floor() else State.JUMP)


func _try_hit() -> void:
	if opponent == null:
		return
	var dx := opponent.global_position.x - global_position.x
	if dx * facing < -0.1:
		return
	var reach: float = cur_attack["reach"]
	if absf(dx) > reach * body_scale:
		return
	if opponent.global_position.y - global_position.y > 1.3:
		return
	_last_result = opponent.receive_hit(cur_attack, self)
	if _last_result != "whiff":
		_has_hit = true
		hitstop = HITSTOP
		if _last_result == "hit" and _combo_name != "":
			combo_named.emit(self, _combo_name)


## Returns [move, finisher name] for the next hit of a combo, or [] if none.
func _pick_chain() -> Array:
	var history := ">".join(_combo_moves)
	for b in BUTTONS:
		if _buffer[b] > 0:
			var key: String = history + "|" + b
			if COMBO_STRINGS.has(key):
				return COMBO_STRINGS[key]
	if _last_result != "hit":
		return []
	var move := _pick_attack()
	if move == "" or move.begins_with("throw"):
		return []
	return [move, ""]


func _try_throw() -> void:
	if opponent == null:
		return
	var dx := opponent.global_position.x - global_position.x
	if dx * facing < -0.1:
		return
	var reach: float = cur_attack["reach"]
	if absf(dx) > reach * body_scale or not opponent.can_be_thrown():
		return
	_has_hit = true
	velocity = Vector3.ZERO
	opponent.grabbed_by(self, attack_name)
	_set_state(State.THROW, true)


func _thrown_update() -> void:
	velocity = Vector3.ZERO
	if _thrower == null:
		_set_state(State.IDLE)
		return
	# Escape: press the matching punch early in the grab.
	if state_frame <= THROW_BREAK_WINDOW and _buffer[_break_button] > 0:
		_buffer[_break_button] = 0
		var dir := signf(global_position.x - _thrower.global_position.x)
		if dir == 0.0:
			dir = float(_thrower.facing)
		_thrower.release_from_throw(-dir)
		release_from_throw(dir)
		throw_broken.emit(self)
		return

	var f := float(_thrower.facing)
	var tx := _thrower.global_position.x
	var t := clampf(float(state_frame) / THROW_FRAMES, 0.0, 1.0)
	if _throw_move == "throw_toss":
		# Lifted over the thrower's head and slammed down behind them.
		var lift := clampf((t - 0.25) / 0.75, 0.0, 1.0)
		position.x = tx + f * lerpf(0.75, -0.95, lift)
		position.y = sin(PI * lift) * 1.5
	else:
		# Held in place and kneed three times.
		position.x = tx + f * 0.7
		position.y = 0.0
		if state_frame in [12, 22, 32]:
			got_hit.emit(self, global_position + Vector3(-f * 0.2, 1.0 * body_scale, 0.35), false, 0, "throw_knee")

	if state_frame >= THROW_FRAMES:
		var dmg := maxi(1, roundi(float(ATTACKS[_throw_move]["dmg"]) * _thrower.power))
		health = maxi(0, health - dmg)
		health_changed.emit(self)
		var dir := -f if _throw_move == "throw_toss" else f
		_knockdown(dir, 2.0, 1.5)
		got_hit.emit(self, global_position + Vector3(0, 0.4, 0.35), false, 0, "throw_slam")
		if health <= 0:
			knocked_out.emit(self)


func _knockdown(dir: float, vy: float, vx: float) -> void:
	guard = false
	crouched = false
	_landed_frame = -1
	_set_state(State.KNOCKDOWN, true)
	velocity = Vector3(dir * vx, vy, 0.0)


func _knockdown_update(delta: float) -> void:
	if is_on_floor() and velocity.y <= 0.0 and state_frame > 4:
		velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
		if _landed_frame < 0:
			_landed_frame = state_frame
		if health <= 0:
			_set_state(State.KO)
		elif state_frame - _landed_frame > 40:
			_set_state(State.GETUP)


func _is_low_profile() -> bool:
	if state == State.CROUCH:
		return true
	if state in [State.BLOCKSTUN, State.IDLE, State.WALK] and crouched:
		return true
	return state == State.ATTACK and crouched


func _face_opponent() -> void:
	if opponent == null:
		return
	var dx := opponent.global_position.x - global_position.x
	if absf(dx) > 0.05:
		var f := 1 if dx > 0.0 else -1
		if f != facing:
			facing = f
			_apply_facing()


func _apply_facing() -> void:
	if _rig != null and is_instance_valid(_rig):
		_rig.rotation.y = 0.0 if facing == 1 else PI


# ---------------------------------------------------------------- CPU brain

func _ai_think() -> void:
	if opponent == null:
		return
	var dx := opponent.global_position.x - global_position.x
	var dist := absf(dx)
	var toward := "right" if dx > 0.0 else "left"
	var away := "left" if dx > 0.0 else "right"

	# Try to escape a grab once, a few frames in.
	if state == State.THROWN:
		if not _ai_break_roll and state_frame >= 5:
			_ai_break_roll = true
			if randf() < cpu_block_chance * 0.6:
				_buffer[_break_button] = BUFFER_FRAMES
		return

	# Continue a combo string once per connected attack.
	if state == State.ATTACK and _has_hit and _ai_combo_checked != attack_id:
		_ai_combo_checked = attack_id
		if randf() < 0.6:
			var prefix := ">".join(_combo_moves) + "|"
			var options: Array[String] = []
			for key: String in COMBO_STRINGS:
				if key.begins_with(prefix):
					options.append(key.substr(prefix.length()))
			if options.size() > 0:
				_buffer[options.pick_random()] = BUFFER_FRAMES
		return

	# React once to each new attack the opponent throws.
	if opponent.state == State.ATTACK and opponent.attack_id != _ai_seen_attack:
		_ai_seen_attack = opponent.attack_id
		if dist < 2.0 and randf() < cpu_block_chance:
			_ai_guarding = 22
			var h: String = opponent.cur_attack["height"]
			_ai_guard_low = h == "low" or (h == "high" and randf() < 0.5)
	if _ai_guarding > 0:
		_ai_guarding -= 1
		_held[away] = true
		_held["down"] = _ai_guard_low
		return

	_ai_timer -= 1
	if _ai_timer <= 0:
		_ai_timer = randi_range(10, 28)
		if opponent.is_down():
			_ai_plan = "wait"
		elif dist > 1.6:
			var r := randf()
			_ai_plan = "approach" if r < 0.75 else ("jump_in" if r < 0.85 else "wait")
			if _ai_plan == "jump_in":
				_buffer["up"] = BUFFER_FRAMES
		else:
			var r := randf()
			if r < 0.6:
				_ai_plan = "attack"
				_ai_attack_down = randf() < 0.3
				if dist < 1.05 and randf() < 0.3:
					# Throw (especially good against a blocking opponent).
					var pair: Array = [["lp", "lk"], ["rp", "rk"]].pick_random()
					_buffer[pair[0]] = BUFFER_FRAMES
					_buffer[pair[1]] = BUFFER_FRAMES
					_ai_attack_down = false
				elif randf() < 0.5:
					# Open with the first move of a combo string.
					var opener: Array = [["lp", false], ["rp", false], ["lk", false], ["lp", true]].pick_random()
					_buffer[opener[0]] = BUFFER_FRAMES
					_ai_attack_down = opener[1]
				else:
					var b: String = BUTTONS.pick_random()
					_buffer[b] = BUFFER_FRAMES
				_ai_timer = randi_range(14, 30)
			elif r < 0.75:
				_ai_plan = "retreat"
			elif r < 0.9:
				_ai_plan = "guard"
			else:
				_ai_plan = "wait"

	match _ai_plan:
		"approach":
			_held[toward] = true
			if dist < (0.9 if randf() < 0.5 else 1.2):
				_ai_plan = "wait"
		"retreat", "guard":
			_held[away] = true
		"jump_in":
			_held[toward] = true
			if state == State.JUMP and velocity.y < 1.0:
				_buffer["rk"] = BUFFER_FRAMES
		"attack":
			_held["down"] = _ai_attack_down


# ---------------------------------------------------------------- poses

func _with(base: Dictionary, over: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(over, true)
	return d


func _build_poses() -> void:
	# Angles in degrees. Limbs: positive swings forward. Knees: negative bends back.
	# lean: positive leans forward. fall: 90 = lying on the back.
	var idle := {"hip_y": 0.92, "lean": 4.0, "head": 0.0, "fu": 35.0, "fe": 105.0, "bu": 15.0, "be": 120.0,
		"ft": 15.0, "fk": -20.0, "bt": -15.0, "bk": -10.0, "fall": 0.0}
	var guard_arms := {"fu": 70.0, "fe": 115.0, "bu": 60.0, "be": 125.0, "lean": -2.0}
	var crouch := _with(idle, {"hip_y": 0.6, "lean": 18.0, "ft": 75.0, "fk": -105.0, "bt": -10.0, "bk": -80.0})
	_poses = {
		"idle": idle,
		"guard": _with(idle, guard_arms),
		"crouch": crouch,
		"crouch_guard": _with(crouch, guard_arms),
		"jump": _with(idle, {"ft": 60.0, "fk": -90.0, "bt": 30.0, "bk": -100.0}),
		"jab": _with(idle, {"fu": 88.0, "fe": 2.0, "lean": 8.0}),
		"straight": _with(idle, {"bu": 88.0, "be": 2.0, "fu": 30.0, "fe": 110.0, "lean": 18.0, "ft": 25.0, "bt": -25.0}),
		"uppercut": _with(idle, {"bu": 165.0, "be": 15.0, "lean": -8.0, "head": -10.0, "hip_y": 0.9}),
		"crouch_jab": _with(crouch, {"fu": 80.0, "fe": 5.0}),
		"low_kick": _with(idle, {"ft": 55.0, "fk": -5.0, "bt": -10.0, "bk": -10.0, "lean": -8.0, "hip_y": 0.9}),
		"high_kick": _with(idle, {"bt": 110.0, "bk": -5.0, "ft": -5.0, "fk": -5.0, "lean": -25.0, "hip_y": 0.94, "fu": 20.0, "fe": 100.0}),
		"sweep": _with(idle, {"hip_y": 0.3, "lean": 30.0, "ft": 80.0, "fk": -150.0, "bt": 82.0, "bk": 0.0, "fu": 60.0, "fe": 30.0}),
		"jump_kick": _with(idle, {"ft": 80.0, "fk": 0.0, "bt": -20.0, "bk": -100.0, "lean": -15.0}),
		"hitstun": _with(idle, {"lean": -22.0, "head": -20.0, "fu": 20.0, "fe": 50.0, "bu": 5.0, "be": 60.0, "hip_y": 0.88}),
		"blockstun": _with(idle, guard_arms.merged({"lean": -8.0})),
		"knockdown": _with(idle, {"fall": 85.0, "fu": 150.0, "fe": 20.0, "bu": 130.0, "be": 30.0, "ft": 10.0, "fk": -10.0,
			"bt": -5.0, "bk": -15.0, "lean": 0.0, "head": 0.0}),
		"getup": crouch,
		"rush_punch": _with(idle, {"fu": 92.0, "fe": 0.0, "bu": 20.0, "be": 110.0, "lean": 26.0, "hip_y": 0.86, "ft": 40.0, "fk": -35.0, "bt": -35.0}),
		"spin_kick": _with(idle, {"ft": 105.0, "fk": -5.0, "bt": -20.0, "bk": -10.0, "lean": -22.0, "fu": 10.0, "fe": 90.0, "bu": -20.0, "be": 60.0}),
		"rising_kick": _with(idle, {"ft": 125.0, "fk": 0.0, "bt": -10.0, "bk": -10.0, "lean": -30.0, "fu": 50.0, "fe": 60.0}),
		"throw_toss": _with(idle, {"fu": 80.0, "fe": 25.0, "bu": 80.0, "be": 25.0, "lean": 12.0}),
		"throw_knee": _with(idle, {"fu": 80.0, "fe": 25.0, "bu": 80.0, "be": 25.0, "lean": 12.0}),
		"throwing_toss": _with(idle, {"fu": 165.0, "fe": 20.0, "bu": 165.0, "be": 20.0, "lean": -25.0, "head": -15.0, "hip_y": 0.88}),
		"throwing_knee": _with(idle, {"fu": 75.0, "fe": 60.0, "bu": 75.0, "be": 60.0, "lean": 15.0, "bt": 95.0, "bk": -110.0}),
		"thrown_toss": _with(idle, {"fall": 160.0, "fu": 150.0, "fe": 30.0, "bu": 140.0, "be": 30.0, "ft": 30.0, "fk": -40.0, "bt": 10.0, "bk": -30.0}),
		"thrown_knee": _with(idle, {"lean": 40.0, "head": 20.0, "fu": 10.0, "fe": 40.0, "bu": 0.0, "be": 40.0, "hip_y": 0.86}),
		"win": _with(idle, {"bu": 170.0, "be": 10.0, "lean": -5.0, "head": -10.0}),
	}


func _update_pose() -> void:
	var target: Dictionary = _poses["idle"]
	var rate := 0.22
	match state:
		State.IDLE:
			target = _poses["guard" if guard else "idle"]
		State.WALK:
			target = (_poses["guard" if guard else "idle"] as Dictionary).duplicate()
			var s := sin(_walk_phase)
			target["ft"] = float(target["ft"]) + s * 18.0
			target["bt"] = float(target["bt"]) - s * 18.0
			target["fk"] = float(target["fk"]) - maxf(0.0, s) * 25.0
			target["bk"] = float(target["bk"]) - maxf(0.0, -s) * 25.0
		State.CROUCH:
			target = _poses["crouch_guard" if guard else "crouch"]
		State.JUMP:
			target = _poses["jump"]
		State.ATTACK:
			var startup: int = cur_attack["startup"]
			var active: int = cur_attack["active"]
			if state_frame < startup + active:
				target = _poses[attack_name]
				rate = 0.5
			elif cur_attack.get("crouch", false):
				target = _poses["crouch"]
			elif cur_attack.get("air", false):
				target = _poses["jump"]
		State.HITSTUN:
			target = _poses["hitstun"]
			rate = 0.5
		State.BLOCKSTUN:
			target = _poses["crouch_guard" if crouched else "blockstun"]
			rate = 0.5
		State.KNOCKDOWN, State.KO:
			target = _poses["knockdown"]
			rate = 0.15
		State.GETUP:
			target = _poses["getup"]
			rate = 0.15
		State.WIN:
			target = _poses["win"]
			rate = 0.1
		State.THROW:
			target = _poses["throwing_toss" if attack_name == "throw_toss" else "throwing_knee"]
			if attack_name == "throw_knee" and (state_frame / 10) % 2 == 1:
				target = _poses["throw_knee"]
			if state_frame > THROW_FRAMES:
				target = _poses["idle"]
			rate = 0.3
		State.THROWN:
			target = _poses["thrown_toss" if _throw_move == "throw_toss" else "thrown_knee"]
			rate = 0.12 if _throw_move == "throw_toss" else 0.4
	for k in target:
		_pose[k] = lerpf(float(_pose.get(k, target[k])), float(target[k]), rate)
	var p := _pose.duplicate()
	if state == State.IDLE:
		p["hip_y"] = float(p["hip_y"]) + sin(_time * 3.0) * 0.008
	_apply_pose(p)


func _apply_pose(p: Dictionary) -> void:
	if _hips == null or not is_instance_valid(_hips):
		return
	_hips.position.y = p["hip_y"]
	_torso.rotation.z = deg_to_rad(-float(p["lean"]))
	_head.rotation.z = deg_to_rad(-float(p["head"]))
	_arm_f.rotation.z = deg_to_rad(p["fu"])
	_elbow_f.rotation.z = deg_to_rad(p["fe"])
	_arm_b.rotation.z = deg_to_rad(p["bu"])
	_elbow_b.rotation.z = deg_to_rad(p["be"])
	_leg_f.rotation.z = deg_to_rad(p["ft"])
	_knee_f.rotation.z = deg_to_rad(p["fk"])
	_leg_b.rotation.z = deg_to_rad(p["bt"])
	_knee_b.rotation.z = deg_to_rad(p["bk"])
	var fall: float = p["fall"]
	_body.rotation.z = deg_to_rad(fall)
	_body.position.y = fall / 90.0 * 0.16
	_sync_model()


# ---------------------------------------------------------------- rigged model

func _setup_model() -> void:
	_skel = null
	_bone_joint.clear()
	_joint_rest.clear()
	_bone_order.clear()
	if model_scene == null:
		return
	var model := model_scene.instantiate() as Node3D
	model.name = "Model"
	# The model faces +Z; the rig faces +X. Scale so the hips line up.
	var s := HIP_HEIGHT / maxf(model_hip_height, 0.01)
	model.transform = Transform3D(Basis(Vector3.UP, PI / 2.0).scaled(Vector3.ONE * s), Vector3.ZERO)
	_rig.add_child(model)
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("%s: model has no Skeleton3D, it will not animate" % name)
		return
	_skel = found[0]
	_skel_to_rig = _rig_space(_skel)
	# The rig's +Z side ("front" limbs) is the model's right side.
	var map := {
		"hips": _hips, "torso": _torso, "head": _head,
		"upper_arm.R": _arm_f, "forearm.R": _elbow_f, "upper_arm.L": _arm_b, "forearm.L": _elbow_b,
		"thigh.R": _leg_f, "shin.R": _knee_f, "thigh.L": _leg_b, "shin.L": _knee_b,
	}
	for bone_name in map:
		var b := _find_bone(bone_name)
		if b < 0:
			push_warning("%s: model is missing bone '%s'" % [name, bone_name])
			continue
		_bone_joint[b] = map[bone_name]
	# Joints are freshly built with every angle at 0, so this is their rest.
	for j in map.values():
		_joint_rest[j] = _rig_space(j)
	for b in _skel.get_bone_count():
		_add_bone_in_order(b)


## Mixamo names for each bone, so Mixamo-rigged models work without renaming.
const MIXAMO_BONES := {
	"hips": "Hips", "torso": "Spine", "head": "Head",
	"upper_arm.R": "RightArm", "forearm.R": "RightForeArm",
	"upper_arm.L": "LeftArm", "forearm.L": "LeftForeArm",
	"thigh.R": "RightUpLeg", "shin.R": "RightLeg",
	"thigh.L": "LeftUpLeg", "shin.L": "LeftLeg",
}


func _find_bone(bone_name: String) -> int:
	var b := _skel.find_bone(bone_name)
	if b >= 0 or not MIXAMO_BONES.has(bone_name):
		return b
	# The importer may turn "mixamorig:" into "mixamorig_".
	for prefix in ["mixamorig:", "mixamorig_", ""]:
		b = _skel.find_bone(prefix + MIXAMO_BONES[bone_name])
		if b >= 0:
			return b
	return -1


func _add_bone_in_order(b: int) -> void:
	if b in _bone_order:
		return
	var p := _skel.get_bone_parent(b)
	if p >= 0:
		_add_bone_in_order(p)
	_bone_order.append(b)


## Transform of a node relative to the rig, built from local transforms so it
## works before the node has a valid global transform.
func _rig_space(n: Node3D) -> Transform3D:
	var t := Transform3D()
	var cur: Node = n
	while cur != null and cur != _rig:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## Turns each mapped bone by the same amount its joint has turned from rest.
func _sync_model() -> void:
	if _skel == null or not is_instance_valid(_skel):
		return
	var to_skel := _skel_to_rig.affine_inverse()
	var global := {}  # bone -> current skeleton-space pose
	for b in _bone_order:
		var parent := _skel.get_bone_parent(b)
		var rest_local := _skel.get_bone_rest(b)
		var pose: Transform3D
		if _bone_joint.has(b):
			var j: Node3D = _bone_joint[b]
			# Joint motion since rest, in rig space, then moved to skeleton space.
			var delta := to_skel * _rig_space(j) * (_joint_rest[j] as Transform3D).affine_inverse() * _skel_to_rig
			var rest_global := _skel.get_bone_global_rest(b)
			if parent < 0:
				pose = delta * rest_global
			else:
				var parent_pose: Transform3D = global[parent]
				pose = Transform3D(delta.basis.orthonormalized() * rest_global.basis, (parent_pose * rest_local).origin)
		else:
			pose = (global[parent] as Transform3D) * rest_local if parent >= 0 else rest_local
		global[b] = pose
		var local := pose if parent < 0 else (global[parent] as Transform3D).affine_inverse() * pose
		_skel.set_bone_pose_position(b, local.origin)
		_skel.set_bone_pose_rotation(b, local.basis.get_rotation_quaternion())


# ---------------------------------------------------------------- body building

func _ensure_collision() -> void:
	if get_node_or_null("Hurtbox") != null:
		return
	var cs := CollisionShape3D.new()
	cs.name = "Hurtbox"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _rig != null and is_instance_valid(_rig):
		remove_child(_rig)
		_rig.queue_free()
	if _poses.is_empty():
		_build_poses()

	_rig = Node3D.new()
	_rig.name = "Rig"
	add_child(_rig)
	_rig.scale = Vector3.ONE * body_scale
	_apply_facing()

	var skin := _mat(skin_color)
	var top := _mat(top_color) if has_top else skin
	var pants := _mat(pants_color)
	var belt := _mat(belt_color)
	var glove := _mat(glove_color)
	var hair := _mat(hair_color)
	var dark := _mat(Color(0.05, 0.05, 0.05))

	_body = _joint(_rig, "Body", Vector3.ZERO)
	_hips = _joint(_body, "Hips", Vector3(0, 0.92, 0))
	_part(_hips, _box(Vector3(0.24, 0.2, 0.36)), Vector3(0, 0.02, 0), pants)
	_part(_hips, _box(Vector3(0.27, 0.07, 0.39)), Vector3(0, 0.1, 0), belt)

	_torso = _joint(_hips, "Torso", Vector3(0, 0.1, 0))
	_part(_torso, _box(Vector3(0.24, 0.24, 0.34)), Vector3(0, 0.14, 0), top)
	_part(_torso, _box(Vector3(0.28, 0.26, 0.5)), Vector3(0, 0.36, 0), top)
	_part(_torso, _cyl(0.06, 0.1), Vector3(0, 0.52, 0), skin)

	_head = _joint(_torso, "Head", Vector3(0, 0.55, 0))
	var skull := _part(_head, _sphere(0.13), Vector3(0, 0.13, 0), skin)
	skull.scale = Vector3(1.0, 1.15, 0.95)
	_part(_head, _box(Vector3(0.05, 0.05, 0.035)), Vector3(0.13, 0.11, 0), skin)
	_part(_head, _box(Vector3(0.02, 0.025, 0.03)), Vector3(0.118, 0.16, 0.048), dark)
	_part(_head, _box(Vector3(0.02, 0.025, 0.03)), Vector3(0.118, 0.16, -0.048), dark)
	if not bald:
		var cap := _part(_head, _sphere(0.138), Vector3(-0.03, 0.17, 0), hair)
		cap.scale = Vector3(1.0, 0.85, 1.0)
	if beard:
		_part(_head, _box(Vector3(0.09, 0.09, 0.17)), Vector3(0.08, 0.04, 0), hair)
	if band_color.a > 0.0:
		_part(_head, _cyl(0.142, 0.045), Vector3(0, 0.2, 0), _mat(band_color))

	var arm_f := _build_arm(0.3, top, skin, glove)
	_arm_f = arm_f[0]
	_elbow_f = arm_f[1]
	var arm_b := _build_arm(-0.3, top, skin, glove)
	_arm_b = arm_b[0]
	_elbow_b = arm_b[1]
	var leg_f := _build_leg(0.11, pants, skin)
	_leg_f = leg_f[0]
	_knee_f = leg_f[1]
	var leg_b := _build_leg(-0.11, pants, skin)
	_leg_b = leg_b[0]
	_knee_b = leg_b[1]

	_setup_model()
	_pose = _poses["idle"].duplicate()
	_apply_pose(_pose)


func _build_arm(z: float, sleeve: Material, skin: Material, glove: Material) -> Array:
	var shoulder := _joint(_torso, "Shoulder", Vector3(0, 0.44, z))
	_part(shoulder, _sphere(0.085), Vector3.ZERO, sleeve)
	_part(shoulder, _capsule(0.07, 0.32), Vector3(0, -0.15, 0), sleeve)
	var elbow := _joint(shoulder, "Elbow", Vector3(0, -0.3, 0))
	_part(elbow, _capsule(0.06, 0.3), Vector3(0, -0.14, 0), skin)
	_part(elbow, _sphere(0.078), Vector3(0, -0.3, 0), glove)
	return [shoulder, elbow]


func _build_leg(z: float, pants: Material, skin: Material) -> Array:
	var hip := _joint(_hips, "Leg", Vector3(0, 0, z))
	_part(hip, _capsule(0.095, 0.48), Vector3(0, -0.22, 0), pants)
	var knee := _joint(hip, "Knee", Vector3(0, -0.45, 0))
	_part(knee, _capsule(0.08, 0.47), Vector3(0, -0.22, 0), pants)
	_part(knee, _box(Vector3(0.25, 0.08, 0.12)), Vector3(0.06, -0.45, 0), skin)
	return [hip, knee]


func _joint(parent: Node3D, n: String, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = n
	j.position = pos
	parent.add_child(j)
	return j


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = pos
	m.material_override = mat
	m.visible = model_scene == null
	parent.add_child(m)
	return m


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.7
	return m


func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return s


func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c


func _cyl(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	return c
