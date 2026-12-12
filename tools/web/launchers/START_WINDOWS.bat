@echo off
rem Eternal Realm Online - local web test. Double-click to start, close this window to stop.
cd /d "%~dp0"
set PORT=8060
where py >nul 2>nul && (set PY=py) || (where python >nul 2>nul && (set PY=python) || (goto nopython))
echo Starting local server on http://localhost:%PORT% ...
start "" "http://localhost:%PORT%/index.html"
%PY% -m http.server %PORT% --bind 127.0.0.1
goto end
:nopython
echo Python 3 is not installed.
echo Install it from https://www.python.org/downloads/  (tick "Add python.exe to PATH"), then double-click this file again.
pause
:end
