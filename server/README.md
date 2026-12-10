# DBZ: D-Chain — Servidor Relay Online (Salas por Código de 4 Letras)

Micro-servidor WebSocket sin dependencias externas escrito en GDScript (`server/relay_server.gd`) para conectar dos jugadores (**Quest 3 ↔ Quest 3**, **PC ↔ PC** o **Quest 3 ↔ PC**) a través de Internet sin abrir puertos en el router.

## 1. Probar en local (PC)
```powershell
# Terminal 1: arrancar el servidor Relay
& "d:\Mis Documentos\dbzvr\server\run_relay.ps1" -Port 8765

# Terminal 2: Jugador 1 (crea sala e imprime el código de 4 letras, ej. K7P2)
& "d:\Mis Documentos\dbzvr\run_desktop_preview.ps1" -Arena -NetCreateRoom -NetRelay "ws://127.0.0.1:8765" -NetChar GOKU

# Terminal 3: Jugador 2 (entra con el código impreso por Terminal 2)
& "d:\Mis Documentos\dbzvr\run_desktop_preview.ps1" -Arena -NetRoom K7P2 -NetRelay "ws://127.0.0.1:8765" -NetChar VEGETA
```

## 2. Probar en LAN directa (sin Relay)
```powershell
# Jugador 1 (Host)
& "d:\Mis Documentos\dbzvr\run_desktop_preview.ps1" -Arena -NetHost -NetChar GOKU

# Jugador 2 (Cliente en la misma PC o en otra PC/Quest de la red)
& "d:\Mis Documentos\dbzvr\run_desktop_preview.ps1" -Arena -NetJoin 127.0.0.1 -NetChar VEGETA
```

## 3. Desplegar en la nube (para jugar con alguien en otra casa/país)
1. Sube `server/relay_server.gd` a un VPS Linux (Oracle Cloud Free Tier, Fly.io, Railway o Hetzner) con el binario `Godot_v4.8_linux.x86_64`.
2. Ejecuta:
   ```bash
   ./Godot_v4.8_linux.x86_64 --headless --script relay_server.gd -- --port=8765
   ```
3. Configura la URL `ws://TU_IP_O_DOMINIO:8765` (o `wss://...` detrás de Caddy/Nginx) en `NetworkManager.DEFAULT_RELAY_URL` o pásala con `-NetRelay`.
