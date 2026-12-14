extends Node

## NetStateSync — Sincroniza el estado de combate 1v1 sobre NetworkManager.
## Fase 1 (Vertical Slice): movimiento suavizado, Ki/NP, transformaciones, guardia,
## recarga de Ki, teletransporte y Ki Blasts reales con ProceduralKiProjectile.

const ProceduralKiProjectileScript = preload("res://scripts/ProceduralKiProjectile.gd")

const SYNC_INTERVAL_SEC: float = 0.04 # 25 Hz
const INTERP_SPEED: float = 16.0

const CHAR_PATHS: Dictionary = {
	"GOKU": "res://resources/goku_zenkai.tres",
	"VEGETA": "res://resources/vegeta_zenkai.tres",
	"RADITZ": "res://resources/raditz_zenkai.tres"
}

var _sync_accum: float = 0.0
var _local_fighter: CharacterInstance = null
var _remote_fighter: CharacterInstance = null
var _remote_target_pos: Vector3 = Vector3.ZERO
var _remote_target_yaw: float = 0.0
var _has_remote_pose: bool = false
var _client_spawn_flipped: bool = false
var _last_remote_trans_idx: int = -1
var _pending_match_ready: bool = false
var _pending_is_host: bool = false
var _pending_remote_char_key: String = ""
var _pending_stage_path: String = ""
var _last_scene_id: int = 0
var _disconnect_return_pending: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	NetworkManager.match_ready.connect(_on_match_ready)
	NetworkManager.peer_left.connect(_on_peer_left)
	NetworkManager.remote_state_received.connect(_on_remote_state_received)
	NetworkManager.remote_action_received.connect(_on_remote_action_received)
	NetworkManager.host_snapshot_received.connect(_on_host_snapshot_received)
	CombatActionBus.action_emitted.connect(_on_local_combat_action)


func _physics_process(delta: float) -> void:
	if not NetworkManager.is_online() or not NetworkManager.has_remote_peer():
		return

	_ensure_fighter_refs()
	if not _fighters_ready():
		return

	if _pending_match_ready:
		_pending_match_ready = false
		_apply_match_ready(_pending_is_host, _pending_remote_char_key, _pending_stage_path)
		if not _fighters_ready():
			return

	# Interpolación suave a 90 FPS del rival remoto
	if _has_remote_pose:
		var t: float = clampf(delta * INTERP_SPEED, 0.0, 1.0)
		_remote_fighter.global_position = _remote_fighter.global_position.lerp(_remote_target_pos, t)
		_remote_fighter.rotation.y = lerp_angle(_remote_fighter.rotation.y, _remote_target_yaw, t)

	_sync_accum += delta
	if _sync_accum >= SYNC_INTERVAL_SEC:
		_sync_accum = 0.0
		_send_local_state()
		if NetworkManager.is_match_host():
			_send_host_snapshot()


func _fighters_ready() -> bool:
	return (
		_local_fighter != null
		and is_instance_valid(_local_fighter)
		and _local_fighter.is_inside_tree()
		and _remote_fighter != null
		and is_instance_valid(_remote_fighter)
		and _remote_fighter.is_inside_tree()
	)


func _ensure_fighter_refs() -> void:
	var scene: Node = get_tree().current_scene if get_tree() else null
	if scene == null or not is_instance_valid(scene) or not scene.is_inside_tree():
		_local_fighter = null
		_remote_fighter = null
		return
	var sid: int = scene.get_instance_id()
	if sid != _last_scene_id:
		_last_scene_id = sid
		_local_fighter = null
		_remote_fighter = null
		_has_remote_pose = false
		_client_spawn_flipped = false
		_last_remote_trans_idx = -1
	if _fighters_ready():
		return
	var p_node: Node = scene.find_child("PlayerCharacterInstance", true, false)
	var e_node: Node = scene.find_child("EnemyCharacterInstance", true, false)
	_local_fighter = p_node as CharacterInstance if (p_node is CharacterInstance and p_node.is_inside_tree()) else null
	_remote_fighter = e_node as CharacterInstance if (e_node is CharacterInstance and e_node.is_inside_tree()) else null


func _on_match_ready(is_host: bool, remote_char_key: String, stage_path: String) -> void:
	_pending_is_host = is_host
	_pending_remote_char_key = remote_char_key
	_pending_stage_path = stage_path
	_ensure_fighter_refs()
	if not _fighters_ready():
		_pending_match_ready = true
		return
	_pending_match_ready = false
	_apply_match_ready(is_host, remote_char_key, stage_path)


func _apply_match_ready(is_host: bool, remote_char_key: String, _stage_path: String) -> void:
	if not _fighters_ready():
		_pending_match_ready = true
		return

	_remote_fighter.set_control_mode(CharacterInstance.ControlMode.REMOTE_HUMAN)
	_has_remote_pose = false
	_last_remote_trans_idx = -1

	_apply_character_key(_local_fighter, NetworkManager.local_char_key)
	_apply_character_key(_remote_fighter, remote_char_key)

	# Posicionamiento simétrico en el ring: Host en +Z mirando a -Z, Cliente en -Z mirando a +Z
	if not is_host and not _client_spawn_flipped:
		var local_root: Node3D = _local_fighter.get_spatial_root()
		var remote_pos: Vector3 = _remote_fighter.global_position
		var local_pos: Vector3 = local_root.global_position
		local_root.global_position = Vector3(remote_pos.x, local_pos.y, remote_pos.z)
		local_root.rotation.y = PI
		_remote_fighter.global_position = Vector3(local_pos.x, remote_pos.y, local_pos.z)
		_client_spawn_flipped = true

	var dd: Node = get_tree().current_scene.find_child("DramaticDirector", true, false) if (get_tree() and get_tree().current_scene) else null
	if dd and dd.has_method("show_center_prompt"):
		var role_txt: String = "HOST" if is_host else "CLIENTE"
		dd.show_center_prompt("ONLINE 1v1 (%s)" % role_txt, "%s VS %s" % [NetworkManager.local_char_key, remote_char_key], Color(0.2, 0.95, 1.0), 2.5)


func _on_peer_left(_peer_id: int) -> void:
	_pending_match_ready = false
	_has_remote_pose = false
	_client_spawn_flipped = false
	_ensure_fighter_refs()
	if _remote_fighter and is_instance_valid(_remote_fighter) and _remote_fighter.is_inside_tree():
		_remote_fighter.set_control_mode(CharacterInstance.ControlMode.AI)

	if _disconnect_return_pending or not is_inside_tree() or not get_tree():
		return
	var cur_scene: Node = get_tree().current_scene
	if cur_scene == null or not is_instance_valid(cur_scene):
		return
	var cur_path: String = String(cur_scene.scene_file_path)
	if cur_path.is_empty() or cur_path == "res://title_screen.tscn":
		return

	_disconnect_return_pending = true
	Engine.time_scale = 1.0
	var dd: Node = cur_scene.find_child("DramaticDirector", true, false)
	if dd and dd.has_method("show_center_prompt"):
		dd.show_center_prompt("RIVAL DESCONECTADO", "Volviendo al menú principal...", Color(1.0, 0.45, 0.22), 1.8)

	var tw: Tween = create_tween()
	if tw:
		tw.tween_interval(1.8)
		tw.tween_callback(_finish_disconnect_return_to_title)
	else:
		call_deferred("_finish_disconnect_return_to_title")


func _finish_disconnect_return_to_title() -> void:
	_disconnect_return_pending = false
	if not is_inside_tree() or not get_tree():
		return
	NetworkManager.disconnect_online()
	Engine.time_scale = 1.0
	get_tree().paused = false
	CombatPracticeConfig.skip_title_splash_once = true
	get_tree().change_scene_to_file("res://title_screen.tscn")


func _apply_character_key(fighter: CharacterInstance, char_key: String) -> void:
	var path: String = String(CHAR_PATHS.get(char_key.to_upper(), ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	if fighter.character_data and fighter.character_data.resource_path == path:
		return
	var res: Resource = load(path)
	if res is CharacterData and fighter.has_method("swap_character_data"):
		fighter.swap_character_data(res)


func _send_local_state() -> void:
	var root_node: Node3D = _local_fighter.get_spatial_root()
	var pos: Vector3 = root_node.global_position
	var yaw: float = root_node.global_rotation.y
	if _local_fighter.get("torso_yaw") != null:
		yaw += float(_local_fighter.get("torso_yaw"))

	var state: Dictionary = {
		"p": [pos.x, pos.y, pos.z],
		"y": yaw,
		"blk": bool(_local_fighter.is_blocking),
		"chg": bool(_local_fighter.is_charging_ki),
		"ti": int(_local_fighter.current_transformation_index),
		"ki": float(_local_fighter.current_ki),
		"np": float(_local_fighter.current_np),
		"fur": bool(_local_fighter.is_in_furia),
		"zen": bool(_local_fighter.is_in_zenkai_state)
	}
	NetworkManager.send_fighter_state(state)


func _send_host_snapshot() -> void:
	var snap: Dictionary = {
		"h_ki": float(_local_fighter.current_ki),
		"h_np": float(_local_fighter.current_np),
		"c_ki": float(_remote_fighter.current_ki),
		"c_np": float(_remote_fighter.current_np),
		"ts": float(Engine.time_scale)
	}
	NetworkManager.send_host_snapshot(snap)


func _on_remote_state_received(state: Dictionary) -> void:
	_ensure_fighter_refs()
	if not _fighters_ready():
		return

	var p_arr: Variant = state.get("p", null)
	if p_arr is Array and p_arr.size() >= 3:
		_remote_target_pos = Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2]))
		if not _has_remote_pose:
			_remote_fighter.global_position = _remote_target_pos
			_has_remote_pose = true

	_remote_target_yaw = float(state.get("y", _remote_target_yaw))
	_remote_fighter.is_blocking = bool(state.get("blk", false))
	_remote_fighter.is_charging_ki = bool(state.get("chg", false))

	if _remote_fighter.procedural_animator:
		if _remote_fighter.procedural_animator.has_method("set_blocking"):
			_remote_fighter.procedural_animator.set_blocking(_remote_fighter.is_blocking)
		if _remote_fighter.procedural_animator.has_method("set_ki_recharge_phase"):
			_remote_fighter.procedural_animator.set_ki_recharge_phase(2 if _remote_fighter.is_charging_ki else 0)

	var remote_ti: int = int(state.get("ti", -1))
	if remote_ti != _last_remote_trans_idx:
		_last_remote_trans_idx = remote_ti
		if remote_ti >= 0 and _remote_fighter.current_transformation_index != remote_ti:
			_force_remote_transformation(remote_ti)
		elif remote_ti < 0 and _remote_fighter.current_transformation_index >= 0 and _remote_fighter.has_method("revert_to_base"):
			_remote_fighter.revert_to_base()

	if NetworkManager.is_match_host():
		_remote_fighter.current_ki = clampf(float(state.get("ki", _remote_fighter.current_ki)), 0.0, _remote_fighter.get_max_ki())


func _on_host_snapshot_received(snap: Dictionary) -> void:
	if NetworkManager.is_match_host():
		return
	_ensure_fighter_refs()
	if not _fighters_ready():
		return

	_remote_fighter.current_ki = float(snap.get("h_ki", _remote_fighter.current_ki))
	_remote_fighter.current_np = float(snap.get("h_np", _remote_fighter.current_np))
	_local_fighter.current_np = float(snap.get("c_np", _local_fighter.current_np))
	if _local_fighter.has_method("_notify_stats"):
		_local_fighter._notify_stats()


func _on_local_combat_action(action_id: StringName, payload: Dictionary) -> void:
	if not NetworkManager.is_online() or not NetworkManager.has_remote_peer():
		return
	if action_id == CombatActionBus.MENU:
		return

	_ensure_fighter_refs()
	if not _fighters_ready():
		return
	var enriched: Dictionary = payload.duplicate()
	if _local_fighter and action_id == CombatActionBus.KI_BLAST:
		var root_node: Node3D = _local_fighter.get_spatial_root()
		var cam: Camera3D = root_node.get_node_or_null("XRCamera3D") as Camera3D
		var origin: Vector3 = cam.global_position if cam else (root_node.global_position + Vector3(0.0, 1.35, 0.0))
		var fwd: Vector3 = (-cam.global_transform.basis.z) if cam else (-root_node.global_transform.basis.z)
		enriched["o"] = [origin.x, origin.y, origin.z]
		enriched["d"] = [fwd.x, fwd.y, fwd.z]

	NetworkManager.send_combat_action(action_id, enriched)


func _on_remote_action_received(action_id: StringName, payload: Dictionary) -> void:
	_ensure_fighter_refs()
	if not _fighters_ready():
		return

	match action_id:
		CombatActionBus.KI_BLAST:
			_spawn_remote_ki_blast(payload)
		CombatActionBus.TRANSFORM:
			var idx: int = int(payload.get("index", -1))
			if idx >= 0:
				_force_remote_transformation(idx)
		CombatActionBus.TELEPORT, CombatActionBus.Z_VANISH:
			if _remote_fighter.has_method("play_character_action_audio"):
				_remote_fighter.play_character_action_audio("z_vanish", true)
		CombatActionBus.PUNCH:
			if _remote_fighter.procedural_animator and _remote_fighter.procedural_animator.has_method("trigger_melee_swing"):
				_remote_fighter.procedural_animator.trigger_melee_swing(int(payload.get("hand", 0)))
		CombatActionBus.SUPER_FIRE:
			_trigger_remote_super_fire(payload)
		CombatActionBus.BEAM_CLASH_PUSH:
			var bc: Node = _find_active_beam_clash()
			if bc and bc.has_method("apply_remote_clash_push"):
				bc.call("apply_remote_clash_push", float(payload.get("push", 0.0)), float(payload.get("ki", 0.0)), bool(payload.get("desist", false)))
		CombatActionBus.BEAM_CLASH_SYNC:
			var bc: Node = _find_active_beam_clash()
			if bc and bc.has_method("apply_host_clash_sync"):
				bc.call("apply_host_clash_sync", float(payload.get("ratio", 0.5)))
		CombatActionBus.BEAM_CLASH_RESULT:
			var bc: Node = _find_active_beam_clash()
			if bc and bc.has_method("apply_host_clash_result"):
				bc.call("apply_host_clash_result", bool(payload.get("winner_is_host", true)), String(payload.get("tech", "Kamehameha")))
		CombatActionBus.MATCH_FINISH:
			_apply_remote_match_finish(payload)


func _find_active_beam_clash() -> Node:
	if not is_inside_tree() or not get_tree() or not get_tree().current_scene:
		return null
	var bc: Node = get_tree().current_scene.find_child("BeamClashController", true, false)
	if bc and is_instance_valid(bc):
		return bc
	return get_tree().current_scene.find_child("GenkidamaStruggleController", true, false)


func _trigger_remote_super_fire(payload: Dictionary) -> void:
	var tech_name: String = String(payload.get("tech", "Kamehameha"))
	var col_arr: Variant = payload.get("col", null)
	var col: Color = Color(0.2, 0.75, 1.0, 1.0)
	if col_arr is Array and col_arr.size() >= 3:
		col = Color(float(col_arr[0]), float(col_arr[1]), float(col_arr[2]), float(col_arr[3]) if col_arr.size() >= 4 else 1.0)
	var dmg: float = float(payload.get("dmg", 1800.0))
	var tier_level: int = int(payload.get("tier", 3))
	var aim_arr: Variant = payload.get("aim", null)
	var aim_dir: Vector3 = Vector3.ZERO
	if aim_arr is Array and aim_arr.size() >= 3:
		aim_dir = Vector3(float(aim_arr[0]), float(aim_arr[1]), float(aim_arr[2]))
	if _remote_fighter.has_method("start_super_beam_sequence"):
		_remote_fighter.start_super_beam_sequence(tech_name, col, dmg, tier_level, aim_dir)


func _apply_remote_match_finish(payload: Dictionary) -> void:
	if _local_fighter.is_match_over or _remote_fighter.is_match_over:
		return
	var remote_won: bool = bool(payload.get("winner_is_local", true))
	var tech_name: String = String(payload.get("tech", "FINISHER ZENKAI"))
	var winner: CharacterInstance = _remote_fighter if remote_won else _local_fighter
	var loser: CharacterInstance = _local_fighter if remote_won else _remote_fighter
	winner.set("_applying_remote_ko", true)
	winner.trigger_zenkai_match_finish(winner, loser, tech_name)
	winner.set("_applying_remote_ko", false)


func _force_remote_transformation(index: int) -> void:
	if not _remote_fighter or not _remote_fighter.character_data:
		return
	if index < 0 or index >= _remote_fighter.character_data.transformations.size():
		return
	var trans: TransformationData = _remote_fighter.character_data.transformations[index]
	if not _remote_fighter.is_transformation_unlocked(trans.form_name):
		_remote_fighter.unlock_transformation(trans.form_name)
	_remote_fighter.transform_to(index, true)


func _spawn_remote_ki_blast(payload: Dictionary) -> void:
	var is_charged: bool = bool(payload.get("charged", false))
	var hand_side: int = int(payload.get("hand", 0))
	var o_arr: Variant = payload.get("o", null)
	var d_arr: Variant = payload.get("d", null)

	var spawn_pos: Vector3 = _remote_fighter.global_position + Vector3(0.0, 1.3, 0.0)
	if o_arr is Array and o_arr.size() >= 3:
		spawn_pos = Vector3(float(o_arr[0]), float(o_arr[1]), float(o_arr[2]))

	var dir: Vector3 = -_remote_fighter.global_transform.basis.z
	if d_arr is Array and d_arr.size() >= 3:
		dir = Vector3(float(d_arr[0]), float(d_arr[1]), float(d_arr[2])).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD

	if _remote_fighter.procedural_animator and _remote_fighter.procedural_animator.has_method("trigger_ki_blast_shot"):
		_remote_fighter.procedural_animator.trigger_ki_blast_shot(hand_side)

	var energy_color: Color = Color(1.0, 0.85, 0.25)
	if _remote_fighter.current_transformation and _remote_fighter.current_transformation.aura_color != Color.BLACK:
		energy_color = _remote_fighter.current_transformation.aura_color
	elif _remote_fighter.character_data and _remote_fighter.character_data.powers.size() > 0:
		for p: PowerData in _remote_fighter.character_data.powers:
			if p and p.gesture_trigger == "ki_blast":
				energy_color = p.energy_color
				break

	var projectile_radius: float = 0.16 if is_charged else 0.06
	var speed: float = 22.0 if is_charged else 28.0
	var projectile := Node3D.new()
	projectile.name = "RemoteKiProjectile_%d" % Time.get_ticks_msec()
	ZenkaiVFXManager.build_zenkai_orb_visual(projectile, projectile_radius, energy_color, is_charged, is_charged)

	var light := OmniLight3D.new()
	light.light_color = energy_color
	light.light_energy = 2.0 if is_charged else 1.2
	light.omni_range = 2.2 if is_charged else 1.2
	projectile.add_child(light)

	projectile.set_script(ProceduralKiProjectileScript)
	projectile.set("speed_velocity", dir * speed)
	projectile.set("p_radius", projectile_radius)
	projectile.set("p_color", energy_color)
	projectile.set("tier", 2 if is_charged else 1)
	projectile.set("base_damage", 620.0 if is_charged else 210.0)
	projectile.set("explosion_radius", 2.2 if is_charged else 1.2)
	projectile.set("shooter_node", _remote_fighter)
	projectile.set("shooter_bp", _remote_fighter.current_np)
	projectile.set("shooter_in_furia", _remote_fighter.is_in_furia)
	projectile.set("original_shooter", _remote_fighter)
	projectile.set("was_launched_in_zenkai", bool(_remote_fighter.get("is_in_zenkai_state")))

	var excludes: Array[RID] = []
	if _remote_fighter.has_method("get_projectile_exclude_rids"):
		excludes = _remote_fighter.get_projectile_exclude_rids().duplicate()
	projectile.set("ray_query_exclude", excludes)

	var current_scene: Node = get_tree().current_scene if (get_tree() and get_tree().current_scene) else null
	if current_scene:
		current_scene.add_child(projectile)
		projectile.global_position = spawn_pos + dir * 0.45
