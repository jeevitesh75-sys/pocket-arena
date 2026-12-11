extends CharacterBody3D
## First-person player: gyro/touch/mouse look, movement, hitscan weapons, recoil, ADS, reload.

signal died(by: Node)

# If aiming with the gyro feels mirrored on your phone, flip these to -1.0.
const GYRO_YAW_SIGN := 1.0
const GYRO_PITCH_SIGN := 1.0

const SPEED := 5.0
const GRAVITY := 20.0
const MAX_HEALTH := 100.0

var hud: Node
var fx: Node                        # match node (tracers / impacts)
var fighter_name := "YOU"
var kills := 0
var shots := 0
var hits := 0
var damage_done := 0.0
var health := MAX_HEALTH
var alive := true
var base_fov := 75.0

var weapon: Dictionary = {}
var weapon_id := "pistol"
var mag := 17
var reserve := 34
var reloading := false

var yaw := 0.0
var pitch := 0.0

var cam: Camera3D
var _view: Node3D
var _weapon_node: Node3D
var _muzzle: Node3D
var _flash: MeshInstance3D
var _flash_t := 0.0
var _reload_t := 0.0
var _reload_total := 1.0
var _cooldown := 0.0
var _kick := 0.0
var _view_kick := 0.0
var _ads := 0.0
var _since_hit := 99.0
var _fire_was := false
var _low_warned := false
var _bob_t := 0.0
var _anim: AnimationPlayer
var _anim_idle := ""
var _anim_shoot := ""
var _anim_reload := ""
var _sway := Vector2.ZERO
var _last_hp_int := 100

func _ready() -> void:
	add_to_group("fighters")
	collision_layer = 4
	collision_mask = 1
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	add_child(col)

	cam = Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	cam.near = 0.03
	cam.far = 150.0
	add_child(cam)
	cam.current = true

	_view = Node3D.new()
	cam.add_child(_view)
	equip(Game.weapon_id)

func equip(id: String) -> void:
	weapon_id = id
	weapon = Game.WEAPONS[id]
	mag = weapon["mag"]
	reserve = weapon["mag"] * 2
	reloading = false
	_low_warned = false
	for c in _view.get_children():
		c.queue_free()
	_build_viewmodel()
	if hud:
		hud.set_ammo(mag, weapon["mag"])

# ---------------------------------------------------------------- viewmodel
func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_x := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	m.material_override = mat
	m.position = pos
	m.rotation_degrees.x = rot_x
	parent.add_child(m)
	return m

func _build_viewmodel() -> void:
	_weapon_node = Node3D.new()
	_view.add_child(_weapon_node)
	var dark: Color = weapon["color"]
	var accent := Color(0.9, 0.55, 0.15)
	var model := Game.load_model(weapon["glb"])
	var rig := Game.load_model(Game.HANDS_GLB)
	_anim = null
	_anim_idle = ""
	_anim_shoot = ""
	_anim_reload = ""
	if model and rig:
		_build_rig_viewmodel(rig, model)
	elif model:
		# gun only (no hands file): the model points +X, we need -Z
		model.rotation_degrees = Vector3(0, 90, 0)
		model.scale = Vector3.ONE * Game.GUN_SCALE * Game.RIG_SCALE
		_weapon_node.add_child(model)
	else:
		if weapon_id == "pistol":
			_box(_weapon_node, Vector3(0.045, 0.05, 0.22), Vector3(0, 0.0, -0.1), dark)
			_box(_weapon_node, Vector3(0.04, 0.035, 0.18), Vector3(0, -0.04, -0.09), dark.lightened(0.1))
			_box(_weapon_node, Vector3(0.04, 0.11, 0.05), Vector3(0, -0.1, -0.005), dark.lightened(0.05), 12.0)
			_box(_weapon_node, Vector3(0.02, 0.012, 0.05), Vector3(0, 0.03, -0.03), accent)
		else:
			_box(_weapon_node, Vector3(0.05, 0.07, 0.38), Vector3(0, 0, -0.15), dark)
			_box(_weapon_node, Vector3(0.03, 0.14, 0.05), Vector3(0, -0.1, -0.1), dark.lightened(0.1), 8.0)
			_box(_weapon_node, Vector3(0.04, 0.1, 0.05), Vector3(0, -0.085, 0.03), dark.lightened(0.05), 14.0)
			_box(_weapon_node, Vector3(0.045, 0.03, 0.12), Vector3(0, 0.05, -0.15), accent)
		_box(_weapon_node, Vector3(0.075, 0.08, 0.13), Vector3(0.0, -0.135, 0.0), Color(0.08, 0.08, 0.1), 10.0)
		_box(_weapon_node, Vector3(0.07, 0.06, 0.11), Vector3(-0.045, -0.115, -0.08), Color(0.08, 0.08, 0.1))

	_muzzle = Node3D.new()
	_muzzle.position = weapon["muzzle"]
	_weapon_node.add_child(_muzzle)
	_flash = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.035
	sph.height = 0.07
	_flash.mesh = sph
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.85, 0.35)
	_flash.material_override = fm
	_flash.visible = false
	_muzzle.add_child(_flash)
	_view.position = weapon["hip_offset"]

func _build_rig_viewmodel(rig: Node3D, gun: Node3D) -> void:
	# hide the Glock that ships inside the rig; we hold our own gun instead
	for n in rig.find_children("*", "Node3D", true, false):
		if "glock" in String(n.name).to_lower():
			n.visible = false
	# rig faces +X (we need -Z) and is much too big
	rig.rotation_degrees = Vector3(0, 90, 0)
	rig.scale = Vector3.ONE * Game.RIG_SCALE
	var gp: Vector3 = Game.RIG_GUN_POS
	rig.position = -Vector3(gp.z, gp.y, -gp.x) * Game.RIG_SCALE   # put the grip at the weapon origin
	_weapon_node.add_child(rig)

	var skels := rig.find_children("*", "Skeleton3D", true, false)
	var attached := false
	if not skels.is_empty():
		var skel := skels[0] as Skeleton3D
		if skel.find_bone("Root") >= 0:
			var att := BoneAttachment3D.new()
			att.bone_name = "Root"
			skel.add_child(att)
			gun.transform = Game.GUN_IN_ROOT
			att.add_child(gun)
			attached = true
	if not attached:
		gun.position = Game.RIG_GUN_POS
		gun.scale = Vector3.ONE * Game.GUN_SCALE
		rig.add_child(gun)

	var aps := rig.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		_anim = aps[0] as AnimationPlayer
		_anim_idle = _find_anim("idle")
		_anim_shoot = _find_anim("shoot")
		_anim_reload = _find_anim("reload")
		if _anim_idle != "":
			_anim.get_animation(_anim_idle).loop_mode = Animation.LOOP_LINEAR
			_anim.play(_anim_idle)
		_anim.animation_finished.connect(_on_anim_finished)

func _find_anim(key: String) -> String:
	for a in _anim.get_animation_list():
		if key in String(a).to_lower():
			return String(a)
	return ""

func _on_anim_finished(_n: StringName) -> void:
	if _anim and _anim_idle != "":
		_anim.speed_scale = 1.0
		_anim.play(_anim_idle)

# ---------------------------------------------------------------- input (PC mouse look)
func _unhandled_input(event: InputEvent) -> void:
	if Game.is_mobile() or not alive:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var k := 0.0022 * Game.sensitivity * (0.65 if _ads > 0.5 else 1.0)
		yaw -= event.relative.x * k
		pitch -= event.relative.y * k

# ---------------------------------------------------------------- per frame (render rate = smooth look)
func _process(delta: float) -> void:
	if not alive or hud == null:
		return

	# look
	var look: Vector2 = hud.consume_look()
	var aim_mul := 0.65 if _ads > 0.5 else 1.0
	var tk := 0.0035 * Game.sensitivity * aim_mul
	yaw -= look.x * tk
	pitch -= look.y * tk
	_sway = _sway.lerp(look * 0.0006, minf(1.0, delta * 10.0))
	if Game.is_mobile() and Game.gyro_enabled:
		var g := Input.get_gyroscope()
		var gk := Game.gyro_sensitivity * aim_mul
		yaw += g.y * GYRO_YAW_SIGN * delta * gk
		pitch += g.x * GYRO_PITCH_SIGN * delta * gk
	var kick_step := _kick * minf(1.0, delta * 18.0)
	pitch += kick_step
	_kick -= kick_step
	pitch = clampf(pitch, -1.45, 1.45)
	rotation.y = yaw
	cam.rotation.x = pitch

	# ads + fov
	_ads = move_toward(_ads, 1.0 if hud.aim_held else 0.0, delta * 9.0)
	cam.fov = lerpf(base_fov, base_fov * 0.78, _ads)

	# weapon logic
	_cooldown -= delta
	if reloading:
		_reload_t -= delta
		if _reload_t <= 0.0:
			_finish_reload()
	var fire_now: bool = hud.fire_held
	if fire_now and not reloading and _cooldown <= 0.0:
		if weapon["auto"] or not _fire_was:
			if mag > 0:
				_shoot()
			elif not _fire_was or weapon["auto"]:
				if reserve > 0:
					start_reload()
				else:
					hud.show_hint("SCAN THE FLOOR FOR AMMO", 2.0)
					_cooldown = 0.4
	_fire_was = fire_now

	# regen
	_since_hit += delta
	if _since_hit > 4.0 and health < MAX_HEALTH:
		health = minf(MAX_HEALTH, health + 12.0 * delta)
		if int(health) != _last_hp_int:
			_last_hp_int = int(health)
			hud.set_health(health)

	_animate_view(delta)

func _physics_process(delta: float) -> void:
	if not alive or hud == null:
		velocity = Vector3.ZERO
		return
	var mv: Vector2 = hud.move_vec
	var dir := global_transform.basis * Vector3(mv.x, 0.0, mv.y)
	var t := minf(1.0, delta * 12.0)
	velocity.x = lerpf(velocity.x, dir.x * SPEED, t)
	velocity.z = lerpf(velocity.z, dir.z * SPEED, t)
	velocity.y = velocity.y - GRAVITY * delta if not is_on_floor() else 0.0
	move_and_slide()

func _animate_view(delta: float) -> void:
	var hip: Vector3 = weapon["hip_offset"]
	var ads: Vector3 = weapon["ads_offset"]
	var target := hip.lerp(ads, _ads)
	var moving := Vector2(velocity.x, velocity.z).length() / SPEED
	_bob_t += delta * (6.0 + moving * 4.0)
	var bob := Vector3(sin(_bob_t) * 0.006, absf(cos(_bob_t)) * 0.005, 0.0) * moving * (1.0 - _ads * 0.8)
	_view_kick = move_toward(_view_kick, 0.0, delta * 9.0)
	var reload_dip := 0.0
	if reloading:
		var p := 1.0 - clampf(_reload_t / _reload_total, 0.0, 1.0)
		reload_dip = sin(p * PI) * (0.0 if _anim_reload != "" else 1.0)
	var pos := target + bob + Vector3(_sway.x, -_sway.y, _view_kick * 0.035)
	pos.y -= reload_dip * 0.1
	_view.position = _view.position.lerp(pos, minf(1.0, delta * 30.0))
	_view.rotation = Vector3(_view_kick * 0.06 - reload_dip * 0.7, -_sway.x * 1.5, reload_dip * 0.3)
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_flash.visible = false

# ---------------------------------------------------------------- shooting
func _shoot() -> void:
	mag -= 1
	shots += 1
	_cooldown = 1.0 / float(weapon["fire_rate"])
	hud.set_ammo(mag, weapon["mag"])
	_kick += float(weapon["recoil"]) * (0.6 if _ads > 0.5 else 1.0)
	_view_kick = 1.0
	_flash.visible = true
	_flash.rotation.z = randf() * TAU
	_flash_t = 0.04
	if _anim and _anim_shoot != "" and not weapon["auto"]:
		_anim.speed_scale = 1.0
		_anim.play(_anim_shoot)
	if fx:
		fx.play_shot(global_position)

	var spread := float(weapon["spread"]) * lerpf(1.0, 0.35, _ads) * (1.0 + Vector2(velocity.x, velocity.z).length() * 0.15)
	var xf := cam.global_transform
	var dir := (-xf.basis.z + xf.basis.x * randf_range(-spread, spread) + xf.basis.y * randf_range(-spread, spread)).normalized()
	var from := xf.origin
	var to := from + dir * 100.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 3)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end := to
	if not hit.is_empty():
		end = hit["position"]
		var c: Object = hit["collider"]
		if c != null and c.has_method("take_damage"):
			var dmg := float(weapon["damage"])
			var head: bool = end.y > (c as Node3D).global_position.y + 1.45
			if head:
				dmg *= 2.0
			var killed: bool = c.take_damage(dmg, self, end)
			hits += 1
			damage_done += dmg
			hud.hit_marker(killed)
			hud.show_damage_number(cam.unproject_position(end), dmg)
		elif fx:
			fx.impact(end, hit["normal"])
	if fx:
		fx.tracer(_muzzle.global_position, end, Color(1.0, 0.9, 0.5))

	if mag > 0 and mag <= int(weapon["mag"] * 0.3) and not _low_warned:
		_low_warned = true
		hud.show_center("LOW AMMO", 1.2)
	if mag == 0 and reserve == 0:
		hud.show_hint("SCAN THE FLOOR FOR AMMO", 3.0)

func start_reload() -> void:
	if reloading or mag >= int(weapon["mag"]) or reserve <= 0 or not alive:
		return
	reloading = true
	_reload_total = float(weapon["reload_time"])
	_reload_t = _reload_total
	if _anim and _anim_reload != "":
		_anim.speed_scale = _anim.get_animation(_anim_reload).length / _reload_total
		_anim.play(_anim_reload)

func _finish_reload() -> void:
	reloading = false
	var take := mini(int(weapon["mag"]) - mag, reserve)
	mag += take
	reserve -= take
	_low_warned = false
	hud.set_ammo(mag, weapon["mag"])

func add_ammo(amount: int) -> void:
	reserve += amount
	if hud:
		hud.show_center("+%d AMMO" % amount, 1.0)
	if mag == 0 and not reloading:
		start_reload()

# ---------------------------------------------------------------- damage / respawn
func take_damage(amount: float, attacker: Object, _hit_pos: Vector3) -> bool:
	if not alive:
		return false
	health -= amount
	_since_hit = 0.0
	if hud:
		hud.flash_damage()
		hud.set_health(maxf(health, 0.0))
	if health <= 0.0:
		alive = false
		velocity = Vector3.ZERO
		reloading = false
		if hud:
			hud.show_center("YOU DIED", 2.2)
			hud.reset_input()
		died.emit(attacker)
		return true
	return false

func respawn(pos: Vector3, face_yaw: float) -> void:
	global_position = pos
	yaw = face_yaw
	pitch = 0.0
	health = MAX_HEALTH
	alive = true
	_since_hit = 99.0
	_last_hp_int = 100
	equip(weapon_id)
	if hud:
		hud.set_health(health)
