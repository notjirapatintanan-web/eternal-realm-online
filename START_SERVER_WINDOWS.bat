@echo off
rem ============================================================
rem  Eternal Realm Online - start the zone server on Windows
rem  1) Put Godot_v4.3-stable_win64.exe AND
rem     Godot_v4.3-stable_win64_console.exe in this folder
rem     (or set GODOT to the console exe path).
rem  2) Fill in .env (created from .env.example on first run).
rem  3) Double-click this file. Keep the window open while playing.
rem ============================================================
cd /d "%~dp0"
if "%GODOT%"=="" if exist "Godot_v4.3-stable_win64_console.exe" set "GODOT=%~dp0Godot_v4.3-stable_win64_console.exe"
if "%GODOT%"=="" (
  echo [!] Godot 4.3 not found.
  echo     Download Godot_v4.3-stable_win64.exe.zip from
  echo     https://godotengine.org/download/archive/4.3-stable/
  echo     and extract BOTH .exe files into this folder.
  pause
  exit /b 1
)
if not exist ".env" (
  copy ".env.example" ".env" >nul
  echo [!] .env created. Fill in GAME_SERVER_EMAIL and GAME_SERVER_PASSWORD,
  echo     save the file, then run this file again.
  notepad ".env"
  exit /b 1
)
for /f "usebackq eol=# tokens=1,* delims==" %%a in (".env") do set "%%a=%%b"
if not exist ".godot\imported" (
  echo First run: importing project files, this takes a minute...
  "%GODOT%" --headless --path . --import
)
echo Starting server... (close this window to stop it)
"%GODOT%" --headless --path . res://server/zone_server.tscn
pause
