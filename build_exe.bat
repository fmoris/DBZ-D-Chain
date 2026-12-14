@echo off
powershell -NoExit -ExecutionPolicy Bypass -File "%~dp0build_exe.ps1" %*
