extends SceneTree

var _ran: bool = false

func _fail(msg: String) -> void:
	printerr("FAIL: %s" % msg)
	quit(1)

func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true

func _process(_delta: float) -> bool:
	if _ran:
		quit(1)
		return true
	_ran = true
	var beam: GDScript = load("res://scripts/SuperBeamSequenceController.gd")
	var clash_s: GDScript = load("res://scripts/BeamClashController.gd")
	var genki_s: GDScript = load("res://scripts/GenkidamaSkyOrb.gd")
	var inst: GDScript = load("res://scripts/character_instance.gd")
	var cfg_s: GDScript = load("res://scripts/resources/ki_economy_config.gd")
	if not _check(beam != null and clash_s != null and genki_s != null and inst != null and cfg_s != null, "scripts load"):
		return true
	if not _check(beam.classify_power_band(2.0) == beam.BAND_OVERWHELM, "2.0 is overwhelm"):
		return true
	if not _check(beam.classify_power_band(1.2) == beam.BAND_CONTEST, "1.2 is contest"):
		return true
	if not _check(beam.classify_power_band(0.5) == beam.BAND_WEAK, "0.5 is weak"):
		return true
	if not _check(beam.can_physical_deflect(80.0, 100.0, false) == false, "beam deflect needs 85%"):
		return true
	if not _check(beam.can_physical_deflect(86.0, 100.0, false), "86% deflects a beam"):
		return true
	if not _check(beam.can_physical_deflect(66.0, 100.0, true), "66% deflects an orb"):
		return true
	if not _check(beam.is_clash_beam("Kamehameha") and not beam.is_clash_beam("Genkidama") and not beam.is_clash_beam("Big Bang Attack"), "clash only beams"):
		return true
	var win_fast: float = beam.reaction_window_sec(1.0, 46.0, false, false)
	var win_slow: float = beam.reaction_window_sec(1.0, 10.0, false, false)
	if not _check(win_slow > win_fast, "slow projectile keeps a longer window"):
		return true
	if not _check(absf(inst.super_charge_power_mult(0.55) - 0.62) < 0.02, "early charge is 0.62"):
		return true
	if not _check(absf(inst.super_charge_power_mult(1.0) - 1.0) < 0.02, "full charge is 1"):
		return true
	if not _check(absf(inst.super_charge_power_mult(1.35) - 1.25) < 0.02, "overcharge is 1.25"):
		return true
	var cfg: Resource = cfg_s.get_default()
	if not _check(absf(float(cfg.get("super_z_vanish_ki_cost")) - 10.0) < 0.01, "vanish costs 10"):
		return true
	if not _check(absf(float(cfg.get("super_z_vanish_ki_reward")) - 18.0) < 0.01, "vanish returns 18"):
		return true
	if not _check(clash_s.evaluate_clash_resolution(clash_s.CLASH_WIN_ATK_RATIO, 0.0, 0.0, 0.5, 5.5) == "attacker", "clash resolves attacker at left extreme"):
		return true
	if not _check(clash_s.evaluate_clash_resolution(clash_s.CLASH_WIN_DEF_RATIO, 0.0, 0.0, 0.5, 5.5) == "defender", "clash resolves defender at right extreme"):
		return true
	if not _check(clash_s.evaluate_clash_resolution(0.50, 0.0, 0.0, 1.0, 5.5) == "", "clash stays active mid-bar"):
		return true
	if not _check(clash_s.evaluate_clash_resolution(0.50, 0.50, 0.0, 1.0, 5.5) == "defender", "clash resolves defender on attacker ki collapse"):
		return true
	if not _check(clash_s.evaluate_clash_resolution(0.42, 0.0, 0.0, 5.5, 5.5) == "attacker", "clash resolves attacker on timeout"):
		return true
	var clash_inst: Node3D = clash_s.new()
	clash_inst.set("clash_ratio", clash_s.CLASH_WIN_ATK_RATIO)
	if not _check(absf(clash_inst.get_player_clash_progress() - 1.0) < 0.001, "hud progress hits 1.0 at attacker win extreme"):
		clash_inst.free()
		return true
	clash_inst.set("clash_ratio", clash_s.CLASH_WIN_DEF_RATIO)
	if not _check(absf(clash_inst.get_player_clash_progress() - 0.0) < 0.001, "hud progress hits 0.0 at defender win extreme"):
		clash_inst.free()
		return true
	clash_inst.free()
	if not _check(beam.can_physical_deflect(250.0, 100.0, true, "Genkidama") == false, "genkidama cannot be slapped away"):
		return true
	if not _check(beam.can_genkidama_struggle(85.0, 100.0, false) == false, "genkidama struggle blocked below 90% BP"):
		return true
	if not _check(beam.can_genkidama_struggle(92.0, 100.0, false), "genkidama struggle allowed at >=90% BP"):
		return true
	if not _check(beam.can_genkidama_struggle(50.0, 100.0, true), "genkidama struggle allowed in zenkai"):
		return true
	var orb_inst: Node3D = genki_s.new()
	orb_inst.call("add_charge", 1.35, 4.5)
	orb_inst.call("set_gathering", false)
	if not _check(absf(float(orb_inst.get("charge_ratio")) - 0.30) < 0.02 and not bool(orb_inst.call("can_launch")), "genkidama persists at 30% and blocks launch below 50%"):
		orb_inst.free()
		return true
	orb_inst.call("add_charge", 1.125, 4.5)
	if not _check(bool(orb_inst.call("can_launch")) and float(orb_inst.get("charge_ratio")) >= 0.50, "genkidama resumes to >=50% and unlocks launch"):
		orb_inst.free()
		return true
	if not _check(genki_s.compute_scaled_damage(6500.0, 1.0) > genki_s.compute_scaled_damage(6500.0, 0.50), "genkidama damage scales from 50% to 100%"):
		orb_inst.free()
		return true
	orb_inst.free()
	print("SUPER RULES OK")
	quit(0)
	return true
