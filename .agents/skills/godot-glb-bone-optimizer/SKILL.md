---
name: godot-glb-bone-optimizer
description: >
  Optimiza y estandariza los nombres de los huesos de cualquier modelo 3D (ej: MMD, FBX, DBFZ) directamente a nivel binario en formato GLB para que puedan ser mapeados en Godot como humanoides o usados por el sistema gestual (GSS), preservando de forma 100% fiel e idéntica las poses locales y globales de reposo del modelo original y previniendo colapsos o estiramientos de malla.
---

# Godot GLB Bone Optimizer Skill

Esta habilidad proporciona una metodología y scripts reutilizables para optimizar y renombrar los esqueletos de los personajes 3D en formato `.glb` sin pasar por el importador/exportador de Blender. Esto soluciona de raíz el problema de la deformación de mallas (los hombros colapsados hacia el origen) al animar modelos cuyas articulaciones originales tienen traslaciones locales complejas pero cabezas de huesos en `(0, 0, 0)`.

---

## 📖 El Problema de la Optimización con Blender (Causa Raíz)

Muchos rigs extraídos de motores de juegos (como los de *Dragon Ball FighterZ* o modelos MMD) tienen huesos estructurados de una manera especial:
1.  En Blender, las cabezas de los huesos (`EditBones`) se colocan en `(0, 0, 0)`.
2.  La posición real de la articulación (como el hombro o el codo) está determinada por una traslación local (`translation`) en el nodo del archivo glTF.
3.  Al importar el modelo a Blender, renombrar los huesos y volver a exportarlo como GLTF/GLB, Blender recalcula los offsets basándose en sus `EditBones`. Al estar en `(0,0,0)`, el archivo exportado tiene traslaciones que colapsan el esqueleto de reposo (`rest pose`) de Godot en el origen global.
4.  Cuando Godot reproduce una animación, deforma la malla jalando los vértices desde el hombro real hacia el origen `(0, 0, 0)`, causando estiramientos catastróficos.

---

## 🛠️ La Solución: Modificación Directa en el Bloque JSON

La solución definitiva consiste en **parchear directamente el JSON embebido en el archivo binario `.glb`**. En la especificación glTF:
*   Los nombres de los huesos son simplemente las propiedades `name` de los objetos en el array `nodes`.
*   El mapeado de la malla con el esqueleto (pesado de vértices / skinning) en glTF se realiza a nivel de **índices de nodos**, no por nombre.
*   Por lo tanto, **si renombramos el campo `name` en el JSON binario del GLB, el pesado de vértices y las transformaciones locales de traslación, rotación y escala se mantienen 100% intactas y fieles a las originales**.

---

## 🐍 Script Reutilizable: `direct_glb_optimizer.py`

Guarda el script [direct_glb_optimizer.py](file:///d:/openclaw/workspace/DBVR/.agents/skills/godot-glb-bone-optimizer/scripts/direct_glb_optimizer.py) en tu caja de herramientas. Se puede ejecutar desde cualquier terminal Python:

```bash
python direct_glb_optimizer.py --input personaje.glb --output personaje_optimized.glb --mapping mapping.json
```

---

## 🚀 Workflow de Optimización para Nuevos Personajes

Cuando el usuario agregue un nuevo personaje (por ejemplo, Piccolo, Frieza o Cell):

### Paso 1: Mapear los Nombres del Esqueleto
Abre el personaje en Godot en modo Generic, inspecciona su esqueleto y crea una lista de los nombres de los huesos originales que deseas renombrar a la nomenclatura estándar de Godot:

| Estándar de Godot (Humanoid) | Ejemplos de Sufijos Originales |
| :--- | :--- |
| `Root` | `_rootJoint`, `Root` |
| `Hips` | `WAIST_04`, `_0126` |
| `LeftUpLeg`, `RightUpLeg` | `THIGH_L_05`, `_0127`, `_0131` |
| `LeftLeg`, `RightLeg` | `CLANK_L_06`, `_0128`, `_0132` |
| `LeftShoulder`, `RightShoulder` | `CLAVICLE_L_0167`, `_0141`, `_0156` |
| `LeftArm`, `RightArm` | `SHOULDER_L_0174`, `_0142`, `_0157` |
| `LeftForeArm`, `RightForeArm` | `ELBOW_L_0175`, `_0143`, `_0158` |
| `LeftHand`, `RightHand` | `WRIST_L_0176`, `_0144`, `_0159` |

### Paso 2: Crear el JSON de Mapeo
Crea un archivo temporal `mapping.json` que asocie los nombres/sufijos con los nombres estándar, o utilízalo directamente en un script Python rápido.

### Paso 3: Ejecutar la Optimización Binaria
Corre el optimizador binario para generar el archivo `_optimized.glb` directamente en la carpeta `res://assets/models/` de tu proyecto de Godot.

### Paso 4: Forzar Reimportación en Godot
Ejecuta el script editor `temp_reimport.gd` en Godot para reimportar el modelo, o simplemente haz foco en el motor para que lo haga solo.

### Paso 5: Validar Poses de Reposo
Lanza el script de comparación `temp_compare_skeletons.gd` en Godot para verificar que las poses globales de reposo de los hombros y brazos del modelo optimizado coinciden milimétricamente con el original.

---

## 🎬 Sistema de Animación para Pruebas en Vivo (`TempVerifierNode`)

Para previsualizar las mallas deformándose en tiempo real dentro de la vista 3D del editor de Godot, asocia el script [temp_verifier_node.gd](file:///D:/Mis%20Documentos/dbzvr/temp_verifier_node.gd) al esqueleto usando el disparador [temp_run_animator.gd](file:///D:/Mis%20Documentos/dbzvr/temp_run_animator.gd). Esto te permitirá ver el movimiento del personaje en vivo y confirmar que no hay distorsión en la malla antes de entrar a VR.

---

## ⚠️ Troubleshooting: Evitando Errores de Índice -1 en Animaciones del Editor

### 1. Error `Index p_bone = -1 is out of bounds`
*   **Problema**: La consola del editor se inunda con errores del tipo `ERROR: scene/3d/skeleton_3d.cpp:568 - Index p_bone = -1 is out of bounds`.
*   **Causa**: El script inyector de animación en caliente busca todo esqueleto con el nombre del personaje e intenta instanciar el animador. En esqueletos originales sin optimizar, los nombres de los huesos están corruptos/Unicode, por lo que `skeleton.find_bone()` para huesos como `RightHand` devuelve `-1`. Si el script intenta llamar a `skeleton.get_bone_global_pose(hand_idx)` usando `-1`, el motor falla.
*   **Solución**:
    *   **Validación de Huesos Críticos**: En la función `_ready()` de tu script animador, valida de forma proactiva si los huesos críticos requeridos devuelven `-1`.
    *   **Auto-destrucción Segura**: Si algún hueso devuelve `-1`, desactiva el procesamiento con `set_process(false)`, cambia la variable de control `active = false`, imprime una advertencia y llama a `queue_free()` de inmediato.
    *   **Evitar Claves de Entrada `-1`**: En funciones como `define_target_poses()`, envuelve las asignaciones en un bloque condicional `if bone_idx != -1:` para evitar poblar diccionarios de poses con claves `-1`.

### 2. Los cambios en el script de animación no se reflejan al re-ejecutar en el Editor
*   **Problema**: Modificas el código de `temp_big_bang_verifier.gd` o similar, vuelves a correr el inyector, pero Godot sigue ejecutando la versión vieja con errores.
*   **Causa**: Godot almacena en caché los scripts cargados en memoria a través de `load()`.
*   **Solución**: En el script del inyector (`temp_run_big_bang.gd`), carga el script de animación ignorando explícitamente la caché del motor:
    ```gdscript
    verifier.set_script(ResourceLoader.load("res://temp_big_bang_verifier.gd", "", ResourceLoader.CACHE_MODE_IGNORE))
    ```
    Y ejecuta el inyector en el editor cargándolo de la misma manera:
    ```gdscript
    ResourceLoader.load("res://temp_run_big_bang.gd", "", ResourceLoader.CACHE_MODE_IGNORE).new()._run()
    ```

### 3. Error `previously freed` al detener animaciones o limpiar nodos
*   **Problema**: Al correr scripts de limpieza o recargar la escena, la consola se inunda con errores como `Invalid access to property or key 'global_transform' on a base object of type 'previously freed'`.
*   **Causa**: Al remover el nodo padre de la animación del esqueleto, su ciclo de destrucción (`_exit_tree()`) puede encolar los sub-nodos (como la esfera de Ki o efectos visuales) para su liberación (`queue_free()`). Sin embargo, en el ciclo de vida del frame en el editor, `_process()` del nodo padre puede recibir una llamada final justo antes de ser removido completamente, intentando acceder a los sub-nodos que ya se encuentran en estado liberado.
*   **Solución**: Envuelve siempre los accesos y liberaciones de sub-nodos en un bloque de control usando `is_instance_valid()`:
    *   Al inicio de `_process(delta)`: `if not is_instance_valid(ki_sphere): return`
    *   En `_exit_tree()`: `if is_instance_valid(ki_sphere): ki_sphere.queue_free()`


