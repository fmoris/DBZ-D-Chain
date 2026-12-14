# DBZ: D-Chain — Servidor Relay Online (Salas por Código de 4 Letras)

Incluye **2 servidores idénticos** con el mismo protocolo JSON:
1. **`server/node_relay/` (Recomendado para la nube gratis en Render.com — 0 tarjeta, SSL `wss://` automático).**
2. **`server/relay_server.gd`** (Godot headless, 0 dependencias externas para pruebas locales).

---

## 1. Desplegar GRATIS en Render.com (3 minutos, sin tarjeta)
1. Crea cuenta gratuita en <https://render.com> (inicia sesión con GitHub).
2. Haz clic en **New + ➔ Web Service** y selecciona tu repositorio `DBZ-D-Chain` (rama `feature/title-screen-ki-menu` o `develop`).
3. Configura:
   - **Root Directory:** `server/node_relay`
   - **Runtime:** `Node`
   - **Build Command:** `npm install`
   - **Start Command:** `npm start`
   - **Instance Type:** `Free`
4. Haz clic en **Create Web Service**. Render te dará una URL como `https://dbz-d-chain-relay.onrender.com`.
5. Cambia `DEFAULT_RELAY_URL` en [NetworkManager.gd](file:///d:/Mis%20Documentos/dbzvr/scripts/net/NetworkManager.gd) a:
   ```gdscript
   const DEFAULT_RELAY_URL: String = "wss://dbz-d-chain-relay.onrender.com"
   ```
   *(Nota: en el plan Free de Render el servidor se duerme tras 15 min sin jugadores; la primera sala tarda ~25s en despertarlo y luego va fluido).*

---

## 2. Probar en local (PC)
```powershell
# Terminal 1: arrancar el servidor Relay local (o DBZ_Launcher.bat -> Opción 7)
& "d:\Mis Documentos\dbzvr\server\run_relay.ps1" -Port 8765

# Ventana 1 y 2: abrir DBZ_Launcher.bat -> Opción 1 (Inicio)
# Jugador 1: Jugar Online -> Elegir PJ -> Crear Sala Online (muestra código gigante de 4 letras)
# Jugador 2: Jugar Online -> Elegir PJ -> Unirse por Código -> ingresar las 4 letras
```
