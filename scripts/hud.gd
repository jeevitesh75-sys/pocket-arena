extends CanvasLayer
## HUD + touch controls. Everything is drawn with a single Control (one draw call batch),
## which keeps it light on low-end phones.

signal reload_pressed
signal pause_changed(is_paused: bool)

var move_vec := Vector2.ZERO      # x = right, y = back (up on stick = forward = negative)
var look_delta := Vector2.ZERO    # accumulated pixels, consumed by the player
var fire_held := false
var aim_held := false

var health := 100.0
var ammo := 17
var ammo_max := 17
var hit_t := 0.0
var kill_t := 0.0

const R_BTN := 56.0
const JOY_RADIUS := 80.0

var _canvas: Control
var _timer_lbl: Label
var _ammo_lbl: Label
var _health_lbl: Label
var _hint_lbl: Label
var _score_lbl: Label
var _center_lbl: Label
var _vignette: TextureRect
var _vig_flash := 0.0
var _dmg_labels: Array[Label] = []
var _dmg_i := 0
var _pause_root: Control
var _hint_tween: Tween

var _fingers := {}                # finger index -> role
var _joy_origin := Vector2.ZERO
var _joy_pos := Vector2.ZERO
var _joy_active := false
var _reload_flash := 0.0

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)

	# damage vignette (radial gradient, transparent centre -> red edge)
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.6, 0, 0, 0), Color(0.6, 0, 0, 0), Color(0.55, 0, 0, 0.85)])
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	_vignette = TextureRect.new()
	_vignette.texture = gt
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	add_child(_vignette)

	_timer_lbl = _make_label(Vector2(96, 28), 18, HORIZONTAL_ALIGNMENT_LEFT)
	_ammo_lbl = _make_label(Vector2(0, 40), 28, HORIZONTAL_ALIGNMENT_RIGHT)
	_health_lbl = _make_label(Vector2(40, 62), 18, HORIZONTAL_ALIGNMENT_LEFT)
	_score_lbl = _make_label(Vector2(0, 8), 16, HORIZONTAL_ALIGNMENT_CENTER)
	_hint_lbl = _make_label(Vector2(0, 40), 18, HORIZONTAL_ALIGNMENT_CENTER)
	_center_lbl = _make_label(Vector2(0, 0), 22, HORIZONTAL_ALIGNMENT_CENTER)
	_hint_lbl.modulate.a = 0.0
	_center_lbl.modulate.a = 0.0

	for i in 8:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 30)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 6)
		l.modulate.a = 0.0
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(l)
		_dmg_labels.append(l)

	_build_pause_menu()
	set_ammo(ammo, ammo_max)
	set_health(100.0)

func _make_label(pos: Vector2, size: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.position = pos
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _build_pause_menu() -> void:
	_pause_root = Control.new()
	_pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.visible = false
	add_child(_pause_root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.08, 0.18, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_root.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(340, 0)
	box.position = Vector2(-170, -90)
	box.add_theme_constant_override("separation", 14)
	_pause_root.add_child(box)
	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	box.add_child(title)
	var resume := Button.new()
	resume.text = "RESUME"
	resume.custom_minimum_size = Vector2(0, 56)
	resume.pressed.connect(func(): set_paused(false))
	box.add_child(resume)
	var quit := Button.new()
	quit.text = "QUIT TO MENU"
	quit.custom_minimum_size = Vector2(0, 56)
	quit.pressed.connect(func():
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	box.add_child(quit)

# ------------------------------------------------------------------ public API
func set_health(v: float) -> void:
	health = clampf(v, 0.0, 100.0)
	_health_lbl.text = str(int(ceil(health)))
	_health_lbl.add_theme_color_override("font_color", Color("ff4040") if health < 35.0 else Color.WHITE)

func set_ammo(cur: int, mx: int) -> void:
	ammo = cur
	ammo_max = mx
	_ammo_lbl.text = "%d/%d" % [cur, mx]
	var col := Color.WHITE
	if cur == 0:
		col = Color("ff4040")
	elif cur <= int(mx * 0.3):
		col = Color("ffc233")
	_ammo_lbl.add_theme_color_override("font_color", col)

func set_time(sec: float) -> void:
	_timer_lbl.text = "%02d:%02d" % [int(sec) / 60, int(sec) % 60]

func set_score(t: String) -> void:
	_score_lbl.text = t

func show_hint(t: String, dur := 2.5) -> void:
	_hint_lbl.text = t
	if _hint_tween:
		_hint_tween.kill()
	_hint_lbl.modulate.a = 1.0
	_hint_tween = create_tween()
	_hint_tween.tween_interval(dur)
	_hint_tween.tween_property(_hint_lbl, "modulate:a", 0.0, 0.4)

func show_center(t: String, dur := 1.2) -> void:
	_center_lbl.text = t
	_center_lbl.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(dur)
	tw.tween_property(_center_lbl, "modulate:a", 0.0, 0.4)

func flash_damage() -> void:
	_vig_flash = 1.0

func hit_marker(kill := false) -> void:
	hit_t = 0.15
	if kill:
		kill_t = 0.35

func show_damage_number(screen_pos: Vector2, value: float) -> void:
	var l := _dmg_labels[_dmg_i]
	_dmg_i = (_dmg_i + 1) % _dmg_labels.size()
	l.text = str(int(value))
	l.position = screen_pos - Vector2(20, 20)
	l.modulate.a = 1.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 50.0, 0.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)

func reset_input() -> void:
	move_vec = Vector2.ZERO
	look_delta = Vector2.ZERO
	fire_held = false
	aim_held = false
	_fingers.clear()
	_joy_active = false

func consume_look() -> Vector2:
	var d := look_delta
	look_delta = Vector2.ZERO
	return d

func set_paused(p: bool) -> void:
	get_tree().paused = p
	_pause_root.visible = p
	if p:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		reset_input()
	elif not Game.is_mobile():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	pause_changed.emit(p)

# ------------------------------------------------------------------ frame
func _process(delta: float) -> void:
	if get_tree().paused:
		return
	hit_t = maxf(0.0, hit_t - delta)
	kill_t = maxf(0.0, kill_t - delta)
	_reload_flash = maxf(0.0, _reload_flash - delta)
	_vig_flash = maxf(0.0, _vig_flash - delta * 2.5)
	var low := clampf((45.0 - health) / 45.0, 0.0, 1.0) * 0.8
	_vignette.modulate.a = maxf(_vig_flash * 0.9, low)

	var s := _canvas.size
	_ammo_lbl.size = Vector2(120, 34)
	_ammo_lbl.position = Vector2(s.x - 180, 40)
	_hint_lbl.size = Vector2(s.x, 30)
	_hint_lbl.position = Vector2(0, 46)
	_score_lbl.size = Vector2(s.x, 24)
	_center_lbl.size = Vector2(s.x, 30)
	_center_lbl.position = Vector2(0, s.y * 0.62)

	if not Game.is_mobile():
		fire_held = Input.is_action_pressed("fire") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		aim_held = Input.is_action_pressed("aim")
		move_vec = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_canvas.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		set_paused(not get_tree().paused)
	elif not Game.is_mobile():
		if event.is_action_pressed("reload"):
			reload_pressed.emit()
		elif event is InputEventMouseButton and event.pressed and not get_tree().paused:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if is_inside_tree() and not get_tree().paused and _pause_root:
			set_paused(true)

# ------------------------------------------------------------------ touch
func _btn_centers() -> Dictionary:
	var s := _canvas.size
	return {
		"aim": Vector2(190, s.y - 110),
		"fire": Vector2(s.x - 190, s.y - 110),
		"reload": Vector2(s.x - 110, s.y - 250),
		"pause": Vector2(52, 44),
	}

func _input(event: InputEvent) -> void:
	if not Game.is_mobile() or get_tree().paused:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		_touch_drag(event.index, event.position, event.relative)

func _touch_down(idx: int, pos: Vector2) -> void:
	var c := _btn_centers()
	if pos.distance_to(c["pause"]) < 36.0:
		set_paused(true)
	elif pos.distance_to(c["fire"]) < R_BTN * 1.35:
		_fingers[idx] = "fire"
		fire_held = true
	elif pos.distance_to(c["aim"]) < R_BTN * 1.35:
		_fingers[idx] = "aim"
		aim_held = true
	elif pos.distance_to(c["reload"]) < R_BTN * 1.0:
		_fingers[idx] = "reload"
		_reload_flash = 0.2
		reload_pressed.emit()
	elif pos.x < _canvas.size.x * 0.45:
		_fingers[idx] = "joy"
		_joy_active = true
		_joy_origin = pos
		_joy_pos = pos
	else:
		_fingers[idx] = "look"

func _touch_up(idx: int) -> void:
	var role: String = _fingers.get(idx, "")
	_fingers.erase(idx)
	match role:
		"fire": fire_held = false
		"aim": aim_held = false
		"joy":
			_joy_active = false
			move_vec = Vector2.ZERO

func _touch_drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var role: String = _fingers.get(idx, "")
	match role:
		"joy":
			var v := pos - _joy_origin
			if v.length() > JOY_RADIUS:
				v = v.normalized() * JOY_RADIUS
			_joy_pos = _joy_origin + v
			move_vec = v / JOY_RADIUS
		"look", "fire", "aim":
			look_delta += rel

# ------------------------------------------------------------------ drawing
func _on_draw() -> void:
	var s := _canvas.size
	var white := Color(1, 1, 1, 0.9)
	var faint := Color(1, 1, 1, 0.25)

	# pause button
	var pc := Vector2(52, 44)
	_canvas.draw_arc(pc, 22.0, 0.0, TAU, 32, white, 2.0)
	_canvas.draw_rect(Rect2(pc + Vector2(-6, -8), Vector2(4, 16)), white)
	_canvas.draw_rect(Rect2(pc + Vector2(2, -8), Vector2(4, 16)), white)

	# health bar (left, vertical)
	var hb := Rect2(46, 96, 6, 170)
	_canvas.draw_rect(hb, faint)
	var hf := clampf(health / 100.0, 0.0, 1.0)
	var hcol := Color("ff4040") if health < 35.0 else Color.WHITE
	_canvas.draw_rect(Rect2(hb.position.x, hb.end.y - hb.size.y * hf, hb.size.x, hb.size.y * hf), hcol)

	# ammo bar (right, segmented)
	var seg_h := 6.0
	var gap := 3.0
	var ax := s.x - 56.0
	for i in ammo_max:
		var y := 90.0 + float(ammo_max - 1 - i) * (seg_h + gap)
		var col := faint
		if i < ammo:
			col = Color("ffc233") if ammo <= int(ammo_max * 0.3) else Color(1, 1, 1, 0.95)
		_canvas.draw_rect(Rect2(ax, y, 14.0, seg_h), col)

	# crosshair
	var cc := s * 0.5
	var gap_c := 7.0 if not aim_held else 4.0
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_canvas.draw_line(cc + d * gap_c, cc + d * (gap_c + 7.0), white, 2.0)
	_canvas.draw_circle(cc, 1.6, white)
	if hit_t > 0.0:
		var hc := Color("ff3030") if kill_t > 0.0 else Color.WHITE
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_canvas.draw_line(cc + d * 10.0, cc + d * 18.0, hc, 3.0)

	if not Game.is_mobile():
		return

	# touch buttons
	var c := _btn_centers()
	_draw_button(c["aim"], "AIM", aim_held)
	_draw_button(c["fire"], "FIRE", fire_held)
	_draw_button(c["reload"], "RELOAD", _reload_flash > 0.0, 40.0, 11)
	if _joy_active:
		_canvas.draw_arc(_joy_origin, JOY_RADIUS, 0.0, TAU, 48, faint, 3.0)
		_canvas.draw_circle(_joy_pos, 30.0, Color(1, 1, 1, 0.35))

func _draw_button(center: Vector2, text: String, active: bool, r := R_BTN, fs := 14) -> void:
	if active:
		_canvas.draw_circle(center, r, Color(1, 1, 1, 0.22))
	_canvas.draw_arc(center, r, 0.0, TAU, 48, Color(1, 1, 1, 0.9), 3.0)
	var font := ThemeDB.fallback_font
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	_canvas.draw_string(font, center + Vector2(-ts.x * 0.5, fs * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
