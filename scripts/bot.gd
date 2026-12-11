extends CharacterBody3D
## Simple but cheap AI opponent: wanders, spots the nearest enemy, strafes and shoots.

signal died(bot: Node, by: Object)

const GRAVITY := 20.0

var fighter_name := "BOT"
var kills := 0
var health := 100.0
var alive := true
var fx: Node
var arena_half := 14.0
var skill := 1.0                # 0.5 easy .. 1.5 hard
var body_color := Color(0.9, 0.4, 0.1)

var _target: Node3D
var _wander_to := Vector3.ZERO
var _think := 0.0
var _react := 0.0
var _fire_cd := 0.0
var _strafe_dir := 1.0
var _strafe_t := 0.0
var _model: Node3D
var _flash_t := 0.0
var _mats: Array[StandardMaterial3D] = []

func _ready() -> void:
	add_to_group("fighters")
	collision_layer = 2
	collision_mask = 1
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)
	_build_model()
	_pick_wander()

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	_mats.append(m)
	return m

func _part(size: Vector3, pos: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = _mat(c)
	mi.position = pos
	_model.add_child(mi)

func _build_model() -> void:
	_model = Node3D.new()
	add_child(_model)
	var glb := Game.load_model("res://assets/props/bot.glb")
	if glb:
		_model.add_child(glb)
		return
	_part(Vector3(0.5, 0.65, 0.28), Vector3(0, 1.15, 0), body_color)             # torso
	_part(Vector3(0.24, 0.26, 0.24), Vector3(0, 1.62, 0), Color(0.9, 0.75, 0.6)) # head
	_part(Vector3(0.2, 0.75, 0.22), Vector3(-0.14, 0.38, 0), Color(0.15, 0.15, 0.2))
	_part(Vector3(0.2, 0.75, 0.22), Vector3(0.14, 0.38, 0), Color(0.15, 0.15, 0.2))
	_part(Vector3(0.14, 0.55, 0.14), Vector3(-0.34, 1.15, 0), body_color.darkened(0.2))
	_part(Vector3(0.14, 0.55, 0.14), Vector3(0.34, 1.15, -0.1), body_color.darkened(0.2))
	_part(Vector3(0.07, 0.1, 0.35), Vector3(0.34, 1.0, -0.38), Color(0.1, 0.1, 0.1))  # gun

func _physics_process(delta: float) -> void:
	if not alive:
		return
	_think -= delta
	_fire_cd -= delta
	_strafe_t -= delta
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			for m in _mats:
				m.emission_enabled = false

	if _think <= 0.0:
		_think = 0.25
		_acquire_target()

	var desired := Vector3.ZERO
	var face := Vector3.ZERO
	if _target != null and is_instance_valid(_target) and _target.get("alive"):
		var to_t := _target.global_position - global_position
		to_t.y = 0.0
		var dist := to_t.length()
		face = to_t
		_react -= delta
		if _strafe_t <= 0.0:
			_strafe_t = randf_range(0.7, 1.6)
			_strafe_dir = -_strafe_dir if randf() < 0.6 else _strafe_dir
		var fwd := to_t.normalized()
		var side := fwd.cross(Vector3.UP) * _strafe_dir
		desired = side * 2.2
		if dist > 12.0:
			desired += fwd * 2.4
		elif dist < 5.0:
			desired -= fwd * 2.0
		if _react <= 0.0 and _fire_cd <= 0.0:
			_shoot_at(_target, dist)
	else:
		var to_w := _wander_to - global_position
		to_w.y = 0.0
		if to_w.length() < 1.0 or is_on_wall():
			_pick_wander()
		else:
			desired = to_w.normalized() * 3.0
			face = to_w

	velocity.x = lerpf(velocity.x, desired.x, minf(1.0, delta * 8.0))
	velocity.z = lerpf(velocity.z, desired.z, minf(1.0, delta * 8.0))
	velocity.y = velocity.y - GRAVITY * delta if not is_on_floor() else 0.0
	move_and_slide()

	if face.length() > 0.1:
		var want := atan2(-face.x, -face.z)
		rotation.y = lerp_angle(rotation.y, want, minf(1.0, delta * 8.0))

func _pick_wander() -> void:
	_wander_to = Vector3(randf_range(-arena_half + 2.0, arena_half - 2.0), 0.0, randf_range(-arena_half + 2.0, arena_half - 2.0))

func _acquire_target() -> void:
	var best: Node3D = null
	var best_d := 38.0
	for f in get_tree().get_nodes_in_group("fighters"):
		if f == self or not f.get("alive"):
			continue
		var d := global_position.distance_to(f.global_position)
		if d < best_d and _has_los(f):
			best = f
			best_d = d
	if best != _target:
		_target = best
		_react = randf_range(0.35, 0.7) / skill

func _has_los(t: Node3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.5, 0), t.global_position + Vector3(0, 1.2, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _shoot_at(t: Node3D, dist: float) -> void:
	_fire_cd = randf_range(0.35, 0.65) / skill
	var chest := t.global_position + Vector3(0, 1.2, 0)
	var muzzle := global_position + Vector3(0, 1.3, 0) + (-global_transform.basis.z) * 0.5
	var chance := clampf((0.6 - dist * 0.014) * skill, 0.08, 0.7)
	if fx:
		fx.play_shot(global_position)
	if randf() < chance:
		if fx:
			fx.tracer(muzzle, chest, Color(1.0, 0.5, 0.3))
		t.take_damage(randf_range(7.0, 12.0) * (0.9 + skill * 0.1), self, chest)
	else:
		var miss := chest + Vector3(randf_range(-1.2, 1.2), randf_range(-0.8, 0.6), randf_range(-1.2, 1.2))
		if fx:
			fx.tracer(muzzle, miss, Color(1.0, 0.5, 0.3))

func take_damage(amount: float, attacker: Object, _hit_pos: Vector3) -> bool:
	if not alive:
		return false
	health -= amount
	_flash_t = 0.08
	for m in _mats:
		m.emission_enabled = true
		m.emission = Color(1, 0.2, 0.2)
	if attacker is Node3D and _target == null:
		_target = attacker as Node3D
		_react = 0.25
	if health <= 0.0:
		alive = false
		visible = false
		collision_layer = 0
		velocity = Vector3.ZERO
		died.emit(self, attacker)
		return true
	return false

func respawn(pos: Vector3) -> void:
	global_position = pos
	health = 100.0
	alive = true
	visible = true
	collision_layer = 2
	_target = null
	_pick_wander()
