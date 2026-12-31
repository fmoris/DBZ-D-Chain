# Squad 2 — Economía de Ki, BP/NP, Estados e IA (`ki-bp-systems`)

## Misión
Administrar el núcleo de reglas de combate sin barra de HP: Ki, Nivel de Poder (NP) con umbrales irreversibles (25/50/75/100%), Furia, Estado Zenkai, Transformaciones, IA reactiva 1v1, dirección dramática y HUD diegético.

## Propiedad Exclusiva de Archivos
- `scripts/character_instance.gd` (lógica de stats, Ki, NP, Furia, Zenkai, transformaciones y daños)
- `scripts/CombatAIController.gd`
- `scripts/DramaticDirector.gd`
- `scripts/DramaticMiniSceneController.gd`
- `scripts/vr_hud.gd` & `vr_hud.tscn`
- `scripts/MatchResultScreen.gd` & `scripts/vr_in_game_menu.gd`

## Fronteras (NO modificar directamente)
- **NO** duplicar lógica de gestos biométricos (`3a-xr-gestures`).
- **NO** implementar shaders ni emisores de humo/explosión locales (`4a-vfx-shaders`).
- **NO** modificar poses esqueléticas (`3b-character-animations`).

## Skills Asignadas
- `godot-state-machine-advanced`
- `godot-signal-architecture`
- `godot-gdscript-mastery`
- `game-ui-specialist`
- `game-ui-specialist`

## Invariantes Críticas
- Arquitectura estricta **Signal Up, Call Down**: el combate emite señales; `vr_hud.gd` solo escucha.
- Los umbrales de NP (25/50/75/100%) son irreversibles una vez alcanzados.
- Las técnicas desbloqueadas en una transformación se heredan en todas las formas posteriores.
- **Ki Máximo Escalable por Transformación:** usar `get_max_ki()` (`base_ki + ki_max_bonus`: 100 Base ➔ 130/160/190/220 según forma) en vez de leer `character_data.base_ki` directamente en regeneración, HUD y límites de cúpula/IA; `revert_to_base()` debe clampear `current_ki` al tope activo.
- **Restauración al Transformar vs Limit Break:** `transform_to()` suma `ki_transform_restore` (`+25..+45 Ki`) únicamente si `not _is_limit_break_running`, para que el Despertar Límite automático de la IA otorgue exclusivamente su `+10 Ki` canónico.
- **Despertar Límite — agencia del jugador:** con `behind_ratio >= 0.40` el jugador **solo desbloquea** la siguiente forma (tier ≤2, candado de líder) y recibe prompt A/X o cintura (`_offer_player_limit_break`); **nunca** auto-`transform_to`. La IA sí llama `trigger_limit_break_transformation` (única fuente; no duplicar en `CombatAIController`). Recheck diferido usa el mismo umbral `0.40`. Climb/match de IA avanza como máximo **+1 tier por tick**.
- **Estados Indefensos Post-Lanzamiento (`VulnerabilityState`):** distinguir `AIRBORNE_LAUNCHED` (intenta Air Brake para pasar a `STABILIZED`) de `CRASHED_STAMPED` (estampado contra suelo/pilar/cordillera, sin despertar aéreo, duración `1.05s–3.40s` pausada durante `HITSTOP`/`DECISION_WINDOW`). El bono `+18 Ki` al estampar (`followup_crash_ki_bonus`) se otorga **como máximo una vez** por lanzamiento (`_crash_bonus_awarded_this_launch`).
- **Física Unificada de Lanzamiento, Choque al Piso y Cero Rebotes (`character_instance.gd`):** `is_pinned_by_crash()` (`CRASHED_STAMPED`, `is_defenseless_crash`, `wall_stick_timer > 0`, `ground_crater_stun_timer > 0`) impide desplazar o relanzar al objetivo tanto en Súpers/Beam Clash como en Martillo/Melee Nv.3/Combo Launch. Cerca del suelo (`SUPER_GROUND_SLAM_HEIGHT = 2.2m`), Martillo y ataques rasantes/descendentes usan `apply_super_ground_slam()` (sin rebote ascendente). Todo vuelo balístico es único (`MAX_BALLISTIC_FLIGHT_SEC = 2.4s`, umbral crash `-6.0 m/s`, frenado seco `knockback_drag = 30.0` y cero `init_vy` pop-up en `start_ragdoll()`).
- `take_hit(..., unblockable=true)` no entra a `block_hit` aunque `is_blocking` esté activo. La Guardia Cruzada de la IA sigue sirviendo para Ki Blast que el perfil no marca como lanzador. Durante bullet-time la física conserva `is_knocked_back` / `is_ballistic_launch`.
- **Desacople total entre `0 Ki` y Zenkai/K.O. + Esencia de Acciones Zenkai:** quedarse sin Ki (`current_ki <= 0`) nunca termina el combate. **Dominio Zenkai** exige Acto III (`current_transformation_index >= 1`, `current_transformation != null and secured_np_threshold_ratio >= 0.50`, o `transformations.is_empty() and secured_np_threshold_ratio >= 0.75` para personajes sin transformaciones como Raditz) + brecha `>= 38%` BP (salida `< 0.25`) y respeta `_revert_zenkai_grace_timer = 6.0s`. **Comeback Zenkai** está limitado a **1× por combate** (`_comeback_zenkai_used`, ventana `25s`, Determinación `1.8s` en Furia, Desvío de Súper o victoria en Beam Clash; fallo consume Comeback con recuperación breve `2.5s` sin recortar BP). Al activar Zenkai se resetean cooldowns de poderes `is_finisher == true`, se garantiza `>= 45 Ki` y los Finishers cargan a `1.6×`. Ningún golpe melee normal (V3/Martillo/Meteoro) ni Súper sin `power.is_finisher == true` llama `trigger_zenkai_match_finish()`; solo los Finishers declarados en `PowerData` (`can_power_trigger_zenkai_ko`) o el *Remate Meteoro Zenkai* (`0 Ki` en Zenkai, con tarjeta dorada dedicada en Follow-Up) sobre rival estampado.
- **Claridad HUD Zenkai (`vr_hud.gd` + `character_instance.gd`):** `get_zenkai_hud_state()` expone progreso hacia Dominio (`>= 22%` brecha o aviso de transformación faltante) sin revelar BP numérico rival; en Zenkai activo el micro-HUD muestra pill de 2 líneas con cuenta regresiva Comeback y pista accionable VR/PC, los slots `is_finisher` conservan `finisher_lv2.png` + insignia dorada `K.O.`, y los Súpers no-Finisher se atenúan.
- **Avisos Centrales de Turno (`DramaticDirector.show_center_prompt`):** pre-alocado en `_build_camera_overlays()` dentro de `XRCamera3D` (`Vector3(0.0, 0.02, -1.08)`, `render_priority = 126..127` máximo permitido por Godot), animado en `real_delta` con `set_ignore_time_scale(true)` y arbitrado por prioridad para no superponer nunca avisos de melee, Follow-Up, Súper entrante, Beam Clash ni Remate Zenkai.
- **HUD solo-jugador + escaneo:** `vr_hud.gd` es micro-HUD de esquina FOV (hex PJ + anillo KI + BP + iconos CD) anclado a `XRCamera3D` vía SubViewport+quad (`no_depth_test`, `render_priority=110`). **Prohibido `CanvasLayer` para HUD de combate en OpenXR** — no se compone en el HMD. Distancia lectura `≈ 0.82m` (no ≥ 1.05); offset FOV abajo-izquierda (`horizontal_offset ≈ -0.20`, no ≤ -0.40). BP/KI del rival **nunca** permanentes; solo vía señal `power_scan_presented` desde Squad 3A.

## Gate de Verificación
```powershell
& "D:\Download\Godot_v4.8-rc3\Godot_v4.8-rc3_win64_console.exe" --headless --xr-mode off --path "d:\Mis Documentos\dbzvr" --quit-after 3
```
