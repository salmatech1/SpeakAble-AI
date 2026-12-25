@echo off
rem Double-clic : installe (la premiere fois) et lance le serveur de reconnaissance vocale.
title SpeakAble AI - reconnaissance vocale
cd /d "%~dp0serveur"
echo Installation des bibliotheques Python...
py -m pip install -q -r requirements.txt
if errorlevel 1 goto error
py modele.py
if errorlevel 1 goto error
echo.
echo SpeakAble ecoute sur ws://127.0.0.1:8770/stt
echo Laisse cette fenetre ouverte pendant la reunion. Ctrl+C arrete le serveur.
echo.
py -m uvicorn stt:app --port 8770
:error
echo.
echo Le serveur s'est arrete. Si un message d'erreur est affiche plus haut, copie-le.
pause
