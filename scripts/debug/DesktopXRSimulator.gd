class_name DesktopXRSimulator
extends Node

## Simulador de entrada XR (manos + cámara + botones) para juego manual con teclado/mouse
## y pruebas automáticas por secuencias en PC/Editor cuando no hay visor OpenXR conectado.
## Se desactiva automáticamente en Android/Meta Quest o cuando OpenXR está inicializado.

enum SimMode {
	MANUAL,
	SCRIPTED
}

static var manual_free_aim_active: bool = false

var sim_active: bool = false
var mode: SimMode = SimMode.MANUAL

# Referencias a nodos XR de la escena
var xr_origin: XROrigin3D = null
var camera: XRCamera3D = null
var left_controller: XRController3D = null
var right_controller: XRController3D = null
var hybrid_controller: Node = null
var gesture_tree: Node = null

# Estado virtual de botones/ejes (preasignado, zero-alloc en hot path)
var v_left_trigger: float = 0.0
var v_right_trigger: float = 0.0
var v_left_grip: float = 0.0
var v_right_grip: float = 0.0
var v_left_ax: bool = false
var v_right_ax: bool = false
var v_left_by: bool = false
var v_right_by: bool = false
var v_left_primary_click: bool = false
var v_right_primary_click: bool = false
var v_left_menu: bool = false
var v_left_stick: Vector2 = Vector2.ZERO
var v_right_stick: Vector2 = Vector2.ZERO

# Poses objetivo en torso-space normalizado (relativo al pecho y yaw de cámara)
var _target_l_torso: Vector3 = Vector3(-0.22, -0.18, 0.22)
var _target_r_torso: Vector3 = Vector3(0.22, -0.18, 0.22)
var _current_l_torso: Vector3 = Vector3(-0.22, -0.18, 0.22)
var _current_r_torso: Vector3 = Vector3(0.22, -0.18, 0.22)
var _l_palm_forward: bool = false
var _r_palm_forward: bool = false
var _pose_lerp_speed: float = 18.0

# Control de cámara desktop (mira libre sin auto-aim)
var _mouse_captured: bool = false
var _cam_yaw: float = 0.0
var _cam_pitch: float = 0.0
const MOUSE_SENSITIVITY: float = 0.0028

# Timers de acciones discretas
var _manual_melee_timer: float = 0.0
var _manual_melee_left: bool = false
var _menu_pulse_timer: float = 0.0
var _menu_paused: bool = false
var _post_menu_grace_timer: float = 0.0
var _hammer_slam_timer: float = 0.0
var _deflect_l_timer: float = 0.0
var _deflect_r_timer: float = 0.0

# Estabilización (Air-Brake) mediante movimiento del mouse
var _mouse_shake_energy: float = 0.0
var _air_shake_phase: float = 0.0

# Súper Poderes: dinámicos por personaje (mantener 1..N para cargar, soltar para lanzar)
var _held_super_key: int = 0
var _held_super_tech: String = ""
var _held_super_name: String = ""
var _super_release_pending: bool = false
var _super_cancel_pending: bool = false
var _super_fire_visual_timer: float = 0.0
var _super_fire_visual_tech: String = ""

# Cúpula Melee por mira estricta + brazos izq/der (LMB / RMB)
var _melee_strike_cd: float = 0.0
var _melee_lmb_hold: float = 0.0
var _melee_rmb_hold: float = 0.0
var _melee_prev_lmb: bool = false
var _melee_prev_rmb: bool = false
var _dome_zone_id: int = -1
var _in_melee_dome: bool = false
var _melee_dome_is_attack: bool = false
var _snap_hands_to_zone: bool = false
var _snap_zone_world: Vector3 = Vector3.ZERO
var _snap_use_left: bool = false
var _snap_use_right: bool = true

const MELEE_ZONE_STRICT_RADIUS: float = 0.155
const MELEE_CHARGED_HOLD_SEC: float = 0.40
const MELEE_V3_HOLD_SEC: float = 0.90

# Mini-HUD de debug + Crosshair 2D central
var _hud_layer: CanvasLayer = null
var _hud_panel: PanelContainer = null
var _hud_label: Label = null
var _hud_visible: bool = true
var _hud_refresh_timer: float = 0.0
var _active_pose_label: String = "IDLE"
var _crosshair_root: Control = null
var _crosshair_parts: Array[ColorRect] = []
var _crosshair_color: Color = Color(0.95, 0.98, 1.0, 0.88)

# Banner superior central de carga de Súper Poder (siempre visible al cargar/bloquear)
var _super_banner_panel: PanelContainer = null
var _super_banner_label: Label = null
var _super_banner_bar_fill: ColorRect = null
const SUPER_BANNER_BAR_WIDTH: float = 340.0


static func is_manual_free_aim_active() -> bool:
	return manual_free_aim_active


func _exit_tree() -> void:
	if mode == SimMode.MANUAL:
		manual_free_aim_active = false
		if _mouse_captured:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_mouse_captured = false


func setup(origin: XROrigin3D, cam: XRCamera3D, is_scripted: bool = false) -> void:
	if OS.has_feature("android"):
		sim_active = false
		manual_free_aim_active = false
		queue_free()
		return

	xr_origin = origin
	camera = cam
	var has_test_suite: bool = false
	for u_a: String in OS.get_cmdline_user_args():
		if u_a.begins_with("--test-suite="):
			has_test_suite = true
			break
	mode = SimMode.SCRIPTED if (is_scripted or has_test_suite) else SimMode.MANUAL
	sim_active = true
	manual_free_aim_active = (mode == SimMode.MANUAL)

	if xr_origin:
		left_controller = xr_origin.get_node_or_null("LeftHand")
		right_controller = xr_origin.get_node_or_null("RightHand")

	if camera:
		_cam_yaw = camera.rotation.y
		_cam_pitch = camera.rotation.x
		if mode == SimMode.MANUAL:
			camera.fov = 82.0

	_bind_controllers_to_hybrid()

	if mode == SimMode.MANUAL and not DisplayServer.get_name().to_lower().contains("headless"):
		process_mode = Node.PROCESS_MODE_ALWAYS
		_create_debug_hud()
		var starts_paused: bool = (get_tree() != null and get_tree().paused) or _is_game_menu_open()
		_menu_paused = starts_paused
		_set_mouse_captured(not starts_paused)
		print("[DesktopXRSimulator] Modo MANUAL (Free-Aim PC) activo. Tab: liberar/capturar mouse | F1: guía.")
	else:
		print("[DesktopXRSimulator] Modo SCRIPTED activo para pruebas automáticas.")


func set_menu_pause_state(paused: bool) -> void:
	_menu_paused = paused
	clear_virtual_buttons()
	_manual_melee_timer = 0.0
	_hammer_slam_timer = 0.0
	_deflect_l_timer = 0.0
	_deflect_r_timer = 0.0
	_held_super_key = 0
	_held_super_tech = ""
	_held_super_name = ""
	_super_release_pending = false
	_super_cancel_pending = false
	_super_fire_visual_timer = 0.0
	_melee_lmb_hold = 0.0
	_melee_rmb_hold = 0.0
	_melee_prev_lmb = false
	_melee_prev_rmb = false
	_mouse_shake_energy = 0.0
	if paused:
		_menu_pulse_timer = 0.0
		if _mouse_captured:
			_set_mouse_captured(false)
		_update_crosshair_visual()
	else:
		_post_menu_grace_timer = 0.22
		if mode == SimMode.MANUAL and not DisplayServer.get_name().to_lower().contains("headless"):
			_set_mouse_captured(true)
			_update_crosshair_visual()


func _is_game_menu_open() -> bool:
	if _menu_paused:
		return true
	if get_tree() and get_tree().paused:
		return true
	if hybrid_controller and is_instance_valid(hybrid_controller):
		var m: Variant = hybrid_controller.get("in_game_menu")
		if m != null and is_instance_valid(m) and bool(m.get("is_open")):
			return true
	return false


func _bind_controllers_to_hybrid() -> void:
	var scene_root: Node = get_tree().current_scene if get_tree() else null
	if not scene_root:
		return
	gesture_tree = scene_root.find_child("GesturePhaseTree", true, false)
	if gesture_tree:
		hybrid_controller = gesture_tree.find_child("HybridCombatController", true, false)
		if not hybrid_controller:
			for child: Node in gesture_tree.get_children():
				if child.get_script() and child.has_method("cancel_super_from_poise_break"):
					hybrid_controller = child
					break
	if hybrid_controller:
		hybrid_controller.set("desktop_sim", self)


func _set_mouse_captured(captured: bool) -> void:
	_mouse_captured = captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _mouse_captured else Input.MOUSE_MODE_VISIBLE


func _toggle_mouse_capture() -> void:
	_set_mouse_captured(not _mouse_captured)


func _unhandled_input(event: InputEvent) -> void:
	if not sim_active or mode != SimMode.MANUAL:
		return
	if _is_game_menu_open():
		return
	if _post_menu_grace_timer > 0.0:
		return

	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			if key_ev.keycode == KEY_TAB:
				_toggle_mouse_capture()
			elif key_ev.keycode == KEY_F1:
				_hud_visible = not _hud_visible
				if _hud_panel:
					_hud_panel.visible = _hud_visible
			elif key_ev.keycode == KEY_K:
				VoiceCombatManager.trigger_debug_kiai()
				VoiceCombatManager.trigger_debug_power_chant("kamehame")
			elif key_ev.keycode == KEY_M:
				VoiceCombatManager.set_debug_shout(true)
			elif key_ev.keycode == KEY_Q:
				_deflect_l_timer = 0.22
			elif key_ev.keycode == KEY_E:
				_deflect_r_timer = 0.22
			elif key_ev.keycode == KEY_F or key_ev.keycode == KEY_V:
				_trigger_manual_melee_or_clash()
			elif key_ev.keycode == KEY_ESCAPE or key_ev.keycode == KEY_P:
				_menu_pulse_timer = 0.20
				if _mouse_captured:
					_set_mouse_captured(false)
		elif not key_ev.pressed and key_ev.keycode == KEY_M:
			VoiceCombatManager.set_debug_shout(false)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			if not _mouse_captured:
				_set_mouse_captured(true)
			# En evento Lore FIST_FLURRY_CLASH, clicks rápidos LMB/RMB inyectan golpes alternos
			var lore_c: Node = _get_active_lore_ctrl()
			if lore_c and bool(lore_c.get("is_event_active")) and int(lore_c.get("active_event_type")) == 1:
				lore_c.call("inject_virtual_clash_punch")
				_manual_melee_timer = 0.10
				_manual_melee_left = (mb.button_index == MOUSE_BUTTON_LEFT)
	elif event is InputEventMouseMotion and _mouse_captured and camera:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		_cam_yaw -= motion.relative.x * MOUSE_SENSITIVITY
		_cam_pitch = clampf(_cam_pitch - motion.relative.y * MOUSE_SENSITIVITY, -1.35, 1.35)
		camera.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
		_mouse_shake_energy = minf(_mouse_shake_energy + motion.relative.length() * 0.025, 3.5)


func _trigger_manual_melee_or_clash() -> void:
	var lore_c: Node = _get_active_lore_ctrl()
	if lore_c and bool(lore_c.get("is_event_active")) and int(lore_c.get("active_event_type")) == 1:
		lore_c.call("inject_virtual_clash_punch")
		_manual_melee_timer = 0.10
		_manual_melee_left = not _manual_melee_left
	elif _manual_melee_timer <= 0.0:
		_manual_melee_timer = 0.28
		_manual_melee_left = not _manual_melee_left


func _process(delta: float) -> void:
	if not sim_active:
		return
	if not hybrid_controller or not is_instance_valid(hybrid_controller):
		_bind_controllers_to_hybrid()
	if not xr_origin or not camera or not left_controller or not right_controller:
		return

	var real_dt: float = maxf(delta / maxf(Engine.time_scale, 0.01), 0.001)
	if mode == SimMode.MANUAL and _is_game_menu_open():
		clear_virtual_buttons()
		_update_crosshair_visual()
		if _super_banner_panel and is_instance_valid(_super_banner_panel):
			_super_banner_panel.visible = false
		return

	if _post_menu_grace_timer > 0.0:
		_post_menu_grace_timer = maxf(_post_menu_grace_timer - real_dt, 0.0)
		clear_virtual_buttons()
		_update_crosshair_visual()
		return

	_snap_hands_to_zone = false
	if mode == SimMode.MANUAL:
		_update_manual_inputs(real_dt)

	_apply_hand_transforms(real_dt)
	if _snap_hands_to_zone:
		_apply_zone_hand_snap()

	if mode == SimMode.MANUAL:
		_update_crosshair_visual()
		_update_super_banner_visual()
		if _hud_label and _hud_visible:
			_hud_refresh_timer += real_dt
			if _hud_refresh_timer >= 0.1:
				_hud_refresh_timer = 0.0
				_update_debug_hud_text()


func _get_player_instance() -> Node:
	if gesture_tree and is_instance_valid(gesture_tree) and gesture_tree.has_method("_get_player_instance"):
		return gesture_tree._get_player_instance()
	return null


func _get_player_dome() -> Node:
	var ply: Node = _get_player_instance()
	if not ply:
		return null
	var dome: Variant = ply.get("active_target_dome")
	if dome != null and is_instance_valid(dome):
		return dome as Node
	return null


func _get_active_lore_ctrl() -> Node:
	var dome: Node = _get_player_dome()
	if not dome:
		return null
	var lore_v: Variant = dome.get("_lore_ctrl")
	if lore_v != null and is_instance_valid(lore_v):
		return lore_v as Node
	return null


func _get_player_followup() -> Node:
	var ply: Node = _get_player_instance()
	if not ply:
		return null
	var fu: Variant = ply.get("active_followup_controller")
	if fu != null and is_instance_valid(fu):
		return fu as Node
	return null


func _is_player_in_defensive_sequence(ply: Node) -> bool:
	if not ply:
		return false
	if _in_melee_dome and not _melee_dome_is_attack:
		return true
	if bool(ply.get("is_in_beam_sequence")):
		var seq: Variant = ply.get("active_beam_sequence")
		if seq != null and is_instance_valid(seq) and seq.get("defender") == ply:
			return true
	var fu: Node = _get_player_followup()
	if fu != null and int(fu.get("state")) != 0 and fu.get("defender") == ply:
		return true
	var lore_c: Node = _get_active_lore_ctrl()
	if lore_c != null and bool(lore_c.get("is_event_active")):
		return true
	return false


func _read_wasd_vector() -> Vector2:
	var sx: float = 0.0
	var sy: float = 0.0
	if Input.is_key_pressed(KEY_D):
		sx += 1.0
	if Input.is_key_pressed(KEY_A):
		sx -= 1.0
	if Input.is_key_pressed(KEY_W):
		sy += 1.0
	if Input.is_key_pressed(KEY_S):
		sy -= 1.0
	return Vector2(sx, sy)


func _read_held_super_number() -> int:
	if Input.is_key_pressed(KEY_1):
		return 1
	if Input.is_key_pressed(KEY_2):
		return 2
	if Input.is_key_pressed(KEY_3):
		return 3
	if Input.is_key_pressed(KEY_4):
		return 4
	if Input.is_key_pressed(KEY_5):
		return 5
	return 0


func get_requested_super_tech() -> String:
	return _held_super_tech


func consume_super_release_request() -> bool:
	if _super_release_pending:
		_super_release_pending = false
		return true
	return false


func consume_super_cancel_request() -> bool:
	if _super_cancel_pending:
		_super_cancel_pending = false
		return true
	return false


func _get_character_super_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var ply: Node = _get_player_instance()
	if not ply or ply.get("character_data") == null:
		return slots
	var cdata: Resource = ply.get("character_data") as Resource
	var powers_v: Variant = cdata.get("powers")
	if not (powers_v is Array):
		return slots
	var seen_triggers: Dictionary = {}
	var key_num: int = 1
	for p in (powers_v as Array):
		if p == null:
			continue
		var trig: String = String(p.get("gesture_trigger"))
		if trig == "" or trig == "ki_blast" or seen_triggers.has(trig):
			continue
		seen_triggers[trig] = true
		var resolved: Resource = p
		if gesture_tree and is_instance_valid(gesture_tree) and gesture_tree.has_method("resolve_power_for_action"):
			var r_p: Resource = gesture_tree.resolve_power_for_action(ply, trig)
			if r_p != null:
				resolved = r_p
		var p_name: String = String(resolved.get("power_name")) if resolved.get("power_name") != null else trig.capitalize()
		var p_col: Color = resolved.get("energy_color") if resolved.get("energy_color") != null else Color(0.25, 0.85, 1.0)
		slots.append({
			"key": key_num,
			"tech": trig,
			"name": p_name,
			"color": p_col
		})
		key_num += 1
		if key_num > 5:
			break
	return slots


func _apply_super_charge_hand_pose(tech: String) -> void:
	match tech:
		"kamehameha":
			v_left_grip = 1.0
			v_right_grip = 1.0
			_target_l_torso = Vector3(-0.28, -0.16, 0.10)
			_target_r_torso = Vector3(-0.16, -0.16, 0.14)
		"galick_ho":
			v_left_grip = 1.0
			v_right_grip = 1.0
			_target_l_torso = Vector3(0.24, 0.05, 0.08)
			_target_r_torso = Vector3(0.32, 0.05, 0.12)
		"final_flash":
			v_left_grip = 1.0
			v_right_grip = 1.0
			_target_l_torso = Vector3(-0.42, 0.04, 0.14)
			_target_r_torso = Vector3(0.42, 0.04, 0.14)
		"genkidama":
			v_left_grip = 1.0
			v_right_grip = 1.0
			_target_l_torso = Vector3(-0.22, 0.58, 0.10)
			_target_r_torso = Vector3(0.22, 0.58, 0.10)
		"big_bang":
			v_right_grip = 1.0
			_r_palm_forward = true
			_target_l_torso = Vector3(-0.24, -0.18, 0.20)
			_target_r_torso = Vector3(0.16, 0.02, 0.54)
		_:
			v_left_grip = 1.0
			v_right_grip = 1.0
			_target_l_torso = Vector3(-0.22, -0.08, 0.14)
			_target_r_torso = Vector3(0.22, -0.08, 0.14)


func _process_super_number_inputs(real_dt: float) -> bool:
	if _super_fire_visual_timer > 0.0:
		_super_fire_visual_timer = maxf(_super_fire_visual_timer - real_dt, 0.0)
		_pose_lerp_speed = 55.0
		if _super_fire_visual_tech == "big_bang":
			_r_palm_forward = true
			_target_l_torso = Vector3(-0.24, -0.18, 0.20)
			_target_r_torso = Vector3(0.14, 0.02, 0.58)
		else:
			_target_l_torso = Vector3(-0.10, -0.02, 0.56)
			_target_r_torso = Vector3(0.10, -0.02, 0.56)
		_active_pose_label = "LANZANDO %s" % _held_super_name.to_upper()
		return true

	var num_held: int = _read_held_super_number()
	if num_held > 0:
		if Input.is_key_pressed(KEY_CTRL):
			if _held_super_tech != "":
				_super_cancel_pending = true
			_held_super_key = 0
			_held_super_tech = ""
			_held_super_name = ""
			_super_release_pending = false
			_active_pose_label = "SUPER CANCELADO"
			return false

		var slots: Array[Dictionary] = _get_character_super_slots()
		if num_held <= slots.size():
			var slot: Dictionary = slots[num_held - 1]
			_held_super_key = num_held
			_held_super_tech = String(slot.get("tech", ""))
			_held_super_name = String(slot.get("name", ""))
			_super_release_pending = false
			_super_cancel_pending = false
			_crosshair_color = slot.get("color", Color(0.25, 0.90, 1.0)) as Color
			_apply_super_charge_hand_pose(_held_super_tech)
			_active_pose_label = "CARGANDO [%d] %s" % [num_held, _held_super_name.to_upper()]
			return true
		return false

	if _held_super_tech != "":
		_super_fire_visual_tech = _held_super_tech
		_super_fire_visual_timer = 0.22
		_held_super_key = 0
		_held_super_tech = ""
		_super_release_pending = true
		return true

	return false


func _find_aimed_melee_zone(dome: Node) -> int:
	if not dome or not camera or not is_instance_valid(camera):
		return -1
	var zones_v: Variant = dome.get("target_zones")
	if not (zones_v is Array):
		return -1
	var zones: Array = zones_v as Array
	if zones.is_empty():
		return -1

	var cam_pos: Vector3 = camera.global_position
	var cam_fwd: Vector3 = (-camera.global_transform.basis.z).normalized()
	var best_idx: int = -1
	var best_perp: float = MELEE_ZONE_STRICT_RADIUS

	for i in range(zones.size()):
		var zdict: Dictionary = zones[i] as Dictionary
		var znode: Node3D = zdict.get("node") as Node3D
		if znode == null or not is_instance_valid(znode) or not znode.visible:
			continue
		var to_z: Vector3 = znode.global_position - cam_pos
		var fwd_dist: float = to_z.dot(cam_fwd)
		if fwd_dist <= 0.05:
			continue
		var closest_pt: Vector3 = cam_pos + cam_fwd * fwd_dist
		var perp_dist: float = closest_pt.distance_to(znode.global_position)
		if perp_dist <= best_perp:
			best_perp = perp_dist
			best_idx = i
	return best_idx


func _zone_torso_offset(zone_id: int) -> Vector3:
	match zone_id:
		0:
			return Vector3(0.0, 0.18, 0.48)
		1:
			return Vector3(0.0, -0.02, 0.50)
		2:
			return Vector3(-0.20, 0.14, 0.46)
		3:
			return Vector3(0.20, 0.14, 0.46)
		4:
			return Vector3(-0.20, -0.16, 0.46)
		5:
			return Vector3(0.20, -0.16, 0.46)
	return Vector3(0.0, 0.0, 0.48)


func _apply_zone_hand_snap() -> void:
	if _snap_use_left and left_controller:
		left_controller.global_position = _snap_zone_world + Vector3(-0.03, 0.0, 0.0)
	if _snap_use_right and right_controller:
		right_controller.global_position = _snap_zone_world + Vector3(0.03, 0.0, 0.0)


func _align_camera_to_dome(dome: Node) -> void:
	if not camera or not is_instance_valid(camera) or not (dome is Node3D):
		return
	var dome_3d: Node3D = dome as Node3D
	var origin_3d: Node3D = camera.get_parent() as Node3D
	var to_dome_w: Vector3 = dome_3d.global_position - camera.global_position
	if to_dome_w.length_squared() < 0.0001:
		return
	var to_dome_local: Vector3 = (origin_3d.global_transform.basis.inverse() * to_dome_w).normalized() if origin_3d else to_dome_w.normalized()
	_cam_yaw = atan2(-to_dome_local.x, -to_dome_local.z)
	_cam_pitch = clampf(asin(clampf(to_dome_local.y, -0.95, 0.95)), -0.35, 0.35)
	camera.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)


func _update_melee_dome_inputs(real_dt: float, dome: Node) -> bool:
	if not dome or not dome.has_method("get_desktop_melee_context"):
		_in_melee_dome = false
		_melee_lmb_hold = 0.0
		_melee_rmb_hold = 0.0
		return false
	var ctx: Dictionary = dome.call("get_desktop_melee_context") as Dictionary
	var is_atk: bool = bool(ctx.get("is_attack", false))
	var is_def: bool = bool(ctx.get("is_defense", false))
	if not is_atk and not is_def:
		_in_melee_dome = false
		_melee_lmb_hold = 0.0
		_melee_rmb_hold = 0.0
		_melee_prev_lmb = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		_melee_prev_rmb = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		return false

	var entered_dome: bool = not _in_melee_dome
	_in_melee_dome = true
	_melee_dome_is_attack = is_atk
	if entered_dome:
		_align_camera_to_dome(dome)
	if _melee_strike_cd > 0.0:
		_melee_strike_cd = maxf(_melee_strike_cd - real_dt, 0.0)

	var aimed_zone: int = _find_aimed_melee_zone(dome)
	_dome_zone_id = aimed_zone
	var lmb: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var rmb: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var ctrl_held: bool = Input.is_key_pressed(KEY_CTRL)
	var shift_held: bool = Input.is_key_pressed(KEY_SHIFT)
	var wasd: Vector2 = _read_wasd_vector()

	# Z-Vanish defensivo: exclusivamente Shift + WASD
	if shift_held and wasd.length_squared() > 0.01:
		var dir_v: Vector2 = wasd.normalized()
		v_right_stick = dir_v
		v_left_stick = dir_v
		v_right_primary_click = true

	if is_atk:
		return _update_melee_attack_dome(real_dt, dome, aimed_zone, lmb, rmb, ctrl_held)
	return _update_melee_defense_dome(dome, aimed_zone, lmb, rmb, ctrl_held)


func _update_melee_attack_dome(
	real_dt: float,
	dome: Node,
	aimed_zone: int,
	lmb: bool,
	rmb: bool,
	ctrl_held: bool
) -> bool:
	var lmb_edge: bool = lmb and not _melee_prev_lmb
	var rmb_edge: bool = rmb and not _melee_prev_rmb
	var lmb_released: bool = (not lmb) and _melee_prev_lmb
	var rmb_released: bool = (not rmb) and _melee_prev_rmb
	_melee_prev_lmb = lmb
	_melee_prev_rmb = rmb

	if aimed_zone >= 0:
		_crosshair_color = Color(0.25, 1.0, 0.45, 0.98)

	# CTRL + botón mouse = Martillo
	if ctrl_held and (lmb_edge or rmb_edge) and _melee_strike_cd <= 0.0:
		_melee_lmb_hold = 0.0
		_melee_rmb_hold = 0.0
		v_left_grip = 1.0
		v_right_grip = 1.0
		v_left_trigger = 1.0
		v_right_trigger = 1.0
		_pose_lerp_speed = 45.0
		_target_l_torso = Vector3(-0.08, 0.28, 0.20)
		_target_r_torso = Vector3(0.08, 0.28, 0.20)
		if dome.has_method("inject_desktop_zone_strike") and bool(dome.call("inject_desktop_zone_strike", maxi(aimed_zone, 0), &"hammer", -1)):
			_melee_strike_cd = 0.28
			_active_pose_label = "MELEE HAMMER!"
		return true

	# Acumular carga por brazo (LMB = izq, RMB = der)
	if lmb and not ctrl_held:
		_melee_lmb_hold += real_dt
		v_left_grip = 1.0
		v_left_trigger = 1.0
		_target_l_torso = Vector3(-0.24, -0.05, 0.18)
		if _melee_lmb_hold >= MELEE_V3_HOLD_SEC:
			_crosshair_color = Color(1.0, 0.25, 0.20, 1.0)
			_active_pose_label = "MELEE ATK L [V3 LISTO]"
		elif _melee_lmb_hold >= MELEE_CHARGED_HOLD_SEC:
			_crosshair_color = Color(1.0, 0.82, 0.20, 1.0)
			_active_pose_label = "MELEE ATK L [CARGADO]"
		else:
			_active_pose_label = "MELEE ATK L (z%d)" % aimed_zone
	if rmb and not ctrl_held:
		_melee_rmb_hold += real_dt
		v_right_grip = 1.0
		v_right_trigger = 1.0
		_target_r_torso = Vector3(0.24, -0.05, 0.18)
		if _melee_rmb_hold >= MELEE_V3_HOLD_SEC:
			_crosshair_color = Color(1.0, 0.25, 0.20, 1.0)
			_active_pose_label = "MELEE ATK R [V3 LISTO]"
		elif _melee_rmb_hold >= MELEE_CHARGED_HOLD_SEC:
			_crosshair_color = Color(1.0, 0.82, 0.20, 1.0)
			_active_pose_label = "MELEE ATK R [CARGADO]"
		else:
			_active_pose_label = "MELEE ATK R (z%d)" % aimed_zone

	# Soltar LMB -> golpe brazo izquierdo (estrictamente si la mira está en un círculo)
	if lmb_released:
		var hold_l: float = _melee_lmb_hold
		_melee_lmb_hold = 0.0
		if not ctrl_held and _melee_strike_cd <= 0.0:
			_pose_lerp_speed = 48.0
			_target_l_torso = _zone_torso_offset(aimed_zone) if aimed_zone >= 0 else Vector3(-0.14, 0.0, 0.56)
			if aimed_zone >= 0 and dome.has_method("inject_desktop_zone_strike"):
				var tier_l: StringName = &"v3" if hold_l >= MELEE_V3_HOLD_SEC else (&"charged" if hold_l >= MELEE_CHARGED_HOLD_SEC else &"jab")
				if bool(dome.call("inject_desktop_zone_strike", aimed_zone, tier_l, 0)):
					_melee_strike_cd = 0.22
					_active_pose_label = "MELEE HIT L %s z%d" % [String(tier_l).to_upper(), aimed_zone]
					return true
			else:
				_active_pose_label = "MELEE WHIFF L (Apunta al circulo)"

	# Soltar RMB -> golpe brazo derecho (estrictamente si la mira está en un círculo)
	if rmb_released:
		var hold_r: float = _melee_rmb_hold
		_melee_rmb_hold = 0.0
		if not ctrl_held and _melee_strike_cd <= 0.0:
			_pose_lerp_speed = 48.0
			_target_r_torso = _zone_torso_offset(aimed_zone) if aimed_zone >= 0 else Vector3(0.14, 0.0, 0.56)
			if aimed_zone >= 0 and dome.has_method("inject_desktop_zone_strike"):
				var tier_r: StringName = &"v3" if hold_r >= MELEE_V3_HOLD_SEC else (&"charged" if hold_r >= MELEE_CHARGED_HOLD_SEC else &"jab")
				if bool(dome.call("inject_desktop_zone_strike", aimed_zone, tier_r, 1)):
					_melee_strike_cd = 0.22
					_active_pose_label = "MELEE HIT R %s z%d" % [String(tier_r).to_upper(), aimed_zone]
					return true
			else:
				_active_pose_label = "MELEE WHIFF R (Apunta al circulo)"

	if not lmb and not rmb and not lmb_released and not rmb_released:
		_active_pose_label = ("MELEE ATK AIM z%d" % aimed_zone) if aimed_zone >= 0 else "MELEE ATK (Apunta al circulo)"
	return true


func _update_melee_defense_dome(
	dome: Node,
	aimed_zone: int,
	lmb: bool,
	rmb: bool,
	ctrl_held: bool
) -> bool:
	if aimed_zone >= 0:
		_crosshair_color = Color(0.25, 1.0, 0.45, 0.98)

	# CTRL mantenido = Guardia X al pecho
	if ctrl_held:
		_active_pose_label = "MELEE DEF GUARDIA X"
		v_left_grip = 1.0
		v_right_grip = 1.0
		v_left_trigger = 1.0
		v_right_trigger = 1.0
		_target_l_torso = Vector3(-0.08, 0.02, 0.24)
		_target_r_torso = Vector3(0.08, 0.02, 0.24)
		return true

	# Mira estricta en zona + LMB (brazo izq) / RMB (brazo der)
	if aimed_zone >= 0 and (lmb or rmb):
		var off: Vector3 = _zone_torso_offset(aimed_zone)
		_pose_lerp_speed = 40.0
		_snap_use_left = lmb
		_snap_use_right = rmb
		if lmb:
			v_left_trigger = 1.0
			v_left_grip = 1.0
			_target_l_torso = off + Vector3(-0.03, 0.0, 0.0)
		else:
			_target_l_torso = Vector3(-0.22, -0.18, 0.22)
		if rmb:
			v_right_trigger = 1.0
			v_right_grip = 1.0
			_target_r_torso = off + Vector3(0.03, 0.0, 0.0)
		else:
			_target_r_torso = Vector3(0.22, -0.18, 0.22)

		var zones_v: Variant = dome.get("target_zones")
		if zones_v is Array:
			var zones: Array = zones_v as Array
			if aimed_zone < zones.size():
				var znode: Node3D = (zones[aimed_zone] as Dictionary).get("node") as Node3D
				if znode and is_instance_valid(znode):
					_snap_zone_world = znode.global_position
					_snap_hands_to_zone = true
		_active_pose_label = "MELEE DEF z%d (%s%s)" % [aimed_zone, "L" if lmb else "", "R" if rmb else ""]
		return true

	if lmb or rmb:
		# Fuera de zona: no hace auto-snap
		_active_pose_label = "MELEE DEF MISS (Apunta a la caja)"
		if lmb:
			v_left_grip = 1.0
			v_left_trigger = 1.0
			_target_l_torso = Vector3(-0.18, 0.0, 0.45)
		if rmb:
			v_right_grip = 1.0
			v_right_trigger = 1.0
			_target_r_torso = Vector3(0.18, 0.0, 0.45)
		return true

	_active_pose_label = "MELEE DEF (Mira+LMB/RMB | Ctrl: Guardia X | Shift+WASD: Vanish)"
	return true


func _update_followup_inputs(real_dt: float, fu: Node, ply: Node) -> bool:
	var st: int = int(fu.get("state"))
	if st == 0 or st == 1 or st == 2:
		return false

	var is_atk: bool = (fu.get("attacker") == ply)
	var lmb: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var rmb: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	var ctrl_held: bool = Input.is_key_pressed(KEY_CTRL)
	var shift_held: bool = Input.is_key_pressed(KEY_SHIFT)
	var wasd: Vector2 = _read_wasd_vector()

	if is_atk:
		# 2. Mantener 1..5 y soltar: Súper Poder rápido (2.4x)
		if _process_super_number_inputs(real_dt):
			return true

		# st == 3: DECISION_WINDOW
		if st == 3:
			# 1. CTRL + BTN: Martillo (ambos puños arriba)
			if ctrl_held and (lmb or rmb):
				v_left_grip = 1.0
				v_right_grip = 1.0
				v_left_trigger = 1.0
				v_right_trigger = 1.0
				_pose_lerp_speed = 50.0
				_target_l_torso = Vector3(-0.08, 0.34, 0.18)
				_target_r_torso = Vector3(0.08, 0.34, 0.18)
				_active_pose_label = "FOLLOWUP: MARTILLO"
				return true

			# 3. SHIFT + BTN: Disparo (Lluvia de Ki Renzoku)
			if shift_held and (lmb or rmb):
				v_left_trigger = 1.0
				v_right_trigger = 1.0
				_l_palm_forward = true
				_r_palm_forward = true
				_pose_lerp_speed = 50.0
				_target_l_torso = Vector3(-0.18, 0.02, 0.50)
				_target_r_torso = Vector3(0.18, 0.02, 0.50)
				_active_pose_label = "FOLLOWUP: LLUVIA KI"
				return true

			# 4. BTN solo (sin Ctrl ni Shift): Continuar Melee (Meteor Chase)
			if (lmb or rmb) and not ctrl_held and not shift_held:
				if _manual_melee_timer <= 0.0:
					_manual_melee_timer = 0.24
					_manual_melee_left = lmb
				_apply_melee_punch_pose(real_dt)
				_active_pose_label = "FOLLOWUP: OTRO MELEE"
				return true

			if _manual_melee_timer > 0.0:
				_apply_melee_punch_pose(real_dt)
				return true

			_active_pose_label = "FOLLOWUP (Ctrl+Click: Martillo | 1: Super | Shift+Click: Lluvia | Click: Melee)"
			return true

		# st == 5: MINI_VANISH_HAMMER
		if st == 5:
			if (lmb or rmb) and _hammer_slam_timer <= 0.0:
				_hammer_slam_timer = 0.26
			v_left_grip = 1.0
			v_right_grip = 1.0
			v_left_trigger = 1.0
			v_right_trigger = 1.0
			_pose_lerp_speed = 60.0
			if _hammer_slam_timer > 0.0:
				_active_pose_label = "FOLLOWUP: HAMMER SLAM!"
				_target_l_torso = Vector3(-0.10, -0.34, 0.42)
				_target_r_torso = Vector3(0.10, -0.34, 0.42)
			else:
				_active_pose_label = "FOLLOWUP: HAMMER (Click para golpear)"
				_target_l_torso = Vector3(-0.08, 0.32, 0.16)
				_target_r_torso = Vector3(0.08, 0.32, 0.16)
			return true

		# st == 7: MINI_KI_BARRAGE_ATK
		if st == 7:
			if ctrl_held:
				v_left_grip = 1.0
				v_right_grip = 1.0
				_active_pose_label = "FOLLOWUP: LLUVIA RELAUNCH (Ctrl)"
				_target_l_torso = Vector3(-0.18, 0.02, 0.50)
				_target_r_torso = Vector3(0.18, 0.02, 0.50)
				return true
			if lmb:
				v_left_trigger = 1.0
				_l_palm_forward = true
				_target_l_torso = Vector3(-0.18, 0.02, 0.52)
			else:
				_target_l_torso = Vector3(-0.22, -0.14, 0.28)
			if rmb:
				v_right_trigger = 1.0
				_r_palm_forward = true
				_target_r_torso = Vector3(0.18, 0.02, 0.52)
			else:
				_target_r_torso = Vector3(0.22, -0.14, 0.28)
			_active_pose_label = "FOLLOWUP: LLUVIA KI (Click I/D | Ctrl: Lanzar)"
			return true
		return false

	# Defensor en Follow-Up (MINI_HAMMER_DEF = 9, MINI_KI_BARRAGE_DEF = 8)
	if shift_held and wasd.length_squared() > 0.01:
		var dir_d: Vector2 = wasd.normalized()
		v_right_stick = dir_d
		v_left_stick = dir_d
		v_right_primary_click = true
		_active_pose_label = "FOLLOWUP DEF: Z-VANISH"
		return true
	if _apply_deflect_poses(real_dt):
		return true
	if ctrl_held:
		_active_pose_label = "FOLLOWUP DEF: GUARDIA X"
		v_left_grip = 1.0
		v_right_grip = 1.0
		v_left_trigger = 1.0
		v_right_trigger = 1.0
		_target_l_torso = Vector3(-0.08, 0.02, 0.24)
		_target_r_torso = Vector3(0.08, 0.02, 0.24)
		return true
	return false


func _apply_deflect_poses(real_dt: float) -> bool:
	var q_held: bool = Input.is_key_pressed(KEY_Q)
	var e_held: bool = Input.is_key_pressed(KEY_E)
	# Q + E juntos = Aguante de rayo / Forcejeo Genkidama / Escape Guard Break
	if q_held and e_held:
		_active_pose_label = "BEAM_HOLD / GUARD_ESCAPE (Q+E)"
		v_left_grip = 1.0
		v_right_grip = 1.0
		_l_palm_forward = true
		_r_palm_forward = true
		_pose_lerp_speed = 42.0
		var lore_c: Node = _get_active_lore_ctrl()
		if lore_c and bool(lore_c.get("is_event_active")) and int(lore_c.get("active_event_type")) == 4:
			_target_l_torso = Vector3(-0.46, 0.02, 0.34)
			_target_r_torso = Vector3(0.46, 0.02, 0.34)
		else:
			_target_l_torso = Vector3(-0.14, 0.0, 0.54)
			_target_r_torso = Vector3(0.14, 0.0, 0.54)
		return true

	var deflecting: bool = false
	if _deflect_l_timer > 0.0:
		_deflect_l_timer = maxf(_deflect_l_timer - real_dt, 0.0)
		deflecting = true
		_pose_lerp_speed = 70.0
		_l_palm_forward = true
		_active_pose_label = "DESVIO_IZQ (Q)"
		if _deflect_l_timer > 0.11:
			_target_l_torso = Vector3(-0.38, -0.04, 0.34)
		else:
			_target_l_torso = Vector3(0.10, 0.10, 0.60)
	if _deflect_r_timer > 0.0:
		_deflect_r_timer = maxf(_deflect_r_timer - real_dt, 0.0)
		deflecting = true
		_pose_lerp_speed = 70.0
		_r_palm_forward = true
		_active_pose_label = "DESVIO_DER (E)"
		if _deflect_r_timer > 0.11:
			_target_r_torso = Vector3(0.38, -0.04, 0.34)
		else:
			_target_r_torso = Vector3(-0.10, 0.10, 0.60)
	return deflecting


func _apply_melee_punch_pose(real_dt: float) -> void:
	_manual_melee_timer = maxf(_manual_melee_timer - real_dt, 0.0)
	_pose_lerp_speed = 48.0
	_active_pose_label = "MELEE_PUNCH"
	if _manual_melee_left:
		v_left_grip = 1.0
		v_left_trigger = 1.0
		if _manual_melee_timer > 0.14:
			_target_l_torso = Vector3(-0.22, -0.05, 0.14)
		else:
			_target_l_torso = Vector3(-0.14, 0.0, 0.58)
		_target_r_torso = Vector3(0.24, -0.18, 0.22)
	else:
		v_right_grip = 1.0
		v_right_trigger = 1.0
		if _manual_melee_timer > 0.14:
			_target_r_torso = Vector3(0.22, -0.05, 0.14)
		else:
			_target_r_torso = Vector3(0.14, 0.0, 0.58)
		_target_l_torso = Vector3(-0.24, -0.18, 0.22)


func _update_manual_inputs(real_dt: float) -> void:
	clear_virtual_buttons()
	_l_palm_forward = false
	_r_palm_forward = false
	_pose_lerp_speed = 18.0
	_crosshair_color = Color(0.95, 0.98, 1.0, 0.88)

	_mouse_shake_energy = maxf(_mouse_shake_energy - real_dt * 4.5, 0.0)
	if _menu_pulse_timer > 0.0:
		_menu_pulse_timer = maxf(_menu_pulse_timer - real_dt, 0.0)
		v_left_menu = true
	if _hammer_slam_timer > 0.0:
		_hammer_slam_timer = maxf(_hammer_slam_timer - real_dt, 0.0)

	var ply: Node = _get_player_instance()

	# Estabilización (Air-Brake): mover el mouse agita ambas manos virtuales
	if ply and bool(ply.get("is_air_brake_active")) and _mouse_shake_energy > 0.12:
		_air_shake_phase += real_dt * (24.0 + _mouse_shake_energy * 14.0)
		_pose_lerp_speed = 65.0
		_active_pose_label = "AIR_BRAKE (Mueve el mouse)"
		var amp: float = clampf(_mouse_shake_energy, 0.30, 1.0) * 0.16
		var ox: float = sin(_air_shake_phase) * amp
		var oy: float = cos(_air_shake_phase * 1.35) * amp
		_target_l_torso = Vector3(-0.22 + ox, -0.10 + oy, 0.30)
		_target_r_torso = Vector3(0.22 - ox, -0.10 - oy, 0.30)
		v_left_grip = 1.0
		v_right_grip = 1.0
		return

	# 1. Cúpula Melee (Ataque / Defensa)
	var dome: Node = _get_player_dome()
	if dome and _update_melee_dome_inputs(real_dt, dome):
		return

	# 2. Secuencia Melee (Follow-Up Bullet-Time)
	var fu: Node = _get_player_followup()
	if fu and _update_followup_inputs(real_dt, fu, ply):
		return

	# 3. Choque de Poderes (Beam Clash)
	if ply and bool(ply.get("is_in_beam_clash")):
		var lmb_c: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		var rmb_c: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		var qe_c: bool = Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_E)
		if lmb_c or rmb_c or qe_c or _read_held_super_number() > 0:
			v_left_grip = 1.0
			v_right_grip = 1.0
			if Input.is_key_pressed(KEY_SPACE) or (lmb_c and rmb_c):
				v_left_trigger = 1.0
				v_right_trigger = 1.0
			_pose_lerp_speed = 45.0
			_target_l_torso = Vector3(-0.12, 0.0, 0.56)
			_target_r_torso = Vector3(0.12, 0.0, 0.56)
			_active_pose_label = "BEAM_CLASH (LMB+RMB / Space)"
			return

	# 4. Movimiento WASD + Vanish (Shift + WASD) + Vuelo (Space / C)
	var wasd: Vector2 = _read_wasd_vector()
	var shift_held: bool = Input.is_key_pressed(KEY_SHIFT)
	var in_def_seq: bool = _is_player_in_defensive_sequence(ply)

	if shift_held and wasd.length_squared() > 0.01:
		var dir_v: Vector2 = wasd.normalized()
		v_right_stick = dir_v
		v_left_stick = dir_v
		if in_def_seq:
			v_right_primary_click = true
			_active_pose_label = "Z_VANISH (Shift+WASD)"
			return
		# Fase Libre: Shunkan Idō (grip sin trigger + flick stick)
		v_left_grip = 1.0
		v_right_grip = 1.0
		_active_pose_label = "SHUNKAN_IDO (Shift+WASD)"
		_target_l_torso = Vector3(-0.20, -0.12, 0.20)
		_target_r_torso = Vector3(0.20, -0.12, 0.20)
		return
	elif not in_def_seq:
		v_right_stick = wasd
		v_left_stick = wasd
		if Input.is_key_pressed(KEY_SPACE):
			v_right_primary_click = true
		if Input.is_key_pressed(KEY_C):
			v_left_primary_click = true

	# 5. Transformaciones: Z subir / X bajar
	if Input.is_key_pressed(KEY_Z):
		v_right_ax = true
	if Input.is_key_pressed(KEY_X):
		v_right_by = true

	# 6. Puñetazo / Melee Rush (F / V)
	if _manual_melee_timer > 0.0:
		_apply_melee_punch_pose(real_dt)
		return

	# 7. Desvío (Q / E) y Aguante de Rayo (Q + E)
	if _apply_deflect_poses(real_dt):
		return

	# 8. Bloqueo X (Ctrl mantenido)
	if Input.is_key_pressed(KEY_CTRL):
		_active_pose_label = "BLOQUEO_X (Ctrl)"
		v_left_grip = 1.0
		v_right_grip = 1.0
		v_left_trigger = 1.0
		v_right_trigger = 1.0
		_target_l_torso = Vector3(-0.08, 0.02, 0.24)
		_target_r_torso = Vector3(0.08, 0.02, 0.24)
		return

	# 9. Determinación / Furia (H)
	if Input.is_key_pressed(KEY_H):
		_active_pose_label = "DETERMINACION (H)"
		v_left_grip = 1.0
		v_right_grip = 1.0
		_target_l_torso = Vector3(-0.08, 0.02, 0.22)
		_target_r_torso = Vector3(0.08, 0.02, 0.22)
		return

	# 10. Carga de Ki (R)
	if Input.is_key_pressed(KEY_R):
		v_left_trigger = 1.0
		v_right_trigger = 1.0
		var in_prep: bool = bool(hybrid_controller.get("ki_prep_phase")) or bool(hybrid_controller.get("is_charging_ki")) if hybrid_controller else false
		if in_prep:
			_active_pose_label = "KI_RECHARGE_P2 (Cintura)"
			_target_l_torso = Vector3(-0.24, -0.30, 0.14)
			_target_r_torso = Vector3(0.24, -0.30, 0.14)
		else:
			_active_pose_label = "KI_RECHARGE_P1 (Pecho)"
			_target_l_torso = Vector3(-0.18, 0.08, 0.26)
			_target_r_torso = Vector3(0.18, 0.08, 0.26)
		return

	# 11. Súper Poderes (1..5: mantener carga, soltar lanza)
	if _process_super_number_inputs(real_dt):
		return

	# 12. Ki Blasts al punto de mira (LMB izq / RMB der)
	var l_click: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var r_click: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if l_click or r_click:
		_active_pose_label = "KI_BLAST"
		if l_click:
			v_left_trigger = 1.0
			_l_palm_forward = true
			_target_l_torso = Vector3(-0.18, 0.02, 0.52)
		else:
			_target_l_torso = Vector3(-0.22, -0.18, 0.22)
		if r_click:
			v_right_trigger = 1.0
			_r_palm_forward = true
			_target_r_torso = Vector3(0.18, 0.02, 0.52)
		else:
			_target_r_torso = Vector3(0.22, -0.18, 0.22)
		return

	_active_pose_label = "IDLE"
	_target_l_torso = Vector3(-0.22, -0.18, 0.22)
	_target_r_torso = Vector3(0.22, -0.18, 0.22)


# --- API para CombatSequenceRunner (Modo SCRIPTED) ---

func clear_virtual_buttons() -> void:
	v_left_trigger = 0.0
	v_right_trigger = 0.0
	v_left_grip = 0.0
	v_right_grip = 0.0
	v_left_ax = false
	v_right_ax = false
	v_left_by = false
	v_right_by = false
	v_left_primary_click = false
	v_right_primary_click = false
	v_left_menu = false
	v_left_stick = Vector2.ZERO
	v_right_stick = Vector2.ZERO


func set_scripted_hands(
	l_torso: Vector3,
	r_torso: Vector3,
	l_palm_fwd: bool = false,
	r_palm_fwd: bool = false,
	instant: bool = false
) -> void:
	_target_l_torso = l_torso
	_target_r_torso = r_torso
	_l_palm_forward = l_palm_fwd
	_r_palm_forward = r_palm_fwd
	if instant:
		_current_l_torso = l_torso
		_current_r_torso = r_torso
		if camera and is_instance_valid(camera):
			_apply_hand_transforms(0.016)


func _apply_hand_transforms(delta: float) -> void:
	var alpha: float = clampf(delta * _pose_lerp_speed, 0.0, 1.0)
	_current_l_torso = _current_l_torso.lerp(_target_l_torso, alpha)
	_current_r_torso = _current_r_torso.lerp(_target_r_torso, alpha)

	var body_scale: float = clampf(xr_origin.scale.y, 0.70, 1.40) if xr_origin else 1.0
	var cam_pos: Vector3 = camera.global_position
	var chest_pos: Vector3 = cam_pos - Vector3(0.0, 0.28 * body_scale, 0.0)

	var raw_fwd: Vector3 = -camera.global_transform.basis.z
	raw_fwd.y = 0.0
	var fwd: Vector3 = raw_fwd.normalized() if raw_fwd.length_squared() > 0.001 else Vector3.FORWARD
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()

	var l_world: Vector3 = chest_pos + (right * _current_l_torso.x + Vector3.UP * _current_l_torso.y + fwd * _current_l_torso.z) * body_scale
	var r_world: Vector3 = chest_pos + (right * _current_r_torso.x + Vector3.UP * _current_r_torso.y + fwd * _current_r_torso.z) * body_scale

	left_controller.global_position = l_world
	right_controller.global_position = r_world

	var cam_fwd_3d: Vector3 = (-camera.global_transform.basis.z).normalized()
	if _l_palm_forward:
		var z_axis: Vector3 = cam_fwd_3d.cross(Vector3.UP).normalized()
		var y_axis: Vector3 = z_axis.cross(cam_fwd_3d).normalized()
		left_controller.global_transform = Transform3D(Basis(cam_fwd_3d, y_axis, z_axis).orthonormalized(), l_world)
	else:
		left_controller.global_transform = Transform3D(Basis(right, Vector3.UP, -fwd).orthonormalized(), l_world)

	if _r_palm_forward:
		var neg_fwd: Vector3 = -cam_fwd_3d
		var z_axis_r: Vector3 = neg_fwd.cross(Vector3.UP).normalized()
		var y_axis_r: Vector3 = z_axis_r.cross(neg_fwd).normalized()
		right_controller.global_transform = Transform3D(Basis(neg_fwd, y_axis_r, z_axis_r).orthonormalized(), r_world)
	else:
		right_controller.global_transform = Transform3D(Basis(right, Vector3.UP, -fwd).orthonormalized(), r_world)


# --- Lectura unificada para HybridCombatController ---

func get_button_pressed(is_left: bool, action: StringName) -> bool:
	match action:
		&"trigger_click":
			return (v_left_trigger > 0.5) if is_left else (v_right_trigger > 0.5)
		&"grip_click":
			return (v_left_grip > 0.5) if is_left else (v_right_grip > 0.5)
		&"ax_button":
			return v_left_ax if is_left else v_right_ax
		&"by_button":
			return v_left_by if is_left else v_right_by
		&"primary_click", &"secondary_click":
			return v_left_primary_click if is_left else v_right_primary_click
		&"menu_button":
			return v_left_menu if is_left else false
	return false


func get_float(is_left: bool, action: StringName) -> float:
	match action:
		&"trigger":
			return v_left_trigger if is_left else v_right_trigger
		&"grip":
			return v_left_grip if is_left else v_right_grip
	return 0.0


func get_vector2(is_left: bool, action: StringName) -> Vector2:
	if action == &"primary":
		return v_left_stick if is_left else v_right_stick
	return Vector2.ZERO


# --- Mini-HUD 2D de Debug + Retícula Central ---

func _create_debug_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "DesktopSimDebugHUD"
	_hud_layer.layer = 100
	add_child(_hud_layer)

	_hud_panel = PanelContainer.new()
	_hud_panel.position = Vector2(14.0, 14.0)
	_hud_layer.add_child(_hud_panel)

	_hud_label = Label.new()
	_hud_label.add_theme_font_size_override("font_size", 13)
	_hud_panel.add_child(_hud_label)

	_create_crosshair()
	_create_super_banner()
	_update_debug_hud_text()


func _create_super_banner() -> void:
	_super_banner_panel = PanelContainer.new()
	_super_banner_panel.name = "PCSuperChargeBanner"
	_super_banner_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_super_banner_panel.offset_left = -210.0
	_super_banner_panel.offset_right = 210.0
	_super_banner_panel.offset_top = 16.0
	_super_banner_panel.offset_bottom = 78.0
	_super_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_super_banner_panel.visible = false
	_hud_layer.add_child(_super_banner_panel)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_super_banner_panel.add_child(vbox)

	_super_banner_label = Label.new()
	_super_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_super_banner_label.add_theme_font_size_override("font_size", 16)
	_super_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_super_banner_label)

	var bar_bg := ColorRect.new()
	bar_bg.custom_minimum_size = Vector2(SUPER_BANNER_BAR_WIDTH, 10.0)
	bar_bg.color = Color(0.10, 0.12, 0.16, 0.85)
	bar_bg.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar_bg)

	_super_banner_bar_fill = ColorRect.new()
	_super_banner_bar_fill.position = Vector2.ZERO
	_super_banner_bar_fill.size = Vector2(0.0, 10.0)
	_super_banner_bar_fill.color = Color(0.25, 0.85, 1.0, 1.0)
	_super_banner_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(_super_banner_bar_fill)


func _update_super_banner_visual() -> void:
	if _super_banner_panel == null or not is_instance_valid(_super_banner_panel):
		return
	if hybrid_controller == null or not is_instance_valid(hybrid_controller) or not hybrid_controller.has_method("get_super_charge_hud_state"):
		_super_banner_panel.visible = false
		return

	var st: Dictionary = hybrid_controller.call("get_super_charge_hud_state") as Dictionary
	var is_act: bool = bool(st.get("active", false))
	var blk_msg: String = String(st.get("block_reason", ""))
	if is_act:
		_super_banner_panel.visible = true
		var p_name: String = String(st.get("power_name", "SUPER")).to_upper()
		var ratio: float = float(st.get("ratio", 0.0))
		var ready: bool = bool(st.get("ready", false))
		var col: Color = st.get("color", Color(0.25, 0.85, 1.0)) as Color
		var key_tag: String = ("[%d] " % _held_super_key) if _held_super_key > 0 else ""
		if ready:
			_super_banner_label.text = "¡%s%s LISTO! SUELTA %sPARA LANZAR" % [key_tag, p_name, key_tag]
			_super_banner_label.modulate = Color(1.0, 0.92, 0.28, 1.0)
			_super_banner_bar_fill.color = Color(0.30, 1.0, 0.45, 1.0)
		else:
			_super_banner_label.text = "CARGANDO %s%s — %d%%" % [key_tag, p_name, int(roundf(ratio * 100.0))]
			_super_banner_label.modulate = Color(0.92, 0.97, 1.0, 1.0)
			_super_banner_bar_fill.color = col
		_super_banner_bar_fill.size = Vector2(SUPER_BANNER_BAR_WIDTH * clampf(ratio, 0.0, 1.0), 10.0)
	elif blk_msg != "":
		_super_banner_panel.visible = true
		_super_banner_label.text = blk_msg
		_super_banner_label.modulate = Color(1.0, 0.45, 0.30, 1.0)
		_super_banner_bar_fill.size = Vector2(0.0, 10.0)
	else:
		_super_banner_panel.visible = false


func _create_crosshair() -> void:
	_crosshair_root = Control.new()
	_crosshair_root.name = "PCFreeAimCrosshair"
	_crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_crosshair_root)

	_crosshair_parts.clear()
	var specs: Array = [
		[Vector2(-1.5, -1.5), Vector2(3.0, 3.0)],   # punto central
		[Vector2(-11.0, -1.0), Vector2(6.0, 2.0)],  # izquierda
		[Vector2(5.0, -1.0), Vector2(6.0, 2.0)],    # derecha
		[Vector2(-1.0, -11.0), Vector2(2.0, 6.0)],  # arriba
		[Vector2(-1.0, 5.0), Vector2(2.0, 6.0)],    # abajo
	]
	for sp in specs:
		var r := ColorRect.new()
		r.position = sp[0]
		r.size = sp[1]
		r.color = _crosshair_color
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair_root.add_child(r)
		_crosshair_parts.append(r)


func _update_crosshair_visual() -> void:
	if _crosshair_root == null or not is_instance_valid(_crosshair_root):
		return
	_crosshair_root.visible = _mouse_captured and not _is_game_menu_open()
	for part: ColorRect in _crosshair_parts:
		if part and is_instance_valid(part):
			part.color = _crosshair_color


func _update_debug_hud_text() -> void:
	if not _hud_label:
		return
	var ply: Node = _get_player_instance()
	var ki_txt: String = "%.0f" % float(ply.get("current_ki")) if (ply and ply.get("current_ki") != null) else "N/A"
	var np_txt: String = "%.0f" % float(ply.get("current_np")) if (ply and ply.get("current_np") != null) else "N/A"
	var blk_txt: String = "SI" if (ply and bool(ply.get("is_blocking"))) else "NO"
	var context_help: String = ""
	if _in_melee_dome:
		if _melee_dome_is_attack:
			context_help = "MELEE ATK: Apunta al circulo | LMB=Brazo Izq RMB=Brazo Der (mantener=Cargado/V3) | Ctrl+Click=Martillo\n"
		else:
			context_help = "MELEE DEF: Apunta+LMB/RMB=Parry | Ctrl=Guardia X | Shift+WASD=Z-Vanish\n"
	elif _get_player_followup() != null and int(_get_player_followup().get("state")) >= 3:
		context_help = "SECUENCIA MELEE: Ctrl+Click=Martillo | Mantener 1-5=Super | Shift+Click=Lluvia Ki | Click=Melee | F=Zenkai\n"

	var slots: Array[Dictionary] = _get_character_super_slots()
	var super_parts: PackedStringArray = PackedStringArray()
	for s: Dictionary in slots:
		super_parts.append("[%d] %s" % [int(s.get("key", 0)), String(s.get("name", ""))])
	var char_lbl: String = String(ply.character_data.character_name) if (ply and ply.get("character_data") != null) else "PC"
	var supers_line: String = "Supers (%s): %s (mantener=cargar, soltar=lanzar, Ctrl=cancelar)\n" % [char_lbl, " | ".join(super_parts)] if not super_parts.is_empty() else ""

	_hud_label.text = (
		"[DBVR PC FREE-AIM | F1: Ocultar | Tab: Mouse (%s)]\n" % ("CAPTURADO" if _mouse_captured else "LIBRE")
		+ "Pose: %s | Ki: %s | NP: %s | Guardia: %s\n" % [_active_pose_label, ki_txt, np_txt, blk_txt]
		+ supers_line
		+ context_help
		+ "WASD: Mover | Space/C: Subir/Bajar | Shift+WASD: Vanish | Ctrl: Bloqueo X | Q/E: Desvio (Q+E: Hold)\n"
		+ "LMB/RMB: Ki Blast (mira) | R: Carga Ki | Z/X: Transf. +/- | T: Scan | F: Melee Rush/Zenkai | H: Furia | Esc/P: Menu"
	)
