---
name: godot-meta-toolkit
description: Integración y automatización del Godot Meta Toolkit para servicios de Meta Quest (IAP, Logros, Leaderboards, Amigos, etc.)
---

# Godot Meta Toolkit Skill

Este skill permite automatizar la configuración y el uso del [Godot Meta Toolkit](https://godot-sdk-integrations.github.io/godot-meta-toolkit/index.html) en proyectos de Godot 4.

## Cuándo usar este skill
- El usuario quiere integrar servicios de Meta (Oculus) en su juego VR.
- Se necesita configurar la inicialización del SDK (`MetaPlatformSDK`).
- Se requiere verificar la "entitlement" (propiedad del juego) del usuario.
- El usuario pide implementar Logros (Achievements), Tablas de Clasificación (Leaderboards) o Compras In-App (IAP).
- Se necesita obtener información del perfil de usuario de Meta o su lista de amigos.

## Conceptos Clave
- **MetaPlatformSDK**: El Singleton principal y punto de entrada.
- **Async Pattern**: Casi todas las llamadas son asíncronas. Se debe usar `await ... .completed`.
- **MetaPlatformSDK_Message**: El objeto de respuesta que contiene `data` o `error`.

## Instrucciones para Antigravity

### 1. Inicialización
Para inicializar el SDK, inyecta un nodo Autoload o un script en el `SceneTree` con el siguiente patrón:

```gdscript
func initialize_meta(app_id: String):
    var result = await MetaPlatformSDK.initialize_platform_async(app_id).completed
    if result.is_error():
        printerr("Error Meta SDK: ", result.error)
        return false
    return true
```

### 2. Verificación de Entitlement
Es obligatorio para publicar en la tienda de Meta.

```gdscript
func check_entitlement():
    var result = await MetaPlatformSDK.entitlement_get_is_viewer_entitled_async().completed
    if result.is_error():
        # El usuario no es dueño legal de la app
        get_tree().quit() 
```

### 3. Manejo de Usuarios y Amigos
```gdscript
func get_meta_friends():
    var result = await MetaPlatformSDK.user_get_logged_in_user_friends_async().completed
    if !result.is_error():
        for friend in result.data: # result.data es un MetaPlatformSDK_UserArray
            print(friend.display_name)
```

## Automatización con MCP
Usa las herramientas de MCP para:
1. **Crear Scripts**: Generar `MetaManager.gd` y adjuntarlo a un nodo en la escena raíz.
2. **Configurar Project Settings**: Asegurarse de que los permisos de Android (Internet) estén activos.
3. **Inyectar Nodos**: Crear nodos de tipo `MetaPlatformSDK` si el plugin los requiere en el árbol.

## Estructura de Datos (Referencia Rápida)
- `MetaPlatformSDK_User`: `display_name`, `id`, `image_url`, `presence`, `presence_status`.
- `MetaPlatformSDK_Message`: `is_error()`, `get_error()`, `data`.

## Tips de Diseño
- Siempre usa `await` para evitar bloqueos.
- Maneja los errores de red y de autenticación de forma elegante (popups en VR).
- Si el usuario no proporciona un `App ID`, pídeselo o usa un placeholder descriptivo `<YOUR_APP_ID>`.
