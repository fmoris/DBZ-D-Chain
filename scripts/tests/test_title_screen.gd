extends SceneTree

## Test automatizado headless para TitleScreenController + KiMenuTarget3D + Character Select
## Corre en el primer tick de _process para que los Autoloads y _ready() estén inicializados.

var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_suite()
	return false


func _run_suite() -> void:
	print("=== [TestTitleScreen] Iniciando verificación empírica ===")

	var title_script: GDScript = load("res://scripts/ui/TitleScreenController.gd") as GDScript
	var packed: PackedScene = load("res://title_screen.tscn") as PackedScene
	if packed == null or title_script == null:
		printerr("[TestTitleScreen] FAIL: No se pudo cargar res://title_screen.tscn")
		quit(1)
		return

	var title_node: Node3D = packed.instantiate() as Node3D
	if title_node == null or not title_node.has_method("_advance_splash"):
		printerr("[TestTitleScreen] FAIL: Raíz de title_screen.tscn no es TitleScreenController")
		quit(1)
		return

	root.add_child(title_node)

	# 1. Verificar etapa inicial BRAND_SPLASH (MasterPieces Forge)
	if int(title_node.get("current_stage")) != 0:
		printerr("[TestTitleScreen] FAIL: Etapa inicial esperada BRAND_SPLASH (0), recibida %s" % str(title_node.get("current_stage")))
		quit(1)
		return
	var splash_lbl: Label = title_node.get("_splash_title") as Label
	if splash_lbl == null or not ("MASTERPIECES FORGE" in splash_lbl.text):
		printerr("[TestTitleScreen] FAIL: Splash no muestra MASTERPIECES FORGE")
		quit(1)
		return
	print("[TestTitleScreen] PASS 1/5: Pantalla 1 (MasterPieces Forge) activa.")

	# 2. Avanzar a FANMADE_NOTICE
	title_node.call("_advance_splash")
	if int(title_node.get("current_stage")) != 1:
		printerr("[TestTitleScreen] FAIL: No avanzó a FANMADE_NOTICE")
		quit(1)
		return
	var body_lbl: Label = title_node.get("_splash_body") as Label
	if body_lbl == null or not ("Toriyama" in body_lbl.text):
		printerr("[TestTitleScreen] FAIL: Aviso Fan-Made no contiene tributo a Toriyama")
		quit(1)
		return
	print("[TestTitleScreen] PASS 2/5: Pantalla 2 (Fan-Made & Tributo Dragon Ball) activa.")

	# 3. Avanzar a MAIN_MENU y probar impacto Ki Blast en TOGGLE_STAGE y CHANGELOG
	title_node.call("_advance_splash")
	var targets: Array = title_node.get("_active_targets")
	if int(title_node.get("current_stage")) != 2 or targets.size() != 5:
		printerr("[TestTitleScreen] FAIL: MAIN_MENU inválido (targets=%d, esperado 5)" % targets.size())
		quit(1)
		return

	var stage_target: Node3D = _find_target(title_node, &"TOGGLE_STAGE")
	if stage_target == null:
		printerr("[TestTitleScreen] FAIL: Falta diana TOGGLE_STAGE")
		quit(1)
		return
	stage_target.call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if String(title_node.get("_selected_stage_path")) != "res://kami_lookout_arena.tscn":
		printerr("[TestTitleScreen] FAIL: TOGGLE_STAGE no alternó a Palacio de Kami")
		quit(1)
		return
	print("[TestTitleScreen] PASS 3/6: Menú Principal 3D con 5 dianas y TOGGLE_STAGE operativo.")

	# 3b. Probar botón CHANGELOG (debe abrir siempre primero la versión actual y permitir navegar)
	_find_target(title_node, &"OPEN_CHANGELOG").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if int(title_node.get("current_stage")) != 7 or int(title_node.get("_changelog_idx")) != 0:
		printerr("[TestTitleScreen] FAIL: OPEN_CHANGELOG no abrió CHANGELOG_VIEW en versión actual (idx=0)")
		quit(1)
		return
	var cl_ver_lbl: Label = title_node.get("_changelog_ver_label") as Label
	if cl_ver_lbl == null or not ("VERSIÓN ACTUAL" in cl_ver_lbl.text):
		printerr("[TestTitleScreen] FAIL: Changelog no marca la versión actual primero")
		quit(1)
		return
	_find_target(title_node, &"CHANGELOG_NEXT").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if int(title_node.get("_changelog_idx")) != 1:
		printerr("[TestTitleScreen] FAIL: CHANGELOG_NEXT no avanzó a versión anterior")
		quit(1)
		return
	_find_target(title_node, &"BACK_TO_MAIN").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if int(title_node.get("current_stage")) != 2:
		printerr("[TestTitleScreen] FAIL: BACK_TO_MAIN desde Changelog no regresó a MAIN_MENU")
		quit(1)
		return
	print("[TestTitleScreen] PASS 4/6: Visor Changelog 3D muestra versión actual primero y navega historial.")

	# 4. Flujo Online -> Character Select -> Submenú Online
	_find_target(title_node, &"PLAY_ONLINE").call("on_ki_blast_hit", Vector3.ZERO, true, Vector3.FORWARD)
	if int(title_node.get("current_stage")) != 3:
		printerr("[TestTitleScreen] FAIL: PLAY_ONLINE no abrió CHAR_SELECT_PLAYER")
		quit(1)
		return
	_find_target(title_node, &"CHAR_0").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if int(title_node.get("current_stage")) != 5:
		printerr("[TestTitleScreen] FAIL: Elegir PJ en modo Online no abrió ONLINE_SUBMENU")
		quit(1)
		return
	print("[TestTitleScreen] PASS 5/8: Flujo Online -> Character Select -> Submenú Online verificado.")

	# 4a. Probar Navegador de Salas Públicas (sin códigos)
	_find_target(title_node, &"ONLINE_OPEN_BROWSER").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if int(title_node.get("current_stage")) != 10:
		printerr("[TestTitleScreen] FAIL: ONLINE_OPEN_BROWSER no abrió ONLINE_ROOM_BROWSER")
		quit(1)
		return
	title_node.call("_on_net_public_rooms_received", [{"code": "AB23", "host_char": "GOKU", "stage_name": "ARENA DE CELL"}])
	if _find_target(title_node, &"JOIN_PUBLIC_AB23") == null:
		printerr("[TestTitleScreen] FAIL: Navegador de Salas Públicas no creó la diana JOIN_PUBLIC_AB23")
		quit(1)
		return
	_find_target(title_node, &"ONLINE_BACK_SUB").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	print("[TestTitleScreen] PASS 6/8: Navegador de Salas Públicas 3D (entrada sin código) verificado.")

	# 4b. Probar Submenú Privada/LAN -> Teclado 3D de Código de Sala
	_find_target(title_node, &"ONLINE_OPEN_PRIVATE").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if int(title_node.get("current_stage")) != 12:
		printerr("[TestTitleScreen] FAIL: ONLINE_OPEN_PRIVATE no abrió ONLINE_PRIVATE_SUBMENU")
		quit(1)
		return
	_find_target(title_node, &"ONLINE_OPEN_JOIN_CODE").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if int(title_node.get("current_stage")) != 9:
		printerr("[TestTitleScreen] FAIL: ONLINE_OPEN_JOIN_CODE no abrió ONLINE_JOIN_CODE")
		quit(1)
		return
	_find_target(title_node, &"KEY_K").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	_find_target(title_node, &"KEY_7").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	_find_target(title_node, &"KEY_P").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	_find_target(title_node, &"KEY_2").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if String(title_node.get("_entered_room_code")) != "K7P2":
		printerr("[TestTitleScreen] FAIL: Código ingresado esperado K7P2, obtenido %s" % String(title_node.get("_entered_room_code")))
		quit(1)
		return
	_find_target(title_node, &"KEY_BACKSPACE").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if String(title_node.get("_entered_room_code")) != "K7P":
		printerr("[TestTitleScreen] FAIL: KEY_BACKSPACE no borró último carácter")
		quit(1)
		return
	_find_target(title_node, &"ONLINE_BACK_SUB").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	print("[TestTitleScreen] PASS 7/8: Submenú Privada/LAN y Teclado 3D (K7P2 + Borrar) verificados.")

	# 5. Volver al Menú -> Offline -> Elegir Vegeta (Jugador) -> Elegir Raditz (Rival) -> Launching
	_find_target(title_node, &"BACK_TO_MAIN").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	_find_target(title_node, &"PLAY_OFFLINE").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	_find_target(title_node, &"CHAR_1").call("on_ki_blast_hit", Vector3.ZERO, false, Vector3.FORWARD)
	if int(title_node.get("current_stage")) != 4:
		printerr("[TestTitleScreen] FAIL: Elegir PJ en Offline no pasó a CHAR_SELECT_ENEMY")
		quit(1)
		return
	_find_target(title_node, &"CHAR_2").call("on_ki_blast_hit", Vector3.ZERO, true, Vector3.FORWARD)
	if int(title_node.get("current_stage")) != 6:
		printerr("[TestTitleScreen] FAIL: Elegir Rival no inició LAUNCHING")
		quit(1)
		return
	if CombatPracticeConfig.selected_player_char_path != "res://resources/vegeta_zenkai.tres" or CombatPracticeConfig.selected_enemy_char_path != "res://resources/raditz_zenkai.tres":
		printerr("[TestTitleScreen] FAIL: Selección persistida incorrecta: %s vs %s" % [CombatPracticeConfig.selected_player_char_path, CombatPracticeConfig.selected_enemy_char_path])
		quit(1)
		return
	print("[TestTitleScreen] PASS 7/7: Flujo Offline -> Character Select (Vegeta vs Raditz) -> Launch verificado.")
	print("=== [TestTitleScreen] ALL TESTS PASSED ===")

	CombatPracticeConfig.clear_selected_fighters()
	title_node.queue_free()
	quit(0)


func _find_target(ctrl: Node3D, id: StringName) -> Node3D:
	var arr: Array = ctrl.get("_active_targets")
	for t: Node3D in arr:
		if t.get("action_id") == id:
			return t
	return null
