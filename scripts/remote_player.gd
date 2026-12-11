extends StaticBody3D
# Stand-in for the REAL opponent on the other phone.
# In AR mode it is invisible (the real person on the camera feed is the picture);
# it only provides the hit box that your shots land on.
# It sits at a bearing + distance from you that you set with the MARK button.

const BASE_Y := 0.3       # lifts the hit box so a level aim is a body shot, aiming higher is a headshot
const HIT_LAYER := 2      # same layer the bots use (player ray mask = 3)

var fighter_name := "OPPONENT"
var weapon_id := "pistol"
var kills := 0
var health := 100.0
var alive := true
var marked := false
var live := false
var bearing := 0.0
var dist := 5.0
var anchor: Node3D
var net: Node

var _cap: CapsuleShape3D
var _vis: MeshInstance3D
var _on := false
var _ar := true


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	_cap = CapsuleShape3D.new()
	_cap.height = 2.4
	_cap.radius = 0.45
	var cs := CollisionShape3D.new()
	cs.shape = _cap
	cs.position.y = 0.9
	add_child(cs)
	_vis = MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.3
	cm.height = 1.8
	_vis.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.35, 0.15)
	_vis.material_override = m
	_vis.position.y = 0.9 - BASE_Y + 0.05
	_vis.visible = false
	add_child(_vis)


func set_ar(on: bool) -> void:
	_ar = on


func mark(new_bearing: float, new_dist: float) -> void:
	bearing = new_bearing
	dist = new_dist
	marked = true
	if _cap:
		_cap.radius = clampf(0.35 + dist * 0.03, 0.4, 0.8)


func set_dist(new_dist: float) -> void:
	dist = new_dist
	if _cap:
		_cap.radius = clampf(0.35 + dist * 0.03, 0.4, 0.8)


func direction() -> Vector3:
	return Vector3(- sin(bearing), 0.0, - cos(bearing))


func _process(_delta: float) -> void:
	if anchor == null:
		return
	global_position = anchor.global_position + direction() * dist + Vector3(0.0, BASE_Y, 0.0)
	var want := marked and alive and live
	if want != _on:
		_on = want
		collision_layer = HIT_LAYER if want else 0
	if _vis:
		_vis.visible = (not _ar) and marked and alive


# Called by the local player's raycast. The real health lives on the other phone;
# we just forward the damage and predict whether it was a kill for the hit marker.
func take_damage(amount: float, _attacker: Object, _hit_pos: Vector3) -> bool:
	if not alive or not live:
		return false
	health = maxf(0.0, health - amount)
	if net != null:
		net.send_hit(amount)
	if health <= 0.0:
		alive = false
		return true
	return false
