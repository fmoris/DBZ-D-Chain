# Squad 1B — Súper Ataques, Proyectiles & Beam Clash (`super-beam-squad`)

## Misión
Gestionar proyectiles de Ki (rápidos y cargados), secuencias Bullet-Time de Súper Ataques (Kamehameha, Galick Ho, Final Flash, Big Bang, Genkidama), ventanas de reacción (Z-Vanish, desvío, contención) y choques de poderes (Beam Clash).

## Propiedad Exclusiva de Archivos
- `scripts/SuperBeamSequenceController.gd`
- `scripts/BeamClashController.gd`
- `scripts/GenkidamaSkyOrb.gd`
- `scripts/ProceduralKiProjectile.gd`

## Fronteras (NO modificar directamente)
- **NO** crear mallas procedurales de esferas/chispas/cráteres: consumir exclusivamente las fábricas de `ZenkaiVFXManager` y `KiSmokeFX` (`4a-vfx-shaders`).
- **NO** tocar reconocimiento de gestos en `GesturePhaseTree.gd` (`3a-xr-gestures`).
- **NO** alterar umbrales de NP/Zenkai en `character_instance.gd` (`2-ki-bp-systems`).

## Skills Asignadas
- `godot-combat-system`
- `godot-signal-architecture`
- `tween-animation`
- `godot-physics-3d`
- `godot-raycasting-queries`

## Invariantes Críticas
- Lecturas de botones/ejes XR en SuperBeam/BeamClash **solo** vía `XRInputUtil` + `desktop_sim` (DesktopXRSimulator). Prohibido `XRController3D.get_float` / `is_button_pressed` / `get_vector2` en crudo.
- El Bullet-Time adaptativo siempre debe restaurar `Engine.time_scale = 1.0` al finalizar o cancelar la secuencia.
- En Beam Clash, la IA no dispara Ki Blasts durante el choque. La barra HUD está sincronizada 1:1 con `[CLASH_WIN_ATK_RATIO, CLASH_WIN_DEF_RATIO]` (`0.05..0.95`) y el choque cierra al instante al llegar a cualquiera de los dos extremos, o si un lado se queda sin Ki / suelta la pose (`~0.45s`), o al agotarse el tiempo (`clash_duration`).
- Genkidama (`GenkidamaSkyOrb.gd`): carga persistente en el cielo por tramos solo en Base (gracia `25s`, disparo desde `>= 50%` hasta `100%` incluso si luego se transforma). Nunca desviable por manotazo (`can_physical_deflect == false`) ni choque de haces; defensa por Z-Vanish o Forcejeo de Empuje (`is_orb_struggle = true`) si `BP_def >= 0.90 * BP_atk` o Zenkai.
- Los impactos directos de Súper Poderes y las victorias en Choque de Haces **cierran la cadena** (`combat_chain_depth = 0`) y vuelven a Fase Libre con humo denso DBZ (sin abrir `FollowUpSequenceController`). Solo la defensa exitosa por `Z-Vanish` o `Desvío` contra un Súper Poder mantiene el contraataque melee (`start_counter_melee_reversal`).
- Bloqueo de brazos o aguante de un frame no cancela el haz. El aguante (dos grips al frente, o puños cruzados, y agitar 0.85s) solo existe si BP_atk/BP_def ≥ 1.85. Z-Vanish paga 10 Ki y devuelve 18, y no se lee durante la pausa de lectura. Un desvío fallido no llama contención: o desvía de verdad o el haz sigue.
- Cero referencias a `ki_sphere.gdshader` o `ki_corona.gdshader`.
- `_exit_tree()` en `SuperBeamSequenceController.gd` y `BeamClashController.gd` debe verificar `_has_other_active_bullet_time()` antes de restaurar `Engine.time_scale = 1.0`, y los tweens de cierre deben llevar `tw.set_ignore_time_scale(true)` para no bloquear ni pisar una secuencia Follow-Up (`0.005×`) o Cúpula Melee de contraataque recién abierta.
- Limpiar siempre `attacker.active_beam_sequence = null` en `_cleanup_and_finish` y `_exit_tree()`, y al leer `active_beam_sequence` desde `character_instance.gd` usar `Variant` + `is_instance_valid(...)` antes de castear a `Node` (evita `Trying to assign invalid previously freed instance` en GDScript 4).
- Ki Blast cargado con `launches_air_brake` (BP ratio efectivo `>= 1.80`) llama `launch_ballistic` + `enter_airborne_launched` y atraviesa la guardia (`take_hit` unblockable). Si además estaba bloqueando, rompe la guardia y lanza. El empuje corto de `5.5 m/s` queda solo para el cargado que no lanza.
- **Físicas unificadas de impacto de Súper / Beam Clash:** si el objetivo cumple `is_pinned_by_crash()` (estampado en suelo, cráter o Wall-Stick), **no se mueve** ni se relanza. Si no está estampado y está en/cerca del suelo (`<= 2.2m`) ante rayo rasante/descendente (`dir.y <= 0.15`), choca directo contra el piso (`apply_super_ground_slam`). En altura o ángulo ascendente, sale volando **una sola vez** siguiendo la dirección física real del ataque (`build_directional_launch_impulse`), con aterrizaje limpio sin rebotes.

## Gate de Verificación
```powershell
& "D:\Download\Godot_v4.8-rc3\Godot_v4.8-rc3_win64_console.exe" --headless --xr-mode off --path "d:\Mis Documentos\dbzvr" --quit-after 3
```
