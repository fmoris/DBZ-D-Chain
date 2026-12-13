param(
    [switch]$DryRun,
    [switch]$DebugBuild,
    [switch]$Launch
)

$ErrorActionPreference = "Stop"

$ProjectDir  = "d:\Mis Documentos\dbzvr"
$GodotCli    = "D:\Download\Godot_v4.8-rc3\Godot_v4.8-rc3_win64_console.exe"
$BuildsPcDir = "d:\Mis Documentos\dbzvr\builds\pc"
$ExePath     = "d:\Mis Documentos\dbzvr\builds\pc\DBZ_D_Chain.exe"
$LockFile    = "d:\Mis Documentos\dbzvr\builds\.exe_build.lock"
$ProjectFile = Join-Path $ProjectDir "project.godot"

$startTime = Get-Date
$lockCreated = $false

try {
    if (-not (Test-Path $BuildsPcDir)) {
        New-Item -ItemType Directory -Path $BuildsPcDir -Force | Out-Null
    }

    if (Test-Path $LockFile) {
        $lockInfo = Get-Content -Path $LockFile -Raw -ErrorAction SilentlyContinue
        $lockAlive = $false
        if ($lockInfo -match 'PID=(\d+)') {
            $lockPid = [int]$Matches[1]
            if ($lockPid -ne $PID -and (Get-Process -Id $lockPid -ErrorAction SilentlyContinue)) {
                $lockAlive = $true
            }
        }
        if ($lockAlive) {
            Write-Host "[WARN] Ya existe un build EXE en curso ($LockFile). Contenido: $lockInfo" -ForegroundColor Yellow
            exit 1
        }
        Write-Host "[INFO] Lockfile huerfano detectado ($lockInfo). Limpiando..." -ForegroundColor Yellow
        Remove-Item -Path $LockFile -Force -ErrorAction SilentlyContinue
    }

    $lockPayload = "PID=$PID; Started=$($startTime.ToString('yyyy-MM-dd HH:mm:ss')); DryRun=$DryRun; DebugBuild=$DebugBuild"
    Set-Content -Path $LockFile -Value $lockPayload -Encoding UTF8
    $lockCreated = $true

    $gitBranch = (& git -C $ProjectDir rev-parse --abbrev-ref HEAD 2>$null)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($gitBranch)) { $gitBranch = "(desconocida)" }
    $gitCommit = (& git -C $ProjectDir log -1 --oneline 2>$null)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($gitCommit)) { $gitCommit = "(sin commits)" }
    $changelogVer = "(sin changelog.json)"
    $changelogFile = Join-Path $ProjectDir "assets\changelog.json"
    if (Test-Path $changelogFile) {
        try {
            $clJson = Get-Content -Path $changelogFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($clJson -and $clJson.current_version) { $changelogVer = [string]$clJson.current_version }
        } catch {}
    }

    $exportFlag = if ($DebugBuild) { "--export-debug" } else { "--export-release" }

    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  DBZ: D-Chain — Build Windows EXE Fuera del Chat (0 Tokens)" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host "  Inicio  : $($startTime.ToString('yyyy-MM-dd HH:mm:ss'))"
    Write-Host "  Version : $changelogVer (assets/changelog.json)" -ForegroundColor Magenta
    Write-Host "  Rama    : $gitBranch"
    Write-Host "  Commit  : $gitCommit"
    Write-Host "  Export : $exportFlag (Preset: Windows Desktop)"
    if ($DryRun) {
        Write-Host "  Modo   : DRY-RUN (validacion sin compilar)" -ForegroundColor Yellow
    }
    Write-Host "============================================================" -ForegroundColor Cyan

    $requiredPaths = @(
        @{ Name = "Godot CLI";     Path = $GodotCli },
        @{ Name = "project.godot"; Path = $ProjectFile },
        @{ Name = "Carpeta pc";    Path = $BuildsPcDir }
    )

    foreach ($item in $requiredPaths) {
        if (-not (Test-Path $item.Path)) {
            Write-Host "[ERROR] No se encontro $($item.Name): $($item.Path)" -ForegroundColor Red
            exit 1
        }
    }

    $godotArgs = @(
        "--headless",
        "--xr-mode", "off",
        "--path", "`"$ProjectDir`"",
        $exportFlag, "`"Windows Desktop`"",
        "`"$ExePath`""
    )

    if ($DryRun) {
        Write-Host "[DRY-RUN] Todas las rutas verificadas correctamente." -ForegroundColor Green
        Write-Host "[DRY-RUN] Comando exacto:" -ForegroundColor Green
        Write-Host "  `"$GodotCli`" $($godotArgs -join ' ')" -ForegroundColor Gray
        exit 0
    }

    Write-Host "[INFO] Iniciando export Windows Desktop ($exportFlag)..." -ForegroundColor Yellow
    $proc = Start-Process -FilePath $GodotCli -ArgumentList $godotArgs -Wait -NoNewWindow -PassThru
    $exitCode = $proc.ExitCode

    if ($exitCode -ne 0) {
        [console]::beep(400, 500)
        Write-Host "[ERROR] La compilacion EXE fallo con ExitCode=$exitCode." -ForegroundColor Red
        exit $exitCode
    }

    if (-not (Test-Path $ExePath)) {
        [console]::beep(400, 500)
        Write-Host "[ERROR] Godot termino con 0 pero no se encontro el EXE en $ExePath" -ForegroundColor Red
        exit 1
    }

    $endTime = Get-Date
    $elapsed = $endTime - $startTime
    $exeInfo = Get-Item $ExePath
    $sizeMb = [math]::Round($exeInfo.Length / 1MB, 2)

    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Green
    Write-Host "  WINDOWS EXE COMPILADO CON EXITO" -ForegroundColor Green
    Write-Host "============================================================" -ForegroundColor Green
    Write-Host "  Archivo   : $ExePath"
    Write-Host "  Tamano    : $sizeMb MB"
    Write-Host "  Fecha     : $($exeInfo.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'))"
    Write-Host "  Duracion  : $([int]$elapsed.TotalMinutes)m $($elapsed.Seconds)s"
    Write-Host "============================================================" -ForegroundColor Green

    [console]::beep(880, 200)
    [console]::beep(1175, 250)

    $doLaunch = $Launch
    if (-not $doLaunch -and $Host.Name -eq "ConsoleHost") {
        $answer = Read-Host "¿Ejecutar ahora DBZ_D_Chain.exe? [S/N]"
        $doLaunch = ($answer -match '^[Ss]$')
    }
    if ($doLaunch) {
        Write-Host "[INFO] Lanzando $ExePath (--xr-mode off)..." -ForegroundColor Cyan
        Start-Process -FilePath $ExePath -ArgumentList @("--xr-mode", "off") -WorkingDirectory $BuildsPcDir
    } else {
        Write-Host "[INFO] EXE listo en: $ExePath" -ForegroundColor Yellow
    }

    exit 0
}
finally {
    if ($lockCreated -and (Test-Path $LockFile)) {
        Remove-Item -Path $LockFile -Force -ErrorAction SilentlyContinue
    }
}
