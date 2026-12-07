extends SceneTree
## Focused checks: player Limit Break unlock-only + Engagement Window never auto-domes.

var _ran: bool = false

func _process(_delta: float) -> bool:
	if _ran:
		quit(1)
		return true
	_ran = true

	var char_s: GDScript = load("res://scripts/character_instance.gd") as GDScript
	var hcc_s: GDScript = load("res://scripts/HybridCombatController.gd") as GDScript
	var goku_res: Resource = load("res://resources/goku.tres") as Resource
	var vegeta_res: Resource = load("res://resources/vegeta.tres") as Resource
	assert(char_s and hcc_s and goku_res and vegeta_res, "scripts/resources must load")

	var root_n: Node = root
	# is_player se resuelve en setup_character como (parent is XROrigin3D)
	var rig: XROrigin3D = XROrigin3D.new()
	rig.name = "Player_XROrigin3D"
	var p_mock: Node3D = char_s.new() as Node3D
	p_mock.name = "PlayerCharacterInstance"
	p_mock.set("character_data", goku_res)
	var ai_mock: Node3D = char_s.new() as Node3D
	ai_mock.name = "EnemyCharacterInstance"
	ai_mock.set("character_data", vegeta_res)
	rig.add_child(p_mock)
	root_n.add_child(rig)
	root_n.add_child(ai_mock)
	p_mock.set_physics_process(false)
	ai_mock.set_physics_process(false)
	assert(bool(p_mock.get("is_player")) == true, "Player under XROrigin3D must resolve is_player")
	assert(bool(ai_mock.get("is_player")) == false, "Enemy must not be player")
	p_mock.set("_cached_opponent", ai_mock)
	ai_mock.set("_cached_opponent", p_mock)
	var ai_ctrl: Variant = ai_mock.get("cached_ai_controller")
	if ai_ctrl and is_instance_valid(ai_ctrl):
		(ai_ctrl as Node).set_physics_process(false)
		ai_ctrl.set("enabled", false)

	# --- Player LB: unlock only ---
	var forms: Array = goku_res.get("transformations")
	p_mock.set("current_transformation", null)
	p_mock.set("current_transformation_index", -1)
	p_mock.set("_limit_break_tiers_used", [] as Array[int])
	p_mock.set("_pending_limit_break_leader", null)
	p_mock.set("_is_limit_break_running", false)
	p_mock.set("current_np", 10000.0)
	p_mock.set("current_ki", 50.0)
	p_mock.set("is_match_over", false)
	ai_mock.set("current_transformation_index", 0)
	ai_mock.set("current_np", 25000.0)
	p_mock.call("check_zenkai_conditions", 25000.0)
	assert(p_mock.get("current_transformation") == null, "Player LB must NOT auto-transform")
	assert(bool(p_mock.call("is_transformation_unlocked", forms[0].get("form_name"))), "Player LB must unlock form")
	assert(float(p_mock.get("_limit_break_prompt_timer")) > 0.0, "Player LB must arm prompt")
	assert(absf(float(p_mock.get("current_ki")) - 50.0) < 0.01, "Player LB must not grant +10 Ki")

	# --- AI LB still transforms ---
	var veg_forms: Array = vegeta_res.get("transformations")
	ai_mock.set("current_transformation", null)
	ai_mock.set("current_transformation_index", -1)
	ai_mock.set("_limit_break_tiers_used", [] as Array[int])
	ai_mock.set("_pending_limit_break_leader", null)
	ai_mock.set("_is_limit_break_running", false)
	ai_mock.set("current_np", 10000.0)
	ai_mock.set("current_ki", 30.0)
	ai_mock.set("is_match_over", false)
	p_mock.set("current_transformation_index", 0)
	p_mock.set("current_np", 25000.0)
	ai_mock.call("check_zenkai_conditions", 25000.0)
	assert(ai_mock.get("current_transformation") != null, "AI LB must still auto-transform")
	assert(absf(float(ai_mock.get("current_ki")) - 40.0) < 0.01, "AI LB must grant +10 Ki")

	# --- Engagement window: no auto dome ---
	var hybrid: Node = hcc_s.new() as Node
	root_n.add_child(hybrid)
	hybrid.set("melee_cooldown", 0.0)
	hybrid.set("melee_approach_progress", 0.0)
	hybrid.set("_approach_haptic_80_sent", false)
	hybrid.set("_engage_prompt_sent", false)
	hybrid.set("is_charging_ki", false)
	hybrid.set("ki_prep_phase", false)
	p_mock.set("is_in_bullet_time", false)
	p_mock.set("is_in_followup_bullet_time", false)
	p_mock.set("is_knocked_back", false)
	p_mock.set("is_ballistic_launch", false)
	p_mock.set("is_flying_to_opponent", false)
	p_mock.set("melee_engage_ready", false)
	p_mock.set("melee_approach_progress", 0.0)
	p_mock.set("_proximity_repulsion_cooldown", 0.0)
	ai_mock.set("is_in_bullet_time", false)
	ai_mock.set("is_knocked_back", false)
	ai_mock.set("is_ballistic_launch", false)
	ai_mock.set("is_flying_to_opponent", false)
	ai_mock.set("_proximity_repulsion_cooldown", 0.0)
	p_mock.global_position = Vector3.ZERO
	ai_mock.global_position = Vector3(0.0, 0.0, 8.0)
	for _i in range(40):
		hybrid.call("_process_melee_approach_bar", 0.25, p_mock)
	assert(bool(p_mock.get("is_in_bullet_time")) == false, "Engage fill must not start dome")
	assert(bool(p_mock.get("melee_engage_ready")) == true, "Engage ready must arm at 100%")
	assert(float(p_mock.get("melee_approach_progress")) >= 0.99, "Progress must reach 100%")
	p_mock.set("is_knocked_back", true)
	hybrid.call("_process_melee_approach_bar", 0.20, p_mock)
	assert(bool(p_mock.get("melee_engage_ready")) == false, "Knockback must clear engage ready")

	print("PASS: agency transforms + melee engagement window")
	quit(0)
	return true
