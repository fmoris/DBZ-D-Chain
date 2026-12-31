---
name: godot-xr-gesture-trie
description: Motor gestual Trie-State-Machine nativo en Godot 4.6 para detección biométrica y concatenación de habilidades VR libre de mandos.
---

# Godot XR Gesture Trie (Trie-State-Machine)

Este skill define la arquitectura, flujos de transición y mejores prácticas de programación para el motor de reconocimiento gestual tridimensional de **DBVR** en **Godot Engine 4.6**, diseñado específicamente para operar sin mandos convencionales (Hand Tracking puro).

---

## 📐 1. Arquitectura Técnica

El sistema se basa en un **Trie de Gestos (Árbol de Prefijos)** modelado de forma ligera en GDScript a través de **Diccionarios Anidados**. Esto permite concatenar poses intermedias (*inicializadores*) que deciden la técnica final (*disparador*) en su último movimiento, evitando solapamientos y falsos positivos.

### 🧠 Estructura de Datos en GDScript (Estructura de Referencia)
```gdscript
var gesture_tree = {
	# Paso 1: Manos cruzadas en el pecho/boca
	"CROSS_ARMS_MOUTH": {
		# Paso 2: Ambas manos cerradas en la cadera -> Carga Ki
		"HANDS_CLOSED_HIP": {
			"action_trigger": "recarga_ki"
		},
		# Paso 2: Dedos en la frente -> Bengala Solar / Taiyoken
		"FINGERS_FOREHEAD": {
			"action_trigger": "taiyoken"
		}
	},
	# Paso 1: Brazo estirado con la palma abierta
	"ARM_STRETCHED_OPEN": {
		# Paso 2: Empuje veloz direccional -> Ki Blast
		"FAST_THRUST": {
			"action_trigger": "ki_blast"
		}
	}
}
```

---

## 🔄 2. Máquina de Estados y Flujos

El control del Trie se rige por un bucle de tres estados gobernado por las siguientes variables miembro de clase:

*   `var current_node: Dictionary = gesture_tree` (Puntero al nodo actual)
*   `var gesture_timer: float = 0.0` (Contador de tiempo transcurrido entre pasos)
*   `const GESTURE_TIMEOUT: float = 1.6` (Segundos máximos permitidos entre gestos)

```mermaid
graph TD
    IDLE[IDLE: Espera Gesto Inicial] -->|Gesto Válido| INIT[Fase Intermedia: Paso 1 Activado]
    INIT -->|Paso 2 Válido| DISPARO[Lanzar Habilidad]
    DISPARO -->|Forzar IDLE| IDLE
    INIT -->|Timeout > 1.6s| CANCEL[Cancelación / Romper Concentración]
    INIT -->|Gesto Inválido| CANCEL
    CANCEL -->|Forzar IDLE| IDLE
```

### 📝 Algoritmo de Transiciones (GDScript)
```gdscript
func process_gesture(gesture_name: String) -> void:
	if gesture_name in current_node:
		# 1. Avanzar en el árbol
		current_node = current_node[gesture_name]
		gesture_timer = 0.0
		
		# 2. ¿Es una habilidad disparada?
		if current_node.has("action_trigger"):
			var skill = current_node["action_trigger"]
			trigger_skill(skill)
			# Forzar el retorno a IDLE inmediatamente
			reset_to_idle()
	else:
		# 3. Gesto erróneo o incompatible -> Cancelación Instantánea
		cancel_current_action()

func cancel_current_action() -> void:
	if current_node != gesture_tree:
		print("[GESTURE] ¡Gesto cancelado! Concentración interrumpida.")
		# Emitir señales o feedback en el HUD 3D de fallo si es necesario
		reset_to_idle()

func reset_to_idle() -> void:
	current_node = gesture_tree
	gesture_timer = 0.0
```

---

## 📈 3. Guía de Escalabilidad (Añadir Nuevas Técnicas)

Para registrar una nueva habilidad en el Trie, debes seguir estos tres pasos secuenciales:

### Paso A: Registrar el Gesto Biométrico
Define la firma física en tu script de análisis de poses (por ejemplo, en `xr_setup.gd` o `GesturePhaseTree.gd`) analizando las articulaciones canónicas de OpenXR:
*   **Kamehameha:** Brazo estirado hacia atrás en cadera con manos unidas (`distancia_muñecas < 0.1m`) -> Empuje frontal rápido a dos manos con palmas abiertas (`velocidad > 2.5m/s`).
*   **Final Flash (Resplandor Final):** Brazos estirados en cruz lateral (`BRAZOS_EN_CRUZ`) -> Manos unidas al frente con palmas enfrentadas (`MANOS_UNIDAS_FRENTE`).

### Paso B: Inyectar en el Diccionario Anidado
Agrega las ramas en el Trie de gestos correspondientes. Por ejemplo, para incorporar el **Kamehameha**:
```gdscript
	"KAMEHAMEHA_CHARGE": {
		"KAMEHAMEHA_FIRE": {
			"action_trigger": "kamehameha"
		}
	}
```

### Paso C: Mapear la Señal y el HUD
Conecta el nuevo disparador en `vr_hud.gd` para descontar el consumo de Ki correspondiente y emitir destellos de VFX premium personalizados.

---

## 🛠️ 4. Depuración y Resolución de Problemas (Troubleshooting)

### 1. Parpadeo de Tracking (Falsas Cancelaciones)
*   **Problema:** El sensor óptico pierde de vista los dedos por una fracción de segundo al mover los brazos muy rápido, disparando una cancelación accidental del Trie.
*   **Solución:** Introduce un **Buffer de Gracia de 3 frames** antes de decretar una cancelación de pose. Si el tracking regresa en menos de 3 cuadros de física, conserva la fase intermedia del Trie.

### 2. Invariancia Biométrica Corporal
*   **Regla de Oro:** Jamás utilices coordenadas absolutas respecto al piso de la escena. Traduce todas las posiciones de las manos como vectores **locales y relativos a la posición y orientación de `XRCamera3D`** (la cabeza del jugador). Esto asegura paridad de detección tanto para jugadores muy altos, muy bajos, o jugando sentados.

### 3. Registro de Técnicas Especiales en el Trie y Matcher
*   **Problema:** Al intentar usar técnicas especiales (ej. Kamehameha, Genkidama), el gesto no se inicia y el sistema de fases se mantiene en IDLE.
*   **Solución:** Asegurar que todos los estados del árbol gestual estén registrados en el diccionario `gesture_tree` raíz, e inyectados en la lógica del matcher `_match_gesture()`. Para ataques de carga especial:
    1. Registrar las ramas inicializadora (`KAMEHAMEHA_CHARGE`) y disparadora (`KAMEHAMEHA_FIRE`) en `gesture_tree`.
    2. Modificar `_match_gesture()` para priorizar el retorno de estos estados (poniéndolos al principio de la función) evitando conflictos con gestos comunes de recarga de Ki o disparos rápidos.

### 4. Invariancia de Escala del Personaje (Scale-Invariance)
*   **Problema:** Al escalar el origen VR (`XROrigin3D`) para diferentes personajes (ej. Goku scale 1.0, Vegeta scale 0.94), el tracker de OpenXR contrae las posiciones espaciales globales en metros. Esto hace que un jugador con un avatar pequeño deba separar sus manos a distancias físicas inalcanzables en su cuerpo real para activar gestos de separación, o estirar los brazos a longitudes no naturales.
*   **Solución:** Normalizar las coordenadas locales `pos_local` y velocidades `speed_val` de las manos dividiéndolas por la escala `Y` de la base del tracker (`origin_scale_y` del `XROrigin3D`).
    `pos_local = pos_local / origin_scale_y`
    `speed_val = (dist_global / scale_adj) / delta`
    Esto garantiza que todas las clasificaciones espaciales de altura, profundidad, lateralidad y velocidad dependan de la envergadura del cuerpo del jugador en escala real (1.0).

### 5. Resiliencia ante Pérdidas del Sensor Óptico (Quest 3 Hand Tracking)
*   **Problema:** Movimientos explosivos y rápidos (como empujar las manos hacia el frente para Ki Blast o separar los puños para Melee) causan caídas de frames en el tracker óptico del Quest 3. Si la transición final del gesto exige un umbral de velocidad lineal, el ataque falla porque la velocidad del tracker se inicializa en `0.0` al recuperar la señal.
*   **Solución:**
    1. **Eliminar requisitos de velocidad en transiciones finales críticas:** Para la fase 2 de Melee (`MELEE_PUNCH`), remover el chequeo de velocidad de separación (`hands_sep_speed`) y basarlo 100% en superar un umbral de distancia física de separación.
    2. **Reducir distancias físicas a niveles ergonómicos:** Bajar el umbral de separación de puños de `35cm` a `30cm`. Esto reduce el recorrido requerido de los brazos, previniendo que las manos salgan del campo visual (FOV) de las cámaras de tracking del visor.
    3. **Remover chequeos estrictos de dedos en gestos de una mano:** Dado que el Ki Blast es la única técnica que usa un solo brazo extendido al frente, remover el chequeo de mano abierta y permitir cualquier pose que no sea un puño cerrado (`shape != "CLOSED"`). Esto previene que el ruido óptico en los dedos obstruya la carga del proyectil.

