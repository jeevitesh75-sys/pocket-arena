extends Node
# Phone-to-phone link (ENet over Wi-Fi / hotspot). One host, one joiner.
# Added as a child named "Net" of the match scene on both phones, so RPC paths match.

signal remote_ready
signal join_failed
signal peer_left
signal hit_received(amount: float)
signal remote_died
signal remote_fired

const PORT := 47830
const DISC_PORT := 47831
const PING_EVERY := 0.25
const STATE_EVERY := 0.2

var is_host := false
var me_ready := false
var they_ready := false
var started := false
var local_name := "GUEST"
var local_weapon := "pistol"
var remote_name := "OPPONENT"
var remote_weapon := "pistol"
var remote_hp := 100.0
var remote_alive := true
var live := false
var state_fresh := false
var health_source: Callable
var found: Dictionary = { }

var _ping_t := 0.0
var _state_t := 0.0
var _after_start := 0.0
var _bcast: PacketPeerUDP
var _listen: PacketPeerUDP
var _bcast_t := 0.0
var _hooked := false


func _ready() -> void:
	_hook()


func _hook() -> void:
	if _hooked:
		return
	_hooked = true
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connection_failed.connect(func (): join_failed.emit())
	multiplayer.server_disconnected.connect(func (): peer_left.emit())


# ---------------------------------------------------------------- connection

static func link_up(tree: SceneTree) -> bool:
	var mp := tree.get_multiplayer()
	var p := mp.multiplayer_peer
	if p == null or p is OfflineMultiplayerPeer:
		return false
	if p.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return mp.get_peers().size() > 0


static func close_link(tree: SceneTree) -> void:
	var mp := tree.get_multiplayer()
	var p := mp.multiplayer_peer
	if p != null and not (p is OfflineMultiplayerPeer):
		p.close()
	mp.multiplayer_peer = null


func host_game() -> int:
	close_link(get_tree())
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	is_host = true
	_bcast = PacketPeerUDP.new()
	_bcast.set_broadcast_enabled(true)
	_bcast.set_dest_address("255.255.255.255", DISC_PORT)
	return OK


func join_game(ip: String) -> int:
	close_link(get_tree())
	stop_discovery()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip.strip_edges(), PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	is_host = false
	return OK


func reset_state() -> void:
	me_ready = false
	they_ready = false
	started = false
	live = false
	is_host = false
	_bcast = null
	remote_hp = 100.0
	remote_alive = true
	stop_discovery()


func resume_existing() -> void:
	# Rematch: the link is still up from the last match.
	is_host = multiplayer.is_server()
	_hook()


func local_ips() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		var s := String(a)
		if s.contains(":") or s.begins_with("127.") or s.begins_with("169.254."):
			continue
		if s.begins_with("192.168.") or s.begins_with("10."):
			out.append(s)
		elif s.begins_with("172."):
			var parts := s.split(".")
			if parts.size() > 1 and int(parts[1]) >= 16 and int(parts[1]) <= 31:
				out.append(s)
	return out


func start_discovery() -> void:
	if _listen != null:
		return
	_listen = PacketPeerUDP.new()
	if _listen.bind(DISC_PORT) != OK:
		_listen = null


func stop_discovery() -> void:
	if _listen != null:
		_listen.close()
		_listen = null
	found.clear()


func _on_peer_connected(_id: int) -> void:
	_bcast = null
	me_ready = true
	_ping_t = 0.0


func _on_peer_disconnected(_id: int) -> void:
	peer_left.emit()


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if is_host and _bcast != null and not link_up(get_tree()):
		_bcast_t -= delta
		if _bcast_t <= 0.0:
			_bcast_t = 1.0
			_bcast.put_packet(("PA1|%s" % local_name).to_utf8_buffer())
	if _listen != null:
		while _listen.get_available_packet_count() > 0:
			var ip := _listen.get_packet_ip()
			var txt := _listen.get_packet().get_string_from_utf8()
			if txt.begins_with("PA1|") and ip != "":
				found[ip] = { "name": txt.substr(4), "t": Time.get_ticks_msec() }
		var now := Time.get_ticks_msec()
		for k in found.keys():
			if now - int(found[k]["t"]) > 3500:
				found.erase(k)
	if not link_up(get_tree()):
		return
	if me_ready and (not started or _after_start < 2.5):
		if started:
			_after_start += delta
		_ping_t -= delta
		if _ping_t <= 0.0:
			_ping_t = PING_EVERY
			rpc("rpc_ready", local_name, local_weapon)
	if live and health_source.is_valid():
		_state_t -= delta
		if _state_t <= 0.0:
			_state_t = STATE_EVERY
			var st: Array = health_source.call()
			rpc("rpc_state", float(st[0]), bool(st[1]))


func arm() -> void:
	# This phone is in the match scene and wants to start.
	me_ready = true
	_ping_t = 0.0


func mark_started() -> void:
	started = true
	_after_start = 0.0


# ---------------------------------------------------------------- outgoing

func send_hit(amount: float) -> void:
	if live and link_up(get_tree()):
		rpc("rpc_hit", amount)


func send_died() -> void:
	if link_up(get_tree()):
		rpc("rpc_died")


func send_fired() -> void:
	if live and link_up(get_tree()):
		rpc("rpc_fired")


# ---------------------------------------------------------------- incoming

@rpc("any_peer", "call_remote", "reliable")
func rpc_ready(pname: String, weapon: String) -> void:
	remote_name = pname.substr(0, 16)
	remote_weapon = weapon
	if not they_ready:
		they_ready = true
		remote_ready.emit()


@rpc("any_peer", "call_remote", "reliable")
func rpc_hit(amount: float) -> void:
	if live:
		hit_received.emit(clampf(amount, 0.0, 100.0))


@rpc("any_peer", "call_remote", "reliable")
func rpc_died() -> void:
	if live:
		remote_died.emit()


@rpc("any_peer", "call_remote", "unreliable")
func rpc_state(hp: float, alive: bool) -> void:
	remote_hp = hp
	remote_alive = alive
	state_fresh = true


@rpc("any_peer", "call_remote", "unreliable")
func rpc_fired() -> void:
	if live:
		remote_fired.emit()
