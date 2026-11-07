class_name HeadIdle
extends RefCounted
## Moves a model's head the way a person does while waiting: mostly still,
## with a slow sway and breathing, and every few seconds a glance somewhere
## (to the side, down, back to the front) followed by a settle.

var skel: Skeleton3D
var model: Node3D
var head := -1
var neck := -1
var chest := -1
var rng := RandomNumberGenerator.new()
var t := 0.0
var seed_offset := 0.0
var next_glance := 0.0
# Current and target look angles in degrees: x = pitch (down +), y = yaw (left +), z = tilt.
var look := Vector3.ZERO
var target := Vector3.ZERO
var speed := 2.0

func _init(s: Skeleton3D, m: Node3D, index: int) -> void:
	skel = s
	model = m
	rng.seed = 1234 + index * 977
	seed_offset = index * 3.7
	head = _find(["head", "mixamorig_Head", "mixamorig:Head", "Head"])
	neck = _find(["neck", "mixamorig_Neck", "mixamorig:Neck", "Neck"])
	chest = _find(["mixamorig_Spine2", "mixamorig:Spine2", "chest", "torso"])
	next_glance = rng.randf_range(0.8, 2.5)

func _find(names: Array) -> int:
	for n in names:
		var b := skel.find_bone(n)
		if b >= 0:
			return b
	return -1

## Head bone height in the model's own units.
func head_height() -> float:
	if head < 0:
		return 1.0
	return (_skel_space() * skel.get_bone_global_rest(head)).origin.y

## Skeleton space -> model space.
func _skel_space() -> Transform3D:
	var xf := Transform3D()
	var cur: Node = skel
	while cur != null and cur != model:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

func update(delta: float) -> void:
	t += delta
	next_glance -= delta
	if next_glance <= 0.0:
		_pick_glance()
	# Ease toward the target; the speed varies so moves don't all feel the same.
	look = look.lerp(target, 1.0 - exp(-speed * delta))

	# Small, never-repeating drift on top of the glance.
	var k := t + seed_offset
	var drift := Vector3(
		sin(k * 0.53) * 1.2 + sin(k * 1.31) * 0.4,
		sin(k * 0.37) * 1.8 + sin(k * 0.91) * 0.5,
		sin(k * 0.29) * 1.0)
	var angles := look + drift
	var breath := sin(k * 1.6) * 1.1

	if chest >= 0:
		_turn(chest, Vector3(-breath, angles.y * 0.1, 0))
	if neck >= 0:
		_turn(neck, angles * 0.4)
		_turn(head, angles * 0.6 + Vector3(breath * 0.6, 0, 0))
	elif head >= 0:
		_turn(head, angles + Vector3(breath * 0.6, 0, 0))

func _pick_glance() -> void:
	var r := rng.randf()
	if r < 0.35:
		# Look off to one side, as if something caught their eye.
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		target = Vector3(rng.randf_range(-4, 6), side * rng.randf_range(18, 32), side * rng.randf_range(-2, 5))
		speed = rng.randf_range(3.0, 5.0)
	elif r < 0.5:
		# Glance down, then back up later.
		target = Vector3(rng.randf_range(10, 16), rng.randf_range(-8, 8), rng.randf_range(-3, 3))
		speed = rng.randf_range(1.5, 2.5)
	elif r < 0.62:
		# Head tilt / neck stretch.
		target = Vector3(rng.randf_range(-6, 2), rng.randf_range(-6, 6), rng.randf_range(-10, 10))
		speed = rng.randf_range(1.2, 2.0)
	else:
		# Back to looking ahead, toward the camera.
		target = Vector3(rng.randf_range(-2, 3), rng.randf_range(-5, 5), rng.randf_range(-2, 2))
		speed = rng.randf_range(1.5, 3.0)
	next_glance = rng.randf_range(1.2, 4.0)

## Rotates a bone away from its rest pose by pitch/yaw/tilt in degrees,
## measured around the model's up/side/forward axes.
func _turn(b: int, deg: Vector3) -> void:
	var to_skel := _skel_space().basis.orthonormalized().inverse()
	var model_rot := Basis(Vector3.UP, deg_to_rad(deg.y)) \
		* Basis(Vector3.RIGHT, deg_to_rad(deg.x)) \
		* Basis(Vector3.BACK, deg_to_rad(deg.z))
	var skel_rot := to_skel.inverse() * model_rot * to_skel
	# Turn in the parent's current frame so motion stacks down the chain.
	var parent := skel.get_bone_parent(b)
	var parent_rest_global := skel.get_bone_global_rest(parent).basis.orthonormalized() if parent >= 0 else Basis()
	var rest_local := skel.get_bone_rest(b).basis.orthonormalized()
	var rest_global := parent_rest_global * rest_local
	var new_global := skel_rot * rest_global
	var local := parent_rest_global.inverse() * new_global
	skel.set_bone_pose_rotation(b, local.get_rotation_quaternion())
