extends CanvasLayer
# Lobby (Solo / Host / Join), in-match MARK + distance buttons, and the enemy name tag
# that is drawn on top of the real person in the camera view.

signal solo_chosen
signal host_chosen
signal join_requested(ip: String)
signal back_requested
signal mark_pressed
signal dist_changed(meters: float)

const DISTS := [2.0, 3.0, 5.0, 8.0, 12.0]
const CFG := "user://pocketarena_mp.cfg"
const GREY := Color("c9d3f0")
const AMBER := Color("ffc233")

var net: Node
var player: Node
var remote: Node

var _di := 2
var _lobby: Control
var _box: VBoxContainer
var _ingame: Control
var _tags: Control
var _bar: HBoxContainer
var _dist_btn: Button
var _mark_btn: Button
var _state := ""
var _found_sig := ""
var _found_box: VBoxContainer
var _ip_edit: LineEdit


func _ready() -> void:
	layer = 120
	_build_lobby()
	_build_ingame()
	_lobby.visible = false
	_ingame.visible = false


func current_dist() -> float:
	return float(DISTS[_di])


# ---------------------------------------------------------------- building

func _build_lobby() -> void:
	_lobby = Control.new()
	_lobby.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_lobby)
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.09, 0.18, 0.88)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby.add_child(cc)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_box.custom_minimum_size = Vector2(420, 0)
	cc.add_child(_box)


func _build_ingame() -> void:
	_ingame = Control.new()
	_ingame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ingame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ingame)
	_tags = Control.new()
	_tags.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tags.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tags.draw.connect(_draw_tags)
	_ingame.add_child(_tags)
	_bar = HBoxContainer.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_constant_override("separation", 8)
	_ingame.add_child(_bar)
	_dist_btn = _make_btn("5 M", false, 88.0, 44.0, 17)
	_dist_btn.pressed.connect(_cycle_dist)
	_bar.add_child(_dist_btn)
	_mark_btn = _make_btn("MARK ENEMY", true, 170.0, 44.0, 17)
	_mark_btn.button_down.connect(func (): mark_pressed.emit())
	_bar.add_child(_mark_btn)
	_refresh_dist_text()


func _make_btn(t: String, primary: bool, w := 300.0, h := 54.0, fs := 20) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", fs)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.17, 0.27, 0.91, 0.95) if primary else Color(0.1, 0.12, 0.2, 0.75)
	sb.border_color = Color(1, 1, 1, 0.65)
	sb.set_border_width_all(0 if primary else 2)
	sb.set_corner_radius_all(4)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_stylebox_override("focus", sb)
	return b


func _clear_box() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_found_box = null
	_ip_edit = null


func _add_label(t: String, size: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	_box.add_child(l)
	return l


func _add_btn(t: String, primary: bool) -> Button:
	var b := _make_btn(t, primary)
	_box.add_child(b)
	return b


# ---------------------------------------------------------------- screens

func show_menu(msg := "") -> void:
	_state = "menu"
	_ingame.visible = false
	_lobby.visible = true
	_clear_box()
	_add_label("POCKET ARENA", 44)
	_add_label("CHOOSE YOUR MATCH", 16, GREY)
	if msg != "":
		_add_label(msg, 18, AMBER)
	var solo := _add_btn("SOLO  (BOTS)", false)
	solo.pressed.connect(func (): solo_chosen.emit())
	var host := _add_btn("HOST  (2 PLAYERS)", true)
	host.pressed.connect(func (): host_chosen.emit())
	var join := _add_btn("JOIN  (2 PLAYERS)", true)
	join.pressed.connect(show_join)


func show_host(ips: Array) -> void:
	_state = "host"
	_ingame.visible = false
	_lobby.visible = true
	_clear_box()
	_add_label("WAITING FOR YOUR OPPONENT", 26)
	_add_label("Both phones on the same Wi-Fi or hotspot.\nOpponent taps JOIN.", 16, GREY)
	if ips.is_empty():
		_add_label("No network address found - turn on Wi-Fi or a hotspot", 16, AMBER)
	else:
		_add_label("YOUR ADDRESS", 14, GREY)
		_add_label("   ".join(PackedStringArray(ips)), 28, AMBER)
	var back := _add_btn("BACK", false)
	back.pressed.connect(func (): back_requested.emit())


func show_join() -> void:
	_state = "join"
	_ingame.visible = false
	_lobby.visible = true
	_clear_box()
	_found_sig = ""
	_add_label("JOIN A MATCH", 30)
	_add_label("Hosts on this network appear below", 15, GREY)
	_found_box = VBoxContainer.new()
	_found_box.add_theme_constant_override("separation", 6)
	_box.add_child(_found_box)
	_add_label("or type the host's address", 15, GREY)
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "192.168.1.23"
	_ip_edit.text = _load_ip()
	_ip_edit.custom_minimum_size = Vector2(300, 48)
	_ip_edit.add_theme_font_size_override("font_size", 22)
	_ip_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(_ip_edit)
	var go := _add_btn("CONNECT", true)
	go.pressed.connect(func (): _request_join(_ip_edit.text))
	var back := _add_btn("BACK", false)
	back.pressed.connect(func (): back_requested.emit())
	if net:
		net.start_discovery()


func show_status(text: String, with_back := true) -> void:
	_state = "status"
	_ingame.visible = false
	_lobby.visible = true
	_clear_box()
	_add_label(text, 28)
	if with_back:
		var back := _add_btn("CANCEL", false)
		back.pressed.connect(func (): back_requested.emit())


func show_ingame() -> void:
	_state = "ingame"
	_lobby.visible = false
	_ingame.visible = true


func hide_all() -> void:
	_state = ""
	_lobby.visible = false
	_ingame.visible = false


func set_marked(on: bool) -> void:
	_mark_btn.text = "RE-MARK" if on else "MARK ENEMY"


func _request_join(ip: String) -> void:
	var clean := ip.strip_edges()
	if clean == "":
		return
	_save_ip(clean)
	join_requested.emit(clean)


func _cycle_dist() -> void:
	_di = (_di + 1) % DISTS.size()
	_refresh_dist_text()
	dist_changed.emit(current_dist())


func _refresh_dist_text() -> void:
	if _dist_btn:
		_dist_btn.text = "%d M" % int(DISTS[_di])


func _load_ip() -> String:
	var cf := ConfigFile.new()
	if cf.load(CFG) == OK:
		return String(cf.get_value("mp", "ip", ""))
	return ""


func _save_ip(ip: String) -> void:
	var cf := ConfigFile.new()
	cf.load(CFG)
	cf.set_value("mp", "ip", ip)
	cf.save(CFG)


# ---------------------------------------------------------------- per frame

func _process(_delta: float) -> void:
	if _ingame.visible:
		var vs := _ingame.size
		_bar.position = Vector2((vs.x - _bar.size.x) * 0.5, 54.0)
		_tags.queue_redraw()
	if _state == "join" and net != null and _found_box != null:
		var sig := ",".join(PackedStringArray(net.found.keys()))
		if sig != _found_sig:
			_found_sig = sig
			for c in _found_box.get_children():
				_found_box.remove_child(c)
				c.queue_free()
			for ip in net.found.keys():
				var nm: String = String(net.found[ip]["name"])
				var b := _make_btn("%s   %s" % [nm, ip], true, 300.0, 50.0, 18)
				var addr: String = String(ip)
				b.pressed.connect(func (): _request_join(addr))
				_found_box.add_child(b)


func _draw_tags() -> void:
	if remote == null or player == null or not remote.marked:
		return
	var cam: Camera3D = player.cam
	if cam == null:
		return
	var vs := _tags.size
	var f: Font = ThemeDB.fallback_font
	var alive: bool = remote.alive
	var col := Color(1.0, 0.35, 0.25) if alive else Color(0.75, 0.75, 0.75)
	var head: Vector3 = remote.global_position + Vector3(0.0, 2.05, 0.0)
	var on_screen := not cam.is_position_behind(head)
	var p := Vector2.ZERO
	if on_screen:
		p = cam.unproject_position(head)
		on_screen = p.x > 24.0 and p.x < vs.x - 24.0 and p.y > 24.0 and p.y < vs.y - 24.0
	var nm := String(remote.fighter_name)
	if not alive:
		nm += "  DOWN"
	if on_screen:
		var frac := clampf(float(remote.health) / 100.0, 0.0, 1.0)
		var base := Vector2(p.x - 100.0, p.y - 34.0)
		_tags.draw_string_outline(f, base, nm, HORIZONTAL_ALIGNMENT_CENTER, 200.0, 20, 5, Color(0, 0, 0, 0.85))
		_tags.draw_string(f, base, nm, HORIZONTAL_ALIGNMENT_CENTER, 200.0, 20, col)
		_tags.draw_rect(Rect2(p.x - 52.0, p.y - 28.0, 104.0, 10.0), Color(0, 0, 0, 0.65))
		_tags.draw_rect(Rect2(p.x - 50.0, p.y - 26.0, 100.0 * frac, 6.0), col)
		_tags.draw_colored_polygon(PackedVector2Array([Vector2(p.x - 9.0, p.y - 14.0), Vector2(p.x + 9.0, p.y - 14.0), Vector2(p.x, p.y)]), col)
	else:
		var d := wrapf(float(remote.bearing) - float(player.yaw), - PI, PI)
		var s := -1.0 if d > 0.0 else 1.0
		var x := 30.0 if d > 0.0 else vs.x - 30.0
		var y := vs.y * 0.5
		_tags.draw_colored_polygon(PackedVector2Array([Vector2(x + s * 16.0, y), Vector2(x - s * 10.0, y - 18.0), Vector2(x - s * 10.0, y + 18.0)]), col)
		var tx := clampf(x - 60.0, 4.0, vs.x - 124.0)
		_tags.draw_string_outline(f, Vector2(tx, y + 40.0), nm, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, 4, Color(0, 0, 0, 0.85))
		_tags.draw_string(f, Vector2(tx, y + 40.0), nm, HORIZONTAL_ALIGNMENT_CENTER, 120.0, 14, col)
