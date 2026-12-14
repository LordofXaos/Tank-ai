extends Node3D

const TEAM_SIZE := 7
const HALF := 200.0   # половина стороны карты

# size - корпус (ширина, высота, длина), tur - башня, armor - [лоб корпуса, лоб башни, борт, корма]
const TANKS := [
	{"name": "БТ-7", "hp": 450, "pen": 75, "dmg": 80, "cd": 2.2, "speed": 17.0, "turn": 1.9, "tspeed": 2.2,
		"armor": [40, 45, 25, 20], "size": Vector3(2.5, 0.8, 4.6), "tur": Vector3(1.6, 0.7, 1.7), "tz": -0.4, "gun": 1.8, "cal": 0.09, "wheels": 4,
		"color": Color(0.27, 0.42, 0.2)},
	{"name": "Т-34-85", "hp": 750, "pen": 130, "dmg": 160, "cd": 4.5, "speed": 13.0, "turn": 1.5, "tspeed": 1.7,
		"armor": [90, 110, 60, 45], "size": Vector3(3.0, 1.0, 5.4), "tur": Vector3(2.1, 0.85, 2.3), "tz": -0.5, "gun": 3.0, "cal": 0.12, "wheels": 5,
		"color": Color(0.22, 0.36, 0.18)},
	{"name": "Шерман", "hp": 700, "pen": 125, "dmg": 140, "cd": 3.8, "speed": 12.0, "turn": 1.5, "tspeed": 2.0,
		"armor": [95, 100, 50, 40], "size": Vector3(2.8, 1.35, 5.2), "tur": Vector3(2.0, 0.85, 2.3), "tz": -0.1, "gun": 2.7, "cal": 0.11, "wheels": 6,
		"color": Color(0.36, 0.38, 0.2)},
	{"name": "Пантера", "hp": 850, "pen": 185, "dmg": 170, "cd": 4.8, "speed": 13.0, "turn": 1.3, "tspeed": 1.3,
		"armor": [140, 120, 50, 40], "size": Vector3(3.3, 1.1, 6.0), "tur": Vector3(2.0, 0.85, 2.5), "tz": 0.1, "gun": 4.3, "cal": 0.11, "wheels": 7,
		"color": Color(0.67, 0.57, 0.32)},
	{"name": "Тигр", "hp": 1100, "pen": 165, "dmg": 240, "cd": 6.0, "speed": 10.0, "turn": 1.1, "tspeed": 1.1,
		"armor": [120, 135, 85, 80], "size": Vector3(3.6, 1.2, 6.0), "tur": Vector3(2.5, 0.95, 2.5), "tz": 0.0, "gun": 4.0, "cal": 0.14, "wheels": 8,
		"color": Color(0.45, 0.46, 0.46)},
	{"name": "КВ-2", "hp": 1000, "pen": 110, "dmg": 500, "cd": 13.0, "speed": 7.5, "turn": 0.9, "tspeed": 0.7,
		"armor": [100, 110, 75, 70], "size": Vector3(3.4, 1.15, 6.0), "tur": Vector3(2.7, 1.9, 2.9), "tz": -0.3, "gun": 2.0, "cal": 0.3, "wheels": 6,
		"color": Color(0.2, 0.32, 0.17)},
	{"name": "ИС-2", "hp": 1150, "pen": 175, "dmg": 390, "cd": 9.5, "speed": 9.5, "turn": 1.1, "tspeed": 0.9,
		"armor": [120, 150, 90, 60], "size": Vector3(3.3, 1.1, 6.0), "tur": Vector3(2.3, 0.95, 2.7), "tz": -0.5, "gun": 4.4, "cal": 0.18, "wheels": 6,
		"color": Color(0.24, 0.33, 0.21)},
	{"name": "Маус", "hp": 2200, "pen": 200, "dmg": 420, "cd": 11.0, "speed": 5.5, "turn": 0.7, "tspeed": 0.6,
		"armor": [200, 230, 160, 130], "size": Vector3(4.2, 1.5, 7.6), "tur": Vector3(3.0, 1.35, 3.8), "tz": 0.9, "gun": 4.2, "cal": 0.22, "wheels": 9,
		"color": Color(0.55, 0.5, 0.38)},
]

class Tank extends CharacterBody3D:
	var team := 0
	var spec: Dictionary
	var hp := 0
	var max_hp := 0
	var reload := 0.0
	var turret: Node3D
	var gun: Node3D
	var muzzle: Marker3D
	var turret_shape: CollisionShape3D
	var turret_yaw := 0.0
	var stuck := 0.0
	var reverse := 0.0

static var selected := 1

var battle := false
var world: Node3D
var preview: Tank
var tanks: Array[Tank] = []
var player: Tank
var camera: Camera3D
var hud: Control
var materials := {}
var cam_yaw := 0.0
var cam_pitch := -0.12
var hangar_angle := 0.7
var sniper := false
var move_id := -1
var look_id := -1
var stick_origin := Vector2.ZERO
var stick := Vector2.ZERO
var message := ""
var message_time := 0.0
var result := ""

func _ready() -> void:
	randomize()
	_build_sky()
	camera = Camera3D.new()
	camera.far = 900
	add_child(camera)
	camera.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_hud)
	layer.add_child(hud)
	_open_hangar()
	# при проверке на сервере (без экрана) сразу запускаем бой
	if DisplayServer.get_name() == "headless":
		_start_battle()

# ---------- построение моделей ----------

func _mat(color: Color) -> StandardMaterial3D:
	if not materials.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.85
		materials[color] = m
	return materials[color]

func _part(parts: Dictionary, mesh: Mesh, color: Color, pos: Vector3, rot := Vector3.ZERO) -> void:
	if not parts.has(color):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		parts[color] = st
	var tool_ref: SurfaceTool = parts[color]
	tool_ref.append_from(mesh, 0, Transform3D(Basis.from_euler(rot), pos))

func _box(parts: Dictionary, size: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO) -> void:
	var m := BoxMesh.new()
	m.size = size
	_part(parts, m, color, pos, rot)

func _cyl(parts: Dictionary, radius: float, height: float, pos: Vector3, color: Color, rot := Vector3.ZERO, top := -1.0) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top < 0.0 else top
	m.height = height
	m.radial_segments = 10
	m.rings = 1
	_part(parts, m, color, pos, rot)

# склеивает все детали в несколько мешей (по цветам), чтобы телефон не тормозил
func _bake(parent: Node3D, parts: Dictionary) -> void:
	for color in parts:
		var tool_ref: SurfaceTool = parts[color]
		var mi := MeshInstance3D.new()
		mi.mesh = tool_ref.commit()
		mi.material_override = _mat(color)
		parent.add_child(mi)

func _make_tank(parent: Node3D, index: int, team: int, pos: Vector3, yaw: float) -> Tank:
	var s: Dictionary = TANKS[index]
	var size: Vector3 = s.size
	var tur: Vector3 = s.tur
	var tz: float = s.tz
	var gun_len: float = s.gun
	var cal: float = s.cal
	var wheels: int = s.wheels
	var color: Color = s.color
	if team == 1:
		color = color.lerp(Color(0.55, 0.15, 0.1), 0.35)
	var dark := Color(0.1, 0.1, 0.1)
	var metal := Color(0.22, 0.22, 0.23)
	var light := color.lightened(0.1)
	var shade := color.darkened(0.2)

	var t := Tank.new()
	t.team = team
	t.spec = s
	t.hp = s.hp
	t.max_hp = s.hp
	t.position = pos
	t.rotation.y = yaw
	t.turret_yaw = yaw
	parent.add_child(t)

	var hull_y := 0.55 + size.y / 2.0
	var hull_cs := CollisionShape3D.new()
	var hull_shape := BoxShape3D.new()
	hull_shape.size = size
	hull_cs.shape = hull_shape
	hull_cs.position.y = hull_y
	t.add_child(hull_cs)

	var h := {}
	var top := 0.55 + size.y
	_box(h, Vector3(size.x * 0.68, size.y, size.z * 0.86), Vector3(0, hull_y, 0), color)
	_box(h, Vector3(size.x, size.y * 0.4, size.z * 0.82), Vector3(0, top - size.y * 0.2, 0.05), color)
	# наклонный лоб и корма
	_box(h, Vector3(size.x * 0.96, 0.18, size.y * 1.3), Vector3(0, hull_y + size.y * 0.05, -size.z * 0.44), light, Vector3(0.75, 0, 0))
	_box(h, Vector3(size.x * 0.9, 0.15, size.y), Vector3(0, hull_y, size.z * 0.45), shade, Vector3(-1.0, 0, 0))
	for side in [-1.0, 1.0]:
		var x: float = side * (size.x / 2.0 - 0.2)
		# гусеницы
		_box(h, Vector3(0.62, 0.14, size.z * 0.86), Vector3(x, 0.07, 0), dark)
		_box(h, Vector3(0.62, 0.12, size.z * 0.98), Vector3(x, 0.98, 0), dark)
		for end in [-1.0, 1.0]:
			_box(h, Vector3(0.62, 0.12, 1.0), Vector3(x, 0.53, end * size.z * 0.475), dark, Vector3(end * 0.95, 0, 0))
		# катки
		var step := size.z * 0.82 / float(wheels)
		var radius := minf(0.43, step * 0.62)
		for i in wheels:
			var wz := -size.z * 0.41 + step * (i + 0.5)
			_cyl(h, radius, 0.5, Vector3(x + side * 0.02, radius + 0.08, wz), shade, Vector3(0, 0, PI / 2))
			_cyl(h, radius * 0.35, 0.58, Vector3(x + side * 0.04, radius + 0.08, wz), metal, Vector3(0, 0, PI / 2))
		# полки, ящики и фары
		_box(h, Vector3(0.66, 0.08, size.z), Vector3(x, 1.1, 0), shade)
		_box(h, Vector3(0.4, 0.25, 1.1), Vector3(x, 1.26, size.z * 0.2), light)
		_box(h, Vector3(0.18, 0.18, 0.12), Vector3(side * size.x * 0.3, top + 0.08, -size.z * 0.36), Color(0.9, 0.9, 0.75))
		_cyl(h, 0.14, 0.8, Vector3(side * size.x * 0.2, hull_y + 0.2, size.z * 0.5), metal, Vector3(PI / 2 - 0.4, 0, 0))
		if s.name == "БТ-7" or s.name == "Т-34-85" or s.name == "ИС-2":
			_cyl(h, 0.28, 1.2, Vector3(side * size.x * 0.4, top + 0.2, size.z * 0.3), shade, Vector3(PI / 2, 0, 0))
		if s.name == "Пантера" or s.name == "Тигр" or s.name == "Маус":
			_box(h, Vector3(0.08, 0.6, size.z * 0.8), Vector3(side * (size.x / 2.0 + 0.14), 1.1, 0), shade)
	# люки и решётки двигателя
	_cyl(h, 0.28, 0.08, Vector3(-size.x * 0.2, top + 0.04, -size.z * 0.3), shade)
	for i in 4:
		_box(h, Vector3(size.x * 0.5, 0.06, 0.14), Vector3(0, top + 0.03, size.z * 0.22 + i * 0.25), metal)
	_bake(t, h)

	var turret_y := top + tur.y / 2.0
	t.turret_shape = CollisionShape3D.new()
	var tur_shape := BoxShape3D.new()
	tur_shape.size = tur
	t.turret_shape.shape = tur_shape
	t.turret_shape.position = Vector3(0, turret_y, tz)
	t.add_child(t.turret_shape)

	t.turret = Node3D.new()
	t.turret.position = Vector3(0, turret_y, tz)
	t.add_child(t.turret)
	var u := {}
	_box(u, Vector3(tur.x * 0.82, tur.y, tur.z), Vector3.ZERO, light)
	_box(u, Vector3(tur.x, tur.y * 0.75, tur.z * 0.72), Vector3(0, -tur.y * 0.1, 0.05), light)
	_box(u, Vector3(tur.x * 0.7, tur.y * 0.65, 0.6), Vector3(0, -0.05, tur.z / 2.0 + 0.25), color)
	_cyl(u, 0.42, 0.35, Vector3(-tur.x * 0.22, tur.y / 2.0 + 0.15, tur.z * 0.15), color)
	_cyl(u, 0.3, 0.08, Vector3(-tur.x * 0.22, tur.y / 2.0 + 0.36, tur.z * 0.15), shade)
	_cyl(u, 0.25, 0.08, Vector3(tur.x * 0.22, tur.y / 2.0 + 0.04, 0), shade)
	_cyl(u, 0.02, 1.8, Vector3(tur.x * 0.33, tur.y / 2.0 + 0.9, tur.z * 0.4), dark)
	_box(u, Vector3(0.1, 0.14, 0.9), Vector3(tur.x * 0.2, tur.y / 2.0 + 0.3, -0.1), dark)
	# звезда у своих, крест у врагов
	for side in [-1.0, 1.0]:
		var mark := Color(0.85, 0.1, 0.08) if team == 0 else Color(0.95, 0.95, 0.95)
		var mx: float = side * (tur.x / 2.0 + 0.01)
		_box(u, Vector3(0.03, 0.5, 0.14), Vector3(mx, 0, 0.1), mark)
		_box(u, Vector3(0.03, 0.14, 0.5), Vector3(mx, 0, 0.1), mark)
	_bake(t.turret, u)

	t.gun = Node3D.new()
	t.gun.position = Vector3(0, 0, -tur.z / 2.0)
	t.turret.add_child(t.gun)
	var g := {}
	var along := Vector3(PI / 2, 0, 0)
	_box(g, Vector3(cal * 3.0 + 0.35, cal * 2.0 + 0.3, 0.45), Vector3(0, 0, -0.1), color)
	_cyl(g, cal * 0.95, gun_len * 0.4, Vector3(0, 0, -gun_len * 0.2), shade, along)
	_cyl(g, cal * 0.65, gun_len, Vector3(0, 0, -gun_len * 0.5), shade, along)
	if s.name != "БТ-7" and s.name != "Шерман":
		_cyl(g, cal * 1.05, 0.4, Vector3(0, 0, -gun_len + 0.1), metal, along)
	_bake(t.gun, g)
	t.muzzle = Marker3D.new()
	t.muzzle.position.z = -gun_len - 0.2
	t.gun.add_child(t.muzzle)
	return t

# ---------- карта и ангар ----------

func _build_sky() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 1.1
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.6, 0.74, 0.88)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.64, 0.7)
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)

func _collider(size: Vector3, pos: Vector3, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = yaw
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	world.add_child(body)

func _house(parts: Dictionary, pos: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var wall := Color(0.75, 0.68, 0.55)
	var roof := Color(0.5, 0.18, 0.12)
	var rot := Vector3(0, yaw, 0)
	_collider(Vector3(12, 6, 8), pos + Vector3(0, 3, 0), yaw)
	_box(parts, Vector3(12, 6, 8), pos + Vector3(0, 3, 0), wall, rot)
	var prism := PrismMesh.new()
	prism.size = Vector3(9, 3.5, 13)
	_part(parts, prism, roof, pos + Vector3(0, 7.75, 0), Vector3(0, yaw + PI / 2, 0))
	_box(parts, Vector3(1, 3, 1), pos + b * Vector3(3, 8, 0), Color(0.35, 0.3, 0.28), rot)
	for side in [-1.0, 1.0]:
		for x in [-4.0, 0.0, 4.0]:
			_box(parts, Vector3(1.6, 1.6, 0.1), pos + b * Vector3(x, 3.4, side * 4.05), Color(0.2, 0.3, 0.4), rot)
	_box(parts, Vector3(1.6, 2.4, 0.2), pos + b * Vector3(2, 1.2, 4.05), Color(0.35, 0.22, 0.12), rot)

func _tree(parts: Dictionary, pos: Vector3, scale_value: float) -> void:
	_collider(Vector3(0.8, 6, 0.8), pos + Vector3(0, 3, 0))
	_cyl(parts, 0.4, 3.0 * scale_value, pos + Vector3(0, 1.5 * scale_value, 0), Color(0.36, 0.24, 0.14))
	_cyl(parts, 2.6 * scale_value, 3.5 * scale_value, pos + Vector3(0, 4.2 * scale_value, 0), Color(0.14, 0.33, 0.15), Vector3.ZERO, 0.4)
	_cyl(parts, 1.9 * scale_value, 3.0 * scale_value, pos + Vector3(0, 6.2 * scale_value, 0), Color(0.18, 0.4, 0.18), Vector3.ZERO, 0.0)

func _rock(parts: Dictionary, pos: Vector3, size: Vector3, yaw: float) -> void:
	var grey := Color(0.45, 0.44, 0.42)
	_collider(size, pos + Vector3(0, size.y / 2.0, 0), yaw)
	_box(parts, size, pos + Vector3(0, size.y / 2.0, 0), grey, Vector3(0, yaw, 0))
	_box(parts, size * 0.65, pos + Vector3(0, size.y, 0), grey.lightened(0.1), Vector3(0.15, yaw + 0.6, 0.1))

func _build_map() -> void:
	_collider(Vector3(HALF * 2, 1, HALF * 2), Vector3(0, -0.55, 0))
	var p := {}
	_box(p, Vector3(HALF * 2, 1, HALF * 2), Vector3(0, -0.56, 0), Color(0.36, 0.49, 0.24))
	var road := Color(0.55, 0.47, 0.34)
	_box(p, Vector3(12, 0.04, HALF * 2), Vector3(0, -0.03, 0), road)
	_box(p, Vector3(HALF * 2, 0.04, 12), Vector3(0, -0.02, 0), road)
	for side in [-1.0, 1.0]:
		var stone := Color(0.4, 0.36, 0.3)
		_collider(Vector3(HALF * 2, 12, 4), Vector3(0, 6, side * HALF))
		_box(p, Vector3(HALF * 2, 12, 4), Vector3(0, 6, side * HALF), stone)
		_collider(Vector3(4, 12, HALF * 2), Vector3(side * HALF, 6, 0))
		_box(p, Vector3(4, 12, HALF * 2), Vector3(side * HALF, 6, 0), stone)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	# всё ставится парами, чтобы у команд были равные условия
	for side in [1.0, -1.0]:
		var turn := 0.0 if side > 0 else PI
		for spot in [Vector3(-28, 0, 18), Vector3(24, 0, 24), Vector3(-52, 0, 40), Vector3(45, 0, 55), Vector3(18, 0, 75)]:
			_house(p, spot * side, turn + spot.x * 0.01)
		# руины
		for spot in [Vector3(-95, 0, 20), Vector3(75, 0, 100), Vector3(-30, 0, 105)]:
			_collider(Vector3(16, 4, 2), spot * side + Vector3(0, 2, 0))
			_box(p, Vector3(16, 4, 2), spot * side + Vector3(0, 2, 0), Color(0.6, 0.36, 0.28))
	rng.seed = 77
	for i in 26:
		var pos := Vector3(rng.randf_range(-180, 180), 0, rng.randf_range(8, 135))
		var size := Vector3(rng.randf_range(4, 10), rng.randf_range(2.5, 5), rng.randf_range(4, 8))
		var yaw := rng.randf_range(0, TAU)
		if absf(pos.x) > 14.0:
			_rock(p, pos, size, yaw)
			_rock(p, -pos, size, yaw)
	for i in 80:
		var pos := Vector3(rng.randf_range(-190, 190), 0, rng.randf_range(10, 190))
		var k := rng.randf_range(0.8, 1.3)
		var spawn_zone := pos.z > 145.0 and absf(pos.x) < 85.0
		if absf(pos.x) > 14.0 and not spawn_zone:
			_tree(p, pos, k)
			_tree(p, -pos, k)
	_bake(world, p)

func _new_world() -> void:
	if world:
		world.queue_free()
	world = Node3D.new()
	add_child(world)

func _open_hangar() -> void:
	battle = false
	_new_world()
	var p := {}
	_box(p, Vector3(60, 1, 60), Vector3(0, -0.8, 0), Color(0.25, 0.25, 0.27))
	_cyl(p, 6.5, 0.3, Vector3(0, -0.15, 0), Color(0.4, 0.38, 0.34))
	_box(p, Vector3(60, 16, 1), Vector3(0, 7, -20), Color(0.33, 0.36, 0.4))
	for x in [-20.0, -10.0, 0.0, 10.0, 20.0]:
		_box(p, Vector3(1.2, 16, 1.2), Vector3(x, 7, -19), Color(0.2, 0.2, 0.22))
	_bake(world, p)
	_show_preview()

func _show_preview() -> void:
	if preview and is_instance_valid(preview):
		preview.queue_free()
	preview = _make_tank(world, selected, 0, Vector3.ZERO, hangar_angle)

func _start_battle() -> void:
	battle = true
	result = ""
	message_time = 0.0
	sniper = false
	move_id = -1
	look_id = -1
	stick = Vector2.ZERO
	cam_yaw = 0.0
	cam_pitch = -0.12
	_new_world()
	preview = null
	tanks.clear()
	_build_map()
	# у обеих команд одинаковый набор техники
	var lineup: Array[int] = []
	for i in TEAM_SIZE - 1:
		lineup.append(randi() % TANKS.size())
	lineup.insert(3, selected)
	for i in TEAM_SIZE:
		var x := (i - 3) * 22.0
		var mine := _make_tank(world, lineup[i], 0, Vector3(x, 0, 165), 0.0)
		var enemy := _make_tank(world, lineup[i], 1, Vector3(-x, 0, -165), PI)
		tanks.append(mine)
		tanks.append(enemy)
		if i == 3:
			player = mine

# ---------- бой ----------

func _ray(from: Vector3, to: Vector3, who: Tank) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [who.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

func _gun_ray(t: Tank, spread := 0.0) -> Dictionary:
	var dir := -t.muzzle.global_transform.basis.z
	dir += Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))
	# луч начинается у основания пушки, чтобы ствол не стрелял сквозь стены
	var from := t.gun.global_position
	return _ray(from, from + dir.normalized() * 450.0, t)

# Приведённая броня в точке попадания (мм) с учётом угла
func _armor(target: Tank, hit: Dictionary, dir: Vector3) -> float:
	var on_turret: bool = hit.shape == 1
	var basis_ref := target.turret.global_transform.basis if on_turret else target.global_transform.basis
	var normal: Vector3 = hit.normal
	var n := basis_ref.inverse() * normal
	var plates: Array = target.spec.armor
	var base: float = plates[2]                # борт
	if n.y > 0.7:
		base = 30.0                            # крыша
	elif n.z < -0.7:
		base = plates[1] if on_turret else plates[0]
	elif n.z > 0.7:
		base = plates[3]                       # корма
	var cos_a := absf(dir.normalized().dot(normal))
	if cos_a < 0.34:                           # угол больше 70° - рикошет
		return 999.0
	return base / cos_a

func _shoot(t: Tank, spread: float) -> void:
	if t.reload > 0.0 or t.hp <= 0:
		return
	var cd: float = t.spec.cd
	t.reload = cd
	var hit := _gun_ray(t, spread)
	var from := t.muzzle.global_position
	var end: Vector3 = from - t.muzzle.global_transform.basis.z * 300.0
	if hit:
		end = hit.position
	var cal: float = t.spec.cal
	_tracer(from, end, cal)
	_puff(from, 0.6 + cal * 5.0, Color(1.0, 0.7, 0.2), 0.12)
	if not hit:
		return
	_puff(end, 1.0 + cal * 4.0, Color(0.55, 0.5, 0.4), 0.3)
	if not (hit.collider is Tank):
		return
	var target: Tank = hit.collider
	if target.team == t.team or target.hp <= 0:
		return
	var armor := _armor(target, hit, end - t.gun.global_position)
	var pen: float = t.spec.pen
	if pen * randf_range(0.9, 1.1) < armor:
		if t == player:
			_say("Рикошет!" if armor > 900.0 else "Не пробил!")
		return
	var dmg: float = t.spec.dmg
	var dealt := int(dmg * randf_range(0.85, 1.15))
	target.hp = maxi(0, target.hp - dealt)
	if t == player:
		_say("Уничтожен!" if target.hp == 0 else "Пробитие! -%d" % dealt)
	if target.hp == 0:
		_destroy(target)

func _destroy(t: Tank) -> void:
	for child in t.find_children("*", "MeshInstance3D", true, false):
		child.material_override = _mat(Color(0.07, 0.06, 0.05))
	var top := t.position + Vector3(0, 2.5, 0)
	_puff(top, 5.0, Color(1.0, 0.5, 0.1), 0.5)
	for i in 4:
		_puff(top + Vector3(randf_range(-1, 1), 1.0 + i * 1.3, randf_range(-1, 1)), 2.0 + i * 0.5, Color(0.15, 0.15, 0.15), 2.0 + i)
	_check_end()

func _puff(pos: Vector3, size: float, color: Color, time: float) -> void:
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 8
	m.rings = 4
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat(color)
	mi.position = pos
	mi.scale = Vector3.ONE * size * 0.3
	world.add_child(mi)
	var tween := mi.create_tween()
	tween.tween_property(mi, "scale", Vector3.ONE * size, time)
	tween.tween_callback(mi.queue_free)

func _tracer(from: Vector3, to: Vector3, cal: float) -> void:
	var length := from.distance_to(to)
	if length < 0.5:
		return
	var m := BoxMesh.new()
	m.size = Vector3(cal, cal, length)
	var line := MeshInstance3D.new()
	line.mesh = m
	line.material_override = _mat(Color(1, 0.85, 0.3))
	world.add_child(line)
	line.look_at_from_position((from + to) / 2.0, to, Vector3.UP)
	var tween := line.create_tween()
	tween.tween_interval(0.08)
	tween.tween_callback(line.queue_free)

func _say(text: String) -> void:
	message = text
	message_time = 1.8

func _alive(team: int) -> int:
	var n := 0
	for t in tanks:
		if t.team == team and t.hp > 0:
			n += 1
	return n

func _check_end() -> void:
	if result != "":
		return
	if _alive(1) == 0:
		result = "ПОБЕДА!"
	elif _alive(0) == 0:
		result = "ПОРАЖЕНИЕ"

func _drive(t: Tank, forward: float, turn: float, delta: float) -> void:
	var turn_speed: float = t.spec.turn
	var speed: float = t.spec.speed
	t.rotation.y += turn * turn_speed * delta
	t.velocity = -t.global_transform.basis.z * forward * speed * (1.0 if forward > 0 else 0.5)
	t.move_and_slide()
	t.position.y = 0.0

func _aim(t: Tank, point: Vector3, delta: float) -> void:
	var d := point - t.turret.global_position
	var want := atan2(-d.x, -d.z)
	var tspeed: float = t.spec.tspeed
	t.turret_yaw = rotate_toward(t.turret_yaw, want, tspeed * delta)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	t.gun.rotation.x = clampf(pitch, -0.16, 0.35)

func _blocked(t: Tank, angle: float) -> bool:
	var from := t.position + Vector3(0, 1.2, 0)
	var dir := -t.global_transform.basis.z.rotated(Vector3.UP, angle)
	return not _ray(from, from + dir * 14.0, t).is_empty()

func _bot(t: Tank, delta: float) -> void:
	var target: Tank = null
	var best := INF
	for other in tanks:
		if other.team != t.team and other.hp > 0:
			var dist := t.position.distance_to(other.position)
			if dist < best:
				best = dist
				target = other
	if target == null:
		return
	var point := target.position + Vector3(0, 1.4, 0)
	var sight := _ray(t.turret.global_position, point, t)
	var visible_target: bool = not sight.is_empty() and sight.collider == target
	_aim(t, point, delta)

	var forward := 1.0
	var d := target.position - t.position
	var turn := clampf(wrapf(atan2(-d.x, -d.z) - t.rotation.y, -PI, PI) * 2.0, -1.0, 1.0)
	if visible_target and best < 75.0:
		forward = 0.0
	elif _blocked(t, 0.0) or _blocked(t, 0.3) or _blocked(t, -0.3):
		turn = 1.0 if _blocked(t, -0.7) else -1.0
		forward = 0.6
	if t.reverse > 0.0:
		t.reverse -= delta
		forward = -1.0
		turn = 1.0
	_drive(t, forward, turn, delta)
	if forward > 0.0 and t.get_real_velocity().length() < 1.0:
		t.stuck += delta
		if t.stuck > 1.0:
			t.stuck = 0.0
			t.reverse = 1.6
	else:
		t.stuck = 0.0

	if visible_target and best < 180.0 and t.reload <= 0.0:
		var to_point := (point - t.gun.global_position).normalized()
		if to_point.dot(-t.gun.global_transform.basis.z) > 0.997:
			_shoot(t, 0.018)
			t.reload += randf_range(0.5, 2.0)

func _camera_dir() -> Vector3:
	return Basis.from_euler(Vector3(cam_pitch, cam_yaw, 0)) * Vector3.FORWARD

func _update_camera() -> void:
	var dir := _camera_dir()
	var focus := player.position + Vector3(0, 4.0, 0)
	var scoped := sniper and player.hp > 0
	if scoped:
		camera.fov = 22
		camera.position = player.gun.global_position + Vector3(0, 0.5, 0)
	else:
		camera.fov = 70
		var want := focus - dir * 14.0 + Vector3(0, 1.5, 0)
		var wall := _ray(focus, want, player)
		if wall and not (wall.collider is Tank):
			var p: Vector3 = wall.position
			want = p.lerp(focus, 0.1)
		camera.position = want
	camera.rotation = Vector3(cam_pitch, cam_yaw, 0)
	player.turret.visible = not scoped

func _physics_process(delta: float) -> void:
	message_time -= delta
	if not battle:
		hangar_angle += delta * 0.35
		preview.rotation.y = hangar_angle
		camera.fov = 55
		camera.position = Vector3(0, 5.0, 12.5)
		camera.rotation = Vector3(-0.24, 0, 0)
	else:
		_update_camera()
		for t in tanks:
			t.reload -= delta
			if result == "" and t.hp > 0:
				if t == player:
					_drive(t, -stick.y, -stick.x, delta)
					var from := camera.global_position
					var far := from + _camera_dir() * 400.0
					var hit := _ray(from, far, t)
					var point: Vector3 = far
					if hit:
						point = hit.position
					_aim(t, point, delta)
				else:
					_bot(t, delta)
			t.turret.rotation.y = t.turret_yaw - t.rotation.y
			t.turret_shape.rotation.y = t.turret.rotation.y
	hud.queue_redraw()

# ---------- управление ----------

func _fire_pos() -> Vector2:
	return hud.size - Vector2(160, 170)

func _zoom_pos() -> Vector2:
	return hud.size - Vector2(160, 350)

func _prev_rect() -> Rect2:
	return Rect2(hud.size.x / 2.0 - 320, hud.size.y - 125, 120, 95)

func _next_rect() -> Rect2:
	return Rect2(hud.size.x / 2.0 + 200, hud.size.y - 125, 120, 95)

func _fight_rect() -> Rect2:
	return Rect2(hud.size.x / 2.0 - 170, hud.size.y - 125, 340, 95)

func _back_rect() -> Rect2:
	return Rect2(hud.size.x / 2.0 - 160, 130, 320, 80)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not battle:
			if event.pressed:
				if _prev_rect().has_point(event.position):
					selected = (selected + TANKS.size() - 1) % TANKS.size()
					_show_preview()
				elif _next_rect().has_point(event.position):
					selected = (selected + 1) % TANKS.size()
					_show_preview()
				elif _fight_rect().has_point(event.position):
					_start_battle()
			return
		if event.pressed:
			if (result != "" or player.hp <= 0) and _back_rect().has_point(event.position):
				tanks.clear()
				_open_hangar()
			elif event.position.distance_to(_fire_pos()) < 90:
				_shoot(player, 0.004 if sniper else 0.01)
				if look_id == -1:
					look_id = event.index
			elif event.position.distance_to(_zoom_pos()) < 70:
				sniper = not sniper
			elif event.position.x < hud.size.x * 0.4:
				move_id = event.index
				stick_origin = event.position
			else:
				look_id = event.index
		else:
			if event.index == move_id:
				move_id = -1
				stick = Vector2.ZERO
			if event.index == look_id:
				look_id = -1
	elif event is InputEventScreenDrag and battle:
		if event.index == move_id:
			stick = ((event.position - stick_origin) / 100.0).limit_length(1.0)
		elif event.index == look_id:
			var sens := 0.0012 if sniper else 0.004
			cam_yaw -= event.relative.x * sens
			cam_pitch = clampf(cam_pitch - event.relative.y * sens, -0.45, 0.3)

# ---------- интерфейс ----------

func _text(text: String, pos: Vector2, size: int, color := Color.WHITE, centered := true) -> void:
	var font := ThemeDB.fallback_font
	var p := pos
	if centered:
		p.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0
	hud.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color.BLACK)
	hud.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _button(rect: Rect2, text: String, color: Color) -> void:
	hud.draw_rect(rect, color)
	hud.draw_rect(rect, Color.WHITE, false, 3)
	_text(text, rect.get_center() + Vector2(0, 14), 38)

func _draw_hangar() -> void:
	var s: Dictionary = TANKS[selected]
	var cx := hud.size.x / 2.0
	_text("АНГАР", Vector2(cx, 45), 34, Color.ORANGE)
	_text("%s  (%d/%d)" % [s.name, selected + 1, TANKS.size()], Vector2(cx, 100), 48)
	hud.draw_rect(Rect2(20, 130, 330, 370), Color(0, 0, 0, 0.55))
	var armor: Array = s.armor
	var rows := [
		["Прочность", float(s.hp) / 2200.0, str(s.hp)],
		["Урон", float(s.dmg) / 500.0, str(s.dmg)],
		["Пробитие", float(s.pen) / 200.0, "%d мм" % s.pen],
		["Перезарядка", float(s.cd) / 13.0, "%.1f с" % s.cd],
		["Скорость", float(s.speed) / 17.0, "%d" % int(s.speed * 3.6)],
		["Лоб башни", float(armor[1]) / 230.0, "%d мм" % armor[1]],
		["Борт", float(armor[2]) / 160.0, "%d мм" % armor[2]],
	]
	for i in rows.size():
		var y := 160.0 + i * 50.0
		var share: float = rows[i][1]
		_text(rows[i][0], Vector2(35, y), 22, Color.WHITE, false)
		_text(rows[i][2], Vector2(250, y), 22, Color.YELLOW, false)
		hud.draw_rect(Rect2(35, y + 10, 300, 8), Color(1, 1, 1, 0.2))
		hud.draw_rect(Rect2(35, y + 10, 300 * share, 8), Color.ORANGE)
	_button(_prev_rect(), "<", Color(0, 0, 0, 0.6))
	_button(_next_rect(), ">", Color(0, 0, 0, 0.6))
	_button(_fight_rect(), "В БОЙ!", Color(0.8, 0.3, 0.05, 0.95))

func _draw_minimap() -> void:
	var side := 200.0
	var origin := Vector2(hud.size.x - side - 20, 20)
	hud.draw_rect(Rect2(origin, Vector2(side, side)), Color(0, 0, 0, 0.45))
	for t in tanks:
		if t.hp <= 0:
			continue
		var p := origin + Vector2(t.position.x + HALF, t.position.z + HALF) * side / (HALF * 2.0)
		if t == player:
			var look := Vector2(-sin(cam_yaw), -cos(cam_yaw))
			hud.draw_line(p, p + look * 22.0, Color.WHITE, 2)
			hud.draw_circle(p, 6, Color.WHITE)
		else:
			hud.draw_circle(p, 5, Color.GREEN if t.team == 0 else Color.RED)

func _draw_hud() -> void:
	if not battle:
		_draw_hangar()
		return
	var s := hud.size
	var center := s / 2.0
	_text("Свои %d : %d Враги" % [_alive(0), _alive(1)], Vector2(center.x, 40), 32)
	_text("%s   %d / %d" % [player.spec.name, player.hp, player.max_hp], Vector2(30, 40), 28, Color.WHITE, false)
	hud.draw_rect(Rect2(30, 55, 300, 14), Color(0, 0, 0, 0.5))
	hud.draw_rect(Rect2(30, 55, 300.0 * player.hp / player.max_hp, 14), Color.GREEN)
	_draw_minimap()

	for t in tanks:
		var top := t.position + Vector3(0, 5.0, 0)
		if t != player and t.hp > 0 and not camera.is_position_behind(top):
			var p := camera.unproject_position(top)
			var c := Color.GREEN if t.team == 0 else Color.RED
			_text(t.spec.name, p - Vector2(0, 6), 18, c)
			hud.draw_rect(Rect2(p - Vector2(35, 0), Vector2(70.0 * t.hp / t.max_hp, 6)), c)

	hud.draw_arc(center, 4, 0, TAU, 12, Color.WHITE, 2)
	if player.hp > 0:
		# кружок показывает, куда реально смотрит пушка
		var hit := _gun_ray(player)
		var point := player.muzzle.global_position - player.muzzle.global_transform.basis.z * 200.0
		if hit:
			point = hit.position
		var color := Color.WHITE
		var label := ""
		if hit and hit.collider is Tank:
			var target: Tank = hit.collider
			if target.team != player.team and target.hp > 0:
				var armor := _armor(target, hit, point - player.gun.global_position)
				var pen: float = player.spec.pen
				if armor <= pen * 0.9:
					color = Color.GREEN
				elif armor <= pen * 1.1:
					color = Color.YELLOW
				else:
					color = Color.RED
				label = "рикошет" if armor > 900.0 else "%d мм" % int(armor)
		if not camera.is_position_behind(point):
			var p := camera.unproject_position(point)
			hud.draw_arc(p, 26, 0, TAU, 40, color, 4)
			hud.draw_circle(p, 5, color)
			if label != "":
				_text(label, p + Vector2(0, 55), 24, color)

	if message_time > 0.0:
		_text(message, Vector2(center.x, s.y * 0.3), 40, Color.ORANGE)

	var origin := stick_origin if move_id != -1 else Vector2(180, s.y - 180)
	hud.draw_circle(origin, 100, Color(1, 1, 1, 0.15))
	hud.draw_circle(origin + stick * 100.0, 40, Color(1, 1, 1, 0.5))
	var can_fire := player.reload <= 0.0
	hud.draw_circle(_fire_pos(), 90, Color(0.9, 0.2, 0.1, 0.8) if can_fire else Color(0.3, 0.3, 0.3, 0.7))
	_text("ОГОНЬ" if can_fire else "%.1f" % player.reload, _fire_pos() + Vector2(0, 12), 32)
	if not can_fire:
		var cd: float = player.spec.cd
		hud.draw_arc(_fire_pos(), 90, -PI / 2, -PI / 2 + TAU * clampf(1.0 - player.reload / cd, 0.0, 1.0), 48, Color.ORANGE, 8)
	hud.draw_circle(_zoom_pos(), 65, Color(0, 0, 0, 0.45))
	_text("ПРИЦЕЛ", _zoom_pos() + Vector2(0, 8), 22)

	if result != "":
		_text(result, center + Vector2(0, -60), 80, Color.YELLOW)
	if result != "" or player.hp <= 0:
		_button(_back_rect(), "В АНГАР", Color(0.8, 0.3, 0.05, 0.95))
