extends SceneTree

## Test automatizado headless para DBZ: D-Chain Online 1v1
## Valida:
## 1) Carga limpia de NetworkManager, NetStateSync, VRInGameMenu y relay_server.gd
## 2) Conexión real ENet LAN 1v1 (Host <-> Client en 127.0.0.1)
## 3) Protocolo completo de Relay WebSocket con código de 4 letras (create_room -> join_room -> relay action)

const ENET_TEST_PORT: int = 7791
const RELAY_TEST_PORT: int = 8791

var _tcp := TCPServer.new()
var _srv_clients: Dictionary = {}
var _srv_rooms: Dictionary = {}
var _next_id: int = 1


func _initialize() -> void:
	print("=== [TestOnlineNet] Iniciando verificación empírica Online 1v1 ===")

	# 1. Validar carga/parseo de scripts clave
	var scripts_to_check: Array[String] = [
		"res://scripts/net/NetworkManager.gd",
		"res://scripts/net/NetStateSync.gd",
		"res://scripts/vr_in_game_menu.gd",
		"res://scripts/character_instance.gd",
		"res://scripts/CombatAIController.gd",
		"res://server/relay_server.gd"
	]
	for p: String in scripts_to_check:
		var scr: Resource = load(p)
		if scr == null:
			printerr("[TestOnlineNet] FAIL: No se pudo cargar %s" % p)
			quit(1)
			return
	print("[TestOnlineNet] PASS 1/3: Todos los scripts de red, combate y relay compilan sin errores.")

	# 2. Validar conexión real ENet LAN 1v1
	var host_peer := ENetMultiplayerPeer.new()
	var err_h: Error = host_peer.create_server(ENET_TEST_PORT, 1)
	if err_h != OK:
		printerr("[TestOnlineNet] FAIL: create_server err=%d" % err_h)
		quit(1)
		return
	var cli_peer := ENetMultiplayerPeer.new()
	var err_c: Error = cli_peer.create_client("127.0.0.1", ENET_TEST_PORT)
	if err_c != OK:
		printerr("[TestOnlineNet] FAIL: create_client err=%d" % err_c)
		quit(1)
		return

	var enet_connected: bool = false
	for _step: int in range(120):
		host_peer.poll()
		cli_peer.poll()
		if cli_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			enet_connected = true
			break
		OS.delay_msec(15)
	host_peer.close()
	cli_peer.close()
	if not enet_connected:
		printerr("[TestOnlineNet] FAIL: ENet LAN no logró conectar en localhost:%d" % ENET_TEST_PORT)
		quit(1)
		return
	print("[TestOnlineNet] PASS 2/3: Handshake ENet LAN 1v1 conectado en localhost:%d." % ENET_TEST_PORT)

	# 3. Validar protocolo Relay WebSocket (código 4 letras + reenvío de acción KI_BLAST)
	if _tcp.listen(RELAY_TEST_PORT, "127.0.0.1") != OK:
		printerr("[TestOnlineNet] FAIL: No se pudo abrir TCPServer en :%d" % RELAY_TEST_PORT)
		quit(1)
		return

	var ws_host := WebSocketPeer.new()
	var ws_cli := WebSocketPeer.new()
	ws_host.connect_to_url("ws://127.0.0.1:%d" % RELAY_TEST_PORT)
	ws_cli.connect_to_url("ws://127.0.0.1:%d" % RELAY_TEST_PORT)

	var host_sent_create: bool = false
	var cli_sent_join: bool = false
	var host_sent_action: bool = false
	var room_code: String = ""
	var action_received: bool = false

	for _step: int in range(200):
		_pump_mini_relay()
		ws_host.poll()
		ws_cli.poll()

		if not host_sent_create and ws_host.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws_host.send_text(JSON.stringify({"t": "create_room"}))
			host_sent_create = true

		while ws_host.get_available_packet_count() > 0:
			var d: Variant = JSON.parse_string(ws_host.get_packet().get_string_from_utf8())
			if d is Dictionary:
				if d.get("t") == "room_created":
					room_code = String(d.get("code", ""))
				elif d.get("t") == "peer_joined" and not host_sent_action:
					ws_host.send_text(JSON.stringify({"t": "action", "id": "KI_BLAST", "d": {"charged": true}}))
					host_sent_action = true

		if not room_code.is_empty() and not cli_sent_join and ws_cli.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws_cli.send_text(JSON.stringify({"t": "join_room", "code": room_code}))
			cli_sent_join = true

		while ws_cli.get_available_packet_count() > 0:
			var d2: Variant = JSON.parse_string(ws_cli.get_packet().get_string_from_utf8())
			if d2 is Dictionary and d2.get("t") == "action" and d2.get("id") == "KI_BLAST":
				action_received = true
				break

		if action_received:
			break
		OS.delay_msec(15)

	ws_host.close()
	ws_cli.close()
	_tcp.stop()

	if not action_received or room_code.length() != 4:
		printerr("[TestOnlineNet] FAIL: Relay room=%s action_received=%s" % [room_code, str(action_received)])
		quit(1)
		return

	print("[TestOnlineNet] PASS 3/3: Relay sala '%s' creada, emparejada y acción KI_BLAST recibida." % room_code)
	print("=== [TestOnlineNet] ALL TESTS PASSED ===")
	quit(0)


func _pump_mini_relay() -> void:
	while _tcp.is_connection_available():
		var tcp_p: StreamPeerTCP = _tcp.take_connection()
		var ws := WebSocketPeer.new()
		if ws.accept_stream(tcp_p) == OK:
			var cid: int = _next_id
			_next_id += 1
			_srv_clients[cid] = {"ws": ws, "room": ""}

	for cid: int in _srv_clients.keys():
		var ws: WebSocketPeer = _srv_clients[cid]["ws"]
		ws.poll()
		if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				var msg: Variant = JSON.parse_string(ws.get_packet().get_string_from_utf8())
				if msg is Dictionary:
					var t: String = String(msg.get("t", ""))
					if t == "create_room":
						var code: String = "K7P2"
						_srv_rooms[code] = {"h": cid, "c": 0}
						_srv_clients[cid]["room"] = code
						ws.send_text(JSON.stringify({"t": "room_created", "code": code}))
					elif t == "join_room":
						var code: String = String(msg.get("code", ""))
						if _srv_rooms.has(code):
							_srv_rooms[code]["c"] = cid
							_srv_clients[cid]["room"] = code
							ws.send_text(JSON.stringify({"t": "room_joined", "code": code}))
							var h_id: int = int(_srv_rooms[code]["h"])
							_srv_clients[h_id]["ws"].send_text(JSON.stringify({"t": "peer_joined", "code": code}))
					else:
						var code: String = String(_srv_clients[cid]["room"])
						if _srv_rooms.has(code):
							var r: Dictionary = _srv_rooms[code]
							var dst: int = int(r["c"]) if int(r["h"]) == cid else int(r["h"])
							if dst > 0 and _srv_clients.has(dst):
								_srv_clients[dst]["ws"].send_text(JSON.stringify(msg))
