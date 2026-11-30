# =============================================================================
#  PIRO SCOLARIS - Installation en un clic (Windows 10 / 11)
#
#  Double-cliquez sur « installer.bat »  OU  dans PowerShell :
#    irm https://raw.githubusercontent.com/wez-ux/piro-scolaris-installateur/main/installer.ps1 | iex
#
#  Relancer l'installation plus tard = mise à jour (les données sont gardées).
#
#  Variables facultatives (installation sans questions) :
#    SMS_DOSSIER, SMS_REPO, SMS_BRANCHE, SMS_PORT
#    SMS_NOM, SMS_VILLE, SMS_LOGO, SMS_ADMIN_EMAIL, SMS_ADMIN_PASSWORD
#    SMS_AUTOSTART=o|n, SMS_LANCER=o|n
# =============================================================================
# 'Continue' : sous Windows PowerShell 5.1, 'Stop' transforme les messages
# d'avertissement des programmes (pip, git...) en erreurs fatales.
# Les erreurs sont verifiees explicitement (code de sortie).
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

function Get-Param($nom, $defaut) {
    $v = [Environment]::GetEnvironmentVariable($nom)
    if ([string]::IsNullOrWhiteSpace($v)) { return $defaut } else { return $v }
}

# Journal complet de l'installation (utile pour le depannage)
$Journal = Get-Param 'PIRO_LOG' (Join-Path $env:TEMP 'piro-scolaris-installation.log')
try { Start-Transcript -Path $Journal -Force | Out-Null } catch {}
trap {
    Write-Host ""; Write-Host "ERREUR inattendue : $_" -ForegroundColor Red
    Write-Host "Ligne $($_.InvocationInfo.ScriptLineNumber) : $($_.InvocationInfo.Line.Trim())"
    try { Stop-Transcript | Out-Null } catch {}
    if (-not $env:PIRO_DEPUIS_BAT) { Read-Host "Appuyez sur Entree pour fermer" }
    exit 1
}

$Repo     = Get-Param 'SMS_REPO'    'https://github.com/wez-ux/SMS-LYCCE-BLITTA.git'
$Branche  = Get-Param 'SMS_BRANCHE' 'main'
$Dossier  = Get-Param 'SMS_DOSSIER' (Join-Path $env:USERPROFILE 'PiroScolaris')
$Port     = Get-Param 'SMS_PORT'    '8000'

$App         = Join-Path $Dossier 'app'
$Donnees     = Join-Path $Dossier 'donnees'
$Sauvegardes = Join-Path $Dossier 'sauvegardes'

function Etape($t)   { Write-Host ""; Write-Host "==> $t" -ForegroundColor Green }
function Info($t)    { Write-Host "    $t" }
function Alerte($t)  { Write-Host "    $t" -ForegroundColor Yellow }
$DepuisBat = [bool]$env:PIRO_DEPUIS_BAT
function Echec($t)   {
    Write-Host ""; Write-Host "ERREUR : $t" -ForegroundColor Red
    try { Stop-Transcript | Out-Null } catch {}
    if (-not $DepuisBat) { Read-Host "Appuyez sur Entree pour fermer" }
    exit 1
}
function Demander($question, $defaut = '') {
    if ($defaut) { $r = Read-Host "$question [$defaut]" } else { $r = Read-Host $question }
    if ([string]::IsNullOrWhiteSpace($r)) { return $defaut } else { return $r.Trim() }
}
function Actualiser-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}
function Executer($exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { Echec "La commande a echoue : $exe $($arguments -join ' ')" }
}

Write-Host ""
Write-Host "==============================================" -ForegroundColor Green
Write-Host "      Installation de PIRO SCOLARIS"            -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green
Info "Dossier d'installation : $Dossier"

# -----------------------------------------------------------------------------
Etape "1/7 Verification de Git et Python 3.12"
# -----------------------------------------------------------------------------
$AWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)

function Trouver-Git {
    $c = Get-Command git -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    foreach ($p in @("$env:ProgramFiles\Git\cmd\git.exe", "$env:LOCALAPPDATA\Programs\Git\cmd\git.exe")) {
        if (Test-Path $p) { return $p }
    }
    return $null
}

$Git = Trouver-Git
if (-not $Git) {
    Alerte "Git n'est pas installe : installation (patientez)..."
    if ($AWinget) {
        winget install -e --id Git.Git --silent --accept-package-agreements --accept-source-agreements | Out-Host
    } else {
        try {
        $rel = Invoke-RestMethod 'https://api.github.com/repos/git-for-windows/git/releases/latest' -UseBasicParsing -ErrorAction Stop
        $asset = $rel.assets | Where-Object { $_.name -match '^Git-.*-64-bit\.exe$' } | Select-Object -First 1
        if (-not $asset) { Echec "Impossible de trouver l'installateur de Git. Installez-le depuis https://git-scm.com puis relancez." }
        $exe = Join-Path $env:TEMP $asset.name
        Invoke-WebRequest $asset.browser_download_url -OutFile $exe -UseBasicParsing -ErrorAction Stop
        Start-Process $exe -ArgumentList '/VERYSILENT', '/NORESTART', '/SUPPRESSMSGBOXES' -Wait
        } catch { Echec "Telechargement de Git impossible. Installez-le depuis https://git-scm.com puis relancez." }
    }
    Actualiser-Path
    $Git = Trouver-Git
    if (-not $Git) { Echec "Git n'a pas pu etre installe. Installez-le depuis https://git-scm.com puis relancez." }
}
Info "Git : $Git"

function Trouver-Python {
    # Python 3.12 : toutes les dependances (Pillow, numpy...) y ont des paquets precompiles
    $candidats = @(
        "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe",
        "$env:ProgramFiles\Python312\python.exe",
        "$env:LOCALAPPDATA\Programs\Python\Python311\python.exe",
        "$env:ProgramFiles\Python311\python.exe"
    )
    foreach ($p in $candidats) { if (Test-Path $p) { return $p } }
    $py = Get-Command py -ErrorAction SilentlyContinue
    if ($py) {
        foreach ($v in @('3.12', '3.11', '3.10')) {
            $chemin = & py "-$v" -c "import sys; print(sys.executable)" 2>$null
            if ($LASTEXITCODE -eq 0 -and $chemin) { return $chemin.Trim() }
        }
    }
    return $null
}

$Python = Trouver-Python
if (-not $Python) {
    Alerte "Python 3.12 n'est pas installe : installation (patientez)..."
    if ($AWinget) {
        winget install -e --id Python.Python.3.12 --scope user --silent --accept-package-agreements --accept-source-agreements | Out-Host
    }
    Actualiser-Path
    $Python = Trouver-Python
    if (-not $Python) {
        $exe = Join-Path $env:TEMP 'python-3.12-amd64.exe'
        $ok = $false
        foreach ($version in @('3.12.10', '3.12.8')) {
            try {
                Invoke-WebRequest "https://www.python.org/ftp/python/$version/python-$version-amd64.exe" -OutFile $exe -UseBasicParsing -ErrorAction Stop
                $ok = $true; break
            } catch { }
        }
        if (-not $ok) { Echec "Telechargement de Python impossible. Installez Python 3.12 depuis https://www.python.org puis relancez." }
        Start-Process $exe -ArgumentList '/quiet', 'InstallAllUsers=0', 'PrependPath=1', 'Include_launcher=1', 'Include_test=0' -Wait
        Actualiser-Path
        $Python = Trouver-Python
    }
    if (-not $Python) { Echec "Python 3.12 n'a pas pu etre installe. Installez-le depuis https://www.python.org puis relancez." }
}
Info "Python : $(& $Python --version) ($Python)"

# -----------------------------------------------------------------------------
Etape "2/7 Telechargement de l'application"
# -----------------------------------------------------------------------------
New-Item -ItemType Directory -Force -Path $Dossier, $Donnees, $Sauvegardes | Out-Null
$PremiereInstallation = -not (Test-Path (Join-Path $Donnees 'db.sqlite3'))

if (Test-Path (Join-Path $App '.git')) {
    Info "Application deja presente : mise a jour..."
    Executer $Git @('-C', $App, 'fetch', 'origin', $Branche)
    Executer $Git @('-C', $App, 'checkout', '-q', $Branche)
    Executer $Git @('-C', $App, 'pull', '--ff-only', 'origin', $Branche)
} else {
    Info "Si une fenetre de connexion GitHub s'ouvre, connectez-vous (depot prive)."
    & $Git clone --branch $Branche --depth 1 $Repo $App
    if ($LASTEXITCODE -ne 0) { Echec "Impossible de telecharger $Repo (connexion internet ? acces au depot ?)" }
}

# -----------------------------------------------------------------------------
Etape "3/7 Environnement Python et dependances (quelques minutes)"
# -----------------------------------------------------------------------------
$Py = Join-Path $App '.venv\Scripts\python.exe'
if (-not (Test-Path $Py)) { Executer $Python @('-m', 'venv', (Join-Path $App '.venv')) }
Executer $Py @('-m', 'pip', 'install', '--upgrade', 'pip', '-q', '--disable-pip-version-check')
Executer $Py @('-m', 'pip', 'install', '-r', (Join-Path $App 'requirements.txt'), '-q', '--disable-pip-version-check')
Executer $Py @('-m', 'pip', 'install', 'waitress>=3.0', '-q', '--disable-pip-version-check')

# -----------------------------------------------------------------------------
Etape "4/7 Configuration"
# -----------------------------------------------------------------------------
$EnvFile = Join-Path $App '.env'
if (-not (Test-Path $EnvFile)) {
    $secret = & $Py -c "import secrets; print(secrets.token_urlsafe(50))"
    $contenu = @(
        "# Genere par l'installateur PIRO SCOLARIS - ne pas partager ce fichier",
        "SMS_DATA_DIR=$Donnees",
        "SMS_SECRET_KEY=$secret",
        "SMS_DEBUG=False",
        "SMS_PORT=$Port"
    )
    [IO.File]::WriteAllLines($EnvFile, $contenu, (New-Object System.Text.UTF8Encoding($false)))
    Info "Fichier de configuration cree."
} else {
    Info "Configuration existante conservee."
}

# -----------------------------------------------------------------------------
Etape "5/7 Base de donnees"
# -----------------------------------------------------------------------------
$env:PYTHONIOENCODING = 'utf-8'
$env:PYTHONUTF8 = '1'
Push-Location $App
if (-not $PremiereInstallation) {
    & $Py manage.py sauvegarder --dest $Sauvegardes | Out-Null
    Info "Sauvegarde avant mise a jour effectuee."
}
Executer $Py @('manage.py', 'migrate', '--noinput')

# -----------------------------------------------------------------------------
Etape "6/7 Etablissement et compte administrateur"
# -----------------------------------------------------------------------------
if ($PremiereInstallation) {
    $Nom = Get-Param 'SMS_NOM' ''
    if (-not $Nom) { $Nom = Demander "Nom de l'etablissement (ex : LYCEE DE SOTOUBOUA)" }
    $Ville = Get-Param 'SMS_VILLE' ''
    if (-not $Ville) { $Ville = Demander "Ville" }
    $Logo = Get-Param 'SMS_LOGO' ''
    if (-not $Logo) {
        $Logo = Demander "Logo : glissez l'image ici puis Entree (ou Entree pour plus tard)"
    }
    $Logo = $Logo.Trim('"').Trim("'")

    $argsEtab = @('manage.py', 'configurer_etablissement')
    if ($Nom)   { $argsEtab += @('--nom', $Nom) }
    if ($Ville) { $argsEtab += @('--ville', $Ville) }
    if ($Logo) {
        if (Test-Path $Logo) { $argsEtab += @('--logo', $Logo) }
        else { Alerte "Logo introuvable ($Logo) : a ajouter plus tard dans le menu Configuration." }
    }
    & $Py @argsEtab
}

$adminExiste = & $Py manage.py shell -c "from student_management_app.models import CustomUser; print(CustomUser.objects.filter(user_type='1').exists())" 2>$null | Select-Object -Last 1
if ("$adminExiste".Trim() -ne 'True') {
    $Email = Get-Param 'SMS_ADMIN_EMAIL' ''
    $Mdp   = Get-Param 'SMS_ADMIN_PASSWORD' ''
    while (-not $Email) { $Email = Demander "Email de l'administrateur (sert d'identifiant de connexion)" }
    while ($Mdp.Length -lt 6) {
        $s = Read-Host "Mot de passe administrateur (6 caracteres min.)" -AsSecureString
        $Mdp = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
    }
    Executer $Py @('manage.py', 'creer_administrateur', '--email', $Email, '--password', $Mdp)
}
Pop-Location

# -----------------------------------------------------------------------------
Etape "7/7 Raccourcis"
# -----------------------------------------------------------------------------
# Les .bat sont lus par cmd.exe dans la page de code OEM (accents dans les chemins)
$Ascii = [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage)

$lancer = @"
@echo off
title PIRO SCOLARIS - serveur (laisser cette fenetre ouverte)
cd /d "$App"
"$Py" serveur.py --port $Port %*
if errorlevel 1 pause
"@
[IO.File]::WriteAllText((Join-Path $Dossier 'lancer.bat'), ($lancer -replace "`r?`n", "`r`n"), $Ascii)

$sauver = @"
@echo off
title PIRO SCOLARIS - sauvegarde
cd /d "$App"
"$Py" manage.py sauvegarder --dest "$Sauvegardes"
if not "%1"=="nopause" pause
"@
[IO.File]::WriteAllText((Join-Path $Dossier 'sauvegarder.bat'), ($sauver -replace "`r?`n", "`r`n"), $Ascii)

$maj = @"
@echo off
title PIRO SCOLARIS - mise a jour
cd /d "$App"
echo Sauvegarde avant mise a jour...
"$Py" manage.py sauvegarder --dest "$Sauvegardes" || goto erreur
echo Telechargement de la nouvelle version...
"$Git" pull --ff-only origin $Branche || goto erreur
"$Py" -m pip install -r requirements.txt -q --disable-pip-version-check || goto erreur
"$Py" manage.py migrate --noinput || goto erreur
echo.
echo Mise a jour terminee. Fermez puis relancez PIRO SCOLARIS.
pause
exit /b 0
:erreur
echo.
echo ERREUR pendant la mise a jour. Vos donnees n'ont pas ete modifiees (sauvegarde dans $Sauvegardes).
pause
exit /b 1
"@
[IO.File]::WriteAllText((Join-Path $Dossier 'mettre-a-jour.bat'), ($maj -replace "`r?`n", "`r`n"), $Ascii)

# Icone a partir du logo de l'etablissement
$Icone = Join-Path $Dossier 'piro-scolaris.ico'
Push-Location $App
& $Py -c "import os,django;os.environ.setdefault('DJANGO_SETTINGS_MODULE','student_management_system.settings');django.setup();from PIL import Image;from student_management_app.models import Etablissement;Image.open(Etablissement.get_solo().logo_path).convert('RGBA').save(r'$Icone',sizes=[(256,256),(64,64),(32,32),(16,16)])" 2>$null
Pop-Location

$Wsh = New-Object -ComObject WScript.Shell
function Creer-Raccourci($chemin, $cible, $arguments, $style) {
    $r = $Wsh.CreateShortcut($chemin)
    $r.TargetPath = $cible
    $r.Arguments = $arguments
    $r.WorkingDirectory = $Dossier
    $r.WindowStyle = $style
    if (Test-Path $Icone) { $r.IconLocation = $Icone }
    $r.Save()
}
$Bureau = [Environment]::GetFolderPath('Desktop')
Creer-Raccourci (Join-Path $Bureau 'PIRO SCOLARIS.lnk') (Join-Path $Dossier 'lancer.bat') '' 1
Creer-Raccourci (Join-Path $Bureau 'PIRO SCOLARIS - Sauvegarde.lnk') (Join-Path $Dossier 'sauvegarder.bat') '' 1
Info "Raccourcis crees sur le Bureau."

$Auto = Get-Param 'SMS_AUTOSTART' ''
if (-not $Auto) { $Auto = Demander "Demarrer PIRO SCOLARIS automatiquement avec l'ordinateur ? (o/n)" 'o' }
$Demarrage = [Environment]::GetFolderPath('Startup')
$RaccourciAuto = Join-Path $Demarrage 'PIRO SCOLARIS.lnk'
if ($Auto -match '^(o|oui|y|yes)$') {
    # Fenetre reduite, sans ouvrir le navigateur
    Creer-Raccourci $RaccourciAuto (Join-Path $Dossier 'lancer.bat') '--no-browser' 7
    Info "Demarrage automatique active."
} elseif (Test-Path $RaccourciAuto) {
    Remove-Item $RaccourciAuto -Force
}

# Autoriser les autres PC du reseau local (pare-feu) - demande les droits administrateur
$Regle = 'PIRO SCOLARIS'
$regleExiste = $false
try { $regleExiste = [bool](Get-NetFirewallRule -DisplayName $Regle -ErrorAction SilentlyContinue) } catch {}
if (-not $regleExiste) {
    Info "Ouverture du port $Port pour le reseau local (Windows peut demander une autorisation)..."
    try {
        Start-Process netsh -ArgumentList "advfirewall firewall add rule name=`"$Regle`" dir=in action=allow protocol=TCP localport=$Port profile=any" -Verb RunAs -Wait -WindowStyle Hidden -ErrorAction Stop
    } catch { Alerte "Pare-feu non modifie : les autres ordinateurs ne pourront peut-etre pas se connecter." }
}

$Ip = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
       Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' -and $_.PrefixOrigin -ne 'WellKnown' } |
       Select-Object -First 1).IPAddress
if (-not $Ip) { $Ip = 'IP-de-ce-PC' }

Write-Host ""
Write-Host "==============================================" -ForegroundColor Green
Write-Host "      Installation terminee !"                  -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green
Info "Sur cet ordinateur : http://localhost:$Port"
Info "Autres ordinateurs : http://${Ip}:$Port"
Info "Demarrer           : icone PIRO SCOLARIS sur le Bureau"
Info "Sauvegarder        : icone PIRO SCOLARIS - Sauvegarde"
Info "Mettre a jour      : $Dossier\mettre-a-jour.bat"
Info "Nom / logo         : menu Configuration une fois connecte"
Write-Host ""

$Lancer = Get-Param 'SMS_LANCER' ''
if (-not $Lancer) { $Lancer = Demander "Demarrer le serveur maintenant ? (o/n)" 'o' }
if ($Lancer -match '^(o|oui|y|yes)$') {
    Start-Process (Join-Path $Dossier 'lancer.bat') -WorkingDirectory $Dossier
}

try { Stop-Transcript | Out-Null } catch {}
if ($DepuisBat) { exit 0 }
