param(
    [switch]$Title,
    [switch]$Arena,
    [switch]$Play,
    [switch]$Kami,
    [switch]$ZenkaiTest,
    [switch]$ZenkaiExplosion,
    [switch]$ZenkaiMeteor,
    [switch]$MeleeHud,
    [switch]$KiAura,
    [switch]$NetHost,
    [string]$NetJoin = "",
    [switch]$NetCreateRoom,
    [string]$NetRoom = "",
    [string]$NetRelay = "",
    [int]$NetPort = 7777,
    [string]$NetChar = "",
    [string]$Resolution = "1440x820"
)
$godot = "D:\Download\Godot_v4.8-rc3\Godot_v4.8-rc3_win64_console.exe"
$project = "d:\Mis Documentos\dbzvr"

$netUserArgs = @()
if ($NetHost) { $netUserArgs += "--net-host" }
if (-not [string]::IsNullOrWhiteSpace($NetJoin)) { $netUserArgs += "--net-join=$NetJoin" }
if ($NetCreateRoom) { $netUserArgs += "--net-create-room" }
if (-not [string]::IsNullOrWhiteSpace($NetRoom)) { $netUserArgs += "--net-room=$NetRoom" }
if (-not [string]::IsNullOrWhiteSpace($NetRelay)) { $netUserArgs += "--net-relay=$NetRelay" }
if ($NetPort -ne 7777) { $netUserArgs += "--net-port=$NetPort" }
if (-not [string]::IsNullOrWhiteSpace($NetChar)) { $netUserArgs += "--net-char=$NetChar" }

if ($Title) {
    Write-Host "[DBZVR] Pantalla de Inicio VR 3D (MasterPieces Forge -> Fan-Made -> Menu Ki Blast -> Character Select)..." -ForegroundColor Magenta
    Write-Host "  Click/Espacio=saltar splash | Mouse=apuntar | LMB/RMB=Disparar Ki Blast a las opciones" -ForegroundColor Gray
    & $godot --xr-mode off --path $project --resolution $Resolution "res://title_screen.tscn"
} elseif ($ZenkaiTest -or $ZenkaiExplosion -or $ZenkaiMeteor) {
    $zFlag = if ($ZenkaiMeteor) { "--zenkai-meteor" } elseif ($ZenkaiExplosion) { "--zenkai-explosion" } else { "--zenkai-test" }
    $sceneArg = if ($Kami) { "res://kami_lookout_arena.tscn" } else { "res://cell_games_arena.tscn" }
    Write-Host "[DBZVR] DEMO AUTOMATICA ZENKAI ($zFlag) — Super Vegeta + Dominio Zenkai + disparo automatico..." -ForegroundColor Yellow
    & $godot --xr-mode off --path $project --resolution $Resolution $sceneArg -- $zFlag
} elseif ($Arena -or $Play -or $NetHost -or -not [string]::IsNullOrWhiteSpace($NetJoin) -or $NetCreateRoom -or -not [string]::IsNullOrWhiteSpace($NetRoom)) {
    $sceneArg = if ($Kami) { "res://kami_lookout_arena.tscn" } else { "res://cell_games_arena.tscn" }
    Write-Host "[DBZVR] PC Play/Test — Arena de Combate (Desktop $Resolution, --xr-mode off)..." -ForegroundColor Cyan
    if ($netUserArgs.Count -gt 0) {
        Write-Host "  ONLINE ARGS: $($netUserArgs -join ' ')" -ForegroundColor Green
    }
    Write-Host "  Controles: Mouse=mira (sin auto-aim) | WASD=mover | Space/C=subir/bajar | Shift+WASD=Vanish | Ctrl=Bloqueo X | Q/E=Desvio" -ForegroundColor Gray
    Write-Host "  LMB/RMB=Ki Blast / Brazos Melee | 1-5=Mantener cargar/Soltar lanzar | R=Ki | Z/X=Transf +/- | T=Scan | F=Melee/Zenkai | F1=HUD" -ForegroundColor Gray
    Write-Host "  (zenkai_showcase es solo VFX/calibracion; combate = -Arena / -Play)" -ForegroundColor DarkYellow
    if ($netUserArgs.Count -gt 0) {
        & $godot --xr-mode off --path $project --resolution $Resolution $sceneArg -- @netUserArgs
    } else {
        & $godot --xr-mode off --path $project --resolution $Resolution $sceneArg
    }
} elseif ($Kami) {
    Write-Host "[DBZVR] PC Play/Test — Palacio de Kami (Zenkai 10_map, Desktop $Resolution, --xr-mode off)..." -ForegroundColor Cyan
    Write-Host "  Controles: Mouse=mira (sin auto-aim) | WASD=mover | Space/C=subir/bajar | Shift+WASD=Vanish | Ctrl=Bloqueo X | Q/E=Desvio" -ForegroundColor Gray
    & $godot --xr-mode off --path $project --resolution $Resolution "res://kami_lookout_arena.tscn"
} elseif ($MeleeHud) {
    Write-Host "[DBZVR] Abriendo Selector Interactivo de HUD Melee ($Resolution)..." -ForegroundColor Cyan
    & $godot --xr-mode off --path $project --resolution $Resolution "res://melee_hud_preview.tscn"
} elseif ($KiAura) {
    Write-Host "[DBZVR] Abriendo Probador de Transparencia de Aura de Ki ($Resolution)..." -ForegroundColor Cyan
    Write-Host "  Teclas 1-6: Grados de transparencia | V: 1ra/3ra persona | Arrastra mouse: mirar" -ForegroundColor Gray
    & $godot --xr-mode off --path $project --resolution $Resolution "res://ki_aura_preview.tscn"
} else {
    Write-Host "[DBZVR] Abriendo Zenkai Showcase & Calibrador de Huesos ($Resolution)..." -ForegroundColor Green
    Write-Host "  Base actual: assets/animations/zenkai/skeleton_axis_calibration.json" -ForegroundColor Yellow
    Write-Host "  Calibrados : LeftArm / RightArm (Adelante, Abajo, Arriba)" -ForegroundColor Gray
    Write-Host "  Pendientes : LeftForeArm/RightForeArm (Codos), LeftHand/RightHand (Munecas), LeftUpLeg/RightUpLeg + LeftLeg/RightLeg (Piernas)" -ForegroundColor Gray
    & $godot --xr-mode off --path $project --resolution $Resolution "res://zenkai_showcase.tscn"
}
