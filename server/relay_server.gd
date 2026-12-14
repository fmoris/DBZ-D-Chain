extends SceneTree

## DBZ: D-Chain — Servidor Relay WebSocket ligero (Salas Públicas, Privadas y Quick Match)
## Uso local / VPS (0 dependencias externas):
##   Godot --headless --xr-mode off --path "d:\Mis Documentos\dbzvr" --script "res://server/relay_server.gd" -- --port=8765

const DEFAULT_PORT: int = 8765
const CODE_CHARS: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const CODE_LENGTH: int = 4

var _tcp_server: TCPServer = TCPServer.new()
var _next_client_id: int = 1
var _clients: Dictionary = {} # int -> { "ws": WebSocketPeer, "room": String, "is_host": bool }
var _rooms: Dictionary = {}   # String -> { "code", "is_public", "host_name", "host_char", "stage_path", "stage_name", "host_id", "client_id" }
var _quick_queue: Array[Dictionary] = []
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


func _get_open_public_rooms() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for room: Dictionary in _rooms.values():
		if bool(room["is_public"]) and int(room["client_id"]) == 0 and _clients.has(int(room["host_id"])):
			out.append({
				"code": room["code"],
				"host_name": room["host_name"],
				"host_char": room["host_char"],
				"stage_path": room["stage_path"],
				"stage_name": room["stage_name"],
				"players": 1,
				"max_players": 2
			})
	return out


func _remove_from_quick_queue(cid: int) -> void:
	for i: int in range(_quick_queue.size() - 1, -1, -1):
		if int(_quick_queue[i]["cid"]) == cid:
			_quick_queue.remove_at(i)


func _handle_quick_match(cid: int, msg: Dictionary) -> void:
	_leave_current_room(cid)
	var char_key: String = String(msg.get("char_key", "GOKU")).to_upper()
	var stage_path: String = String(msg.get("stage_path", "res://cell_games_arena.tscn"))
	var stage_name: String = String(msg.get("stage_name", "PALACIO DE KAMI" if "kami" in stage_path else "ARENA DE CELL"))
	var player_name: String = String(msg.get("player_name", char_key))

	while not _quick_queue.is_empty():
		var waiting: Dictionary = _quick_queue.pop_front()
		var w_cid: int = int(waiting["cid"])
		if not _clients.has(w_cid) or w_cid == cid:
			continue
		var code: String = _generate_room_code()
		_rooms[code] = {
			"code": code,
			"is_public": false,
			"host_name": waiting["player_name"],
			"host_char": waiting["char_key"],
			"stage_path": waiting["stage_path"],
			"stage_name": waiting["stage_name"],
			"host_id": w_cid,
			"client_id": cid
		}
		_clients[w_cid]["room"] = code
		_clients[w_cid]["is_host"] = true
		_clients[cid]["room"] = code
		_clients[cid]["is_host"] = false
		_send_json(w_cid, {"t": "quick_matched", "is_host": true, "code": code, "stage_path": waiting["stage_path"]})
		_send_json(cid, {"t": "quick_matched", "is_host": false, "code": code, "stage_path": waiting["stage_path"]})
		return

	for room: Dictionary in _rooms.values():
		if bool(room["is_public"]) and int(room["client_id"]) == 0 and _clients.has(int(room["host_id"])) and int(room["host_id"]) != cid:
			room["client_id"] = cid
			_clients[cid]["room"] = room["code"]
			_clients[cid]["is_host"] = false
			_send_json(cid, {"t": "quick_matched", "is_host": false, "code": room["code"], "stage_path": room["stage_path"]})
			_send_json(int(room["host_id"]), {"t": "peer_joined", "code": room["code"]})
			return

	_quick_queue.append({"cid": cid, "char_key": char_key, "stage_path": stage_path, "stage_name": stage_name, "player_name": player_name})
	_send_json(cid, {"t": "quick_searching", "queue_size": _quick_queue.size()})


func _handle_client_message(cid: int, msg: Dictionary) -> void:
	var msg_type: String = String(msg.get("t", ""))
	match msg_type:
		"create_room":
			_leave_current_room(cid)
			var code: String = _generate_room_code()
			var is_pub: bool = bool(msg.get("is_public", true))
			var h_char: String = String(msg.get("char_key", "GOKU")).to_upper()
			var s_path: String = String(msg.get("stage_path", "res://cell_games_arena.tscn"))
			var s_name: String = String(msg.get("stage_name", "PALACIO DE KAMI" if "kami" in s_path else "ARENA DE CELL"))
			var h_name: String = String(msg.get("host_name", h_char))
			_rooms[code] = {
				"code": code,
				"is_public": is_pub,
				"host_name": h_name,
				"host_char": h_char,
				"stage_path": s_path,
				"stage_name": s_name,
				"host_id": cid,
				"client_id": 0
			}
			_clients[cid]["room"] = code
			_clients[cid]["is_host"] = true
			_send_json(cid, {"t": "room_created", "code": code, "is_public": is_pub})
			print("[RelayServer] Sala %s (%s) creada por #%d" % [code, "PUBLICA" if is_pub else "PRIVADA", cid])
		"list_rooms":
			_send_json(cid, {"t": "rooms_list", "rooms": _get_open_public_rooms()})
		"quick_match":
			_handle_quick_match(cid, msg)
		"cancel_quick_match":
			_remove_from_quick_queue(cid)
			_send_json(cid, {"t": "quick_cancelled"})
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
			_send_json(cid, {"t": "room_joined", "code": code, "stage_path": room["stage_path"]})
			_send_json(int(room["host_id"]), {"t": "peer_joined", "code": code})
			print("[RelayServer] Cliente #%d unido a sala %s" % [cid, code])
		_:
			var code: String = String(_clients[cid]["room"])
			if code.is_empty() or not _rooms.has(code):
				return
			var room: Dictionary = _rooms[code]
			var target_id: int = int(room["client_id"]) if int(room["host_id"]) == cid else int(room["host_id"])
			if target_id > 0 and _clients.has(target_id):
				_send_json(target_id, msg)


func _leave_current_room(cid: int) -> void:
	_remove_from_quick_queue(cid)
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
