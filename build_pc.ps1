param(
    [switch]$DebugBuild
)

$ErrorActionPreference = "Stop"
$godot = "D:\Download\Godot_v4.8-rc3\Godot_v4.8-rc3_win64_console.exe"
$project = "d:\Mis Documentos\dbzvr"
$outDir = Join-Path $project "builds\pc"
$outExe = Join-Path $outDir "DBZ_D_Chain.exe"
$launcherBat = Join-Path $outDir "Jugar_PC.bat"

New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$modeFlag = if ($DebugBuild) { "--export-debug" } else { "--export-release" }
Write-Host "[DBZVR] Compilando ejecutable PC ($modeFlag) -> $outExe" -ForegroundColor Cyan

& $godot --headless --xr-mode off --path $project $modeFlag "Windows Desktop" $outExe
if ($LASTEXITCODE -ne 0) {
    Write-Host "[DBZVR] ERROR al exportar PC (exit $LASTEXITCODE)." -ForegroundColor Red
    exit $LASTEXITCODE
}

$batContent = "@echo off`r`ncd /d `"%~dp0`"`r`nstart `"`" `"DBZ_D_Chain.exe`" --xr-mode off`r`n"
Set-Content -Path $launcherBat -Value $batContent -Encoding ASCII

$sizeMb = [math]::Round((Get-Item $outExe).Length / 1MB, 1)
Write-Host "[DBZVR] OK: $outExe ($sizeMb MB)" -ForegroundColor Green
Write-Host "[DBZVR] Lanzador sin VR creado: $launcherBat" -ForegroundColor Yellow
