@tool
extends Node3D
## Builds the arena: a stone courtyard at dusk with lanterns and distant mountains.

const PLATFORM_HALF_WIDTH := 10.5


func _ready() -> void:
	_build()


func _build() -> void:
	var old := get_node_or_null("Generated")
	if old != null:
		remove_child(old)
		old.queue_free()
	var root := Node3D.new()
	root.name = "Generated"
	add_child(root)

	_build_environment(root)
	_build_ground(root)
	_build_backdrop(root)
	for x in [-PLATFORM_HALF_WIDTH, PLATFORM_HALF_WIDTH]:
		for z in [-3.6, 3.6]:
			_lantern(root, Vector3(x, 0, z))


func _build_environment(root: Node3D) -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.18, 0.4)
	sky_mat.sky_horizon_color = Color(0.98, 0.56, 0.36)
	sky_mat.ground_horizon_color = Color(0.55, 0.35, 0.3)
	sky_mat.ground_bottom_color = Color(0.1, 0.08, 0.1)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.85, 0.55, 0.45)
	env.fog_density = 0.006

	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.8, 0.62)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-30, -35, 0)
	root.add_child(sun)


func _build_ground(root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Floor"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 40)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	root.add_child(body)

	_box(root, Vector3(120, 0.1, 80), Vector3(0, -0.1, 0), _mat(Color(0.32, 0.29, 0.27)))

	# Tiled fighting platform.
	var tile_a := _mat(Color(0.62, 0.58, 0.52))
	var tile_b := _mat(Color(0.55, 0.5, 0.45))
	var size := 1.5
	var cols := int(PLATFORM_HALF_WIDTH * 2.0 / size)
	for i in cols:
		for j in 5:
			var x := -PLATFORM_HALF_WIDTH + size * (i + 0.5)
			var z := -3.75 + size * (j + 0.5)
			_box(root, Vector3(size - 0.04, 0.1, size - 0.04), Vector3(x, -0.05, z), tile_a if (i + j) % 2 == 0 else tile_b)
	var trim := _mat(Color(0.25, 0.2, 0.18))
	_box(root, Vector3(PLATFORM_HALF_WIDTH * 2.0 + 0.6, 0.14, 0.3), Vector3(0, -0.04, 3.9), trim)
	_box(root, Vector3(PLATFORM_HALF_WIDTH * 2.0 + 0.6, 0.14, 0.3), Vector3(0, -0.04, -3.9), trim)


func _build_backdrop(root: Node3D) -> void:
	var lacquer := _mat(Color(0.55, 0.12, 0.08))
	var wood := _mat(Color(0.18, 0.12, 0.1))
	var stone := _mat(Color(0.4, 0.37, 0.35))

	# Colonnade behind the platform.
	for i in 9:
		var x := -20.0 + i * 5.0
		var col := _mesh(root, _cyl(0.35, 5.0), Vector3(x, 2.5, -8.0), lacquer)
		col.name = "Pillar"
		_box(root, Vector3(1.0, 0.4, 1.0), Vector3(x, 0.2, -8.0), stone)
	_box(root, Vector3(44, 0.5, 1.2), Vector3(0, 5.2, -8.0), wood)
	_box(root, Vector3(46, 0.25, 2.0), Vector3(0, 5.55, -8.0), wood)

	# Low wall further back.
	_box(root, Vector3(70, 1.4, 0.6), Vector3(0, 0.7, -11.0), stone)

	# Distant mountains.
	var rock := _mat(Color(0.25, 0.18, 0.28))
	var peaks := [[-45.0, 22.0, 18.0], [-20.0, 30.0, 26.0], [8.0, 26.0, 20.0], [35.0, 34.0, 28.0], [60.0, 20.0, 16.0]]
	for p in peaks:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = p[2]
		cone.height = p[1]
		_mesh(root, cone, Vector3(p[0], p[1] / 2.0 - 1.0, -70.0), rock)


func _lantern(root: Node3D, pos: Vector3) -> void:
	var stone := _mat(Color(0.45, 0.42, 0.4))
	var glow := _mat(Color(1.0, 0.7, 0.35))
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.6, 0.25)
	glow.emission_energy_multiplier = 3.0
	_box(root, Vector3(0.5, 0.2, 0.5), pos + Vector3(0, 0.1, 0), stone)
	_mesh(root, _cyl(0.1, 1.0), pos + Vector3(0, 0.7, 0), stone)
	_box(root, Vector3(0.35, 0.35, 0.35), pos + Vector3(0, 1.35, 0), glow)
	_box(root, Vector3(0.6, 0.12, 0.6), pos + Vector3(0, 1.6, 0), stone)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.65, 0.35)
	light.light_energy = 1.5
	light.omni_range = 5.0
	light.position = pos + Vector3(0, 1.35, 0)
	root.add_child(light)


func _box(root: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(root, b, pos, mat)


func _mesh(root: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = pos
	m.material_override = mat
	root.add_child(m)
	return m


func _cyl(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	return c


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m
