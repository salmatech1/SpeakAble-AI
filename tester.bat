@echo off
rem Double-clic : analyse le code et lance tous les tests automatiques.
title Tests SpeakAble AI
cd /d "%~dp0app"
echo [1/3] Analyse du code Flutter
call flutter analyze
if errorlevel 1 goto error
echo [2/3] Tests Flutter
call flutter test
if errorlevel 1 goto error
cd /d "%~dp0signaling"
echo [3/3] Tests du serveur
py -m pip install -q -r requirements.txt httpx
if errorlevel 1 goto error
py -W ignore -m unittest discover tests
if errorlevel 1 goto error
echo.
echo TOUS LES TESTS SONT REUSSIS
pause
exit /b 0

:error
echo.
echo UN TEST A ECHOUE. Copie le message affiche plus haut.
pause
exit /b 1
