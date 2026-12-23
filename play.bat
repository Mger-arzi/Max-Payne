@echo off
cd /d "%~dp0"
for /d %%D in ("%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine*") do for %%F in ("%%D\Godot*win64.exe") do (
  start "" "%%F" --path . %*
  exit /b
)
echo Godot not found. Install it: winget install GodotEngine.GodotEngine
pause
