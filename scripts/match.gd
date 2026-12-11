extends Node3D
## Free-for-all match: builds the world in code, spawns you + bots, tracks score, runs FX.

const KILL_LIMIT := 5
const TIME_LIMIT := 120.0
const ARENA_HALF := 14.0
const BOT_NAMES := ["MICKY", "RYU", "NOVA"]
const BOT_COLORS := [Color(0.9, 0.4, 0.1), Color(0.2, 0.6, 0.95), Color(0.75, 0.2, 0.8)]
const BOT_COUNT := 2
const PLAYER_NAME := "GUEST"

var player: CharacterBody3D
var hud: CanvasLayer
var bots: Array = []
var camera_bg: CanvasLayer

var elapsed := 0.0
var _last_sec := -1
var _ended := false
var _ar_mode := false
var _env: Environment
var _arena_visuals: Array[Node3D] = []
var _crates_built := false
var _pickups: Array[Node3D] = []
var _pickup_t := 6.0
var _spawns: Array[Vector3] = []
var _deaths := {}
var _xp0 := 0
var _lv0 := 1

# fx pools
var _tracers: Array[MeshInstance3D] = []
var _tracer_life: Array[float] = []
var _tracer_i := 0
var _impacts: Array[MeshInstance3D] = []
var _impact_life: Array[float] = []
var _impact_i := 0
var _sfx: Array[AudioStreamPlayer] = []
var _sfx_i := 0
var _shot_stream: AudioStreamWAV

func _ready() -> void:
	randomize()
	_xp0 = Game.xp
	_lv0 = Game.level
	if not Game.is_mobile():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_spawns = [
		Vector3(0, 0.05, 11), Vector3(0, 0.05, -11), Vector3(11, 0.05, 0), Vector3(-11, 0.05, 0),
		Vector3(9, 0.05, 9), Vector3(-9, 0.05, 9), Vector3(9, 0.05, -9), Vector3(-9, 0.05, -9),
	]

	_build_environment()
	_build_arena()
	_build_fx()

	hud = (load("res://scripts/hud.gd") as GDScript).new()
	add_child(hud)

	player = (load("res://scripts/player.gd") as GDScript).new()
	player.hud = hud
	player.fx = self
	player.fighter_name = PLAYER_NAME
	add_child(player)
	player.global_position = _spawns[0]
	player.died.connect(_on_player_died)
	player.base_fov = 52.0 if Game.use_camera_bg else 75.0
	hud.reload_pressed.connect(player.start_reload)
	hud.set_health(100.0)

	for i in BOT_COUNT:
		var b = (load("res://scripts/bot.gd") as GDScript).new()
		b.fighter_name = BOT_NAMES[i]
		b.body_color = BOT_COLORS[i]
		b.arena_half = ARENA_HALF
		b.fx = self
		b.skill = 0.9
		add_child(b)
		b.global_position = _spawns[(i + 1) * 2 % _spawns.size()]
		b.died.connect(_on_bot_died)
		bots.append(b)

	_deaths[player] = 0
	for b in bots:
		_deaths[b] = 0

	# AR camera background
	_set_ar_mode(Game.use_camera_bg)
	if Game.use_camera_bg:
		camera_bg = (load("res://scripts/camera_bg.gd") as GDScript).new()
		add_child(camera_bg)
		camera_bg.failed.connect(_on_camera_failed)
		camera_bg.start()

	hud.show_hint("FIRST TO %d ELIMINATIONS" % KILL_LIMIT, 3.0)
	_update_score()

func _exit_tree() -> void:
	if camera_bg and is_instance_valid(camera_bg):
		camera_bg.stop()

# ---------------------------------------------------------------- world
func _build_environment() -> void:
	_env = Environment.new()
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.85, 0.88, 0.95)
	_env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 0.9
	sun.shadow_enabled = not Game.is_mobile()
	add_child(sun)

func _static_box(size: Vector3, pos: Vector3, color: Color, visual := true) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = pos
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	if visual:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.9
		mi.material_override = m
		sb.add_child(mi)
		_arena_visuals.append(mi)
	add_child(sb)
	return sb

func _build_arena() -> void:
	var h := ARENA_HALF
	# floor with a checker texture
	var floor_body := _static_box(Vector3(h * 2.0 + 8.0, 1.0, h * 2.0 + 8.0), Vector3(0, -0.5, 0), Color.WHITE)
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for x in 64:
		for y in 64:
			var c := Color(0.30, 0.34, 0.42) if ((x / 32 + y / 32) % 2 == 0) else Color(0.24, 0.27, 0.35)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	var fm := floor_body.get_child(1) as MeshInstance3D
	var fmat := fm.material_override as StandardMaterial3D
	fmat.albedo_texture = tex
	fmat.uv1_triplanar = true
	fmat.uv1_scale = Vector3(0.5, 0.5, 0.5)
	# walls (collision always, visual only in the virtual arena)
	var wall_c := Color(0.45, 0.5, 0.62)
	_static_box(Vector3(h * 2.0 + 2.0, 4.0, 1.0), Vector3(0, 2.0, -h - 0.5), wall_c)
	_static_box(Vector3(h * 2.0 + 2.0, 4.0, 1.0), Vector3(0, 2.0, h + 0.5), wall_c)
	_static_box(Vector3(1.0, 4.0, h * 2.0), Vector3(-h - 0.5, 2.0, 0), wall_c)
	_static_box(Vector3(1.0, 4.0, h * 2.0), Vector3(h + 0.5, 2.0, 0), wall_c)

func _build_crates() -> void:
	if _crates_built:
		return
	_crates_built = true
	var spots := [Vector2(-5, -4), Vector2(5, 3), Vector2(0, 0), Vector2(-7, 6), Vector2(7, -6), Vector2(3, -8), Vector2(-3, 8)]
	for s in spots:
		var sz := Vector3(randf_range(1.5, 2.6), randf_range(1.2, 2.4), randf_range(1.5, 2.6))
		_static_box(sz, Vector3(s.x, sz.y * 0.5, s.y), Color(0.55, 0.42, 0.28))

func _set_ar_mode(on: bool) -> void:
	_ar_mode = on
	for n in _arena_visuals:
		n.visible = not on
	if on:
		_env.background_mode = Environment.BG_CANVAS
		_env.canvas_max_layer = 0
	else:
		_env.background_mode = Environment.BG_COLOR
		_env.background_color = Color(0.56, 0.72, 0.92)
		_build_crates()
		for n in _arena_visuals:
			n.visible = true

func _on_camera_failed(reason: String) -> void:
	_set_ar_mode(false)
	if player:
		player.base_fov = 75.0
	hud.show_hint("%s - using virtual arena" % reason, 3.5)

# ---------------------------------------------------------------- loop
func _process(delta: float) -> void:
	if _ended:
		_update_fx(delta)
		return
	elapsed += delta
	var sec := int(elapsed)
	if sec != _last_sec:
		_last_sec = sec
		hud.set_time(elapsed)
	_update_fx(delta)
	_update_pickups(delta)
	if elapsed >= TIME_LIMIT:
		_end_match()

func _update_pickups(delta: float) -> void:
	_pickup_t -= delta
	if _pickup_t <= 0.0 and _pickups.size() < 3:
		_pickup_t = 10.0
		_spawn_pickup()
	for p in _pickups.duplicate():
		p.rotation.y += delta * 2.0
		p.position.y = 0.45 + sin(elapsed * 3.0 + p.position.x) * 0.08
		var d := Vector2(p.global_position.x - player.global_position.x, p.global_position.z - player.global_position.z).length()
		if d < 1.3 and player.alive:
			player.add_ammo(int(player.weapon["mag"]))
			_pickups.erase(p)
			p.queue_free()

func _spawn_pickup() -> void:
	var p := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.4, 0.28, 0.25)
	p.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.75, 0.2)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.6, 0.1)
	m.emission_energy_multiplier = 0.8
	p.material_override = m
	add_child(p)
	var half := ARENA_HALF - 3.0
	p.global_position = Vector3(randf_range(-half, half), 0.45, randf_range(-half, half))
	_pickups.append(p)

# ---------------------------------------------------------------- scoring
func _fighters() -> Array:
	var arr: Array = [player]
	arr.append_array(bots)
	return arr

func _update_score() -> void:
	var parts: Array[String] = []
	for f in _fighters():
		parts.append("%s %d" % [f.fighter_name, f.kills])
	hud.set_score("   ·   ".join(parts))

func _on_player_died(by: Object) -> void:
	_deaths[player] += 1
	if by != null and by != player and "kills" in by:
		by.kills += 1
	_update_score()
	_check_limit()
	if not _ended:
		get_tree().create_timer(2.5, false).timeout.connect(func():
			if not _ended:
				player.respawn(_best_spawn(), 0.0))

func _on_bot_died(bot: Node, by: Object) -> void:
	_deaths[bot] += 1
	if by != null and by != bot and "kills" in by:
		by.kills += 1
	if by == player:
		hud.show_center("ELIMINATED %s" % bot.fighter_name, 1.3)
	_update_score()
	_check_limit()
	if not _ended:
		get_tree().create_timer(3.0, false).timeout.connect(func():
			if not _ended and is_instance_valid(bot):
				bot.respawn(_best_spawn()))

func _best_spawn() -> Vector3:
	var best := _spawns[0]
	var best_d := -1.0
	for s in _spawns:
		var md := 999.0
		for f in _fighters():
			if f.alive:
				md = minf(md, s.distance_to(f.global_position))
		if md > best_d:
			best_d = md
			best = s
	return best

func _check_limit() -> void:
	for f in _fighters():
		if f.kills >= KILL_LIMIT:
			_end_match()
			return

func _end_match() -> void:
	if _ended:
		return
	_ended = true
	var list: Array = []
	for f in _fighters():
		list.append({"name": f.fighter_name, "kills": f.kills, "you": f == player,
			"weapon": Game.weapon_id if f == player else ("pistol" if f.fighter_name != "MICKY" else "smg")})
	list.sort_custom(func(a, b): return a["kills"] > b["kills"] or (a["kills"] == b["kills"] and a["you"]))
	var place := 1
	for i in list.size():
		if list[i]["you"]:
			place = i + 1
	var victory := place == 1
	var xp_gain: int = 15 + player.kills * 12 + (40 if victory else 0)
	var acc := 0
	if player.shots > 0:
		acc = int(round(100.0 * float(player.hits) / float(player.shots)))
	Game.add_xp(xp_gain)
	Game.last_result = {
		"ranks": list, "place": place, "total": list.size(), "victory": victory,
		"xp_gain": xp_gain, "xp0": _xp0, "lv0": _lv0, "kills": player.kills,
		"accuracy": acc, "damage": int(player.damage_done), "deaths": _deaths[player],
		"weapon": Game.weapon_id,
	}
	hud.show_center("MATCH OVER", 2.0)
	hud.reset_input()
	player.set_process(false)
	get_tree().create_timer(1.6, false).timeout.connect(func():
		get_tree().change_scene_to_file("res://scenes/results.tscn"))

# ---------------------------------------------------------------- FX (called by player / bots)
func _build_fx() -> void:
	for i in 12:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1, 1, 1)
		mi.mesh = bm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
		mi.visible = false
		mi.top_level = true
		add_child(mi)
		_tracers.append(mi)
		_tracer_life.append(0.0)
	for i in 10:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.06
		sm.height = 0.12
		sm.radial_segments = 6
		sm.rings = 3
		mi.mesh = sm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.85, 0.5)
		mi.material_override = m
		mi.visible = false
		mi.top_level = true
		add_child(mi)
		_impacts.append(mi)
		_impact_life.append(0.0)
	_shot_stream = _make_shot_stream()
	for i in 6:
		var ap := AudioStreamPlayer.new()
		ap.stream = _shot_stream
		add_child(ap)
		_sfx.append(ap)

func tracer(from: Vector3, to: Vector3, color: Color) -> void:
	var dist := from.distance_to(to)
	if dist < 0.2:
		return
	var i := _tracer_i
	_tracer_i = (_tracer_i + 1) % _tracers.size()
	var mi := _tracers[i]
	var dir := (to - from) / dist
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	var b := Basis.looking_at(dir, up) * Basis.from_scale(Vector3(0.012, 0.012, dist))
	mi.global_transform = Transform3D(b, (from + to) * 0.5)
	(mi.material_override as StandardMaterial3D).albedo_color = color
	mi.visible = true
	_tracer_life[i] = 0.06

func impact(pos: Vector3, _normal: Vector3) -> void:
	var i := _impact_i
	_impact_i = (_impact_i + 1) % _impacts.size()
	_impacts[i].global_position = pos
	_impacts[i].visible = true
	_impact_life[i] = 0.18

func play_shot(pos: Vector3) -> void:
	if player == null:
		return
	var d := pos.distance_to(player.global_position)
	if d > 40.0:
		return
	var ap := _sfx[_sfx_i]
	_sfx_i = (_sfx_i + 1) % _sfx.size()
	ap.volume_db = -3.0 - d * 0.55
	ap.pitch_scale = randf_range(0.92, 1.08)
	ap.play()

func _update_fx(delta: float) -> void:
	for i in _tracers.size():
		if _tracer_life[i] > 0.0:
			_tracer_life[i] -= delta
			if _tracer_life[i] <= 0.0:
				_tracers[i].visible = false
	for i in _impacts.size():
		if _impact_life[i] > 0.0:
			_impact_life[i] -= delta
			if _impact_life[i] <= 0.0:
				_impacts[i].visible = false

## Procedural gunshot so the game has sound with zero audio files.
func _make_shot_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.16)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	for i in n:
		var t := float(i) / rate
		var env := exp(-t * 28.0)
		var s := (rng.randf() * 2.0 - 1.0) * env * 0.8 + sin(TAU * 90.0 * t) * exp(-t * 40.0) * 0.6
		var v := int(clampf(s, -1.0, 1.0) * 30000.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
