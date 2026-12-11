extends Control
## Main menu, built entirely in code so there is no fragile scene data.

const BG := Color("1d2b4f")
const ACCENT := Color("3b5bff")

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 40)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	add_child(margin)
	margin.add_child(root)

	# ---- left: title + profile
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(left)
	left.add_child(_label("POCKET ARENA", 64, Color.WHITE))
	left.add_child(_label("FREE FOR ALL  ·  YOU VS BOTS", 16, Color("9fb0d9")))
	left.add_child(_spacer(24))
	left.add_child(_label("LEVEL %d" % Game.level, 28, Color.WHITE))
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(320, 18)
	bar.max_value = Game.xp_needed(Game.level)
	bar.value = Game.xp
	bar.show_percentage = false
	left.add_child(bar)
	left.add_child(_label("%d / %d XP" % [Game.xp, Game.xp_needed(Game.level)], 14, Color("9fb0d9")))

	# ---- right: buttons
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(380, 0)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 14)
	root.add_child(right)

	var play := _button("PLAY", true)
	play.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/match.tscn"))
	right.add_child(play)

	var weapon_btn := _button("WEAPON: " + Game.WEAPONS[Game.weapon_id]["name"], false)
	weapon_btn.pressed.connect(func():
		var ids: Array = Game.WEAPONS.keys()
		Game.weapon_id = ids[(ids.find(Game.weapon_id) + 1) % ids.size()]
		weapon_btn.text = "WEAPON: " + Game.WEAPONS[Game.weapon_id]["name"]
		Game.save())
	right.add_child(weapon_btn)

	var cam_btn := _button("", false)
	var set_cam_text := func(): cam_btn.text = "BACKGROUND: " + ("LIVE CAMERA (AR)" if Game.use_camera_bg else "VIRTUAL ARENA")
	set_cam_text.call()
	cam_btn.pressed.connect(func():
		Game.use_camera_bg = not Game.use_camera_bg
		set_cam_text.call()
		Game.save())
	right.add_child(cam_btn)

	if Game.is_mobile():
		var gyro_btn := _button("", false)
		var set_gyro_text := func(): gyro_btn.text = "GYRO AIM: " + ("ON" if Game.gyro_enabled else "OFF")
		set_gyro_text.call()
		gyro_btn.pressed.connect(func():
			Game.gyro_enabled = not Game.gyro_enabled
			set_gyro_text.call()
			Game.save())
		right.add_child(gyro_btn)

	if not OS.has_feature("android") and not OS.has_feature("web"):
		var quit := _button("QUIT", false)
		quit.pressed.connect(func(): get_tree().quit())
		right.add_child(quit)

func _label(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c

func _button(t: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 58)
	b.add_theme_font_size_override("font_size", 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = ACCENT if primary else Color(1, 1, 1, 0.08)
	sb.border_color = Color(1, 1, 1, 0.5)
	sb.set_border_width_all(0 if primary else 2)
	sb.set_corner_radius_all(4)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	var pressed := sb.duplicate() as StyleBoxFlat
	pressed.bg_color = sb.bg_color.lightened(0.2)
	b.add_theme_stylebox_override("pressed", pressed)
	return b
