extends Control
## Post-match flow: podium -> stats / XP screen -> continue or rematch.

const BG := Color("1d2b4f")
const BLUE := Color("2b45e8")
const GREY := Color("6b7490")

var r: Dictionary

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	r = Game.last_result
	if r.is_empty():
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
		return
	_show_podium()

func _clear() -> void:
	for c in get_children():
		c.queue_free()

func _bg() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

func _label(t: String, size: int, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

func _btn(t: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(190, 54)
	b.add_theme_font_size_override("font_size", 18)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2, 0.28, 0.5) if primary else Color(1, 1, 1, 0.05)
	sb.border_color = Color(1, 1, 1, 0.6)
	sb.set_border_width_all(0 if primary else 2)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	return b

# ---------------------------------------------------------------- podium
func _show_podium() -> void:
	_clear()
	_bg()
	var s := get_viewport_rect().size
	var title := _label("VICTORY" if r["victory"] else "DEFEAT", 64, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	title.position = Vector2(0, 14)
	title.size = Vector2(s.x, 80)
	add_child(title)
	var sub := _label("FREE FOR ALL  ·  %d PLAYERS" % r["total"], 15, Color("c9d3f0"), HORIZONTAL_ALIGNMENT_CENTER)
	sub.position = Vector2(0, 92)
	sub.size = Vector2(s.x, 20)
	add_child(sub)

	var ranks: Array = r["ranks"]
	var col_w := 170.0
	var gap := 12.0
	var heights := [200.0, 150.0, 110.0, 80.0]
	# classic order: 2nd, 1st, 3rd
	var order: Array = []
	if ranks.size() >= 3:
		order = [1, 0, 2]
	elif ranks.size() == 2:
		order = [1, 0]
	else:
		order = [0]
	var total_w := order.size() * col_w + (order.size() - 1) * gap
	var x0 := (s.x - total_w) * 0.5
	var base_y := s.y - 20.0
	for i in order.size():
		var idx: int = order[i]
		var h: float = heights[idx]
		var x := x0 + i * (col_w + gap)
		var block := ColorRect.new()
		block.color = BLUE if idx == 0 else GREY
		block.position = Vector2(x, base_y - h)
		block.size = Vector2(col_w, h)
		add_child(block)
		var num := _label(str(idx + 1), 44, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		num.position = Vector2(x, base_y - h + 8)
		num.size = Vector2(col_w, 56)
		add_child(num)
		var nm := _label(ranks[idx]["name"] + ("  [YOU]" if ranks[idx]["you"] else ""), 16, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		nm.position = Vector2(x - 10, base_y - h - 56)
		nm.size = Vector2(col_w + 20, 22)
		add_child(nm)
		var kl := _label("%d ELIMS  ·  %s" % [ranks[idx]["kills"], Game.WEAPONS[ranks[idx]["weapon"]]["name"]], 12, Color("c9d3f0"), HORIZONTAL_ALIGNMENT_CENTER)
		kl.position = Vector2(x - 10, base_y - h - 30)
		kl.size = Vector2(col_w + 20, 18)
		add_child(kl)

	var cont := _btn("CONTINUE", true)
	cont.position = Vector2(s.x - 210, 20)
	cont.pressed.connect(_show_stats)
	add_child(cont)

# ---------------------------------------------------------------- stats / xp
func _show_stats() -> void:
	_clear()
	_bg()
	var s := get_viewport_rect().size
	var title := _label("VICTORY" if r["victory"] else "DEFEAT", 56, Color.WHITE)
	title.position = Vector2(60, 30)
	add_child(title)

	var suffix: String = ["ST", "ND", "RD", "TH"][mini(int(r["place"]) - 1, 3)]
	var badge := _label("%d%s  OF %d" % [r["place"], suffix, r["total"]], 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	badge.position = Vector2(s.x - 220, 36)
	badge.size = Vector2(160, 36)
	add_child(badge)

	# weapon panel
	var panel := ColorRect.new()
	panel.color = BLUE
	panel.position = Vector2(0, 140)
	panel.size = Vector2(s.x * 0.5, 210)
	add_child(panel)
	var wname := _label(Game.WEAPONS[r["weapon"]]["name"], 38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	wname.position = Vector2(0, 170)
	wname.size = Vector2(s.x * 0.5, 50)
	add_child(wname)
	var stats := _label("ELIMS %d      ACCURACY %d%%      DAMAGE %d" % [r["kills"], r["accuracy"], r["damage"]], 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	stats.position = Vector2(0, 280)
	stats.size = Vector2(s.x * 0.5, 30)
	add_child(stats)

	# xp
	var rx := s.x * 0.55
	var xp_l := _label("+%d XP" % r["xp_gain"], 44, Color.WHITE)
	xp_l.position = Vector2(rx, 150)
	add_child(xp_l)
	var lv := _label("LEVEL %d" % Game.level, 22, Color("c9d3f0"))
	lv.position = Vector2(rx, 215)
	add_child(lv)
	var bar := ProgressBar.new()
	bar.position = Vector2(rx, 252)
	bar.size = Vector2(s.x * 0.38, 16)
	bar.show_percentage = false
	bar.max_value = Game.xp_needed(Game.level)
	bar.value = float(r["xp0"]) if Game.level == int(r["lv0"]) else 0.0
	add_child(bar)
	var tw := create_tween()
	tw.tween_property(bar, "value", float(Game.xp), 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if Game.level > int(r["lv0"]):
		var up := _label("LEVEL UP!", 22, Color("ffc233"))
		up.position = Vector2(rx, 280)
		add_child(up)

	var rematch := _btn("RUN IT BACK", false)
	rematch.position = Vector2(s.x - 420, s.y - 84)
	rematch.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/match.tscn"))
	add_child(rematch)
	var cont := _btn("CONTINUE", true)
	cont.position = Vector2(s.x - 215, s.y - 84)
	cont.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	add_child(cont)
