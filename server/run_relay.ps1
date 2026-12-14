param(
    [int]$Port = 8765
)
$godot = "D:\Download\Godot_v4.8-rc3\Godot_v4.8-rc3_win64_console.exe"
$project = "d:\Mis Documentos\dbzvr"

Write-Host "[DBZVR] Iniciando Servidor Relay WebSocket (Salas por codigo 4 letras) en puerto $Port..." -ForegroundColor Cyan
& $godot --headless --xr-mode off --path $project --script "res://server/relay_server.gd" -- "--port=$Port"
