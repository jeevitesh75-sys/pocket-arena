extends Node
## Global singleton ("Game"): settings, save data, weapon stats, input map, GLB loader.

const SAVE_PATH := "user://save.cfg"

# Weapon table. glb = model in assets/weapons/ (Quaternius guns: barrel points +X, handled below).
const WEAPONS := {
	"pistol": {
		"name": "PISTOL", "glb": "res://assets/weapons/pistol.glb",
		"damage": 23.0, "mag": 17, "fire_rate": 4.5, "auto": false,
		"reload_time": 1.2, "spread": 0.004, "recoil": 0.035,
		# camera-space position of the grip: hip and aimed-down-sights
		"hip_offset": Vector3(0.15, -0.15, -0.32), "ads_offset": Vector3(0.0, -0.085, -0.26),
		"muzzle": Vector3(0.0, 0.06, -0.16), "color": Color(0.12, 0.12, 0.14)
	},
	"smg": {
		"name": "SMG", "glb": "res://assets/weapons/smg.glb",
		"damage": 12.0, "mag": 30, "fire_rate": 13.0, "auto": true,
		"reload_time": 1.7, "spread": 0.012, "recoil": 0.02,
		"hip_offset": Vector3(0.16, -0.16, -0.36), "ads_offset": Vector3(0.0, -0.112, -0.30),
		"muzzle": Vector3(0.0, 0.09, -0.245), "color": Color(0.15, 0.13, 0.1)
	},
}

# First-person arms rig (J-Toastie FPS rig). The rig faces +X and is ~17x too big, so it is
# rotated 90 degrees about Y and scaled by RIG_SCALE. Our guns (also +X forward) sit in the right
# hand's "Root" bone: GUN_IN_ROOT is that placement (computed from the rig's bone data).
# Nudge RIG_GUN_POS / GUN_SCALE if a gun floats too far from the hands.
const HANDS_GLB := "res://assets/hands/hands.glb"
const RIG_SCALE := 0.058
const GUN_SCALE := 1.8
const RIG_GUN_POS := Vector3(1.98, 0.55, 3.70)   # grip position in the rig's own units
const GUN_IN_ROOT := Transform3D(
	Basis(Vector3(0.0047101, 0.0015708, -0.0019902), Vector3(-0.0014198, 0.0051129, 0.0006752), Vector3(0.0021005, -0.0000663, 0.0049190)),
	Vector3(0.0002362, 0.0001296, -0.0001023))

var xp: int = 0
var level: int = 1
var use_camera_bg: bool = false     # AR-style live camera background (default on for phones)
var gyro_enabled: bool = true
var sensitivity: float = 1.0
var gyro_sensitivity: float = 1.0
var weapon_id: String = "pistol"
var last_result: Dictionary = {}

func _ready() -> void:
	_setup_input()
	use_camera_bg = is_mobile()
	load_save()

# ---------------------------------------------------------------- input map
func _setup_input() -> void:
	_key("move_forward", KEY_W); _key("move_back", KEY_S)
	_key("move_left", KEY_A); _key("move_right", KEY_D)
	_key("reload", KEY_R); _key("pause", KEY_ESCAPE); _key("jump", KEY_SPACE)
	_mouse("fire", MOUSE_BUTTON_LEFT); _mouse("aim", MOUSE_BUTTON_RIGHT)

func _key(action: String, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var e := InputEventKey.new()
	e.physical_keycode = keycode
	InputMap.action_add_event(action, e)

func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var e := InputEventMouseButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)

# ---------------------------------------------------------------- save / xp
func xp_needed(lv: int) -> int:
	return 100 + (lv - 1) * 60

func add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_needed(level):
		xp -= xp_needed(level)
		level += 1
	save()

func save() -> void:
	var c := ConfigFile.new()
	c.set_value("p", "xp", xp)
	c.set_value("p", "level", level)
	c.set_value("p", "camera", use_camera_bg)
	c.set_value("p", "gyro", gyro_enabled)
	c.set_value("p", "sens", sensitivity)
	c.set_value("p", "gsens", gyro_sensitivity)
	c.set_value("p", "weapon", weapon_id)
	c.save(SAVE_PATH)

func load_save() -> void:
	var c := ConfigFile.new()
	if c.load(SAVE_PATH) != OK:
		return
	xp = c.get_value("p", "xp", 0)
	level = c.get_value("p", "level", 1)
	use_camera_bg = c.get_value("p", "camera", use_camera_bg)
	gyro_enabled = c.get_value("p", "gyro", true)
	sensitivity = c.get_value("p", "sens", 1.0)
	gyro_sensitivity = c.get_value("p", "gsens", 1.0)
	weapon_id = c.get_value("p", "weapon", "pistol")

# ---------------------------------------------------------------- helpers
func is_mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or "--touch" in OS.get_cmdline_user_args()

## Returns an instance of an imported GLB, or null when the file isn't there.
func load_model(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is PackedScene:
			return res.instantiate() as Node3D
	return null
