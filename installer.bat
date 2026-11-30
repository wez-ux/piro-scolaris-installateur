@echo off
rem ==========================================================
rem  PIRO SCOLARIS - Installation en un clic (double-cliquer)
rem  Relancer = mettre a jour (les donnees sont conservees)
rem ==========================================================
title Installation de PIRO SCOLARIS
if exist "%~dp0installer.ps1" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer.ps1"
) else (
  powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; iex ((New-Object Net.WebClient).DownloadString('https://raw.githubusercontent.com/wez-ux/piro-scolaris-installateur/main/installer.ps1'))"
)
echo.
pause
