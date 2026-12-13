param(
    [switch]$DryRun
)

$ErrorActionPreference = "Continue"

$ProjectDir  = "d:\Mis Documentos\dbzvr"
$GodotCli    = "D:\Download\Godot_v4.8-rc3\Godot_v4.8-rc3_win64_console.exe"
$AdbExe      = "D:\androidSdk\platform-tools\adb.exe"
$PreviewPs1  = Join-Path $ProjectDir "run_desktop_preview.ps1"
$BuildApkPs1 = Join-Path $ProjectDir "build_apk.ps1"
$BuildExePs1 = Join-Path $ProjectDir "build_exe.ps1"
$RelayPs1    = Join-Path $ProjectDir "server\run_relay.ps1"
$BuildsDir   = Join-Path $ProjectDir "builds"
$Changelog   = Join-Path $ProjectDir "assets\changelog.json"

function Get-ProjectBannerInfo {
    $branch = (& git -C $ProjectDir rev-parse --abbrev-ref HEAD 2>$null)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($branch)) { $branch = "(desconocida)" }
    $ver = "(sin changelog)"
    if (Test-Path $Changelog) {
        try {
            $cl = Get-Content -Path $Changelog -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($cl -and $cl.current_version) { $ver = [string]$cl.current_version }
        } catch {}
    }
    return @{ Branch = $branch; Version = $ver }
}

function Show-Header {
    Clear-Host
    $info = Get-ProjectBannerInfo
    Write-Host "================================================================" -ForegroundColor Cyan
    Write-Host "   DBZ: D-CHAIN  —  MASTERPIECES FORGE LAUNCHER (0 TOKENS)" -ForegroundColor Yellow
    Write-Host "================================================================" -ForegroundColor Cyan
    Write-Host "   Version : $($info.Version)   |   Rama: $($info.Branch)" -ForegroundColor Magenta
    Write-Host "================================================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  [ PROBAR EN PC (Escritorio, --xr-mode off) ]" -ForegroundColor Green
    Write-Host "    1) Flujo Completo Inicio (MasterPieces Forge -> Menu Ki Blast -> Character Select)"
    Write-Host "    2) Combate Directo — Arena de Cell"
    Write-Host "    3) Combate Directo — Palacio de Kami"
    Write-Host "    4) Zenkai Showcase & Calibrador de Huesos"
    Write-Host "    5) Probador de Aura Ki / HUD Melee"
    Write-Host ""
    Write-Host "  [ MULTIJUGADOR ONLINE 1v1 ]" -ForegroundColor Cyan
    Write-Host "    6) Probar LAN 1v1 en esta PC (Abre 2 ventanas: Host Goku + Cliente Vegeta)"
    Write-Host "    7) Iniciar Servidor Relay (Salas por codigo de 4 letras, puerto 8765)"
    Write-Host ""
    Write-Host "  [ COMPILAR BUILDS ]" -ForegroundColor Yellow
    Write-Host "    8) Compilar APK para Meta Quest 3 (Clean + pregunta instalar ADB)"
    Write-Host "    9) Compilar APK Rapido (-Fast, reutiliza Gradle)"
    Write-Host "   10) Compilar Windows .EXE (Release, PCK embebido)"
    Write-Host ""
    Write-Host "  [ QA Y UTILIDADES ]" -ForegroundColor Gray
    Write-Host "   11) Correr Tests Automatizados Headless (Title + Online)"
    Write-Host "   12) Verificar Meta Quest conectados (adb devices)"
    Write-Host "   13) Abrir carpeta builds\"
    Write-Host "    0) Salir"
    Write-Host ""
}

function Pause-Return {
    Write-Host ""
    Read-Host "Presiona ENTER para volver al menu"
}

if ($DryRun) {
    $info = Get-ProjectBannerInfo
    $checks = @($GodotCli, $PreviewPs1, $BuildApkPs1, $BuildExePs1, $RelayPs1, $Changelog)
    foreach ($p in $checks) {
        if (-not (Test-Path $p)) {
            Write-Host "[ERROR] Falta ruta requerida: $p" -ForegroundColor Red
            exit 1
        }
    }
    Write-Host "[DRY-RUN OK] DBZ_Launcher listo | Version=$($info.Version) | Rama=$($info.Branch)" -ForegroundColor Green
    exit 0
}

while ($true) {
    Show-Header
    $choice = (Read-Host "Elige una opcion (0-13)").Trim()

    switch ($choice) {
        "1" {
            & $PreviewPs1 -Title
            Pause-Return
        }
        "2" {
            & $PreviewPs1 -Arena
            Pause-Return
        }
        "3" {
            & $PreviewPs1 -Kami
            Pause-Return
        }
        "4" {
            & $PreviewPs1
            Pause-Return
        }
        "5" {
            $sub = (Read-Host "  [A] Aura Ki  |  [H] HUD Melee").Trim().ToUpper()
            if ($sub -eq "H") { & $PreviewPs1 -MeleeHud } else { & $PreviewPs1 -KiAura }
            Pause-Return
        }
        "6" {
            Write-Host "[LAN] Abriendo Ventana 1 (Host GOKU) y Ventana 2 (Cliente VEGETA)..." -ForegroundColor Cyan
            Start-Process powershell.exe -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", $PreviewPs1, "-Arena", "-NetHost", "-NetChar", "GOKU", "-Resolution", "960x540")
            Start-Sleep -Seconds 2
            Start-Process powershell.exe -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", $PreviewPs1, "-Arena", "-NetJoin", "127.0.0.1", "-NetChar", "VEGETA", "-Resolution", "960x540")
            Pause-Return
        }
        "7" {
            Start-Process powershell.exe -ArgumentList @("-NoExit", "-ExecutionPolicy", "Bypass", "-File", $RelayPs1, "-Port", "8765")
            Write-Host "[Relay] Servidor lanzado en ventana nueva (ws://127.0.0.1:8765)." -ForegroundColor Green
            Pause-Return
        }
        "8" {
            & $BuildApkPs1
            Pause-Return
        }
        "9" {
            & $BuildApkPs1 -Fast
            Pause-Return
        }
        "10" {
            & $BuildExePs1
            Pause-Return
        }
        "11" {
            Write-Host "[QA] Ejecutando test_title_screen.gd + test_online_net.gd..." -ForegroundColor Yellow
            & $GodotCli --headless --xr-mode off --path $ProjectDir --script "res://scripts/tests/test_title_screen.gd"
            & $GodotCli --headless --xr-mode off --path $ProjectDir --script "res://scripts/tests/test_online_net.gd"
            Pause-Return
        }
        "12" {
            if (Test-Path $AdbExe) {
                & $AdbExe devices
            } else {
                Write-Host "[WARN] No se encontro ADB en $AdbExe" -ForegroundColor Yellow
            }
            Pause-Return
        }
        "13" {
            if (Test-Path $BuildsDir) {
                Start-Process explorer.exe $BuildsDir
            }
        }
        "0" {
            Write-Host "Hasta pronto!" -ForegroundColor Cyan
            exit 0
        }
        default {
            Write-Host "Opcion invalida: $choice" -ForegroundColor Red
            Start-Sleep -Seconds 1
        }
    }
}
