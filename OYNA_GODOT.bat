@echo off
chcp 65001 >nul
cd /d "%~dp0"
if exist "C:\Godot\Godot_v4.8-stable_win64.exe" (
  start "" "C:\Godot\Godot_v4.8-stable_win64.exe" --path "%~dp0godot"
) else (
  echo Godot 4.8 bulunamadi: C:\Godot\Godot_v4.8-stable_win64.exe
  pause
)
