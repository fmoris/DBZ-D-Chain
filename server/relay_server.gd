extends SceneTree

## DBZ: D-Chain — Servidor Relay WebSocket ligero (Salas 1v1 por código de 4 letras)
## Uso local / VPS (0 dependencias externas):
##   Godot --headless --xr-mode off --path "d:\Mis Documentos\dbzvr" --script "res://server/relay_server.gd" -- --port=8765
## Soporta Quest 3 <-> Quest 3 y Quest 3 <-> PC sin abrir puertos en el router del jugador.

const DEFAULT_PORT: int = 8765
const CODE_CHARS: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const CODE_LENGTH: int = 4

var _tcp_server: TCPServer = TCPServer.new()
var _next_client_id: int = 1
var _clients: Dictionary = {} # int -> Dictionary { "ws": WebSocketPeer, "room": String, "is_host": bool }
var _rooms: Dictionary = {} # String -> Dictionary { "host_id": int, "client_id": int }
var _port: int = DEFAULT_PORT
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.randomize()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_port = int(arg.substr("--port=".length()))
	var env_port: String = OS.get_environment("PORT")
	if not env_port.is_empty():
		_port = int(env_port)

	var err: Error = _tcp_server.listen(_port, "0.0.0.0")
	if err != OK:
		printerr("[RelayServer] Error al escuchar en puerto %d (err=%d)" % [_port, err])
		quit(1)
		return
	print("[RelayServer] DBZ: D-Chain Relay escuchando en ws://0.0.0.0:%d" % _port)


func _process(_delta: float) -> bool:
	while _tcp_server.is_connection_available():
		var tcp_peer: StreamPeerTCP = _tcp_server.take_connection()
		if tcp_peer != null:
			var ws := WebSocketPeer.new()
			var err: Error = ws.accept_stream(tcp_peer)
			if err == OK:
				var cid: int = _next_client_id
				_next_client_id += 1
				_clients[cid] = {"ws": ws, "room": "", "is_host": false}

	var to_remove: Array[int] = []
	for cid: int in _clients.keys():
		var entry: Dictionary = _clients[cid]
		var ws: WebSocketPeer = entry["ws"]
		ws.poll()
		var state: int = ws.get_ready_state()
		if state == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				var text: String = ws.get_packet().get_string_from_utf8()
				var parsed: Variant = JSON.parse_string(text)
				if parsed is Dictionary:
					_handle_client_message(cid, parsed)
		elif state == WebSocketPeer.STATE_CLOSED:
			to_remove.append(cid)

	for cid: int in to_remove:
		_cleanup_client(cid)

	OS.delay_msec(4)
	return false


func _handle_client_message(cid: int, msg: Dictionary) -> void:
	var msg_type: String = String(msg.get("t", ""))
	match msg_type:
		"create_room":
			_leave_current_room(cid)
			var code: String = _generate_room_code()
			_rooms[code] = {"host_id": cid, "client_id": 0}
			_clients[cid]["room"] = code
			_clients[cid]["is_host"] = true
			_send_json(cid, {"t": "room_created", "code": code})
			print("[RelayServer] Sala %s creada por cliente #%d" % [code, cid])
		"join_room":
			var code: String = String(msg.get("code", "")).strip_edges().to_upper()
			if not _rooms.has(code):
				_send_json(cid, {"t": "error", "msg": "Sala %s no encontrada" % code})
				return
			var room: Dictionary = _rooms[code]
			if int(room["client_id"]) != 0:
				_send_json(cid, {"t": "error", "msg": "Sala %s llena" % code})
				return
			_leave_current_room(cid)
			room["client_id"] = cid
			_clients[cid]["room"] = code
			_clients[cid]["is_host"] = false
			_send_json(cid, {"t": "room_joined", "code": code})
			_send_json(int(room["host_id"]), {"t": "peer_joined", "code": code})
			print("[RelayServer] Cliente #%d unido a sala %s" % [cid, code])
		_:
			# Reenvío directo al otro jugador de la sala
			var code: String = String(_clients[cid]["room"])
			if code.is_empty() or not _rooms.has(code):
				return
			var room: Dictionary = _rooms[code]
			var target_id: int = int(room["client_id"]) if int(room["host_id"]) == cid else int(room["host_id"])
			if target_id > 0 and _clients.has(target_id):
				_send_json(target_id, msg)


func _leave_current_room(cid: int) -> void:
	if not _clients.has(cid):
		return
	var code: String = String(_clients[cid]["room"])
	if code.is_empty() or not _rooms.has(code):
		return
	var room: Dictionary = _rooms[code]
	var host_id: int = int(room["host_id"])
	var client_id: int = int(room["client_id"])
	if host_id == cid:
		if client_id > 0 and _clients.has(client_id):
			_clients[client_id]["room"] = ""
			_send_json(client_id, {"t": "peer_left"})
		_rooms.erase(code)
		print("[RelayServer] Sala %s cerrada (Host #%d salió)" % [code, cid])
	elif client_id == cid:
		room["client_id"] = 0
		if host_id > 0 and _clients.has(host_id):
			_send_json(host_id, {"t": "peer_left"})
		print("[RelayServer] Cliente #%d salió de sala %s" % [cid, code])
	_clients[cid]["room"] = ""
	_clients[cid]["is_host"] = false


func _cleanup_client(cid: int) -> void:
	_leave_current_room(cid)
	_clients.erase(cid)


func _send_json(cid: int, payload: Dictionary) -> void:
	if not _clients.has(cid):
		return
	var ws: WebSocketPeer = _clients[cid]["ws"]
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(payload))


func _generate_room_code() -> String:
	for _attempt: int in range(32):
		var code: String = ""
		for _i: int in range(CODE_LENGTH):
			var idx: int = _rng.randi_range(0, CODE_CHARS.length() - 1)
			code += CODE_CHARS[idx]
		if not _rooms.has(code):
			return code
	return "Z999"
