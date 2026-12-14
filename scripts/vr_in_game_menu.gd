class_name VRInGameMenu
extends Node3D

## VRInGameMenu (DBZ: D-Chain)
## Menú táctico 3D con estética canónica Scouter / Dragon Ball Z.
## Accionado por el botón Option (☰) del mando izquierdo.

signal menu_toggled(is_open: bool)

var is_open: bool = false
var selected_index: int = 0
var input_cooldown: float = 0.0

var xr_origin_ref: Node3D = null
var camera_ref: Camera3D = null
var left_controller: XRController3D = null
var right_controller: XRController3D = null
var _desktop_sim: Node = null

var sub_viewport: SubViewport = null
var menu_mesh: MeshInstance3D = null
var button_panels: Array[Panel] = []
var button_labels: Array[Label] = []

const ROSTER_DEFS: Array[Dictionary] = [
	{ "key": "GOKU", "label": "GOKU", "path": "res://resources/goku_zenkai.tres", "fallback": "res://resources/goku.tres" },
	{ "key": "VEGETA", "label": "VEGETA", "path": "res://resources/vegeta_zenkai.tres", "fallback": "res://resources/vegeta.tres" },
	{ "key": "RADITZ", "label": "RADITZ", "path": "res://resources/raditz_zenkai.tres", "fallback": "res://resources/raditz_zenkai.tres" }
]

const STAGE_DEFS: Array[Dictionary] = [
	{ "name": "ARENA DE CELL", "scene": "res://cell_games_arena.tscn" },
	{ "name": "PALACIO DE KAMI", "scene": "res://kami_lookout_arena.tscn" }
]

const BUTTON_DEFS = [
	{ "id": 0, "title": "▶ COMENZAR / CONTINUAR COMBATE", "desc": "Cerrar el menú y reanudar el combate (Esc / P)", "action": "resume" },
	{ "id": 1, "title": "🥋 JUGADOR: GOKU ➔ VEGETA", "desc": "Ciclar tu luchador (Goku / Vegeta / Raditz) en tiempo real", "action": "cycle_player" },
	{ "id": 2, "title": "👹 RIVAL IA: VEGETA ➔ RADITZ", "desc": "Ciclar rival IA (Goku / Vegeta / Raditz) en tiempo real", "action": "cycle_enemy" },
	{ "id": 3, "title": "🌍 ESCENARIO: ARENA DE CELL ➔ PALACIO DE KAMI", "desc": "Cambiar de escenario en vivo (Arena de Cell / Palacio de Kami)", "action": "swap_stage" },
	{ "id": 4, "title": "⚔️ DIFICULTAD IA: NORMAL", "desc": "Alternar nivel táctico del rival (Entrenamiento / Normal / Z-Hard)", "action": "cycle_difficulty" },
	{ "id": 5, "title": "⏱️ VELOCIDAD DE JUEGO: 100% (NORMAL)", "desc": "Ralentizar melee, defensas, secuencias y súper poderes para probar", "action": "cycle_pace" },
	{ "id": 6, "title": "🥊 MODO RIVAL: ACTIVO (COMBATE)", "desc": "Activar saco de pruebas: el rival no ataca ni defiende", "action": "toggle_dummy" },
	{ "id": 7, "title": "⚡ COOLDOWN PODERES: ACTIVO (NORMAL)", "desc": "Desactivar cooldown y requisitos para probar todos los súper poderes", "action": "toggle_cooldown" },
	{ "id": 8, "title": "📖 MOSTRAR / OCULTAR GUÍA", "desc": "Alternar panel holográfico de técnicas y gestos", "action": "toggle_guide" },
	{ "id": 9, "title": "🌐 ONLINE 1v1: OFFLINE (CREAR SALA)", "desc": "Crear Sala Online con código, Host LAN o volver a Offline vs IA", "action": "cycle_online" },
	{ "id": 10, "title": "🔄 RESETEAR COMBATE", "desc": "Reiniciar el combate actual desde el inicio", "action": "reset" },
	{ "id": 11, "title": "🎯 CALIBRAR VISTA VR", "desc": "Centrar posición y orientación física del visor", "action": "calibrate" }
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_scouter_menu_ui()
	if NetworkManager:
		NetworkManager.connection_state_changed.connect(_on_net_state_updated)
		NetworkManager.room_code_assigned.connect(_on_net_code_updated)
		NetworkManager.ping_updated.connect(_on_net_ping_updated)


func _exit_tree() -> void:
	if NetworkManager and is_instance_valid(NetworkManager):
		if NetworkManager.connection_state_changed.is_connected(_on_net_state_updated):
			NetworkManager.connection_state_changed.disconnect(_on_net_state_updated)
		if NetworkManager.room_code_assigned.is_connected(_on_net_code_updated):
			NetworkManager.room_code_assigned.disconnect(_on_net_code_updated)
		if NetworkManager.ping_updated.is_connected(_on_net_ping_updated):
			NetworkManager.ping_updated.disconnect(_on_net_ping_updated)


func _on_net_state_updated(_st: String, _det: String) -> void:
	if is_inside_tree():
		_refresh_dynamic_labels()


func _on_net_code_updated(_code: String) -> void:
	if is_inside_tree():
		_refresh_dynamic_labels()


func _on_net_ping_updated(_rtt: int) -> void:
	if is_inside_tree():
		_refresh_dynamic_labels()


func setup_references(xr_origin: Node3D, camera: Camera3D, left_ctrl: XRController3D, right_ctrl: XRController3D) -> void:
	xr_origin_ref = xr_origin
	camera_ref = camera
	left_controller = left_ctrl
	right_controller = right_ctrl
	_desktop_sim = xr_origin.get_node_or_null("DesktopXRSimulator") if xr_origin else null
	if not is_inside_tree() and xr_origin_ref and is_instance_valid(xr_origin_ref) and xr_origin_ref.is_inside_tree():
		xr_origin_ref.add_child(self)


func _ctrl_pressed(ctrl: XRController3D, action: StringName) -> bool:
	return XRInputUtil.button_pressed(ctrl, action, _desktop_sim, left_controller)


func _ctrl_float(ctrl: XRController3D, action: StringName) -> float:
	return XRInputUtil.axis_float(ctrl, action, _desktop_sim, left_controller)


func _ctrl_vec2(ctrl: XRController3D, action: StringName) -> Vector2:
	return XRInputUtil.axis_vec2(ctrl, action, _desktop_sim, left_controller)


func _ctrl_live(ctrl: XRController3D) -> bool:
	if not ctrl or not is_instance_valid(ctrl):
		return false
	if _desktop_sim and is_instance_valid(_desktop_sim) and bool(_desktop_sim.get("sim_active")):
		return true
	return ctrl.get_is_active()


func _build_scouter_menu_ui() -> void:
	# 1. Crear SubViewport 2D de alta resolución (1024x768)
	sub_viewport = SubViewport.new()
	sub_viewport.name = "MenuSubViewport"
	sub_viewport.size = Vector2i(1024, 1120)
	sub_viewport.transparent_bg = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(sub_viewport)

	# 2. Contenedor base de Control
	var root_control = Control.new()
	root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	sub_viewport.add_child(root_control)

	# 3. Panel de Cristal Scouter (Verde Esmeralda Profundo con Bisel Neón)
	var main_panel = Panel.new()
	main_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_panel.offset_left = 32
	main_panel.offset_top = 32
	main_panel.offset_right = -32
	main_panel.offset_bottom = -32

	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.015, 0.045, 0.04, 0.88) # Cristal Scouter
	panel_style.border_width_left = 4
	panel_style.border_width_top = 4
	panel_style.border_width_right = 4
	panel_style.border_width_bottom = 4
	panel_style.border_color = Color(0.0, 0.95, 0.65, 0.95) # Verde Neón fluorescente
	panel_style.corner_radius_top_left = 26
	panel_style.corner_radius_top_right = 26
	panel_style.corner_radius_bottom_left = 26
	panel_style.corner_radius_bottom_right = 26
	panel_style.set_content_margin_all(28)
	main_panel.add_theme_stylebox_override("panel", panel_style)
	root_control.add_child(main_panel)

	var vbox = VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 6)
	main_panel.add_child(vbox)

	# 4. Título Estilo Dragon Ball Scouter
	var title = Label.new()
	title.text = "⚡ DBZ: D-CHAIN // MENÚ TÁCTICO ⚡"
	var t_set = LabelSettings.new()
	t_set.font_size = 32
	t_set.font_color = Color(1.0, 0.88, 0.15) # Oro Saiyan
	t_set.shadow_size = 6
	t_set.shadow_color = Color(0.0, 0.0, 0.0, 0.9)
	title.label_settings = t_set
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var sub_title = Label.new()
	sub_title.text = "PAUSA DE COMBATE — W/S o ↑/↓: NAVEGAR | ENTER/CLICK: ELEGIR | ESC/P: SALIR"
	var st_set = LabelSettings.new()
	st_set.font_size = 17
	st_set.font_color = Color(0.3, 0.9, 0.75, 0.85)
	sub_title.label_settings = st_set
	sub_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(sub_title)

	# Separador
	var sep = HSeparator.new()
	vbox.add_child(sep)

	# 5. Botones interactivos
	button_panels.clear()
	button_labels.clear()

	for i in range(BUTTON_DEFS.size()):
		var def = BUTTON_DEFS[i]
		var btn_panel = Panel.new()
		btn_panel.custom_minimum_size = Vector2(0, 56)

		var btn_style = StyleBoxFlat.new()
		btn_style.bg_color = Color(0.02, 0.08, 0.06, 0.85)
		btn_style.border_width_left = 3
		btn_style.border_width_top = 3
		btn_style.border_width_right = 3
		btn_style.border_width_bottom = 3
		btn_style.border_color = Color(0.15, 0.65, 0.50, 0.6)
		btn_style.corner_radius_top_left = 14
		btn_style.corner_radius_top_right = 14
		btn_style.corner_radius_bottom_left = 14
		btn_style.corner_radius_bottom_right = 14
		btn_panel.add_theme_stylebox_override("panel", btn_style)
		vbox.add_child(btn_panel)

		var btn_vbox = VBoxContainer.new()
		btn_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		btn_panel.add_child(btn_vbox)

		var lbl_title = Label.new()
		lbl_title.text = def["title"]
		var l_set = LabelSettings.new()
		l_set.font_size = 25
		l_set.font_color = Color.WHITE
		lbl_title.label_settings = l_set
		lbl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn_vbox.add_child(lbl_title)

		var lbl_desc = Label.new()
		lbl_desc.text = def["desc"]
		var d_set = LabelSettings.new()
		d_set.font_size = 15
		d_set.font_color = Color(0.65, 0.80, 0.80)
		lbl_desc.label_settings = d_set
		lbl_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn_vbox.add_child(lbl_desc)

		button_panels.append(btn_panel)
		button_labels.append(lbl_title)

	# 6. Malla Quad 3D espacial para proyectar el menú
	menu_mesh = MeshInstance3D.new()
	menu_mesh.name = "MenuQuadMesh"
	var quad = QuadMesh.new()
	quad.size = Vector2(1.05, 1.00)
	menu_mesh.mesh = quad

	var mat = StandardMaterial3D.new()
	mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = StandardMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = sub_viewport.get_texture()
	mat.no_depth_test = true
	mat.render_priority = 110
	menu_mesh.material_override = mat
	add_child(menu_mesh)

	_update_selection_visuals()


func open_on_startup() -> void:
	if not is_inside_tree() or not get_tree():
		return
	var root_scene: Node = get_tree().current_scene
	if root_scene and root_scene.has_meta("startup_menu_shown"):
		return
	if root_scene:
		root_scene.set_meta("startup_menu_shown", true)
	selected_index = 0
	open_menu()


func open_menu() -> void:
	if not is_open:
		toggle_menu()


func close_menu() -> void:
	if is_open:
		toggle_menu()


func _notify_menu_pause_consumers(menu_open: bool) -> void:
	if (not _desktop_sim or not is_instance_valid(_desktop_sim)) and xr_origin_ref:
		_desktop_sim = xr_origin_ref.get_node_or_null("DesktopXRSimulator")
	if _desktop_sim and is_instance_valid(_desktop_sim) and _desktop_sim.has_method("set_menu_pause_state"):
		_desktop_sim.call("set_menu_pause_state", menu_open)
	if not menu_open and is_inside_tree() and get_tree() and get_tree().current_scene:
		var hybrid: Node = get_tree().current_scene.find_child("HybridCombatController", true, false)
		if hybrid and is_instance_valid(hybrid):
			hybrid.set("menu_toggle_cooldown", 0.45)


func toggle_menu() -> void:
	if not is_inside_tree():
		if xr_origin_ref and is_instance_valid(xr_origin_ref) and xr_origin_ref.is_inside_tree():
			xr_origin_ref.add_child(self)
		else:
			var tree = Engine.get_main_loop() as SceneTree
			if tree and tree.current_scene and tree.current_scene is Node3D:
				tree.current_scene.add_child(self)
			else:
				push_warning("[VRInGameMenu] Advertencia: No se puede alternar el menú fuera de un nodo 3D del árbol.")
				return

	if not is_inside_tree():
		return

	is_open = not is_open
	visible = is_open
	input_cooldown = 0.28

	if get_tree():
		get_tree().paused = is_open
	_notify_menu_pause_consumers(is_open)

	if is_open:
		_reposition_in_front_of_player()
		_refresh_dynamic_labels()
		_update_selection_visuals()
		if sub_viewport and is_instance_valid(sub_viewport):
			sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		if menu_mesh and is_instance_valid(menu_mesh):
			menu_mesh.scale = Vector3.ZERO
			if is_inside_tree():
				var tw = create_tween()
				if tw:
					tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
					tw.tween_property(menu_mesh, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if left_controller and is_instance_valid(left_controller) and left_controller.has_method("trigger_haptic_pulse"):
			left_controller.trigger_haptic_pulse("haptic", 120.0, 0.5, 0.1, 0.0)
	else:
		if sub_viewport and is_instance_valid(sub_viewport):
			sub_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if left_controller and is_instance_valid(left_controller) and left_controller.has_method("trigger_haptic_pulse"):
			left_controller.trigger_haptic_pulse("haptic", 80.0, 0.3, 0.05, 0.0)

	emit_signal("menu_toggled", is_open)


func _reposition_in_front_of_player() -> void:
	if not is_inside_tree():
		return

	var cam: Camera3D = camera_ref
	if not cam or not is_instance_valid(cam) or not cam.is_inside_tree():
		if is_inside_tree() and get_viewport():
			cam = get_viewport().get_camera_3d()
	if not cam or not is_instance_valid(cam) or not cam.is_inside_tree():
		return

	# Proyectar flotando a 1.65m exactamente frente a la mirada del jugador
	var cam_pos = cam.global_position
	var fwd = -cam.global_transform.basis.z.normalized()
	fwd.y = 0.0 # Mantener nivelado con el horizonte para evitar cabeceo incómodo
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()

	global_position = cam_pos + fwd * 1.65 + Vector3(0.0, -0.05, 0.0)
	if global_position.distance_squared_to(cam_pos) > 0.01:
		look_at(cam_pos, Vector3.UP)
		rotate_y(PI) # Alinear la normal frontal del Quad hacia los ojos


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo and input_cooldown <= 0.0:
			if kev.keycode == KEY_ESCAPE or kev.keycode == KEY_P:
				get_viewport().set_input_as_handled()
				close_menu()
				return
			elif kev.keycode == KEY_UP or kev.keycode == KEY_W:
				get_viewport().set_input_as_handled()
				selected_index = (selected_index - 1 + BUTTON_DEFS.size()) % BUTTON_DEFS.size()
				_on_selection_changed()
				input_cooldown = 0.14
				return
			elif kev.keycode == KEY_DOWN or kev.keycode == KEY_S:
				get_viewport().set_input_as_handled()
				selected_index = (selected_index + 1) % BUTTON_DEFS.size()
				_on_selection_changed()
				input_cooldown = 0.14
				return
			elif kev.keycode == KEY_ENTER or kev.keycode == KEY_KP_ENTER or kev.keycode == KEY_SPACE:
				get_viewport().set_input_as_handled()
				input_cooldown = 0.25
				_activate_action(BUTTON_DEFS[selected_index]["action"])
				return
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and input_cooldown <= 0.0:
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				get_viewport().set_input_as_handled()
				selected_index = (selected_index - 1 + BUTTON_DEFS.size()) % BUTTON_DEFS.size()
				_on_selection_changed()
				input_cooldown = 0.08
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				get_viewport().set_input_as_handled()
				selected_index = (selected_index + 1) % BUTTON_DEFS.size()
				_on_selection_changed()
				input_cooldown = 0.08
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				get_viewport().set_input_as_handled()
				input_cooldown = 0.25
				_activate_action(BUTTON_DEFS[selected_index]["action"])


func _process(delta: float) -> void:
	if not is_open:
		return

	if input_cooldown > 0.0:
		input_cooldown -= delta

	# Cerrar con botón Option/Menu en VR mientras el juego está pausado
	if input_cooldown <= 0.0 and left_controller and is_instance_valid(left_controller) and left_controller.get_is_active() and left_controller.is_button_pressed(&"menu_button"):
		close_menu()
		return

	# 1. Navegación con Stick Analógico VR
	_process_analog_navigation()

	# 2. Selección con Gatillo o Botón A/X VR
	_process_interactions()


func _process_analog_navigation() -> void:
	if input_cooldown > 0.0:
		return

	# Refresh sim ref (spawned after menu setup on desktop)
	if (not _desktop_sim or not is_instance_valid(_desktop_sim)) and xr_origin_ref:
		_desktop_sim = xr_origin_ref.get_node_or_null("DesktopXRSimulator")

	var joy_y: float = 0.0
	if _ctrl_live(right_controller):
		joy_y = _ctrl_vec2(right_controller, &"primary").y
	if abs(joy_y) < 0.3 and _ctrl_live(left_controller):
		joy_y = _ctrl_vec2(left_controller, &"primary").y
	if abs(joy_y) < 0.3:
		if Input.is_key_pressed(KEY_DOWN):
			joy_y = -1.0
		elif Input.is_key_pressed(KEY_UP):
			joy_y = 1.0

	if abs(joy_y) > 0.5:
		if joy_y < -0.5: # Stick hacia abajo
			selected_index = (selected_index + 1) % BUTTON_DEFS.size()
			_on_selection_changed()
		elif joy_y > 0.5: # Stick hacia arriba
			selected_index = (selected_index - 1 + BUTTON_DEFS.size()) % BUTTON_DEFS.size()
			_on_selection_changed()
		input_cooldown = 0.22


func _on_selection_changed() -> void:
	_update_selection_visuals()
	if right_controller and right_controller.has_method("trigger_haptic_pulse"):
		right_controller.trigger_haptic_pulse("haptic", 120.0, 0.35, 0.05, 0.0)
	if left_controller and left_controller.has_method("trigger_haptic_pulse"):
		left_controller.trigger_haptic_pulse("haptic", 120.0, 0.35, 0.05, 0.0)


func _update_selection_visuals() -> void:
	for i in range(button_panels.size()):
		var p = button_panels[i]
		var l = button_labels[i]
		var style = p.get_theme_stylebox("panel") as StyleBoxFlat
		if not style:
			continue

		if i == selected_index:
			style.bg_color = Color(0.9, 0.70, 0.12, 0.95) # Oro brillante al seleccionar
			style.border_color = Color(1.0, 1.0, 0.4, 1.0)
			style.border_width_left = 5
			style.border_width_top = 5
			style.border_width_right = 5
			style.border_width_bottom = 5
			l.label_settings.font_color = Color(0.02, 0.04, 0.04, 1.0) # Texto oscuro sobre oro
		else:
			style.bg_color = Color(0.02, 0.08, 0.06, 0.85)
			style.border_color = Color(0.15, 0.65, 0.50, 0.6)
			style.border_width_left = 3
			style.border_width_top = 3
			style.border_width_right = 3
			style.border_width_bottom = 3
			l.label_settings.font_color = Color(0.85, 0.98, 0.92, 1.0)
	if sub_viewport and is_instance_valid(sub_viewport):
		sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if is_open else SubViewport.UPDATE_DISABLED


func _process_interactions() -> void:
	if (not _desktop_sim or not is_instance_valid(_desktop_sim)) and xr_origin_ref:
		_desktop_sim = xr_origin_ref.get_node_or_null("DesktopXRSimulator")

	var trigger_pressed = false
	if _ctrl_live(right_controller):
		trigger_pressed = _ctrl_float(right_controller, &"trigger") > 0.6 or _ctrl_pressed(right_controller, &"trigger_click") or _ctrl_pressed(right_controller, &"ax_button")
	if not trigger_pressed and _ctrl_live(left_controller):
		trigger_pressed = _ctrl_float(left_controller, &"trigger") > 0.6 or _ctrl_pressed(left_controller, &"trigger_click") or _ctrl_pressed(left_controller, &"ax_button")

	if not trigger_pressed and (Input.is_key_pressed(KEY_ENTER) or Input.is_key_pressed(KEY_KP_ENTER)):
		trigger_pressed = true

	if trigger_pressed and input_cooldown <= 0.0:
		input_cooldown = 0.4
		_activate_action(BUTTON_DEFS[selected_index]["action"])


func _activate_action(action_name: String) -> void:
	print("[VRInGameMenu] Acción seleccionada: ", action_name)

	# Pulso háptico de confirmación
	if right_controller and right_controller.has_method("trigger_haptic_pulse"):
		right_controller.trigger_haptic_pulse("haptic", 200.0, 0.9, 0.2, 0.0)
	if left_controller and left_controller.has_method("trigger_haptic_pulse"):
		left_controller.trigger_haptic_pulse("haptic", 200.0, 0.9, 0.2, 0.0)

	match action_name:
		"resume":
			close_menu()

		"cycle_player":
			_cycle_fighter(true)
			_refresh_dynamic_labels()

		"cycle_enemy":
			_cycle_fighter(false)
			_refresh_dynamic_labels()

		"swap_character":
			_cycle_fighter(true)
			_refresh_dynamic_labels()

		"swap_stage":
			_execute_stage_swap()

		"cycle_difficulty":
			_cycle_ai_difficulty()
			_refresh_dynamic_labels()

		"cycle_pace":
			var new_pace: float = CombatPracticeConfig.cycle_pace_preset()
			print("[VRInGameMenu] ⏱️ Velocidad de juego cambiada a: %s (%.2f)" % [CombatPracticeConfig.get_pace_label(), new_pace])
			_refresh_dynamic_labels()

		"toggle_dummy":
			var is_dummy: bool = CombatPracticeConfig.toggle_dummy_opponent()
			if is_dummy:
				_reset_enemy_for_dummy_mode()
			print("[VRInGameMenu] 🥊 Modo rival cambiado a: %s" % CombatPracticeConfig.get_dummy_label())
			_refresh_dynamic_labels()

		"toggle_cooldown":
			var no_cd: bool = CombatPracticeConfig.toggle_no_power_cooldown()
			if no_cd and is_inside_tree() and get_tree() and get_tree().current_scene:
				var player: Node = get_tree().current_scene.find_child("PlayerCharacterInstance", true, false)
				if player and player.has_method("clear_power_cooldowns"):
					player.clear_power_cooldowns()
			print("[VRInGameMenu] ⚡ Cooldown de poderes cambiado a: %s" % CombatPracticeConfig.get_cooldown_label())
			_refresh_dynamic_labels()

		"toggle_guide":
			if is_inside_tree() and get_tree() and get_tree().root:
				var hud = get_tree().root.find_child("VRHUD", true, false)
				if hud and hud.has_method("toggle_moves_guide"):
					hud.toggle_moves_guide()
			toggle_menu()

		"cycle_online":
			_cycle_online_mode()
			_refresh_dynamic_labels()

		"reset":
			print("[VRInGameMenu] 🔄 Reiniciando combate...")
			close_menu()
			if is_inside_tree() and get_tree():
				get_tree().paused = false
				get_tree().reload_current_scene()

		"calibrate":
			print("[VRInGameMenu] 🎯 Calibrando vista VR...")
			XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
			if is_inside_tree() and get_tree():
				var tw = create_tween()
				if tw:
					tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
					tw.tween_interval(0.35)
					tw.tween_callback(func(): _reposition_in_front_of_player())
			else:
				_reposition_in_front_of_player()


func _refresh_dynamic_labels() -> void:
	if not is_inside_tree() or not get_tree() or not get_tree().current_scene:
		return
	var scene: Node = get_tree().current_scene
	var player: Node = scene.find_child("PlayerCharacterInstance", true, false)
	var enemy: Node = scene.find_child("EnemyCharacterInstance", true, false)

	if button_labels.size() > 1 and player and player.get("character_data"):
		var p_idx: int = _get_roster_index(str(player.character_data.character_name))
		var p_next: int = (p_idx + 1) % ROSTER_DEFS.size()
		button_labels[1].text = "🥋 JUGADOR: %s ➔ %s" % [ROSTER_DEFS[p_idx]["label"], ROSTER_DEFS[p_next]["label"]]

	if button_labels.size() > 2 and enemy and enemy.get("character_data"):
		var e_idx: int = _get_roster_index(str(enemy.character_data.character_name))
		var e_next: int = (e_idx + 1) % ROSTER_DEFS.size()
		button_labels[2].text = "👹 RIVAL IA: %s ➔ %s" % [ROSTER_DEFS[e_idx]["label"], ROSTER_DEFS[e_next]["label"]]

	if button_labels.size() > 3:
		var cur_stage_idx: int = _get_current_stage_index()
		var next_stage_idx: int = (cur_stage_idx + 1) % STAGE_DEFS.size()
		button_labels[3].text = "🌍 ESCENARIO: %s ➔ %s" % [STAGE_DEFS[cur_stage_idx]["name"], STAGE_DEFS[next_stage_idx]["name"]]

	if button_labels.size() > 4 and enemy:
		var ai_ctrl: Node = enemy.get_node_or_null("CombatAIController")
		if ai_ctrl and ai_ctrl.has_method("get_difficulty_label"):
			button_labels[4].text = "⚔️ DIFICULTAD IA: %s" % ai_ctrl.get_difficulty_label()

	if button_labels.size() > 5:
		button_labels[5].text = "⏱️ VELOCIDAD DE JUEGO: %s" % CombatPracticeConfig.get_pace_label()

	if button_labels.size() > 6:
		button_labels[6].text = "🥊 MODO RIVAL: %s" % CombatPracticeConfig.get_dummy_label()

	if button_labels.size() > 7:
		button_labels[7].text = "⚡ COOLDOWN PODERES: %s" % CombatPracticeConfig.get_cooldown_label()

	if button_labels.size() > 9 and NetworkManager:
		button_labels[9].text = _get_online_button_label()

	if sub_viewport and is_instance_valid(sub_viewport):
		sub_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if is_open else SubViewport.UPDATE_DISABLED


func _get_roster_index(char_name: String) -> int:
	var up: String = char_name.to_upper()
	for i in range(ROSTER_DEFS.size()):
		if String(ROSTER_DEFS[i]["key"]) in up:
			return i
	return 0


func _load_roster_character(idx: int) -> CharacterData:
	var def: Dictionary = ROSTER_DEFS[posmod(idx, ROSTER_DEFS.size())]
	var res: CharacterData = load(String(def["path"])) as CharacterData
	if not res:
		res = load(String(def["fallback"])) as CharacterData
	return res


func _cycle_fighter(is_player: bool) -> void:
	if not is_inside_tree() or not get_tree() or not get_tree().current_scene:
		return
	var scene: Node = get_tree().current_scene
	var player: Node = scene.find_child("PlayerCharacterInstance", true, false)
	var enemy: Node = scene.find_child("EnemyCharacterInstance", true, false)
	var target: Node = player if is_player else enemy
	if not target:
		return

	var cur_name: String = str(target.character_data.character_name) if target.get("character_data") else "GOKU"
	var next_idx: int = (_get_roster_index(cur_name) + 1) % ROSTER_DEFS.size()
	var new_data: CharacterData = _load_roster_character(next_idx)
	if not new_data:
		push_warning("[VRInGameMenu] No se pudo cargar el luchador del roster idx=%d" % next_idx)
		return

	if target.has_method("swap_character_data"):
		target.swap_character_data(new_data)

	var hud: Node = get_tree().root.find_child("VRHUD", true, false)
	if hud and hud.has_method("refresh_for_character_swap"):
		hud.refresh_for_character_swap()

	var lockon: Node = scene.find_child("KiSenseAndLockOn", true, false)
	if lockon and lockon.has_method("show_scouter_alert"):
		var p_lbl: String = str(player.character_data.character_name).to_upper() if (player and player.get("character_data")) else "?"
		var e_lbl: String = str(enemy.character_data.character_name).to_upper() if (enemy and enemy.get("character_data")) else "?"
		lockon.show_scouter_alert("🥋 %s vs %s" % [p_lbl, e_lbl], "Luchador actualizado en vivo", Color(0.25, 0.9, 1.0), 2.2)

	print("[VRInGameMenu] 🥋 Roster actualizado (%s): %s" % ["JUGADOR" if is_player else "RIVAL", new_data.character_name])


func _execute_character_swap() -> void:
	_cycle_fighter(true)


func _cycle_ai_difficulty() -> void:
	if not is_inside_tree() or not get_tree() or not get_tree().current_scene:
		return
	var enemy: Node = get_tree().current_scene.find_child("EnemyCharacterInstance", true, false)
	if not enemy:
		return
	var ai_ctrl: Node = enemy.get_node_or_null("CombatAIController")
	if not ai_ctrl or not ai_ctrl.has_method("set_difficulty"):
		return
	var current_diff: int = int(ai_ctrl.get("difficulty"))
	var next_diff: int = (current_diff + 1) % 3
	ai_ctrl.set_difficulty(next_diff)
	var label_str: String = ai_ctrl.get_difficulty_label() if ai_ctrl.has_method("get_difficulty_label") else str(next_diff)
	print("[VRInGameMenu] ⚔️ Dificultad IA cambiada a: %s" % label_str)


func _reset_enemy_for_dummy_mode() -> void:
	if not is_inside_tree() or not get_tree() or not get_tree().current_scene:
		return
	var enemy: Node = get_tree().current_scene.find_child("EnemyCharacterInstance", true, false)
	if not enemy or not is_instance_valid(enemy):
		return
	enemy.set("is_blocking", false)
	enemy.set("is_charging_ki", false)
	var ai_ctrl: Node = enemy.get_node_or_null("CombatAIController")
	if ai_ctrl and ai_ctrl.has_method("reset_ai_for_character"):
		ai_ctrl.reset_ai_for_character()


func _get_current_stage_index() -> int:
	if not is_inside_tree() or not get_tree() or not get_tree().current_scene:
		return 0
	var cur_path: String = str(get_tree().current_scene.scene_file_path)
	for i in range(STAGE_DEFS.size()):
		if STAGE_DEFS[i]["scene"] == cur_path:
			return i
	return 0


func _get_online_button_label() -> String:
	if not NetworkManager.is_online():
		return "🌐 ONLINE 1v1: OFFLINE ➔ CREAR SALA"
	var ping_txt: String = (" [%dms]" % NetworkManager.last_rtt_ms) if NetworkManager.has_remote_peer() else ""
	if NetworkManager.transport_mode == NetworkManager.TransportMode.RELAY_ROOM:
		var code_txt: String = NetworkManager.room_code if not NetworkManager.room_code.is_empty() else "..."
		return "🌐 SALA %s%s ➔ HOST LAN / SALIR" % [code_txt, ping_txt]
	return "🌐 HOST LAN :%d%s ➔ DESCONECTAR" % [NetworkManager.DEFAULT_LAN_PORT, ping_txt]


func _cycle_online_mode() -> void:
	var player_key: String = "GOKU"
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		var player: Node = get_tree().current_scene.find_child("PlayerCharacterInstance", true, false)
		if player and player.get("character_data"):
			var idx: int = _get_roster_index(str(player.character_data.character_name))
			player_key = String(ROSTER_DEFS[idx]["key"])
	var stage_path: String = String(STAGE_DEFS[_get_current_stage_index()]["scene"])
	if not NetworkManager.is_online():
		NetworkManager.create_relay_room("", player_key, stage_path)
	elif NetworkManager.transport_mode == NetworkManager.TransportMode.RELAY_ROOM:
		NetworkManager.host_lan(NetworkManager.DEFAULT_LAN_PORT, player_key, stage_path)
	else:
		NetworkManager.disconnect_online()


func _execute_stage_swap() -> void:
	if not is_inside_tree() or not get_tree():
		return
	var next_idx: int = (_get_current_stage_index() + 1) % STAGE_DEFS.size()
	var target_stage: Dictionary = STAGE_DEFS[next_idx]
	var target_scene: String = str(target_stage["scene"])
	if not ResourceLoader.exists(target_scene):
		push_warning("[VRInGameMenu] Escenario no encontrado: %s" % target_scene)
		return
	print("[VRInGameMenu] 🌍 Cambiando escenario a %s (%s)..." % [target_stage["name"], target_scene])
	close_menu()
	get_tree().paused = false
	get_tree().call_deferred("change_scene_to_file", target_scene)
