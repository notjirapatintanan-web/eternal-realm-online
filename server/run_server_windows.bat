@echo off
rem Starts the Eternal Realm zone server on Windows. Put your settings in .env
rem (copy .env.example) and set GODOT to the Godot 4.3 console executable path.
cd /d "%~dp0\.."
if exist .env (
  for /f "usebackq eol=# tokens=1,* delims==" %%a in (".env") do set "%%a=%%b"
)
if "%GODOT%"=="" set GODOT=godot
"%GODOT%" --headless --path . res://server/zone_server.tscn
pause
