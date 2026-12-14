extends Node

## NetworkManager (Autoload) — DBZ: D-Chain Online 1v1
## Soporta transporte ENet (LAN / IP directa) y transporte Relay por código de sala (WebSocket).
## Expone una API uniforme de acciones y snapshots para NetStateSync.gd.

enum TransportMode { OFFLINE = 0, ENET_LAN = 1, RELAY_ROOM = 2 }
enum NetRole { NONE = 0, HOST = 1, CLIENT = 2 }

signal connection_state_changed(state: String, detail: String)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
signal match_ready(is_host: bool, remote_char_key: String, stage_path: String)
signal remote_state_received(state: Dictionary)
signal remote_action_received(action_id: StringName, payload: Dictionary)
signal host_snapshot_received(snapshot: Dictionary)
signal room_code_assigned(room_code: String)
signal ping_updated(rtt_ms: int)
signal public_rooms_received(rooms: Array)
signal quick_match_status_changed(searching: bool, detail: String)

const DEFAULT_LAN_PORT: int = 7777
const DEFAULT_RELAY_URL: String = "wss://dbz-d-chain.onrender.com"
const PROTOCOL_VERSION: int = 1
const PING_INTERVAL_SEC: float = 2.0

var transport_mode: int = TransportMode.OFFLINE
var net_role: int = NetRole.NONE
var remote_peer_id: int = 0
var local_char_key: String = "GOKU"
var remote_char_key: String = "VEGETA"
var match_stage_path: String = "res://cell_games_arena.tscn"
var room_code: String = ""
var relay_url: String = DEFAULT_RELAY_URL
var last_rtt_ms: int = 0
var connection_status_text: String = "OFFLINE"

var _enet_peer: ENetMultiplayerPeer = null
var _ws_peer: WebSocketPeer = null
var _ws_connected: bool = false
var _ws_pending_create: bool = false
var _ws_pending_create_public: bool = true
var _ws_pending_host_name: String = ""
var _ws_pending_join_code: String = ""
var _ws_pending_list_rooms: bool = false
var _ws_pending_quick_match: bool = false
var _ping_timer: float = 0.0
var _state_sync_node: Node = null

const NetStateSyncScript = preload("res://scripts/net/NetStateSync.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_enet_peer_connected)
	multiplayer.peer_disconnected.connect(_on_enet_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_enet_connected_to_server)
	multiplayer.connection_failed.connect(_on_enet_connection_failed)
	multiplayer.server_disconnected.connect(_on_enet_server_disconnected)

	_state_sync_node = NetStateSyncScript.new()
	_state_sync_node.name = "NetStateSync"
	add_child(_state_sync_node)

	call_deferred("_parse_cmdline_network_args")


func _process(delta: float) -> void:
	if transport_mode == TransportMode.RELAY_ROOM and _ws_peer != null:
		_poll_relay_websocket()

	if is_online() and has_remote_peer():
		_ping_timer += delta
		if _ping_timer >= PING_INTERVAL_SEC:
			_ping_timer = 0.0
			_send_ping()


func is_online() -> bool:
	return transport_mode != TransportMode.OFFLINE


func is_match_host() -> bool:
	return is_online() and net_role == NetRole.HOST


func is_match_client() -> bool:
	return is_online() and net_role == NetRole.CLIENT


func has_remote_peer() -> bool:
	if transport_mode == TransportMode.ENET_LAN:
		return remote_peer_id > 0
	if transport_mode == TransportMode.RELAY_ROOM:
		return _ws_connected and remote_peer_id > 0
	return false


func host_lan(port: int = DEFAULT_LAN_PORT, char_key: String = "GOKU", stage_path: String = "") -> Error:
	disconnect_online()
	local_char_key = char_key.to_upper()
	if not stage_path.is_empty():
		match_stage_path = stage_path

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, 1)
	if err != OK:
		_set_status("ERROR", "No se pudo abrir puerto LAN %d (err=%d)" % [port, err])
		return err

	_enet_peer = peer
	multiplayer.multiplayer_peer = peer
	transport_mode = TransportMode.ENET_LAN
	net_role = NetRole.HOST
	remote_peer_id = 0
	_set_status("HOSTING_LAN", "Esperando rival en LAN :%d..." % port)
	print("[NetworkManager] Host LAN activo en puerto %d (PJ=%s)" % [port, local_char_key])
	return OK


func join_lan(ip: String, port: int = DEFAULT_LAN_PORT, char_key: String = "VEGETA") -> Error:
	disconnect_online()
	local_char_key = char_key.to_upper()

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(ip, port)
	if err != OK:
		_set_status("ERROR", "No se pudo conectar a %s:%d (err=%d)" % [ip, port, err])
		return err

	_enet_peer = peer
	multiplayer.multiplayer_peer = peer
	transport_mode = TransportMode.ENET_LAN
	net_role = NetRole.CLIENT
	remote_peer_id = 0
	_set_status("CONNECTING_LAN", "Conectando a %s:%d..." % [ip, port])
	print("[NetworkManager] Conectando a Host LAN %s:%d (PJ=%s)" % [ip, port, local_char_key])
	return OK


func create_relay_room(server_url: String = "", char_key: String = "GOKU", stage_path: String = "", is_public: bool = true, host_name: String = "") -> Error:
	disconnect_online()
	local_char_key = char_key.to_upper()
	if not stage_path.is_empty():
		match_stage_path = stage_path
	if not server_url.is_empty():
		relay_url = server_url

	_ws_peer = WebSocketPeer.new()
	var err: Error = _ws_peer.connect_to_url(relay_url)
	if err != OK:
		_ws_peer = null
		_set_status("ERROR", "No se pudo conectar al Relay %s (err=%d)" % [relay_url, err])
		return err

	transport_mode = TransportMode.RELAY_ROOM
	net_role = NetRole.HOST
	_ws_connected = false
	_ws_pending_create = true
	_ws_pending_create_public = is_public
	_ws_pending_host_name = host_name if not host_name.is_empty() else local_char_key
	_ws_pending_join_code = ""
	_ws_pending_list_rooms = false
	_ws_pending_quick_match = false
	remote_peer_id = 0
	room_code = ""
	_set_status("CONNECTING_RELAY", "Creando sala %s en Relay..." % ("pública" if is_public else "privada"))
	print("[NetworkManager] Conectando al Relay %s para crear sala (%s)..." % [relay_url, "PUBLICA" if is_public else "PRIVADA"])
	return OK


func fetch_public_rooms(server_url: String = "") -> Error:
	if not server_url.is_empty():
		relay_url = server_url
	if transport_mode == TransportMode.RELAY_ROOM and _ws_peer != null and _ws_connected and remote_peer_id == 0:
		_ws_send_json({"t": "list_rooms"})
		return OK

	disconnect_online()
	_ws_peer = WebSocketPeer.new()
	var err: Error = _ws_peer.connect_to_url(relay_url)
	if err != OK:
		_ws_peer = null
		_set_status("ERROR", "No se pudo conectar al Relay %s (err=%d)" % [relay_url, err])
		return err

	transport_mode = TransportMode.RELAY_ROOM
	net_role = NetRole.NONE
	_ws_connected = false
	_ws_pending_create = false
	_ws_pending_join_code = ""
	_ws_pending_list_rooms = true
	_ws_pending_quick_match = false
	remote_peer_id = 0
	room_code = ""
	_set_status("BROWSING_ROOMS", "Consultando salas públicas...")
	return OK


func start_quick_match(char_key: String = "GOKU", stage_path: String = "", server_url: String = "") -> Error:
	disconnect_online()
	local_char_key = char_key.to_upper()
	if not stage_path.is_empty():
		match_stage_path = stage_path
	if not server_url.is_empty():
		relay_url = server_url

	_ws_peer = WebSocketPeer.new()
	var err: Error = _ws_peer.connect_to_url(relay_url)
	if err != OK:
		_ws_peer = null
		_set_status("ERROR", "No se pudo conectar al Relay %s (err=%d)" % [relay_url, err])
		return err

	transport_mode = TransportMode.RELAY_ROOM
	net_role = NetRole.NONE
	_ws_connected = false
	_ws_pending_create = false
	_ws_pending_join_code = ""
	_ws_pending_list_rooms = false
	_ws_pending_quick_match = true
	remote_peer_id = 0
	room_code = ""
	_set_status("QUICK_MATCH", "Buscando rival en línea...")
	quick_match_status_changed.emit(true, "Conectando al servidor...")
	return OK


func cancel_quick_match() -> void:
	if transport_mode == TransportMode.RELAY_ROOM and _ws_connected:
		_ws_send_json({"t": "cancel_quick_match"})
	quick_match_status_changed.emit(false, "Búsqueda cancelada")
	disconnect_online()


func join_relay_room(code: String, server_url: String = "", char_key: String = "VEGETA") -> Error:
	disconnect_online()
	local_char_key = char_key.to_upper()
	if not server_url.is_empty():
		relay_url = server_url

	var clean_code: String = code.strip_edges().to_upper()
	if clean_code.length() < 4:
		_set_status("ERROR", "Código de sala inválido")
		return ERR_INVALID_PARAMETER

	_ws_peer = WebSocketPeer.new()
	var err: Error = _ws_peer.connect_to_url(relay_url)
	if err != OK:
		_ws_peer = null
		_set_status("ERROR", "No se pudo conectar al Relay %s (err=%d)" % [relay_url, err])
		return err

	transport_mode = TransportMode.RELAY_ROOM
	net_role = NetRole.CLIENT
	_ws_connected = false
	_ws_pending_create = false
	_ws_pending_join_code = clean_code
	remote_peer_id = 0
	room_code = clean_code
	_set_status("CONNECTING_RELAY", "Uniéndose a sala %s..." % clean_code)
	print("[NetworkManager] Conectando al Relay %s para unirse a sala %s..." % [relay_url, clean_code])
	return OK


func disconnect_online() -> void:
	var was_online: bool = is_online()
	if _enet_peer != null:
		_enet_peer.close()
		_enet_peer = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	if _ws_peer != null:
		_ws_peer.close()
		_ws_peer = null

	transport_mode = TransportMode.OFFLINE
	net_role = NetRole.NONE
	remote_peer_id = 0
	room_code = ""
	_ws_connected = false
	_ws_pending_create = false
	_ws_pending_join_code = ""
	_ws_pending_list_rooms = false
	_ws_pending_quick_match = false
	last_rtt_ms = 0
	Engine.time_scale = 1.0

	if was_online:
		_set_status("OFFLINE", "Desconectado (Modo Offline vs IA)")
		peer_left.emit(0)


func send_fighter_state(state: Dictionary) -> void:
	if not has_remote_peer():
		return
	if transport_mode == TransportMode.ENET_LAN:
		_rpc_receive_fighter_state.rpc_id(remote_peer_id, state)
	elif transport_mode == TransportMode.RELAY_ROOM:
		_ws_send_json({"t": "state", "d": state})


func send_combat_action(action_id: StringName, payload: Dictionary = {}) -> void:
	if not has_remote_peer():
		return
	if transport_mode == TransportMode.ENET_LAN:
		_rpc_receive_combat_action.rpc_id(remote_peer_id, String(action_id), payload)
	elif transport_mode == TransportMode.RELAY_ROOM:
		_ws_send_json({"t": "action", "id": String(action_id), "d": payload})


func send_host_snapshot(snapshot: Dictionary) -> void:
	if not is_match_host() or not has_remote_peer():
		return
	if transport_mode == TransportMode.ENET_LAN:
		_rpc_receive_host_snapshot.rpc_id(remote_peer_id, snapshot)
	elif transport_mode == TransportMode.RELAY_ROOM:
		_ws_send_json({"t": "snap", "d": snapshot})


func _send_handshake() -> void:
	var payload: Dictionary = {
		"proto": PROTOCOL_VERSION,
		"char_key": local_char_key,
		"stage_path": match_stage_path,
		"is_host": is_match_host()
	}
	if transport_mode == TransportMode.ENET_LAN and remote_peer_id > 0:
		_rpc_receive_handshake.rpc_id(remote_peer_id, payload)
	elif transport_mode == TransportMode.RELAY_ROOM and _ws_connected:
		_ws_send_json({"t": "hello", "d": payload})


func _send_ping() -> void:
	var now_ms: int = Time.get_ticks_msec()
	if transport_mode == TransportMode.ENET_LAN and remote_peer_id > 0:
		_rpc_ping.rpc_id(remote_peer_id, now_ms)
	elif transport_mode == TransportMode.RELAY_ROOM and _ws_connected:
		_ws_send_json({"t": "ping", "ts": now_ms})


@rpc("any_peer", "call_remote", "reliable")
func _rpc_receive_handshake(payload: Dictionary) -> void:
	_handle_handshake(payload)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_receive_fighter_state(state: Dictionary) -> void:
	remote_state_received.emit(state)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_receive_combat_action(action_name: String, payload: Dictionary) -> void:
	remote_action_received.emit(StringName(action_name), payload)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_receive_host_snapshot(snapshot: Dictionary) -> void:
	host_snapshot_received.emit(snapshot)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_ping(sent_ms: int) -> void:
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0:
		_rpc_pong.rpc_id(sender_id, sent_ms)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_pong(sent_ms: int) -> void:
	last_rtt_ms = maxi(0, Time.get_ticks_msec() - sent_ms)
	ping_updated.emit(last_rtt_ms)


func _handle_handshake(payload: Dictionary) -> void:
	remote_char_key = String(payload.get("char_key", "VEGETA")).to_upper()
	if is_match_client():
		var host_stage: String = String(payload.get("stage_path", ""))
		if not host_stage.is_empty():
			match_stage_path = host_stage
	_set_status("IN_MATCH", "Conectado 1v1 (%s vs %s)" % [local_char_key, remote_char_key])
	print("[NetworkManager] Handshake completado: local=%s remote=%s host=%s" % [local_char_key, remote_char_key, str(is_match_host())])
	match_ready.emit(is_match_host(), remote_char_key, match_stage_path)


func _on_enet_peer_connected(id: int) -> void:
	remote_peer_id = id
	print("[NetworkManager] ENet peer conectado: %d" % id)
	peer_joined.emit(id)
	_send_handshake()


func _on_enet_peer_disconnected(id: int) -> void:
	print("[NetworkManager] ENet peer desconectado: %d" % id)
	if id == remote_peer_id:
		remote_peer_id = 0
		Engine.time_scale = 1.0
		_set_status("WAITING" if is_match_host() else "OFFLINE", "Rival desconectado")
		peer_left.emit(id)


func _on_enet_connected_to_server() -> void:
	remote_peer_id = 1
	print("[NetworkManager] Conectado al Host LAN (peer 1)")
	peer_joined.emit(1)
	_send_handshake()


func _on_enet_connection_failed() -> void:
	printerr("[NetworkManager] Fallo al conectar al Host LAN.")
	disconnect_online()
	_set_status("ERROR", "No se pudo conectar al Host LAN")


func _on_enet_server_disconnected() -> void:
	print("[NetworkManager] El Host LAN cerró la partida.")
	disconnect_online()


func _poll_relay_websocket() -> void:
	_ws_peer.poll()
	var state: int = _ws_peer.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not _ws_connected:
			_ws_connected = true
			var stage_name: String = "PALACIO DE KAMI" if "kami" in match_stage_path else "ARENA DE CELL"
			if _ws_pending_create:
				_ws_pending_create = false
				_ws_send_json({
					"t": "create_room",
					"is_public": _ws_pending_create_public,
					"host_name": _ws_pending_host_name,
					"char_key": local_char_key,
					"stage_path": match_stage_path,
					"stage_name": stage_name
				})
			elif not _ws_pending_join_code.is_empty():
				var code_to_join: String = _ws_pending_join_code
				_ws_pending_join_code = ""
				_ws_send_json({"t": "join_room", "code": code_to_join})
			elif _ws_pending_list_rooms:
				_ws_pending_list_rooms = false
				_ws_send_json({"t": "list_rooms"})
			elif _ws_pending_quick_match:
				_ws_pending_quick_match = false
				_ws_send_json({
					"t": "quick_match",
					"char_key": local_char_key,
					"stage_path": match_stage_path,
					"stage_name": stage_name,
					"player_name": local_char_key
				})

		while _ws_peer.get_available_packet_count() > 0:
			var raw: PackedByteArray = _ws_peer.get_packet()
			var text: String = raw.get_string_from_utf8()
			var parsed: Variant = JSON.parse_string(text)
			if parsed is Dictionary:
				_handle_relay_message(parsed)
	elif state == WebSocketPeer.STATE_CLOSED:
		var close_code: int = _ws_peer.get_close_code()
		print("[NetworkManager] WebSocket Relay cerrado (code=%d)" % close_code)
		disconnect_online()


func _ws_send_json(msg: Dictionary) -> void:
	if _ws_peer == null or _ws_peer.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	_ws_peer.send_text(JSON.stringify(msg))


func _handle_relay_message(msg: Dictionary) -> void:
	var msg_type: String = String(msg.get("t", ""))
	match msg_type:
		"room_created":
			room_code = String(msg.get("code", "")).to_upper()
			_set_status("HOSTING_RELAY", "Sala %s lista — esperando rival..." % room_code)
			print("[NetworkManager] Sala Relay creada: %s" % room_code)
			room_code_assigned.emit(room_code)
		"room_joined":
			room_code = String(msg.get("code", room_code)).to_upper()
			var j_stage: String = String(msg.get("stage_path", ""))
			if not j_stage.is_empty():
				match_stage_path = j_stage
			remote_peer_id = 1
			_set_status("RELAY_JOINED", "Unido a sala %s" % room_code)
			peer_joined.emit(1)
			_send_handshake()
		"rooms_list":
			var r_var: Variant = msg.get("rooms", [])
			var rooms_arr: Array = r_var if r_var is Array else []
			public_rooms_received.emit(rooms_arr)
		"quick_searching":
			var q_size: int = int(msg.get("queue_size", 1))
			_set_status("QUICK_MATCH", "Buscando rival en línea (cola: %d)..." % q_size)
			quick_match_status_changed.emit(true, "Buscando rival disponible...")
		"quick_matched":
			var am_host: bool = bool(msg.get("is_host", false))
			room_code = String(msg.get("code", "")).to_upper()
			var m_stage: String = String(msg.get("stage_path", ""))
			if not m_stage.is_empty():
				match_stage_path = m_stage
			net_role = NetRole.HOST if am_host else NetRole.CLIENT
			remote_peer_id = 2 if am_host else 1
			_set_status("MATCHED", "¡Rival encontrado! Sala %s" % room_code)
			quick_match_status_changed.emit(false, "¡Rival encontrado!")
			peer_joined.emit(remote_peer_id)
			_send_handshake()
		"quick_cancelled":
			quick_match_status_changed.emit(false, "Búsqueda cancelada")
		"peer_joined":
			remote_peer_id = 2
			print("[NetworkManager] Rival entró a la sala %s" % room_code)
			peer_joined.emit(2)
			_send_handshake()
		"peer_left":
			remote_peer_id = 0
			Engine.time_scale = 1.0
			_set_status("HOSTING_RELAY" if is_match_host() else "OFFLINE", "Rival salió de la sala")
			peer_left.emit(2)
		"error":
			var err_msg: String = String(msg.get("msg", "Error de Relay"))
			printerr("[NetworkManager] Relay error: %s" % err_msg)
			_set_status("ERROR", err_msg)
		"hello":
			var d: Variant = msg.get("d", {})
			if d is Dictionary:
				_handle_handshake(d)
		"state":
			var d: Variant = msg.get("d", {})
			if d is Dictionary:
				remote_state_received.emit(d)
		"action":
			var act_id: String = String(msg.get("id", ""))
			var d: Variant = msg.get("d", {})
			if not act_id.is_empty() and d is Dictionary:
				remote_action_received.emit(StringName(act_id), d)
		"snap":
			var d: Variant = msg.get("d", {})
			if d is Dictionary:
				host_snapshot_received.emit(d)
		"ping":
			_ws_send_json({"t": "pong", "ts": int(msg.get("ts", 0))})
		"pong":
			var sent_ms: int = int(msg.get("ts", 0))
			last_rtt_ms = maxi(0, Time.get_ticks_msec() - sent_ms)
			ping_updated.emit(last_rtt_ms)


func _set_status(state: String, detail: String) -> void:
	connection_status_text = detail
	connection_state_changed.emit(state, detail)


func _parse_cmdline_network_args() -> void:
	var do_host: bool = false
	var join_ip: String = ""
	var port: int = DEFAULT_LAN_PORT
	var char_key: String = ""
	var do_create_room: bool = false
	var join_room_code: String = ""
	var custom_relay: String = ""

	for arg: String in OS.get_cmdline_user_args():
		if arg == "--net-host":
			do_host = true
		elif arg.begins_with("--net-join="):
			join_ip = arg.substr("--net-join=".length())
		elif arg.begins_with("--net-port="):
			port = int(arg.substr("--net-port=".length()))
		elif arg.begins_with("--net-char="):
			char_key = arg.substr("--net-char=".length()).to_upper()
		elif arg.begins_with("--net-relay="):
			custom_relay = arg.substr("--net-relay=".length())
		elif arg == "--net-create-room":
			do_create_room = true
		elif arg.begins_with("--net-room="):
			join_room_code = arg.substr("--net-room=".length()).to_upper()

	if not custom_relay.is_empty():
		relay_url = custom_relay

	if do_create_room:
		create_relay_room(relay_url, char_key if not char_key.is_empty() else "GOKU")
	elif not join_room_code.is_empty():
		join_relay_room(join_room_code, relay_url, char_key if not char_key.is_empty() else "VEGETA")
	elif do_host:
		host_lan(port, char_key if not char_key.is_empty() else "GOKU")
	elif not join_ip.is_empty():
		join_lan(join_ip, port, char_key if not char_key.is_empty() else "VEGETA")
