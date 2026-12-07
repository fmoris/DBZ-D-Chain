class_name GenkidamaSkyOrb
extends Node3D

signal charge_changed(charge_ratio: float, is_ready: bool)
signal orb_ready_threshold_reached()
signal orb_full_reached()
signal orb_dissipated()

const SKY_HEIGHT: float = 9.8

var owner_fighter: Node3D = null
var orb_color: Color = Color(0.55, 0.90, 1.0, 0.95)
var charge_ratio: float = 0.0
var is_gathering: bool = false
var idle_timer: float = 0.0
var _pulse_time: float = 0.0
var _reached_ready: bool = false
var _reached_full: bool = false
var _consumed: bool = false

var _visual_root: Node3D = null
var _orb_light: OmniLight3D = null
var _gather_particles: CPUParticles3D = null
var _status_label: Label3D = null


static func compute_scaled_damage(base_damage: float, p_charge_ratio: float, min_ratio: float = 0.50) -> float:
	var clamped: float = clampf(p_charge_ratio, 0.0, 1.0)
	if clamped < min_ratio:
		return base_damage * lerpf(0.25, 0.55, clamped / maxf(min_ratio, 0.01))
	var t: float = clampf((clamped - min_ratio) / maxf(1.0 - min_ratio, 0.01), 0.0, 1.0)
	return base_damage * lerpf(0.55, 1.0, t)


static func compute_scaled_radius(p_charge_ratio: float) -> float:
	var c: float = clampf(p_charge_ratio, 0.0, 1.0)
	if c < 0.50:
		return lerpf(0.35, 0.90, c / 0.50)
	return lerpf(0.90, 2.40, (c - 0.50) / 0.50)


static func compute_scaled_aoe_radius(p_charge_ratio: float) -> float:
	var t: float = clampf((clampf(p_charge_ratio, 0.50, 1.0) - 0.50) / 0.50, 0.0, 1.0)
	return lerpf(9.5, 14.0, t)


static func compute_scaled_speed(p_charge_ratio: float) -> float:
	var t: float = clampf((clampf(p_charge_ratio, 0.50, 1.0) - 0.50) / 0.50, 0.0, 1.0)
	return lerpf(13.0, 10.0, t)


func setup(p_owner: Node3D, p_color: Color = Color(0.55, 0.90, 1.0, 0.95)) -> void:
	owner_fighter = p_owner
	orb_color = p_color
	charge_ratio = 0.04
	is_gathering = true
	idle_timer = 0.0
	_reached_ready = false
	_reached_full = false
	_consumed = false

	_build_visuals()
	_sync_sky_position(1.0)
	_refresh_visual_scale()


func _build_visuals() -> void:
	_visual_root = ZenkaiVFXManager.build_zenkai_orb_visual(self, 1.0, orb_color, true, true)
	_visual_root.name = "GenkidamaVisualCore"

	_orb_light = OmniLight3D.new()
	_orb_light.name = "GenkidamaSkyLight"
	_orb_light.light_color = orb_color
	_orb_light.light_energy = 3.0
	_orb_light.omni_range = 18.0
	add_child(_orb_light)

	_gather_particles = CPUParticles3D.new()
	_gather_particles.name = "GenkiGatherParticles"
	_gather_particles.amount = 36
	_gather_particles.lifetime = 0.95
	_gather_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	_gather_particles.emission_sphere_radius = 6.5
	_gather_particles.gravity = Vector3.ZERO
	_gather_particles.radial_accel_min = -14.0
	_gather_particles.radial_accel_max = -9.0
	_gather_particles.scale_amount_min = 0.14
	_gather_particles.scale_amount_max = 0.32
	_gather_particles.emitting = true
	var p_mesh := QuadMesh.new()
	p_mesh.size = Vector2(0.28, 0.28)
	var p_mat := StandardMaterial3D.new()
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	p_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	p_mat.albedo_color = Color(0.65, 0.94, 1.0, 0.92)
	p_mesh.material = p_mat
	_gather_particles.mesh = p_mesh
	add_child(_gather_particles)

	_status_label = Label3D.new()
	_status_label.name = "GenkidamaSkyLabel"
	_status_label.font_size = 38
	_status_label.pixel_size = 0.0085
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.no_depth_test = true
	_status_label.render_priority = 120
	_status_label.outline_size = 10
	_status_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.92)
	_status_label.position = Vector3(0.0, -2.6, 0.0)
	add_child(_status_label)


func set_gathering(active: bool) -> void:
	is_gathering = active
	if active:
		idle_timer = 0.0
	if _gather_particles and is_instance_valid(_gather_particles):
		_gather_particles.emitting = active
	_refresh_status_label()


func get_min_launch_ratio() -> float:
	var cfg: KiEconomyConfig = KiEconomyConfig.get_default()
	return float(cfg.genkidama_min_launch_ratio) if cfg.get("genkidama_min_launch_ratio") != null else 0.50


func can_launch() -> bool:
	return not _consumed and charge_ratio >= get_min_launch_ratio()


func add_charge(delta_sec: float, full_sec: float = -1.0) -> float:
	if _consumed or delta_sec <= 0.0:
		return charge_ratio
	var cfg: KiEconomyConfig = KiEconomyConfig.get_default()
	var target_full: float = full_sec if full_sec > 0.1 else (float(cfg.genkidama_full_charge_sec) if cfg.get("genkidama_full_charge_sec") != null else 4.5)
	var min_ratio: float = get_min_launch_ratio()
	var prev_ratio: float = charge_ratio
	charge_ratio = clampf(charge_ratio + (delta_sec / maxf(target_full, 0.5)), 0.0, 1.0)
	idle_timer = 0.0
	is_gathering = true
	if not _reached_ready and charge_ratio >= min_ratio:
		_reached_ready = true
		emit_signal("orb_ready_threshold_reached")
	if not _reached_full and charge_ratio >= 0.999:
		_reached_full = true
		charge_ratio = 1.0
		emit_signal("orb_full_reached")
	if absf(charge_ratio - prev_ratio) > 0.0001:
		emit_signal("charge_changed", charge_ratio, can_launch())
	_refresh_visual_scale()
	return charge_ratio


func consume_for_launch() -> Dictionary:
	_consumed = true
	is_gathering = false
	var data: Dictionary = {
		"origin": global_position,
		"charge_ratio": clampf(charge_ratio, 0.0, 1.0),
		"radius": compute_scaled_radius(charge_ratio),
	}
	if owner_fighter and is_instance_valid(owner_fighter) and owner_fighter.get("active_genkidama_orb") == self:
		owner_fighter.set("active_genkidama_orb", null)
	queue_free()
	return data


func _process(delta: float) -> void:
	if _consumed:
		return
	if owner_fighter == null or not is_instance_valid(owner_fighter) or bool(owner_fighter.get("is_match_over")):
		queue_free()
		return

	var real_dt: float = delta / maxf(Engine.time_scale, 0.01)
	_pulse_time += real_dt
	_sync_sky_position(clampf(real_dt * 3.5, 0.0, 1.0))

	if _visual_root and is_instance_valid(_visual_root):
		_visual_root.rotate_y(real_dt * (1.2 if is_gathering else 0.45))

	if not is_gathering:
		idle_timer += real_dt
		var cfg: KiEconomyConfig = KiEconomyConfig.get_default()
		var grace_sec: float = float(cfg.genkidama_persist_grace_sec) if cfg.get("genkidama_persist_grace_sec") != null else 25.0
		if idle_timer > grace_sec:
			var decay: float = float(cfg.genkidama_decay_per_sec) if cfg.get("genkidama_decay_per_sec") != null else 0.04
			charge_ratio = maxf(charge_ratio - decay * real_dt, 0.0)
			if charge_ratio <= 0.0:
				if owner_fighter and is_instance_valid(owner_fighter) and owner_fighter.get("active_genkidama_orb") == self:
					owner_fighter.set("active_genkidama_orb", null)
				emit_signal("orb_dissipated")
				queue_free()
				return

	_refresh_visual_scale()


func _sync_sky_position(lerp_weight: float) -> void:
	if owner_fighter == null or not is_instance_valid(owner_fighter):
		return
	var base_root: Node3D = owner_fighter.get_spatial_root() if owner_fighter.has_method("get_spatial_root") else owner_fighter
	var base_pos: Vector3 = base_root.global_position
	var bob: float = sin(_pulse_time * 2.2) * 0.18
	var target_sky: Vector3 = Vector3(base_pos.x, maxf(base_pos.y + SKY_HEIGHT, SKY_HEIGHT) + bob, base_pos.z)
	if lerp_weight >= 0.99 or global_position == Vector3.ZERO:
		global_position = target_sky
	else:
		global_position = global_position.lerp(target_sky, lerp_weight)


func _refresh_visual_scale() -> void:
	var r: float = compute_scaled_radius(charge_ratio)
	var pulse: float = 1.0 + sin(_pulse_time * (9.0 if is_gathering else 3.2)) * (0.06 if is_gathering else 0.025)
	if _visual_root and is_instance_valid(_visual_root):
		_visual_root.scale = Vector3.ONE * (r * pulse)
	if _orb_light and is_instance_valid(_orb_light):
		_orb_light.light_energy = lerpf(2.2, 8.5, charge_ratio) * pulse
		_orb_light.omni_range = lerpf(12.0, 28.0, charge_ratio)
	if _status_label and is_instance_valid(_status_label):
		_status_label.position.y = -(r + 0.95)
	_refresh_status_label()


func _refresh_status_label() -> void:
	if not _status_label or not is_instance_valid(_status_label):
		return
	var pct: int = int(roundf(charge_ratio * 100.0))
	if charge_ratio >= 0.999:
		_status_label.text = "✨ GENKIDAMA 100% — ¡LISTA! ✨"
		_status_label.modulate = Color(1.0, 0.96, 0.55)
	elif can_launch():
		_status_label.text = "⚡ GENKIDAMA %d%% (LANZABLE)" % pct
		_status_label.modulate = Color(0.45, 1.0, 0.72)
	elif is_gathering:
		_status_label.text = "☁️ REUNIENDO GENKIDAMA %d%%" % pct
		_status_label.modulate = Color(0.55, 0.92, 1.0)
	else:
		_status_label.text = "☁️ GENKIDAMA EN CIELO %d%%" % pct
		_status_label.modulate = Color(0.75, 0.88, 1.0)
