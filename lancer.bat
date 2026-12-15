@echo off
rem Double-clic : compile l'application, lance le serveur et ouvre Chrome.
title SpeakAble AI
cd /d "%~dp0app"
if not exist "build\web\index.html" goto build
choice /C ON /N /T 15 /D O /M "Recompiler l'application ? O = oui, N = non (oui dans 15 s) "
if errorlevel 2 goto server

:build
call flutter build web
if errorlevel 1 goto error

:server
cd /d "%~dp0signaling"
py -m pip install -q -r requirements.txt
if errorlevel 1 goto error
start "" /min cmd /c "timeout /t 5 >nul & start http://127.0.0.1:8000"
echo.
echo SpeakAble AI : http://127.0.0.1:8000
echo Laisse cette fenetre ouverte. Ctrl+C arrete le serveur.
echo.
py -m uvicorn signaling:app --port 8000

:error
echo.
echo Le lancement s'est arrete. Si un message d'erreur est affiche plus haut, copie-le.
pause
