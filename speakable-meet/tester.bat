@echo off
rem Double-clic : lance les tests automatiques du serveur de reconnaissance vocale.
title Tests SpeakAble AI for Meet
cd /d "%~dp0serveur"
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
