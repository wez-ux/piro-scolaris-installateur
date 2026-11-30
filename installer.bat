@echo off
rem ==========================================================
rem  PIRO SCOLARIS - Installation en un clic (double-cliquer)
rem  Relancer = mettre a jour (les donnees sont conservees)
rem ==========================================================
setlocal
title Installation de PIRO SCOLARIS
cd /d "%~dp0"

set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "SCRIPT=%~dp0installer.ps1"
set "COPIE=%TEMP%\piro-scolaris-installer.ps1"
set "LOG=%TEMP%\piro-scolaris-installation.log"
set "URL=https://raw.githubusercontent.com/wez-ux/piro-scolaris-installateur/main/installer.ps1"
set "PIRO_DEPUIS_BAT=1"
set "PIRO_LOG=%LOG%"

echo.
echo  Installation de PIRO SCOLARIS
echo  Journal : %LOG%
echo.

rem --- 1. PowerShell autorise sur ce PC ? ----------------------------------
if not exist "%PS%" set "PS=powershell.exe"
"%PS%" -NoProfile -Command "exit 0" >nul 2>&1
if errorlevel 1 goto ps_refuse

rem --- 2. Script local (dossier extrait) ou telechargement -----------------
if exist "%SCRIPT%" goto copier
echo "%~dp0" | find /i "\Temp\" >nul
if not errorlevel 1 goto depuis_zip
echo  Telechargement du script d'installation...
"%PS%" -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; (New-Object Net.WebClient).DownloadFile($env:URL, $env:COPIE)"
if errorlevel 1 goto telechargement
goto lancer

:copier
copy /y "%SCRIPT%" "%COPIE%" >nul
if errorlevel 1 goto copie_refusee

:lancer
rem Copie dans %TEMP% + Unblock-File : evite les blocages "fichier venant d'Internet"
"%PS%" -NoProfile -ExecutionPolicy Bypass -Command "Unblock-File -LiteralPath $env:COPIE -ErrorAction SilentlyContinue; & $env:COPIE"
if errorlevel 1 goto echec
goto fin

:ps_refuse
echo  [!] Windows refuse de lancer PowerShell sur ce PC ("Acces refuse").
echo      Causes probables : antivirus, ou restriction du poste.
echo      1. Clic droit sur installer.bat puis "Executer en tant qu'administrateur"
echo      2. Sinon, desactivez temporairement l'antivirus pendant l'installation.
goto fin

:depuis_zip
echo  [!] installer.bat est lance directement depuis le fichier ZIP.
echo      Clic droit sur le ZIP puis "Extraire tout...",
echo      puis double-cliquez sur installer.bat dans le dossier extrait.
goto fin

:copie_refusee
echo  [!] Acces refuse en lisant installer.ps1.
echo      Deplacez le dossier de l'installateur sur le Bureau puis relancez.
goto fin

:telechargement
echo  [!] Telechargement impossible : verifiez la connexion internet.
goto fin

:echec
echo.
echo  [!] L'installation s'est arretee sur une erreur.
echo      Le detail est dans : %LOG%

:fin
echo.
echo  Appuyez sur une touche pour fermer cette fenetre.
pause >nul
endlocal
