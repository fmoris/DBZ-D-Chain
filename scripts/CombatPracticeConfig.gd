class_name CombatPracticeConfig
extends RefCounted

## Configuración centralizada de práctica y pruebas de gameplay (zero-allocation, VR-safe).
## Persiste entre reinicios de combate y cambios de escenario mientras dure la sesión.

const PACE_PRESETS: Array[float] = [1.0, 0.70, 0.50, 0.35]

static var gameplay_pace_scale: float = 1.0
static var passive_dummy_opponent: bool = false
static var no_power_cooldown: bool = false
static var selected_player_char_path: String = ""
static var selected_enemy_char_path: String = ""
static var skip_title_splash_once: bool = false


static func set_selected_fighters(player_path: String, enemy_path: String = "") -> void:
	selected_player_char_path = player_path
	selected_enemy_char_path = enemy_path


static func clear_selected_fighters() -> void:
	selected_player_char_path = ""
	selected_enemy_char_path = ""


static func get_pace_scale() -> float:
	return clampf(gameplay_pace_scale, 0.25, 1.0)


static func scale_combat_dt(dt: float) -> float:
	return dt * get_pace_scale()


static func scale_intro_pause(base_sec: float) -> float:
	var pace: float = get_pace_scale()
	if pace >= 0.99:
		return base_sec
	return minf(base_sec / maxf(pace, 0.60), base_sec * 1.65)


static func cycle_pace_preset() -> float:
	var cur_idx: int = 0
	var best_diff: float = 999.0
	for i in range(PACE_PRESETS.size()):
		var d: float = absf(PACE_PRESETS[i] - gameplay_pace_scale)
		if d < best_diff:
			best_diff = d
			cur_idx = i
	var next_idx: int = (cur_idx + 1) % PACE_PRESETS.size()
	gameplay_pace_scale = PACE_PRESETS[next_idx]
	return gameplay_pace_scale


static func get_pace_label() -> String:
	var pct: int = int(roundf(get_pace_scale() * 100.0))
	if pct >= 98:
		return "100% (NORMAL)"
	if pct >= 65:
		return "%d%% (LENTO)" % pct
	if pct >= 45:
		return "%d%% (PRÁCTICA)" % pct
	return "%d%% (ULTRA LENTO)" % pct


static func is_dummy_opponent() -> bool:
	return passive_dummy_opponent


static func toggle_dummy_opponent() -> bool:
	passive_dummy_opponent = not passive_dummy_opponent
	return passive_dummy_opponent


static func get_dummy_label() -> String:
	return "PASIVO (SACO DE PRUEBAS)" if passive_dummy_opponent else "ACTIVO (COMBATE)"


static func is_no_power_cooldown() -> bool:
	return no_power_cooldown


static func toggle_no_power_cooldown() -> bool:
	no_power_cooldown = not no_power_cooldown
	return no_power_cooldown


static func get_cooldown_label() -> String:
	return "DESACTIVADO (LIBRE)" if no_power_cooldown else "ACTIVO (NORMAL)"


static func reset_defaults() -> void:
	gameplay_pace_scale = 1.0
	passive_dummy_opponent = false
	no_power_cooldown = false
