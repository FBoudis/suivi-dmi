@echo off
rem Environnement Python reserve a l'application, cree au premier lancement (hors depot, sur le poste)
set "ENVDMI=%LOCALAPPDATA%\suivi_dmi"
cd /d "%~dp0.."
if not exist "%ENVDMI%\Scripts\python.exe" python -m venv "%ENVDMI%"
"%ENVDMI%\Scripts\python.exe" -m pip install -q --disable-pip-version-check -r app\requirements.txt
"%ENVDMI%\Scripts\python.exe" app\serveur.py
pause
