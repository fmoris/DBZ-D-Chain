class_name TitleScreenController
extends Node3D

## Orquestador 3D OpenXR de inicio para DBZ: D-Chain:
## 1. Splash de Marca: MasterPieces Forge
## 2. Aviso Fan-Made & Tributo a Dragon Ball / Akira Toriyama
## 3. Menú Principal 3D disparable con Ki Blasts (Offline / Online / Arena / Entrenamiento)
## 4. Character Select 3D disparable con Ki Blasts (Goku / Vegeta / Raditz) + Submenú Online

enum ScreenStage {
	BRAND_SPLASH = 0,
	FANMADE_NOTICE = 1,
	MAIN_MENU = 2,
	CHAR_SELECT_PLAYER = 3,
	CHAR_SELECT_ENEMY = 4,
	ONLINE_SUBMENU = 5,
	LAUNCHING = 6,
	CHANGELOG_VIEW = 7,
	ONLINE_WAITING_ROOM = 8,
	ONLINE_JOIN_CODE = 9,
	ONLINE_ROOM_BROWSER = 10,
	ONLINE_QUICK_MATCH = 11,
	ONLINE_PRIVATE_SUBMENU = 12
}

const KiMenuTarget3DClass = preload("res://scripts/ui/KiMenuTarget3D.gd")
const CHANGELOG_PATH: String = "res://assets/changelog.json"
const ROOM_CODE_CHARS: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

const STAGE_CELL: String = "res://cell_games_arena.tscn"
const STAGE_KAMI: String = "res://kami_lookout_arena.tscn"

const ROSTER: Array[Dictionary] = [
	{
		"key": "GOKU",
		"name": "GOKU",
		"sub": "9.000 BP • SSJ / SSJ2 / SSJ3 / UI",
		"path": "res://resources/goku_zenkai.tres",
		"portrait": "res://assets/ui_zenkai/hex_goku_base.png",
		"color": Color(1.0, 0.58, 0.12, 1.0)
	},
	{
		"key": "VEGETA",
		"name": "VEGETA",
		"sub": "10.000 BP • SSJ / SSJ2 / ULTRA EGO",
		"path": "res://resources/vegeta_zenkai.tres",
		"portrait": "res://assets/ui_zenkai/hex_vegeta_base.png",
		"color": Color(0.20, 0.62, 1.0, 1.0)
	},
	{
		"key": "RADITZ",
		"name": "RADITZ",
		"sub": "1.500 BP • GUERRERO SAIYAN",
		"path": "res://resources/raditz_zenkai.tres",
		"portrait": "res://assets/ui_zenkai/hex_raditz_base.png",
		"color": Color(0.75, 0.25, 0.95, 1.0)
	}
]

const BRAND_HOLD_SEC: float = 2.8
const FANMADE_HOLD_SEC: float = 3.8

var current_stage: int = ScreenStage.BRAND_SPLASH
var _stage_timer: float = 0.0
var _selected_stage_path: String = STAGE_CELL
var _pending_mode: String = "OFFLINE" # "OFFLINE" | "PRACTICE" | "ONLINE"
var _selected_player_idx: int = 0
var _selected_enemy_idx: int = 1
var _skip_locked: bool = false

var _splash_quad: MeshInstance3D = null
var _splash_mat: StandardMaterial3D = null
var _splash_vp: SubViewport = null
var _splash_title: Label = null
var _splash_body: Label = null
var _splash_footer: Label = null
var _splash_panel_style: StyleBoxFlat = null

var _header_quad: MeshInstance3D = null
var _header_vp: SubViewport = null
var _header_title: Label = null
var _header_sub: Label = null

var _targets_root: Node3D = null
var _active_targets: Array[Node3D] = []
var _player_char: CharacterInstance = null
var _hybrid_ctrl: Node = null
var _xr_camera: Camera3D = null
var _hovered_target: Node3D = null
var _hovered_hit_point: Vector3 = Vector3.ZERO
var _aim_ray_params: PhysicsRayQueryParameters3D = null

var _changelog_versions: Array[Dictionary] = []
var _changelog_idx: int = 0
var _changelog_quad: MeshInstance3D = null
var _changelog_vp: SubViewport = null
var _changelog_ver_label: Label = null
var _changelog_title_label: Label = null
var _changelog_body_label: Label = null
var _entered_room_code: String = ""
var _net_signals_bound: bool = false
var _public_rooms_cache: Array = []
var _waiting_room_is_public: bool = true
var _quick_match_elapsed: float = 0.0
var _quick_match_last_sec: int = -1


func _ready() -> void:
	Engine.time_scale = 1.0

	if _should_bypass_intro():
		call_deferred("_jump_directly_to_arena")
		return

	_load_changelog_data()
	_build_splash_panel()
	_build_header_panel()
	_build_changelog_panel()

	_targets_root = Node3D.new()
	_targets_root.name = "KiMenuTargets"
	add_child(_targets_root)

	call_deferred("_cache_xr_refs")
	call_deferred("_bind_network_signals")
	if CombatPracticeConfig.skip_title_splash_once:
		CombatPracticeConfig.skip_title_splash_once = false
		_enter_stage(ScreenStage.MAIN_MENU)
	else:
		_enter_stage(ScreenStage.BRAND_SPLASH)


func _should_bypass_intro() -> bool:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--skip-intro" or arg == "--auto-test" or arg.begins_with("--auto-test=") or arg.begins_with("--test-suite=") or arg.begins_with("--net-") or arg.begins_with("--zenkai-"):
			return true
	return false


func _jump_directly_to_arena() -> void:
	if is_inside_tree() and get_tree():
		get_tree().change_scene_to_file(STAGE_CELL)


func _cache_xr_refs() -> void:
	_player_char = find_child("PlayerCharacterInstance", true, false) as CharacterInstance
	_hybrid_ctrl = find_child("HybridCombatController", true, false)
	_xr_camera = find_child("XRCamera3D", true, false) as Camera3D
	var xr_orig: Node3D = find_child("Player_XROrigin3D", true, false) as Node3D
	if xr_orig:
		xr_orig.set_meta("lock_locomotion", true)
	_set_combat_firing_enabled(current_stage >= ScreenStage.MAIN_MENU)


func _process(delta: float) -> void:
	if current_stage == ScreenStage.LAUNCHING:
		return

	# Mantener Ki al máximo en el menú para disparar Ki Blasts libremente
	if _player_char and is_instance_valid(_player_char):
		_player_char.current_ki = _player_char.get_max_ki()
	elif current_stage >= ScreenStage.MAIN_MENU:
		_cache_xr_refs()

	if current_stage == ScreenStage.BRAND_SPLASH or current_stage == ScreenStage.FANMADE_NOTICE:
		_stage_timer += delta
		var hold_dur: float = BRAND_HOLD_SEC if current_stage == ScreenStage.BRAND_SPLASH else FANMADE_HOLD_SEC
		var fade_in: float = clampf(_stage_timer / 0.55, 0.0, 1.0)
		var fade_out: float = clampf((hold_dur - _stage_timer) / 0.55, 0.0, 1.0)
		var alpha: float = minf(fade_in, fade_out)
		if _splash_mat:
			_splash_mat.albedo_color = Color(1.0, 1.0, 1.0, alpha)

		if _stage_timer >= hold_dur:
			_advance_splash()
	elif current_stage == ScreenStage.ONLINE_QUICK_MATCH:
		_quick_match_elapsed += delta
		var secs: int = int(_quick_match_elapsed)
		if secs != _quick_match_last_sec:
			_quick_match_last_sec = secs
			_set_header("⚡ BUSCANDO RIVAL...", "Emparejamiento global activo • %02d:%02d" % [secs / 60, secs % 60])


func _physics_process(_delta: float) -> void:
	if current_stage < ScreenStage.MAIN_MENU or current_stage == ScreenStage.LAUNCHING:
		_set_hovered_target(null, Vector3.ZERO)
		return
	_update_camera_target_hover()
	_converge_player_projectiles_to_hovered()


func _update_camera_target_hover() -> void:
	if not _xr_camera or not is_instance_valid(_xr_camera):
		_xr_camera = find_child("XRCamera3D", true, false) as Camera3D
	if not _xr_camera or not get_world_3d():
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if not space:
		return
	if _aim_ray_params == null:
		_aim_ray_params = PhysicsRayQueryParameters3D.new()
	var origin: Vector3 = _xr_camera.global_position
	var fwd: Vector3 = -_xr_camera.global_transform.basis.z
	_aim_ray_params.from = origin
	_aim_ray_params.to = origin + fwd * 12.0
	var hit: Dictionary = space.intersect_ray(_aim_ray_params)
	if hit and hit.get("collider") and hit["collider"].has_method("on_ki_blast_hit"):
		_set_hovered_target(hit["collider"] as Node3D, Vector3(hit["position"]))
	else:
		_set_hovered_target(null, Vector3.ZERO)


func _set_hovered_target(target: Node3D, hit_pos: Vector3) -> void:
	if _hovered_target != target:
		if _hovered_target and is_instance_valid(_hovered_target) and _hovered_target.has_method("set_hovered"):
			_hovered_target.call("set_hovered", false)
		_hovered_target = target
		if _hovered_target and is_instance_valid(_hovered_target) and _hovered_target.has_method("set_hovered"):
			_hovered_target.call("set_hovered", true)
	_hovered_hit_point = hit_pos


func _converge_player_projectiles_to_hovered() -> void:
	if not _hovered_target or not is_instance_valid(_hovered_target):
		return
	var goal: Vector3 = _hovered_hit_point if _hovered_hit_point.length_squared() > 0.01 else _hovered_target.global_position
	for child: Node in get_children():
		if not child.name.begins_with("ProceduralKiProjectile_"):
			continue
		if child.get_meta("title_aim_locked", false):
			continue
		var vel_var: Variant = child.get("speed_velocity")
		if vel_var is Vector3:
			var vel: Vector3 = vel_var
			var spd: float = vel.length()
			if spd > 1.0:
				var to_goal: Vector3 = (goal - (child as Node3D).global_position)
				if to_goal.length_squared() > 0.04:
					child.set("speed_velocity", to_goal.normalized() * spd)
					child.set_meta("title_aim_locked", true)


func _unhandled_input(event: InputEvent) -> void:
	if current_stage == ScreenStage.ONLINE_JOIN_CODE:
		if event is InputEventKey and event.pressed and not event.echo:
			var kc: int = event.keycode
			if kc == KEY_BACKSPACE:
				_handle_join_code_backspace()
			elif kc == KEY_ENTER or kc == KEY_KP_ENTER:
				_submit_join_room_code()
			elif kc == KEY_ESCAPE:
				_enter_stage(ScreenStage.ONLINE_SUBMENU)
			else:
				var ch: String = char(event.unicode).to_upper()
				if ch.length() == 1 and ROOM_CODE_CHARS.contains(ch):
					_append_join_code_char(ch)
		return

	if current_stage != ScreenStage.BRAND_SPLASH and current_stage != ScreenStage.FANMADE_NOTICE:
		return
	if _stage_timer < 0.7 or _skip_locked:
		return
	var skip_pressed: bool = false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			skip_pressed = true
	elif event is InputEventMouseButton and event.pressed:
		skip_pressed = true
	if skip_pressed:
		_skip_locked = true
		_advance_splash()


func _advance_splash() -> void:
	_skip_locked = false
	if current_stage == ScreenStage.BRAND_SPLASH:
		_enter_stage(ScreenStage.FANMADE_NOTICE)
	elif current_stage == ScreenStage.FANMADE_NOTICE:
		_enter_stage(ScreenStage.MAIN_MENU)


func _enter_stage(stage: int) -> void:
	current_stage = stage
	_stage_timer = 0.0

	match stage:
		ScreenStage.BRAND_SPLASH:
			_set_combat_firing_enabled(false)
			_clear_targets()
			if _header_quad:
				_header_quad.visible = false
			if _changelog_quad:
				_changelog_quad.visible = false
			_show_splash(
				"MASTERPIECES FORGE",
				"VR INTERACTIVE STUDIO",
				"Presenta una experiencia de combate en Realidad Virtual",
				Color(1.0, 0.78, 0.22, 1.0)
			)

		ScreenStage.FANMADE_NOTICE:
			_set_combat_firing_enabled(false)
			_clear_targets()
			if _header_quad:
				_header_quad.visible = false
			if _changelog_quad:
				_changelog_quad.visible = false
			_show_splash(
				"PROYECTO FAN-MADE • TRIBUTO",
				"Hecho sin fines de lucro con profunda admiración y agradecimiento\na Akira Toriyama, Bird Studio, Shueisha, Toei Animation y Bandai Namco.\n\nDragon Ball, sus personajes y universo pertenecen a sus respectivos dueños.",
				"Gracias Maestro Toriyama por inspirar a generaciones.",
				Color(0.25, 0.90, 1.0, 1.0)
			)

		ScreenStage.MAIN_MENU:
			if _splash_quad:
				_splash_quad.visible = false
			if _changelog_quad:
				_changelog_quad.visible = false
			if _header_quad:
				_header_quad.visible = true
			_set_header("DBZ: D-CHAIN", "🔥 ¡DISPARA UN KI BLAST A UNA OPCIÓN PARA COMENZAR! 🔥")
			_set_combat_firing_enabled(true)
			_spawn_main_menu_targets()

		ScreenStage.CHAR_SELECT_PLAYER:
			if _splash_quad:
				_splash_quad.visible = false
			if _changelog_quad:
				_changelog_quad.visible = false
			if _header_quad:
				_header_quad.visible = true
			_set_header("SELECCIÓN DE PERSONAJE", "🥋 DISPARA UN KI BLAST A TU LUCHADOR")
			_set_combat_firing_enabled(true)
			_spawn_character_select_targets(true)

		ScreenStage.CHAR_SELECT_ENEMY:
			if _changelog_quad:
				_changelog_quad.visible = false
			var p_name: String = String(ROSTER[_selected_player_idx]["name"])
			_set_header("TU LUCHADOR: %s" % p_name, "👹 DISPARA UN KI BLAST A TU RIVAL IA")
			_set_combat_firing_enabled(true)
			_spawn_character_select_targets(false)

		ScreenStage.ONLINE_SUBMENU:
			if _changelog_quad:
				_changelog_quad.visible = false
			var p_name: String = String(ROSTER[_selected_player_idx]["name"])
			_set_header("ONLINE 1v1 • %s" % p_name, "🌐 DISPARA UN KI BLAST AL MODO DE CONEXIÓN")
			_set_combat_firing_enabled(true)
			_spawn_online_submenu_targets()

		ScreenStage.CHANGELOG_VIEW:
			if _splash_quad:
				_splash_quad.visible = false
			if _header_quad:
				_header_quad.visible = true
			_changelog_idx = 0 # Siempre mostrar primero la versión actual
			_set_header("HISTORIAL DE VERSIONES", "📜 DISPARA A LAS FLECHAS PARA EXPLORAR VERSIONES")
			_set_combat_firing_enabled(true)
			if _changelog_quad:
				_changelog_quad.visible = true
			_refresh_changelog_view()
			_spawn_changelog_targets()

		ScreenStage.ONLINE_WAITING_ROOM:
			if _splash_quad:
				_splash_quad.visible = false
			if _changelog_quad:
				_changelog_quad.visible = false
			if _header_quad:
				_header_quad.visible = true
			var kind_txt: String = "SALA PÚBLICA" if _waiting_room_is_public else "SALA PRIVADA"
			_set_header("%s • CREANDO..." % kind_txt, "Conectando al servidor Relay...")
			_set_combat_firing_enabled(true)
			_spawn_waiting_room_targets()

		ScreenStage.ONLINE_JOIN_CODE:
			if _splash_quad:
				_splash_quad.visible = false
			if _changelog_quad:
				_changelog_quad.visible = false
			if _header_quad:
				_header_quad.visible = true
			_entered_room_code = ""
			_refresh_join_code_header()
			_set_combat_firing_enabled(true)
			_spawn_join_code_keyboard_targets()

		ScreenStage.ONLINE_ROOM_BROWSER:
			if _splash_quad:
				_splash_quad.visible = false
			if _changelog_quad:
				_changelog_quad.visible = false
			if _header_quad:
				_header_quad.visible = true
			_set_header("📋 SALAS PÚBLICAS", "Consultando salas abiertas en línea...")
			_set_combat_firing_enabled(true)
			_spawn_room_browser_targets(_public_rooms_cache)

		ScreenStage.ONLINE_QUICK_MATCH:
			if _splash_quad:
				_splash_quad.visible = false
			if _changelog_quad:
				_changelog_quad.visible = false
			if _header_quad:
				_header_quad.visible = true
			_quick_match_elapsed = 0.0
			_quick_match_last_sec = -1
			_set_header("⚡ BUSCANDO RIVAL...", "Conectando al servidor de matchmaking...")
			_set_combat_firing_enabled(true)
			_spawn_quick_match_targets()

		ScreenStage.ONLINE_PRIVATE_SUBMENU:
			if _splash_quad:
				_splash_quad.visible = false
			if _changelog_quad:
				_changelog_quad.visible = false
			if _header_quad:
				_header_quad.visible = true
			_set_header("🔑 SALA PRIVADA / LAN", "Juega con un amigo específico por código o Wi-Fi")
			_set_combat_firing_enabled(true)
			_spawn_private_submenu_targets()


func _set_combat_firing_enabled(enabled: bool) -> void:
	if not _hybrid_ctrl or not is_instance_valid(_hybrid_ctrl):
		_hybrid_ctrl = find_child("HybridCombatController", true, false)
	if _hybrid_ctrl and is_instance_valid(_hybrid_ctrl):
		_hybrid_ctrl.set_process(enabled)
		_hybrid_ctrl.set_physics_process(enabled)


func _build_splash_panel() -> void:
	_splash_vp = SubViewport.new()
	_splash_vp.name = "SplashViewport"
	_splash_vp.size = Vector2i(1680, 780)
	_splash_vp.transparent_bg = true
	_splash_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_splash_vp)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_splash_vp.add_child(root)

	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.clip_contents = true
	panel.offset_left = 36
	panel.offset_top = 36
	panel.offset_right = -36
	panel.offset_bottom = -36

	_splash_panel_style = StyleBoxFlat.new()
	_splash_panel_style.bg_color = Color(0.015, 0.025, 0.045, 0.92)
	_splash_panel_style.border_color = Color(1.0, 0.78, 0.22, 0.95)
	_splash_panel_style.set_border_width_all(6)
	_splash_panel_style.set_corner_radius_all(30)
	panel.add_theme_stylebox_override("panel", _splash_panel_style)
	root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 96
	vbox.offset_top = 64
	vbox.offset_right = -96
	vbox.offset_bottom = -64
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 30)
	panel.add_child(vbox)

	_splash_title = Label.new()
	_splash_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_splash_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var ts := LabelSettings.new()
	ts.font_size = 64
	ts.font_color = Color(1.0, 0.86, 0.30, 1.0)
	ts.outline_size = 10
	ts.outline_color = Color(0.02, 0.02, 0.04, 1.0)
	_splash_title.label_settings = ts
	vbox.add_child(_splash_title)

	_splash_body = Label.new()
	_splash_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_splash_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bs := LabelSettings.new()
	bs.font_size = 34
	bs.font_color = Color(0.92, 0.96, 1.0, 1.0)
	bs.outline_size = 5
	bs.outline_color = Color(0.01, 0.02, 0.04, 0.9)
	_splash_body.label_settings = bs
	vbox.add_child(_splash_body)

	_splash_footer = Label.new()
	_splash_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var fs := LabelSettings.new()
	fs.font_size = 24
	fs.font_color = Color(0.45, 0.95, 0.85, 0.95)
	_splash_footer.label_settings = fs
	vbox.add_child(_splash_footer)

	var quad := QuadMesh.new()
	quad.size = Vector2(4.0, 1.86)
	_splash_mat = StandardMaterial3D.new()
	_splash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_splash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_splash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_splash_mat.albedo_texture = _splash_vp.get_texture()

	_splash_quad = MeshInstance3D.new()
	_splash_quad.name = "SplashQuad3D"
	_splash_quad.mesh = quad
	_splash_quad.material_override = _splash_mat
	_splash_quad.position = Vector3(0.0, 1.72, -3.45)
	add_child(_splash_quad)


func _show_splash(title_txt: String, body_txt: String, footer_txt: String, accent: Color) -> void:
	if _splash_title:
		_splash_title.text = title_txt
		_splash_title.label_settings.font_color = accent
	if _splash_body:
		_splash_body.text = body_txt
	if _splash_footer:
		_splash_footer.text = footer_txt
	if _splash_panel_style:
		_splash_panel_style.border_color = accent
	if _splash_vp:
		_splash_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _splash_quad:
		_splash_quad.visible = true
	if _splash_mat:
		_splash_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)


func _build_header_panel() -> void:
	_header_vp = SubViewport.new()
	_header_vp.name = "HeaderViewport"
	_header_vp.size = Vector2i(1200, 260)
	_header_vp.transparent_bg = true
	_header_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_header_vp)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 8)
	_header_vp.add_child(vbox)

	_header_title = Label.new()
	_header_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ts := LabelSettings.new()
	ts.font_size = 86
	ts.font_color = Color(1.0, 0.84, 0.18, 1.0)
	ts.outline_size = 12
	ts.outline_color = Color(0.08, 0.02, 0.01, 1.0)
	_header_title.label_settings = ts
	vbox.add_child(_header_title)

	_header_sub = Label.new()
	_header_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ss := LabelSettings.new()
	ss.font_size = 32
	ss.font_color = Color(0.10, 0.72, 0.92, 1.0)
	ss.outline_size = 9
	ss.outline_color = Color(0.01, 0.03, 0.06, 0.98)
	_header_sub.label_settings = ss
	vbox.add_child(_header_sub)

	var quad := QuadMesh.new()
	quad.size = Vector2(3.6, 0.78)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = _header_vp.get_texture()

	_header_quad = MeshInstance3D.new()
	_header_quad.name = "HeaderQuad3D"
	_header_quad.mesh = quad
	_header_quad.material_override = mat
	_header_quad.position = Vector3(0.0, 2.75, -3.8)
	_header_quad.visible = false
	add_child(_header_quad)


func _set_header(title_txt: String, sub_txt: String) -> void:
	if _header_title:
		_header_title.text = title_txt
	if _header_sub:
		_header_sub.text = sub_txt
	if _header_vp:
		_header_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _clear_targets() -> void:
	_active_targets.clear()
	if not _targets_root:
		return
	for c: Node in _targets_root.get_children():
		_targets_root.remove_child(c)
		c.queue_free()


func _add_target(
	action_id: StringName,
	title_txt: String,
	sub_txt: String,
	pos: Vector3,
	yaw_rad: float,
	color: Color,
	panel_size: Vector2 = Vector2(1.48, 0.48),
	portrait_path: String = "",
	single_shot: bool = false
) -> Node3D:
	var t: Node3D = KiMenuTarget3DClass.new()
	t.name = "Target_%s" % String(action_id)
	_targets_root.add_child(t)
	t.configure(action_id, title_txt, sub_txt, color, panel_size, portrait_path, single_shot)
	t.set_anchor_position(pos)
	t.rotation.y = yaw_rad
	t.target_blasted.connect(_on_target_blasted)
	_active_targets.append(t)
	return t


func _spawn_main_menu_targets() -> void:
	_clear_targets()
	var stage_lbl: String = "ARENA DE CELL" if _selected_stage_path == STAGE_CELL else "PALACIO DE KAMI"
	var cur_ver: String = get_current_version_tag()
	_add_target(&"PLAY_OFFLINE", "⚔️ JUGAR OFFLINE", "Combate 1v1 contra IA • Elegir Personaje", Vector3(-1.02, 2.00, -3.65), 0.14, Color(1.0, 0.65, 0.15, 1.0), Vector2(1.74, 0.62), "", true)
	_add_target(&"PLAY_ONLINE", "🌐 JUGAR ONLINE", "1v1 por Código de Sala o LAN (Quest ↔ PC)", Vector3(1.02, 2.00, -3.65), -0.14, Color(0.15, 0.88, 1.0, 1.0), Vector2(1.74, 0.62), "", true)
	_add_target(&"TOGGLE_STAGE", "🌍 %s" % stage_lbl, "Dispara para cambiar de escenario", Vector3(-1.02, 1.26, -3.65), 0.14, Color(0.32, 0.95, 0.52, 1.0), Vector2(1.74, 0.58), "", false)
	_add_target(&"PRACTICE_MODE", "🥋 ENTRENAMIENTO", "Rival pasivo (Saco de pruebas)", Vector3(1.02, 1.26, -3.65), -0.14, Color(0.82, 0.45, 1.0, 1.0), Vector2(1.74, 0.58), "", true)
	_add_target(&"OPEN_CHANGELOG", "📜 CHANGELOG (%s)" % cur_ver, "Ver novedades de la versión actual e historial", Vector3(0.0, 0.58, -3.55), 0.0, Color(1.0, 0.84, 0.25, 1.0), Vector2(2.05, 0.46), "", true)


func _spawn_changelog_targets() -> void:
	_clear_targets()
	_add_target(&"CHANGELOG_PREV", "⬅ MÁS RECIENTE", "Ver versión más nueva", Vector3(-1.28, 0.56, -3.45), 0.14, Color(0.25, 0.92, 1.0, 1.0), Vector2(1.22, 0.42), "", false)
	_add_target(&"BACK_TO_MAIN", "↩ VOLVER", "Regresar al menú principal", Vector3(0.0, 0.56, -3.45), 0.0, Color(0.90, 0.35, 0.35, 1.0), Vector2(1.18, 0.42), "", true)
	_add_target(&"CHANGELOG_NEXT", "➡ ANTERIOR", "Ver versión más antigua", Vector3(1.28, 0.56, -3.45), -0.14, Color(1.0, 0.78, 0.22, 1.0), Vector2(1.22, 0.42), "", false)


func _spawn_character_select_targets(picking_player: bool) -> void:
	_clear_targets()
	var x_positions: Array[float] = [-1.28, 0.0, 1.28]
	var yaws: Array[float] = [0.22, 0.0, -0.22]
	for i: int in range(ROSTER.size()):
		var entry: Dictionary = ROSTER[i]
		var act_id: StringName = StringName("CHAR_%d" % i)
		_add_target(
			act_id,
			String(entry["name"]),
			String(entry["sub"]),
			Vector3(x_positions[i], 1.78, -3.55),
			yaws[i],
			entry["color"],
			Vector2(1.02, 1.22),
			String(entry["portrait"]),
			true
		)

	if not picking_player:
		_add_target(&"CHAR_RANDOM", "🎲 ALEATORIO", "Elegir rival al azar", Vector3(-0.78, 0.85, -3.35), 0.12, Color(1.0, 0.85, 0.25, 1.0), Vector2(1.22, 0.36), "", true)
		_add_target(&"BACK_TO_MAIN", "↩ VOLVER", "Regresar al menú", Vector3(0.78, 0.85, -3.35), -0.12, Color(0.85, 0.35, 0.35, 1.0), Vector2(1.22, 0.36), "", true)
	else:
		_add_target(&"BACK_TO_MAIN", "↩ VOLVER", "Regresar al menú principal", Vector3(0.0, 0.85, -3.35), 0.0, Color(0.85, 0.35, 0.35, 1.0), Vector2(1.28, 0.36), "", true)


func _spawn_online_submenu_targets() -> void:
	_clear_targets()
	_add_target(&"ONLINE_START_QUICK", "⚡ PARTIDA RÁPIDA", "Emparejamiento automático con desconocidos", Vector3(-1.02, 2.00, -3.65), 0.14, Color(1.0, 0.78, 0.15, 1.0), Vector2(1.74, 0.62), "", true)
	_add_target(&"ONLINE_OPEN_BROWSER", "📋 SALAS PÚBLICAS", "Ver salas abiertas y entrar sin código", Vector3(1.02, 2.00, -3.65), -0.14, Color(0.15, 0.92, 1.0, 1.0), Vector2(1.74, 0.62), "", true)
	_add_target(&"ONLINE_CREATE_PUBLIC", "📡 CREAR SALA PÚBLICA", "Abrir sala visible para todos", Vector3(-1.02, 1.26, -3.65), 0.14, Color(0.32, 0.95, 0.55, 1.0), Vector2(1.74, 0.58), "", true)
	_add_target(&"ONLINE_OPEN_PRIVATE", "🔑 PRIVADA / CÓDIGO / LAN", "Jugar con amigos por código o Wi-Fi", Vector3(1.02, 1.26, -3.65), -0.14, Color(0.78, 0.48, 1.0, 1.0), Vector2(1.74, 0.58), "", true)
	_add_target(&"BACK_TO_MAIN", "↩ VOLVER", "Regresar al menú principal", Vector3(0.0, 0.58, -3.55), 0.0, Color(0.88, 0.34, 0.34, 1.0), Vector2(1.55, 0.44), "", true)


func _spawn_private_submenu_targets() -> void:
	_clear_targets()
	_add_target(&"ONLINE_CREATE_PRIVATE", "🔒 CREAR SALA PRIVADA", "Solo accesible con código de 4 letras", Vector3(-1.02, 1.92, -3.65), 0.14, Color(0.75, 0.48, 1.0, 1.0), Vector2(1.74, 0.62), "", true)
	_add_target(&"ONLINE_OPEN_JOIN_CODE", "🔑 UNIRSE POR CÓDIGO", "Ingresar código de 4 letras en teclado 3D", Vector3(1.02, 1.92, -3.65), -0.14, Color(1.0, 0.78, 0.20, 1.0), Vector2(1.74, 0.62), "", true)
	_add_target(&"ONLINE_HOST_LAN", "🔌 HOST LAN (:7777)", "Partida directa en red local Wi-Fi", Vector3(-1.02, 1.16, -3.65), 0.14, Color(0.35, 0.95, 0.55, 1.0), Vector2(1.74, 0.58), "", true)
	_add_target(&"ONLINE_BACK_SUB", "↩ VOLVER", "Regresar a Online 1v1", Vector3(1.02, 1.16, -3.65), -0.14, Color(0.88, 0.34, 0.34, 1.0), Vector2(1.74, 0.58), "", true)


func _spawn_quick_match_targets() -> void:
	_clear_targets()
	_add_target(&"ONLINE_CANCEL_QUICK", "↩ CANCELAR BÚSQUEDA", "Volver al menú Online", Vector3(0.0, 1.05, -3.45), 0.0, Color(0.92, 0.32, 0.32, 1.0), Vector2(1.75, 0.52), "", true)


func _spawn_room_browser_targets(rooms: Array) -> void:
	_clear_targets()
	var shown: int = mini(rooms.size(), 4)
	var positions: Array[Vector3] = [
		Vector3(-1.02, 2.00, -3.65),
		Vector3(1.02, 2.00, -3.65),
		Vector3(-1.02, 1.28, -3.65),
		Vector3(1.02, 1.28, -3.65)
	]
	var yaws: Array[float] = [0.14, -0.14, 0.14, -0.14]
	if shown == 0:
		_add_target(&"ONLINE_CREATE_PUBLIC", "📡 NO HAY SALAS — CREAR UNA", "Abre una sala pública ahora mismo", Vector3(0.0, 1.66, -3.55), 0.0, Color(0.32, 0.95, 0.55, 1.0), Vector2(2.35, 0.62), "", true)
	else:
		for i: int in range(shown):
			var r: Dictionary = rooms[i]
			var code: String = String(r.get("code", "")).to_upper()
			var h_char: String = String(r.get("host_char", "GOKU")).to_upper()
			var s_name: String = String(r.get("stage_name", "ARENA DE CELL"))
			var title_txt: String = "🥋 %s  [1/2]" % h_char
			var sub_txt: String = "%s • Dispara para entrar" % s_name
			_add_target(StringName("JOIN_PUBLIC_" + code), title_txt, sub_txt, positions[i], yaws[i], Color(0.18, 0.90, 1.0, 1.0), Vector2(1.76, 0.58), "", true)

	_add_target(&"ONLINE_REFRESH_ROOMS", "🔄 ACTUALIZAR", "Buscar salas nuevas", Vector3(-1.18, 0.56, -3.45), 0.12, Color(1.0, 0.80, 0.22, 1.0), Vector2(1.24, 0.42), "", false)
	_add_target(&"ONLINE_CREATE_PUBLIC", "📡 CREAR SALA", "Abrir sala pública", Vector3(0.0, 0.56, -3.45), 0.0, Color(0.32, 0.95, 0.55, 1.0), Vector2(1.24, 0.42), "", true)
	_add_target(&"ONLINE_BACK_SUB", "↩ VOLVER", "Menú Online", Vector3(1.18, 0.56, -3.45), -0.12, Color(0.88, 0.34, 0.34, 1.0), Vector2(1.18, 0.42), "", true)


func _spawn_waiting_room_targets() -> void:
	_clear_targets()
	_add_target(&"ONLINE_CANCEL_ROOM", "↩ CANCELAR SALA", "Desconectar y volver al menú Online", Vector3(0.0, 1.05, -3.45), 0.0, Color(0.92, 0.32, 0.32, 1.0), Vector2(1.65, 0.52), "", true)


func _spawn_join_code_keyboard_targets() -> void:
	_clear_targets()
	var cols: int = 8
	var spacing_x: float = 0.42
	var spacing_y: float = 0.38
	var start_x: float = -((cols - 1) * spacing_x) * 0.5
	var start_y: float = 2.08
	for i: int in range(ROOM_CODE_CHARS.length()):
		var ch: String = ROOM_CODE_CHARS[i]
		var r: int = i / cols
		var c: int = i % cols
		var pos := Vector3(start_x + c * spacing_x, start_y - r * spacing_y, -3.55)
		_add_target(StringName("KEY_" + ch), ch, "", pos, 0.0, Color(0.20, 0.86, 1.0, 1.0), Vector2(0.34, 0.30), "", false)

	_add_target(&"KEY_BACKSPACE", "⌫ BORRAR", "", Vector3(-1.20, 0.48, -3.45), 0.12, Color(1.0, 0.55, 0.22, 1.0), Vector2(1.05, 0.38), "", false)
	_add_target(&"KEY_SUBMIT", "✅ ENTRAR A SALA", "", Vector3(0.0, 0.48, -3.45), 0.0, Color(0.25, 0.95, 0.50, 1.0), Vector2(1.22, 0.38), "", false)
	_add_target(&"ONLINE_BACK_SUB", "↩ VOLVER", "", Vector3(1.20, 0.48, -3.45), -0.12, Color(0.88, 0.32, 0.32, 1.0), Vector2(1.05, 0.38), "", true)


func _on_target_blasted(action_id: StringName, _is_charged: bool) -> void:
	if current_stage == ScreenStage.LAUNCHING:
		return

	match action_id:
		&"PLAY_OFFLINE":
			_pending_mode = "OFFLINE"
			CombatPracticeConfig.passive_dummy_opponent = false
			_enter_stage(ScreenStage.CHAR_SELECT_PLAYER)

		&"PRACTICE_MODE":
			_pending_mode = "PRACTICE"
			CombatPracticeConfig.passive_dummy_opponent = true
			_enter_stage(ScreenStage.CHAR_SELECT_PLAYER)

		&"PLAY_ONLINE":
			_pending_mode = "ONLINE"
			CombatPracticeConfig.passive_dummy_opponent = false
			_enter_stage(ScreenStage.CHAR_SELECT_PLAYER)

		&"TOGGLE_STAGE":
			_selected_stage_path = STAGE_KAMI if _selected_stage_path == STAGE_CELL else STAGE_CELL
			var stage_lbl: String = "🌍 ARENA DE CELL" if _selected_stage_path == STAGE_CELL else "🌍 PALACIO DE KAMI"
			for t: Node3D in _active_targets:
				if t.get("action_id") == &"TOGGLE_STAGE":
					t.call("update_texts", stage_lbl, "Dispara para cambiar de escenario")

		&"BACK_TO_MAIN":
			_enter_stage(ScreenStage.MAIN_MENU)

		&"OPEN_CHANGELOG":
			_enter_stage(ScreenStage.CHANGELOG_VIEW)

		&"CHANGELOG_PREV":
			if _changelog_idx > 0:
				_changelog_idx -= 1
				_refresh_changelog_view()

		&"CHANGELOG_NEXT":
			if _changelog_idx < _changelog_versions.size() - 1:
				_changelog_idx += 1
				_refresh_changelog_view()

		&"CHAR_0", &"CHAR_1", &"CHAR_2":
			var idx: int = int(String(action_id).substr(5))
			_handle_character_picked(idx)

		&"CHAR_RANDOM":
			var rand_idx: int = randi() % ROSTER.size()
			_handle_character_picked(rand_idx)

		&"ONLINE_START_QUICK":
			var p_key: String = String(ROSTER[_selected_player_idx]["key"])
			_enter_stage(ScreenStage.ONLINE_QUICK_MATCH)
			var nm: Node = _get_network_manager()
			if nm:
				nm.call("start_quick_match", p_key, _selected_stage_path, "")

		&"ONLINE_CANCEL_QUICK":
			var nm: Node = _get_network_manager()
			if nm:
				nm.call("cancel_quick_match")
			_enter_stage(ScreenStage.ONLINE_SUBMENU)

		&"ONLINE_OPEN_BROWSER":
			_public_rooms_cache = []
			_enter_stage(ScreenStage.ONLINE_ROOM_BROWSER)
			var nm: Node = _get_network_manager()
			if nm:
				nm.call("fetch_public_rooms", "")

		&"ONLINE_REFRESH_ROOMS":
			_set_header("📋 SALAS PÚBLICAS", "Actualizando lista de salas...")
			var nm: Node = _get_network_manager()
			if nm:
				nm.call("fetch_public_rooms", "")

		&"ONLINE_OPEN_PRIVATE":
			_enter_stage(ScreenStage.ONLINE_PRIVATE_SUBMENU)

		&"ONLINE_CREATE_PUBLIC", &"ONLINE_CREATE_ROOM":
			var p_key: String = String(ROSTER[_selected_player_idx]["key"])
			_waiting_room_is_public = true
			_enter_stage(ScreenStage.ONLINE_WAITING_ROOM)
			var nm: Node = _get_network_manager()
			if nm:
				nm.call("create_relay_room", "", p_key, _selected_stage_path, true, p_key)

		&"ONLINE_CREATE_PRIVATE":
			var p_key: String = String(ROSTER[_selected_player_idx]["key"])
			_waiting_room_is_public = false
			_enter_stage(ScreenStage.ONLINE_WAITING_ROOM)
			var nm: Node = _get_network_manager()
			if nm:
				nm.call("create_relay_room", "", p_key, _selected_stage_path, false, p_key)

		&"ONLINE_OPEN_JOIN_CODE":
			_enter_stage(ScreenStage.ONLINE_JOIN_CODE)

		&"ONLINE_CANCEL_ROOM":
			var nm: Node = _get_network_manager()
			if nm:
				nm.call("disconnect_online")
			_enter_stage(ScreenStage.ONLINE_SUBMENU)

		&"ONLINE_BACK_SUB":
			_enter_stage(ScreenStage.ONLINE_SUBMENU)

		&"KEY_BACKSPACE":
			_handle_join_code_backspace()

		&"KEY_SUBMIT":
			_submit_join_room_code()

		&"ONLINE_HOST_LAN":
			var p_key: String = String(ROSTER[_selected_player_idx]["key"])
			var nm: Node = _get_network_manager()
			if nm:
				nm.call("host_lan", int(nm.get("DEFAULT_LAN_PORT")), p_key, _selected_stage_path)
			_launch_selected_arena()

		&"ONLINE_JOIN_LAN":
			var p_key: String = String(ROSTER[_selected_player_idx]["key"])
			var nm: Node = _get_network_manager()
			if nm:
				nm.call("join_lan", "127.0.0.1", int(nm.get("DEFAULT_LAN_PORT")), p_key)
			_launch_selected_arena()
		_:
			var act_str: String = String(action_id)
			if act_str.begins_with("KEY_") and act_str.length() == 5:
				_append_join_code_char(act_str.substr(4, 1))
			elif act_str.begins_with("JOIN_PUBLIC_"):
				var target_code: String = act_str.substr("JOIN_PUBLIC_".length())
				var p_key: String = String(ROSTER[_selected_player_idx]["key"])
				var nm: Node = _get_network_manager()
				if nm:
					_set_header("ENTRANDO A SALA...", "Conectando sin código...")
					nm.call("join_relay_room", target_code, "", p_key)


func _get_network_manager() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root:
		return get_tree().root.get_node_or_null("NetworkManager")
	return null


func _exit_tree() -> void:
	_unbind_network_signals()


func _unbind_network_signals() -> void:
	if not _net_signals_bound:
		return
	_net_signals_bound = false
	var nm: Node = _get_network_manager()
	if not nm or not is_instance_valid(nm):
		return
	if nm.has_signal("room_code_assigned") and nm.is_connected("room_code_assigned", _on_net_room_code_assigned):
		nm.disconnect("room_code_assigned", _on_net_room_code_assigned)
	if nm.has_signal("peer_joined") and nm.is_connected("peer_joined", _on_net_peer_joined):
		nm.disconnect("peer_joined", _on_net_peer_joined)
	if nm.has_signal("connection_state_changed") and nm.is_connected("connection_state_changed", _on_net_state_changed):
		nm.disconnect("connection_state_changed", _on_net_state_changed)
	if nm.has_signal("public_rooms_received") and nm.is_connected("public_rooms_received", _on_net_public_rooms_received):
		nm.disconnect("public_rooms_received", _on_net_public_rooms_received)


func _bind_network_signals() -> void:
	if _net_signals_bound:
		return
	var nm: Node = _get_network_manager()
	if not nm:
		return
	_net_signals_bound = true
	if nm.has_signal("room_code_assigned"):
		nm.connect("room_code_assigned", _on_net_room_code_assigned)
	if nm.has_signal("peer_joined"):
		nm.connect("peer_joined", _on_net_peer_joined)
	if nm.has_signal("connection_state_changed"):
		nm.connect("connection_state_changed", _on_net_state_changed)
	if nm.has_signal("public_rooms_received"):
		nm.connect("public_rooms_received", _on_net_public_rooms_received)


func _on_net_public_rooms_received(rooms: Array) -> void:
	_public_rooms_cache = rooms.duplicate()
	if current_stage == ScreenStage.ONLINE_ROOM_BROWSER:
		var count: int = _public_rooms_cache.size()
		if count == 0:
			_set_header("📋 SALAS PÚBLICAS (0)", "No hay salas abiertas — crea una o usa Partida Rápida")
		else:
			_set_header("📋 SALAS PÚBLICAS (%d)" % count, "Dispara un Ki Blast a cualquier sala para entrar")
		_spawn_room_browser_targets(_public_rooms_cache)


func _on_net_room_code_assigned(code: String) -> void:
	if current_stage == ScreenStage.ONLINE_WAITING_ROOM:
		var spaced: String = " ".join(code.split(""))
		if _waiting_room_is_public:
			_set_header("SALA PÚBLICA ABIERTA (%s)" % spaced, "Visible para todos en Salas Públicas • Esperando rival...")
		else:
			_set_header("SALA PRIVADA:  %s" % spaced, "Pasa este código a tu amigo — esperando conexión...")


func _on_net_peer_joined(_peer_id: int) -> void:
	if current_stage in [ScreenStage.ONLINE_WAITING_ROOM, ScreenStage.ONLINE_JOIN_CODE, ScreenStage.ONLINE_QUICK_MATCH, ScreenStage.ONLINE_ROOM_BROWSER]:
		var nm: Node = _get_network_manager()
		if nm:
			var nm_stage: String = String(nm.get("match_stage_path"))
			if not nm_stage.is_empty():
				_selected_stage_path = nm_stage
		_launch_selected_arena()


func _on_net_state_changed(state: String, detail: String) -> void:
	if state == "ERROR" and current_stage in [ScreenStage.ONLINE_WAITING_ROOM, ScreenStage.ONLINE_JOIN_CODE, ScreenStage.ONLINE_QUICK_MATCH, ScreenStage.ONLINE_ROOM_BROWSER]:
		_set_header("ERROR DE CONEXIÓN", detail)


func _append_join_code_char(ch: String) -> void:
	if _entered_room_code.length() >= 4:
		return
	_entered_room_code += ch.to_upper()
	_refresh_join_code_header()


func _handle_join_code_backspace() -> void:
	if _entered_room_code.length() > 0:
		_entered_room_code = _entered_room_code.substr(0, _entered_room_code.length() - 1)
		_refresh_join_code_header()


func _refresh_join_code_header() -> void:
	var slots: PackedStringArray = PackedStringArray()
	for i: int in range(4):
		slots.append("[%s]" % (_entered_room_code[i] if i < _entered_room_code.length() else "_"))
	_set_header("CÓDIGO:  %s" % " ".join(slots), "Dispara a las teclas (o escribe en PC) y dispara a ENTRAR")


func _submit_join_room_code() -> void:
	if _entered_room_code.length() < 4:
		_set_header("CÓDIGO INCOMPLETO", "Ingresa las 4 letras del código de sala")
		return
	var p_key: String = String(ROSTER[_selected_player_idx]["key"])
	var nm: Node = _get_network_manager()
	if nm:
		_set_header("CONECTANDO A %s..." % _entered_room_code, "Buscando sala en servidor Relay...")
		nm.call("join_relay_room", _entered_room_code, "", p_key)


func get_current_version_tag() -> String:
	if _changelog_versions.size() > 0:
		return String(_changelog_versions[0].get("version", "v0.9.0"))
	return "v0.9.0"


func _load_changelog_data() -> void:
	_changelog_versions.clear()
	if FileAccess.file_exists(CHANGELOG_PATH):
		var raw: String = FileAccess.get_file_as_string(CHANGELOG_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			var arr: Variant = parsed.get("versions", [])
			if arr is Array:
				for item: Variant in arr:
					if item is Dictionary:
						_changelog_versions.append(item)
	if _changelog_versions.is_empty():
		_changelog_versions.append({
			"version": "v0.9.0",
			"date": "2026-12-13",
			"title": "DBZ: D-Chain",
			"changes": ["Historial no disponible."]
		})


func _build_changelog_panel() -> void:
	_changelog_vp = SubViewport.new()
	_changelog_vp.name = "ChangelogViewport"
	_changelog_vp.size = Vector2i(1680, 820)
	_changelog_vp.transparent_bg = true
	_changelog_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_changelog_vp)

	var root_ctrl := Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_changelog_vp.add_child(root_ctrl)

	var panel := Panel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.clip_contents = true
	panel.offset_left = 30
	panel.offset_top = 24
	panel.offset_right = -30
	panel.offset_bottom = -24

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.015, 0.03, 0.055, 0.94)
	style.border_color = Color(1.0, 0.82, 0.25, 0.95)
	style.set_border_width_all(6)
	style.set_corner_radius_all(28)
	panel.add_theme_stylebox_override("panel", style)
	root_ctrl.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 68
	vbox.offset_top = 42
	vbox.offset_right = -68
	vbox.offset_bottom = -42
	vbox.add_theme_constant_override("separation", 18)
	panel.add_child(vbox)

	_changelog_ver_label = Label.new()
	_changelog_ver_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var vs := LabelSettings.new()
	vs.font_size = 44
	vs.font_color = Color(1.0, 0.86, 0.28, 1.0)
	vs.outline_size = 6
	vs.outline_color = Color(0.02, 0.02, 0.04, 1.0)
	_changelog_ver_label.label_settings = vs
	vbox.add_child(_changelog_ver_label)

	_changelog_title_label = Label.new()
	_changelog_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_changelog_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var ts := LabelSettings.new()
	ts.font_size = 34
	ts.font_color = Color(0.35, 0.96, 1.0, 1.0)
	ts.outline_size = 5
	ts.outline_color = Color(0.01, 0.02, 0.04, 0.95)
	_changelog_title_label.label_settings = ts
	vbox.add_child(_changelog_title_label)

	_changelog_body_label = Label.new()
	_changelog_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_changelog_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bs := LabelSettings.new()
	bs.font_size = 28
	bs.font_color = Color(0.94, 0.97, 1.0, 1.0)
	bs.outline_size = 4
	bs.outline_color = Color(0.01, 0.02, 0.04, 0.9)
	_changelog_body_label.label_settings = bs
	vbox.add_child(_changelog_body_label)

	var quad := QuadMesh.new()
	quad.size = Vector2(3.95, 1.92)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = _changelog_vp.get_texture()

	_changelog_quad = MeshInstance3D.new()
	_changelog_quad.name = "ChangelogQuad3D"
	_changelog_quad.mesh = quad
	_changelog_quad.material_override = mat
	_changelog_quad.position = Vector3(0.0, 1.72, -3.65)
	_changelog_quad.visible = false
	add_child(_changelog_quad)


func _refresh_changelog_view() -> void:
	if _changelog_versions.is_empty():
		return
	_changelog_idx = clampi(_changelog_idx, 0, _changelog_versions.size() - 1)
	var entry: Dictionary = _changelog_versions[_changelog_idx]
	var ver_str: String = String(entry.get("version", "v?"))
	var date_str: String = String(entry.get("date", ""))
	var title_str: String = String(entry.get("title", ""))
	var badge: String = "★ VERSIÓN ACTUAL  •  " if _changelog_idx == 0 else "VERSIÓN ANTERIOR  •  "
	if _changelog_ver_label:
		_changelog_ver_label.text = "%s%s  (%s)  [%d / %d]" % [badge, ver_str, date_str, _changelog_idx + 1, _changelog_versions.size()]
	if _changelog_title_label:
		_changelog_title_label.text = title_str

	var lines: PackedStringArray = PackedStringArray()
	var changes_var: Variant = entry.get("changes", [])
	if changes_var is Array:
		for ch: Variant in changes_var:
			lines.append("•  " + String(ch))
	if _changelog_body_label:
		_changelog_body_label.text = "\n".join(lines)
	if _changelog_vp:
		_changelog_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _handle_character_picked(idx: int) -> void:
	if current_stage == ScreenStage.CHAR_SELECT_PLAYER:
		_selected_player_idx = clampi(idx, 0, ROSTER.size() - 1)
		if _pending_mode == "ONLINE":
			CombatPracticeConfig.set_selected_fighters(String(ROSTER[_selected_player_idx]["path"]), "")
			_enter_stage(ScreenStage.ONLINE_SUBMENU)
		else:
			_enter_stage(ScreenStage.CHAR_SELECT_ENEMY)
	elif current_stage == ScreenStage.CHAR_SELECT_ENEMY:
		_selected_enemy_idx = clampi(idx, 0, ROSTER.size() - 1)
		CombatPracticeConfig.set_selected_fighters(
			String(ROSTER[_selected_player_idx]["path"]),
			String(ROSTER[_selected_enemy_idx]["path"])
		)
		_launch_selected_arena()


func _launch_selected_arena() -> void:
	if current_stage == ScreenStage.LAUNCHING:
		return
	current_stage = ScreenStage.LAUNCHING
	_unbind_network_signals()
	_set_header("¡PREPARANDO COMBATE!", "Cargando arena...")
	var tw: Tween = create_tween()
	if tw:
		tw.tween_interval(0.35)
		tw.tween_callback(func():
			if is_inside_tree() and get_tree():
				get_tree().change_scene_to_file(_selected_stage_path)
		)
	elif is_inside_tree() and get_tree():
		get_tree().call_deferred("change_scene_to_file", _selected_stage_path)
