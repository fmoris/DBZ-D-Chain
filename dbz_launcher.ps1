param(
    [switch]$DryRun,
    [string]$Action = ""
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

function Invoke-LauncherAction {
    param(
        [string]$Choice,
        [bool]$IsNonInteractive,
        [bool]$IsDryRun
    )

    if ($IsDryRun) {
        Write-Host "[DRY-RUN] Ejecutaria accion '$Choice' (NonInteractive=$IsNonInteractive)." -ForegroundColor Green
        return 0
    }

    switch ($Choice) {
        "1" {
            if ($IsNonInteractive) {
                Start-Process powershell.exe -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", "`"$PreviewPs1`"", "-Title")
                Write-Host "[Launcher] Preview -Title lanzado en ventana independiente." -ForegroundColor Green
            } else { & $PreviewPs1 -Title }
        }
        "2" {
            if ($IsNonInteractive) {
                Start-Process powershell.exe -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", "`"$PreviewPs1`"", "-Arena")
                Write-Host "[Launcher] Preview -Arena lanzado en ventana independiente." -ForegroundColor Green
            } else { & $PreviewPs1 -Arena }
        }
        "3" {
            if ($IsNonInteractive) {
                Start-Process powershell.exe -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", "`"$PreviewPs1`"", "-Kami")
                Write-Host "[Launcher] Preview -Kami lanzado en ventana independiente." -ForegroundColor Green
            } else { & $PreviewPs1 -Kami }
        }
        "4" {
            if ($IsNonInteractive) {
                Start-Process powershell.exe -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", "`"$PreviewPs1`"")
                Write-Host "[Launcher] Zenkai Showcase lanzado en ventana independiente." -ForegroundColor Green
            } else { & $PreviewPs1 }
        }
        "5" {
            if ($IsNonInteractive) {
                Start-Process powershell.exe -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", "`"$PreviewPs1`"", "-KiAura")
                Write-Host "[Launcher] Probador Aura Ki lanzado en ventana independiente." -ForegroundColor Green
            } else {
                $sub = (Read-Host "  [A] Aura Ki  |  [H] HUD Melee").Trim().ToUpper()
                if ($sub -eq "H") { & $PreviewPs1 -MeleeHud } else { & $PreviewPs1 -KiAura }
            }
        }
        "6" {
            Write-Host "[LAN] Abriendo Ventana 1 (Host GOKU) y Ventana 2 (Cliente VEGETA)..." -ForegroundColor Cyan
            Start-Process powershell.exe -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", "`"$PreviewPs1`"", "-Arena", "-NetHost", "-NetChar", "GOKU", "-Resolution", "960x540")
            Start-Sleep -Seconds 2
            Start-Process powershell.exe -ArgumentList @("-ExecutionPolicy", "Bypass", "-File", "`"$PreviewPs1`"", "-Arena", "-NetJoin", "127.0.0.1", "-NetChar", "VEGETA", "-Resolution", "960x540")
        }
        "7" {
            Start-Process powershell.exe -ArgumentList @("-NoExit", "-ExecutionPolicy", "Bypass", "-File", "`"$RelayPs1`"", "-Port", "8765")
            Write-Host "[Relay] Servidor lanzado en ventana nueva (ws://127.0.0.1:8765)." -ForegroundColor Green
        }
        "8" {
            if ($IsNonInteractive) {
                Start-Process powershell.exe -ArgumentList @("-NoExit", "-ExecutionPolicy", "Bypass", "-File", "`"$BuildApkPs1`"")
                Write-Host "[Build] build_apk.ps1 lanzado en ventana independiente (0 tokens)." -ForegroundColor Green
            } else { & $BuildApkPs1 }
        }
        "9" {
            if ($IsNonInteractive) {
                Start-Process powershell.exe -ArgumentList @("-NoExit", "-ExecutionPolicy", "Bypass", "-File", "`"$BuildApkPs1`"", "-Fast")
                Write-Host "[Build] build_apk.ps1 -Fast lanzado en ventana independiente (0 tokens)." -ForegroundColor Green
            } else { & $BuildApkPs1 -Fast }
        }
        "10" {
            if ($IsNonInteractive) {
                Start-Process powershell.exe -ArgumentList @("-NoExit", "-ExecutionPolicy", "Bypass", "-File", "`"$BuildExePs1`"")
                Write-Host "[Build] build_exe.ps1 lanzado en ventana independiente (0 tokens)." -ForegroundColor Green
            } else { & $BuildExePs1 }
        }
        "11" {
            Write-Host "[QA] Ejecutando test_title_screen.gd + test_online_net.gd..." -ForegroundColor Yellow
            & $GodotCli --headless --xr-mode off --path $ProjectDir --script "res://scripts/tests/test_title_screen.gd"
            if ($LASTEXITCODE -ne 0) { return $LASTEXITCODE }
            & $GodotCli --headless --xr-mode off --path $ProjectDir --script "res://scripts/tests/test_online_net.gd"
            return $LASTEXITCODE
        }
        "12" {
            if (Test-Path $AdbExe) {
                & $AdbExe devices
                return $LASTEXITCODE
            }
            Write-Host "[WARN] No se encontro ADB en $AdbExe" -ForegroundColor Yellow
            return 1
        }
        "13" {
            if (Test-Path $BuildsDir) {
                Start-Process explorer.exe -ArgumentList @("`"$BuildsDir`"")
            }
        }
        default {
            Write-Host "Opcion invalida: $Choice" -ForegroundColor Red
            return 1
        }
    }
    return 0
}

function Pause-Return {
    Write-Host ""
    Read-Host "Presiona ENTER para volver al menu"
}

if (-not [string]::IsNullOrWhiteSpace($Action)) {
    $code = Invoke-LauncherAction -Choice $Action.Trim() -IsNonInteractive $true -IsDryRun ([bool]$DryRun)
    exit $code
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
    if ($choice -eq "0") {
        Write-Host "Hasta pronto!" -ForegroundColor Cyan
        exit 0
    }
    $null = Invoke-LauncherAction -Choice $choice -IsNonInteractive $false -IsDryRun $false
    if ($choice -ne "13") {
        Pause-Return
    }
}
