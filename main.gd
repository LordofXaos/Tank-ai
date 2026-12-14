extends Node3D

const TEAM_SIZE := 7
const PEN := 115.0        # пробитие пушки, мм
const DAMAGE := 100
const RELOAD := 3.5

class Tank extends CharacterBody3D:
	var team := 0
	var hp := 400
	var reload := 0.0
	var turret: Node3D
	var gun: Node3D
	var muzzle: Marker3D
	var turret_shape: CollisionShape3D
	var turret_yaw := 0.0
	var stuck := 0.0
	var reverse := 0.0

var tanks: Array[Tank] = []
var player: Tank
var camera: Camera3D
var hud: Control
var cam_yaw := 0.0
var cam_pitch := -0.12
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
	_build_world()
	for i in TEAM_SIZE:
		var x := (i - 3) * 14.0
		_spawn(0, Vector3(x, 0, 65), 0.0)
		_spawn(1, Vector3(x, 0, -65), PI)
	player = tanks[6]  # центр своей команды
	camera = Camera3D.new()
	camera.far = 600
	add_child(camera)
	camera.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_hud)
	layer.add_child(hud)

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m

func _mesh(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = _mat(color)
	mi.position = pos
	parent.add_child(mi)
	return mi

func _block(size: Vector3, pos: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	add_child(body)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	_mesh(body, size, Vector3.ZERO, color)

func _build_world() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.72, 0.9)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.environment = e
	add_child(env)
	_block(Vector3(180, 1, 180), Vector3(0, -0.55, 0), Color(0.36, 0.48, 0.25))
	for side in [-1.0, 1.0]:
		_block(Vector3(180, 6, 2), Vector3(0, 3, side * 90), Color(0.4, 0.35, 0.3))
		_block(Vector3(2, 6, 180), Vector3(side * 90, 3, 0), Color(0.4, 0.35, 0.3))
	# дома и камни, симметрично для обеих команд
	for p in [Vector3(-55, 0, 25), Vector3(-20, 0, 15), Vector3(25, 0, 30), Vector3(55, 0, 8), Vector3(0, 0, 42)]:
		_block(Vector3(12, 5, 7), p + Vector3(0, 2.5, 0), Color(0.62, 0.55, 0.45))
		_block(Vector3(12, 5, 7), Vector3(-p.x, 2.5, -p.z), Color(0.62, 0.55, 0.45))

func _spawn(team: int, pos: Vector3, yaw: float) -> void:
	var t := Tank.new()
	t.team = team
	t.position = pos
	t.rotation.y = yaw
	t.turret_yaw = yaw
	add_child(t)
	var color := Color(0.25, 0.4, 0.2) if team == 0 else Color(0.55, 0.22, 0.18)

	var hull_cs := CollisionShape3D.new()
	var hull := BoxShape3D.new()
	hull.size = Vector3(3.2, 1.2, 5.0)
	hull_cs.shape = hull
	hull_cs.position.y = 0.8
	t.add_child(hull_cs)
	_mesh(t, Vector3(2.4, 1.0, 5.0), Vector3(0, 0.9, 0), color)
	_mesh(t, Vector3(0.6, 0.9, 5.2), Vector3(-1.4, 0.5, 0), Color(0.12, 0.12, 0.12))
	_mesh(t, Vector3(0.6, 0.9, 5.2), Vector3(1.4, 0.5, 0), Color(0.12, 0.12, 0.12))

	t.turret_shape = CollisionShape3D.new()
	var tur := BoxShape3D.new()
	tur.size = Vector3(2.0, 0.9, 2.4)
	t.turret_shape.shape = tur
	t.turret_shape.position.y = 1.85
	t.add_child(t.turret_shape)

	t.turret = Node3D.new()
	t.turret.position.y = 1.85
	t.add_child(t.turret)
	_mesh(t.turret, Vector3(2.0, 0.9, 2.4), Vector3.ZERO, color.lightened(0.1))
	t.gun = Node3D.new()
	t.gun.position = Vector3(0, 0, -1.0)
	t.turret.add_child(t.gun)
	_mesh(t.gun, Vector3(0.25, 0.25, 3.0), Vector3(0, 0, -1.5), color.darkened(0.2))
	t.muzzle = Marker3D.new()
	t.muzzle.position.z = -3.1
	t.gun.add_child(t.muzzle)
	tanks.append(t)

func _ray(from: Vector3, to: Vector3, who: Tank) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [who.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

func _gun_ray(t: Tank, spread := 0.0) -> Dictionary:
	var dir := -t.muzzle.global_transform.basis.z
	dir += Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))
	# луч начинается внутри башни, чтобы ствол не стрелял сквозь стены
	var from := t.gun.global_position
	return _ray(from, from + dir.normalized() * 250.0, t)

# Приведённая броня в точке попадания (мм) с учётом угла
func _armor(target: Tank, hit: Dictionary, dir: Vector3) -> float:
	var on_turret: bool = hit.shape == 1
	var basis_ref := target.turret.global_transform.basis if on_turret else target.global_transform.basis
	var normal: Vector3 = hit.normal
	var n := basis_ref.inverse() * normal
	var base := 70.0                       # борт
	if n.y > 0.7:
		base = 30.0                        # крыша
	elif n.z < -0.7:
		base = 140.0 if on_turret else 100.0  # лоб
	elif n.z > 0.7:
		base = 45.0                        # корма
	var cos_a := absf(dir.normalized().dot(normal))
	if cos_a < 0.34:                       # угол больше 70° - рикошет
		return 999.0
	return base / cos_a

func _shoot(t: Tank, spread: float) -> void:
	if t.reload > 0.0 or t.hp <= 0:
		return
	t.reload = RELOAD
	var hit := _gun_ray(t, spread)
	var from := t.muzzle.global_position
	var end: Vector3 = hit.position if hit else from - t.muzzle.global_transform.basis.z * 150.0
	_tracer(from, end)
	if not hit or not (hit.collider is Tank):
		return
	var target: Tank = hit.collider
	if target.team == t.team or target.hp <= 0:
		return
	var armor := _armor(target, hit, end - t.gun.global_position)
	if PEN * randf_range(0.9, 1.1) < armor:
		if t == player:
			_say("Рикошет!" if armor > 900.0 else "Не пробил!")
		return
	target.hp -= int(DAMAGE * randf_range(0.8, 1.2))
	if t == player:
		_say("Уничтожен!" if target.hp <= 0 else "Пробитие!")
	if target.hp <= 0:
		target.hp = 0
		for child in target.find_children("*", "MeshInstance3D", true, false):
			child.material_override = _mat(Color(0.08, 0.08, 0.08))
		_check_end()

func _tracer(from: Vector3, to: Vector3) -> void:
	if from.distance_to(to) < 0.5:
		return
	var line := _mesh(self, Vector3(0.12, 0.12, from.distance_to(to)), (from + to) / 2.0, Color(1, 0.8, 0.2))
	line.look_at(to, Vector3.UP)
	get_tree().create_timer(0.08).timeout.connect(line.queue_free)

func _say(text: String) -> void:
	message = text
	message_time = 1.5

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
	t.rotation.y += turn * 1.4 * delta
	t.velocity = -t.global_transform.basis.z * forward * (10.0 if forward > 0 else 5.0)
	t.move_and_slide()
	t.position.y = 0.0

func _aim(t: Tank, point: Vector3, delta: float) -> void:
	var d := point - t.turret.global_position
	var want := atan2(-d.x, -d.z)
	t.turret_yaw = rotate_toward(t.turret_yaw, want, 1.6 * delta)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	t.gun.rotation.x = clampf(pitch, -0.14, 0.3)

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
	var point := target.position + Vector3(0, 1.2, 0)
	var sight := _ray(t.turret.global_position, point, t)
	var visible_target: bool = sight and sight.collider == target
	_aim(t, point, delta)

	var forward := 1.0
	var d := target.position - t.position
	var turn := clampf(wrapf(atan2(-d.x, -d.z) - t.rotation.y, -PI, PI) * 2.0, -1.0, 1.0)
	var nose := t.position + Vector3(0, 1, 0)
	var ahead := _ray(nose, nose - t.global_transform.basis.z * 9.0, t)
	if visible_target and best < 45.0:
		forward = 0.0
	elif ahead:
		turn = 1.0 if t.get_instance_id() % 2 == 0 else -1.0
		forward = 0.5
	if t.reverse > 0.0:
		t.reverse -= delta
		forward = -1.0
		turn = 1.0
	_drive(t, forward, turn, delta)
	if forward > 0.0 and t.get_real_velocity().length() < 1.0:
		t.stuck += delta
		if t.stuck > 1.0:
			t.stuck = 0.0
			t.reverse = 1.3
	else:
		t.stuck = 0.0

	if visible_target and best < 110.0:
		var to_point := (point - t.gun.global_position).normalized()
		if to_point.dot(-t.gun.global_transform.basis.z) > 0.995:
			if t.reload <= 0.0:
				_shoot(t, 0.02)
				t.reload = RELOAD + randf_range(0.5, 2.0)

func _camera_dir() -> Vector3:
	return Basis.from_euler(Vector3(cam_pitch, cam_yaw, 0)) * Vector3.FORWARD

func _update_camera() -> void:
	var dir := _camera_dir()
	var focus := player.position + Vector3(0, 3.0, 0)
	if sniper and player.hp > 0:
		camera.fov = 25
		camera.position = player.gun.global_position + Vector3(0, 0.5, 0)
	else:
		camera.fov = 70
		var want := focus - dir * 11.0 + Vector3(0, 1.0, 0)
		var wall := _ray(focus, want, player)
		if wall and not (wall.collider is Tank):
			var p: Vector3 = wall.position
			want = p.lerp(focus, 0.1)
		camera.position = want
	camera.rotation = Vector3(cam_pitch, cam_yaw, 0)
	# свой танк не должен закрывать обзор в прицеле
	player.turret.visible = not (sniper and player.hp > 0)

func _physics_process(delta: float) -> void:
	message_time -= delta
	_update_camera()
	for t in tanks:
		t.reload -= delta
		if result == "" and t.hp > 0:
			if t == player:
				_drive(t, -stick.y, -stick.x, delta)
				var from := camera.global_position
				var far := from + _camera_dir() * 200.0
				var hit := _ray(from, far, t)
				var point: Vector3 = hit.position if hit else far
				_aim(t, point, delta)
			else:
				_bot(t, delta)
		t.turret.rotation.y = t.turret_yaw - t.rotation.y
		t.turret_shape.rotation.y = t.turret.rotation.y
	hud.queue_redraw()

func _fire_pos() -> Vector2:
	return hud.size - Vector2(160, 170)

func _zoom_pos() -> Vector2:
	return hud.size - Vector2(160, 350)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if result != "" or player.hp <= 0 and event.position.y < 140:
				get_tree().reload_current_scene()
			elif event.position.distance_to(_fire_pos()) < 90:
				_shoot(player, 0.005 if sniper else 0.012)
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
	elif event is InputEventScreenDrag:
		if event.index == move_id:
			stick = ((event.position - stick_origin) / 100.0).limit_length(1.0)
		elif event.index == look_id:
			var sens := 0.0015 if sniper else 0.004
			cam_yaw -= event.relative.x * sens
			cam_pitch = clampf(cam_pitch - event.relative.y * sens, -0.45, 0.3)

func _text(text: String, pos: Vector2, size: int, color := Color.WHITE) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := pos - Vector2(w / 2.0, 0)
	hud.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color.BLACK)
	hud.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _draw_hud() -> void:
	var s := hud.size
	var center := s / 2.0
	_text("Свои %d : %d Враги" % [_alive(0), _alive(1)], Vector2(center.x, 40), 32)
	_text("Прочность: %d" % player.hp, Vector2(150, 40), 28)

	# полоски прочности над танками
	for t in tanks:
		var top := t.position + Vector3(0, 3.6, 0)
		if t != player and t.hp > 0 and not camera.is_position_behind(top):
			var p := camera.unproject_position(top)
			var c := Color.GREEN if t.team == 0 else Color.RED
			hud.draw_rect(Rect2(p - Vector2(30, 0), Vector2(60.0 * t.hp / 400.0, 6)), c)

	hud.draw_arc(center, 4, 0, TAU, 12, Color.WHITE, 2)
	if player.hp > 0:
		# кружок показывает, куда реально смотрит пушка
		var hit := _gun_ray(player)
		var point: Vector3 = hit.position if hit else player.muzzle.global_position - player.muzzle.global_transform.basis.z * 150.0
		var color := Color.WHITE
		var label := ""
		if hit and hit.collider is Tank:
			var target: Tank = hit.collider
			if target.team != player.team and target.hp > 0:
				var armor := _armor(target, hit, point - player.gun.global_position)
				if armor <= PEN * 0.9:
					color = Color.GREEN
				elif armor <= PEN * 1.1:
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
		_text(message, Vector2(center.x, s.y * 0.25), 40, Color.ORANGE)

	var origin := stick_origin if move_id != -1 else Vector2(180, s.y - 180)
	hud.draw_circle(origin, 100, Color(1, 1, 1, 0.15))
	hud.draw_circle(origin + stick * 100.0, 40, Color(1, 1, 1, 0.5))
	var can_fire := player.reload <= 0.0
	hud.draw_circle(_fire_pos(), 90, Color(0.9, 0.2, 0.1, 0.8) if can_fire else Color(0.3, 0.3, 0.3, 0.7))
	_text("ОГОНЬ" if can_fire else "%.1f" % player.reload, _fire_pos() + Vector2(0, 12), 32)
	hud.draw_circle(_zoom_pos(), 65, Color(0, 0, 0, 0.45))
	_text("ПРИЦЕЛ", _zoom_pos() + Vector2(0, 8), 22)

	if result != "":
		_text(result, center + Vector2(0, -60), 80, Color.YELLOW)
		_text("Нажми на экран, чтобы играть снова", center + Vector2(0, 40), 32)
	elif player.hp <= 0:
		_text("Танк уничтожен. Нажми сюда (вверху), чтобы начать заново", Vector2(center.x, 100), 30)
