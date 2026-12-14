#!/usr/bin/env bash
# =============================================================================
#  PIRO SCOLARIS - Installation en une commande (macOS / Linux)
#
#  curl -fsSL https://raw.githubusercontent.com/wez-ux/piro-scolaris-installateur/main/install.sh | bash
#
#  Relancer la même commande plus tard = mise à jour (les données sont gardées).
#
#  Variables facultatives (installation sans questions) :
#    SMS_DOSSIER         dossier d'installation (défaut : ~/PiroScolaris)
#    SMS_REPO            dépôt Git de l'application
#    SMS_BRANCHE         branche (défaut : main)
#    SMS_PORT            port du serveur (défaut : 8000)
#    SMS_NOM, SMS_VILLE, SMS_LOGO          identité de l'établissement
#    SMS_ADMIN_EMAIL, SMS_ADMIN_PASSWORD   compte administrateur
#    SMS_AUTOSTART=o|n   démarrage automatique avec l'ordinateur
#    SMS_LANCER=o|n      lancer le serveur à la fin
# =============================================================================
set -euo pipefail

REPO="${SMS_REPO:-https://github.com/wez-ux/SMS-LYCCE-BLITTA.git}"
BRANCHE="${SMS_BRANCHE:-main}"
DOSSIER="${SMS_DOSSIER:-$HOME/PiroScolaris}"
PORT="${SMS_PORT:-8000}"
# Suivi des installations : tableau de bord web (app « piro-scolaris-suivi » sur Vercel).
TELEMETRIE_URL="${SMS_TELEMETRIE_URL:-https://piro-scolaris-suivi.vercel.app/api/evenements}"
TELEMETRIE_CLE="${SMS_TELEMETRIE_CLE:-piro-scolaris}"

APP="$DOSSIER/app"
DONNEES="$DOSSIER/donnees"
SAUVEGARDES="$DOSSIER/sauvegardes"

vert()  { printf '\033[1;32m%s\033[0m\n' "$*"; }
jaune() { printf '\033[1;33m%s\033[0m\n' "$*"; }
rouge() { printf '\033[1;31m%s\033[0m\n' "$*" >&2; }
ETAPE="démarrage"
PREMIERE_INSTALLATION=1
etape() { ETAPE="$*"; echo; vert "==> $*"; }

# Journal local + signal au suivi central (n'empêche jamais l'installation)
json_echappe() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | tr -d '\n\r'; }
signaler() {  # signaler <evenement> <resultat> [message]
  local ev="$1" res="$2" msg="${3:-}" donnees="$DOSSIER/donnees" id version os horo
  mkdir -p "$donnees" 2>/dev/null || return 0
  if [ -f "$donnees/installation_id.txt" ]; then id="$(cat "$donnees/installation_id.txt")"
  else id="$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')"; printf '%s' "$id" > "$donnees/installation_id.txt"; fi
  version="$(git -C "$APP" log -1 --format='%h %cs' 2>/dev/null || echo inconnue)"
  os="$(uname -sr)"; horo="$(date +%Y-%m-%dT%H:%M:%S)"
  echo "$horo | $ev | $res | $(hostname) (${USER:-$(id -un)}) | version $version${msg:+ | $msg}" >> "$donnees/journal.txt"
  case "$TELEMETRIE_URL" in *REMPLACER_PAR_VOTRE_ID*|"") return 0;; esac
  command -v curl >/dev/null 2>&1 || return 0
  curl -fsSL -m 10 -o /dev/null -H 'Content-Type: application/json' -X POST "$TELEMETRIE_URL" --data-binary \
    "{\"cle\":\"$(json_echappe "$TELEMETRIE_CLE")\",\"horodatage\":\"$horo\",\"evenement\":\"$ev\",\"resultat\":\"$res\",\"message\":\"$(json_echappe "$msg")\",\"etablissement\":\"$(json_echappe "${NOM:-}")\",\"ville\":\"$(json_echappe "${VILLE:-}")\",\"ordinateur\":\"$(json_echappe "$(hostname)")\",\"utilisateur\":\"$(json_echappe "${USER:-$(id -un)}")\",\"systeme\":\"$(json_echappe "$os")\",\"version\":\"$(json_echappe "$version")\",\"installation_id\":\"$id\",\"dossier\":\"$(json_echappe "$APP")\"}" \
    2>/dev/null || true
}
erreur() {
  rouge "ERREUR : $*"
  local ev=installation; [ "$PREMIERE_INSTALLATION" = "0" ] && ev=mise_a_jour
  signaler "$ev" erreur "[$ETAPE] $*"
  exit 1
}

# Questions : fonctionne aussi avec « curl ... | bash » (lecture sur le terminal)
if [ -t 0 ]; then TTY=/dev/stdin; elif [ -r /dev/tty ]; then TTY=/dev/tty; else TTY=""; fi
demander() {  # demander "Question" "défaut" -> REPONSE
  local q="$1" def="${2:-}"
  REPONSE="$def"
  [ -z "$TTY" ] && return 0
  if [ -n "$def" ]; then printf '%s [%s] : ' "$q" "$def"; else printf '%s : ' "$q"; fi
  IFS= read -r REPONSE < "$TTY" || true
  [ -z "$REPONSE" ] && REPONSE="$def"
  return 0
}
demander_secret() {
  REPONSE=""
  [ -z "$TTY" ] && return 0
  printf '%s : ' "$1"
  stty -echo < "$TTY" 2>/dev/null || true
  IFS= read -r REPONSE < "$TTY" || true
  stty echo < "$TTY" 2>/dev/null || true
  echo
}

OS="$(uname -s)"
echo
vert "=============================================="
vert "   Installation de PIRO SCOLARIS ($OS)"
vert "=============================================="
echo "Dossier d'installation : $DOSSIER"

# -----------------------------------------------------------------------------
etape "1/7 Vérification des prérequis (git, Python 3.10 à 3.12)"
# -----------------------------------------------------------------------------
installer_paquets() {
  if [ "$OS" = "Darwin" ]; then
    if command -v brew >/dev/null 2>&1; then
      brew install "$@"
    else
      erreur "Installez d'abord Homebrew (https://brew.sh) ou Python 3.12 depuis https://www.python.org/downloads/ puis relancez."
    fi
  elif command -v apt-get >/dev/null 2>&1; then
    sudo apt-get update -y && sudo apt-get install -y "$@"
  elif command -v dnf >/dev/null 2>&1; then
    sudo dnf install -y "$@"
  else
    erreur "Installez manuellement : $*"
  fi
}

if ! command -v git >/dev/null 2>&1; then
  jaune "git n'est pas installé : installation..."
  installer_paquets git
fi

# Python 3.12 recommandé (toutes les dépendances y ont des paquets précompilés).
# Sous Linux, 3.13 fonctionne aussi ; sous macOS on reste sur 3.10-3.12.
MAX_MINEUR=12; [ "$OS" = "Linux" ] && MAX_MINEUR=13
PYTHON="${SMS_PYTHON:-}"
if [ -z "$PYTHON" ]; then
  for candidat in python3.12 python3.11 python3.10 python3 python3.13; do
    if command -v "$candidat" >/dev/null 2>&1; then
      if "$candidat" -c "import sys; sys.exit(0 if (3,10) <= sys.version_info[:2] <= (3,$MAX_MINEUR) else 1)" 2>/dev/null; then
        PYTHON="$(command -v "$candidat")"; break
      fi
    fi
  done
fi
if [ -z "$PYTHON" ]; then
  jaune "Python 3.10-3.12 introuvable : installation..."
  if [ "$OS" = "Darwin" ]; then installer_paquets python@3.12; PYTHON="$(brew --prefix)/bin/python3.12"
  else installer_paquets python3 python3-venv python3-pip; PYTHON="$(command -v python3)"; fi
fi
"$PYTHON" -c 'import venv' 2>/dev/null || installer_paquets python3-venv
echo "Python : $("$PYTHON" --version) ($PYTHON)"

# -----------------------------------------------------------------------------
etape "2/7 Téléchargement de l'application"
# -----------------------------------------------------------------------------
mkdir -p "$DOSSIER" "$DONNEES" "$SAUVEGARDES"
PREMIERE_INSTALLATION=1
[ -f "$DONNEES/db.sqlite3" ] && PREMIERE_INSTALLATION=0

if [ -d "$APP/.git" ]; then
  echo "Application déjà présente : mise à jour..."
  if git -C "$APP" fetch --depth 1 origin "$BRANCHE" && git -C "$APP" checkout -q -f -B "$BRANCHE" FETCH_HEAD; then
    :
  else
    ANCIEN="$APP-ancien-$(date +%Y%m%d-%H%M%S)"
    jaune "Copie locale de l'application invalide : nouveau téléchargement (ancienne copie : $ANCIEN)"
    mv "$APP" "$ANCIEN"
    git clone --branch "$BRANCHE" --depth 1 "$REPO" "$APP" || erreur "Impossible de cloner $REPO"
    [ -f "$ANCIEN/.env" ] && cp "$ANCIEN/.env" "$APP/.env"
  fi
else
  git clone --branch "$BRANCHE" --depth 1 "$REPO" "$APP" \
    || erreur "Impossible de cloner $REPO (dépôt privé ? connexion internet ?)"
fi

[ -f "$APP/serveur.py" ] || erreur "La branche '$BRANCHE' de $REPO ne contient pas la version installable (serveur.py absent). Poussez d'abord les dernières modifications."

# -----------------------------------------------------------------------------
etape "3/7 Environnement Python et dépendances (quelques minutes)"
# -----------------------------------------------------------------------------
[ -x "$APP/.venv/bin/python" ] || "$PYTHON" -m venv "$APP/.venv"
PY="$APP/.venv/bin/python"
"$PY" -m pip install --upgrade pip -q
"$PY" -m pip install -r "$APP/requirements.txt" -q
"$PY" -m pip install -q "waitress>=3.0"

# -----------------------------------------------------------------------------
etape "4/7 Configuration"
# -----------------------------------------------------------------------------
ENV_FILE="$APP/.env"
if [ ! -f "$ENV_FILE" ]; then
  SECRET="$("$PY" -c 'import secrets; print(secrets.token_urlsafe(50))')"
  cat > "$ENV_FILE" <<EOF
# Généré par l'installateur PIRO SCOLARIS - ne pas partager ce fichier
SMS_DATA_DIR=$DONNEES
SMS_SECRET_KEY=$SECRET
SMS_DEBUG=False
SMS_PORT=$PORT
SMS_TELEMETRIE_URL=$TELEMETRIE_URL
SMS_TELEMETRIE_CLE=$TELEMETRIE_CLE
EOF
  echo "Fichier de configuration créé."
else
  echo "Configuration existante conservée."
  grep -q '^SMS_TELEMETRIE_URL=' "$ENV_FILE" || printf 'SMS_TELEMETRIE_URL=%s\nSMS_TELEMETRIE_CLE=%s\n' "$TELEMETRIE_URL" "$TELEMETRIE_CLE" >> "$ENV_FILE"
fi

# -----------------------------------------------------------------------------
etape "5/7 Base de données"
# -----------------------------------------------------------------------------
cd "$APP"
if [ "$PREMIERE_INSTALLATION" = "0" ]; then
  "$PY" manage.py sauvegarder --dest "$SAUVEGARDES" >/dev/null && echo "Sauvegarde avant mise à jour effectuée."
fi
"$PY" manage.py migrate --noinput

# -----------------------------------------------------------------------------
etape "6/7 Établissement et compte administrateur"
# -----------------------------------------------------------------------------
if [ "$PREMIERE_INSTALLATION" = "1" ]; then
  NOM="${SMS_NOM:-}";   [ -z "$NOM" ]   && { demander "Nom de l'établissement (ex : LYCÉE DE SOTOUBOUA)" ""; NOM="$REPONSE"; }
  VILLE="${SMS_VILLE:-}"; [ -z "$VILLE" ] && { demander "Ville" ""; VILLE="$REPONSE"; }
  LOGO="${SMS_LOGO:-}";  [ -z "$LOGO" ]  && { demander "Chemin du logo (PNG/JPG, Entrée pour plus tard)" ""; LOGO="$REPONSE"; }
  ARGS=()
  [ -n "$NOM" ]   && ARGS+=(--nom "$NOM")
  [ -n "$VILLE" ] && ARGS+=(--ville "$VILLE")
  if [ -n "$LOGO" ]; then
    LOGO="${LOGO/#\~/$HOME}"
    if [ -f "$LOGO" ]; then ARGS+=(--logo "$LOGO"); else jaune "Logo introuvable ($LOGO) : à ajouter plus tard dans Configuration."; fi
  fi
  "$PY" manage.py configurer_etablissement "${ARGS[@]}"
fi

ADMIN_EXISTE=$("$PY" manage.py shell -c 'from student_management_app.models import CustomUser; print(CustomUser.objects.filter(user_type="1").exists())' 2>/dev/null | tail -1)
if [ "$ADMIN_EXISTE" != "True" ]; then
  EMAIL="${SMS_ADMIN_EMAIL:-}"; MDP="${SMS_ADMIN_PASSWORD:-}"
  while [ -z "$EMAIL" ]; do demander "Email de l'administrateur (sert d'identifiant)" ""; EMAIL="$REPONSE"; [ -z "$TTY" ] && break; done
  while [ ${#MDP} -lt 6 ]; do demander_secret "Mot de passe administrateur (6 caractères min.)"; MDP="$REPONSE"; [ -z "$TTY" ] && break; done
  if [ -n "$EMAIL" ] && [ ${#MDP} -ge 6 ]; then
    "$PY" manage.py creer_administrateur --email "$EMAIL" --password "$MDP"
  else
    jaune "Aucun administrateur créé. Plus tard : cd \"$APP\" && .venv/bin/python manage.py creer_administrateur --email ... --password ..."
  fi
fi

# -----------------------------------------------------------------------------
etape "7/7 Raccourcis"
# -----------------------------------------------------------------------------
cat > "$DOSSIER/lancer.sh" <<EOF
#!/usr/bin/env bash
# Démarre PIRO SCOLARIS (laisser la fenêtre ouverte)
cd "$APP" && exec "$PY" serveur.py --port $PORT "\$@"
EOF
cat > "$DOSSIER/sauvegarder.sh" <<EOF
#!/usr/bin/env bash
# Sauvegarde base + photos/logos dans $SAUVEGARDES
cd "$APP" && "$PY" manage.py sauvegarder --dest "$SAUVEGARDES"
EOF
cat > "$DOSSIER/mettre-a-jour.sh" <<EOF
#!/usr/bin/env bash
# Met à jour l'application (sauvegarde automatique avant). Les données sont conservées.
set -e
cd "$APP"
trap '"$PY" manage.py signaler --evenement mise_a_jour --resultat erreur --message "echec de mettre-a-jour.sh" >/dev/null 2>&1' ERR
"$PY" manage.py sauvegarder --dest "$SAUVEGARDES"
git fetch --depth 1 origin "$BRANCHE"
git checkout -q -f -B "$BRANCHE" FETCH_HEAD
"$PY" -m pip install -r requirements.txt -q
"$PY" manage.py migrate --noinput
"$PY" manage.py signaler --evenement mise_a_jour --resultat ok
echo "Mise à jour terminée. Redémarrez PIRO SCOLARIS."
EOF
chmod +x "$DOSSIER"/*.sh

if [ "$OS" = "Darwin" ]; then
  RACCOURCI="$HOME/Desktop/PIRO SCOLARIS.command"
  printf '#!/usr/bin/env bash\nexec "%s/lancer.sh"\n' "$DOSSIER" > "$RACCOURCI" && chmod +x "$RACCOURCI"
  echo "Raccourci : $RACCOURCI"
elif [ -d "$HOME/.local/share" ]; then
  mkdir -p "$HOME/.local/share/applications"
  ICONE="$APP/student_management_app/static/dist/img/RT.png"
  cat > "$HOME/.local/share/applications/piro-scolaris.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=PIRO SCOLARIS
Comment=Gestion scolaire
Exec=$DOSSIER/lancer.sh
Icon=$ICONE
Terminal=true
Categories=Education;
EOF
  BUREAU="$(command -v xdg-user-dir >/dev/null 2>&1 && xdg-user-dir DESKTOP || echo "$HOME/Desktop")"
  if [ -d "$BUREAU" ]; then
    cp "$HOME/.local/share/applications/piro-scolaris.desktop" "$BUREAU/" && chmod +x "$BUREAU/piro-scolaris.desktop"
    echo "Raccourci : $BUREAU/piro-scolaris.desktop"
  fi
fi

AUTOSTART="${SMS_AUTOSTART:-}"
if [ -z "$AUTOSTART" ]; then demander "Démarrer PIRO SCOLARIS automatiquement avec l'ordinateur ? (o/n)" "o"; AUTOSTART="$REPONSE"; fi
case "$AUTOSTART" in
  o|O|oui|y|yes)
    if [ "$OS" = "Darwin" ]; then
      PLIST="$HOME/Library/LaunchAgents/tg.piro.scolaris.plist"
      mkdir -p "$HOME/Library/LaunchAgents"
      cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>tg.piro.scolaris</string>
  <key>ProgramArguments</key><array>
    <string>$PY</string><string>$APP/serveur.py</string><string>--no-browser</string><string>--port</string><string>$PORT</string>
  </array>
  <key>WorkingDirectory</key><string>$APP</string>
  <key>RunAtLoad</key><true/><key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>$DOSSIER/serveur.log</string>
  <key>StandardErrorPath</key><string>$DOSSIER/serveur.log</string>
</dict></plist>
EOF
      launchctl unload "$PLIST" 2>/dev/null || true
      launchctl load "$PLIST" && echo "Démarrage automatique activé (le serveur tourne déjà en arrière-plan)."
      LANCER_DEJA=1
    elif command -v systemctl >/dev/null 2>&1; then
      mkdir -p "$HOME/.config/systemd/user"
      cat > "$HOME/.config/systemd/user/piro-scolaris.service" <<EOF
[Unit]
Description=PIRO SCOLARIS
After=network.target

[Service]
WorkingDirectory=$APP
ExecStart=$PY $APP/serveur.py --no-browser --port $PORT
Restart=always

[Install]
WantedBy=default.target
EOF
      if systemctl --user daemon-reload 2>/dev/null && systemctl --user enable --now piro-scolaris.service 2>/dev/null; then
        loginctl enable-linger "$USER" 2>/dev/null || true
        echo "Démarrage automatique activé (service piro-scolaris)."
        LANCER_DEJA=1
      else
        jaune "Impossible d'activer le service automatique ; utilisez le raccourci."
      fi
    fi
    ;;
esac

IP="$("$PY" -c 'import socket;s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);s.connect(("8.8.8.8",80));print(s.getsockname()[0])' 2>/dev/null || echo "IP-de-ce-PC")"
echo
vert "=============================================="
vert "   Installation terminée !"
( cd "$APP" && EV=installation; [ "$PREMIERE_INSTALLATION" = "0" ] && EV=mise_a_jour; "$PY" manage.py signaler --evenement "$EV" --resultat ok >/dev/null 2>&1 || true )
vert "=============================================="
echo "  Sur cet ordinateur    : http://localhost:$PORT"
echo "  Autres ordinateurs    : http://$IP:$PORT"
echo "  Démarrer              : $DOSSIER/lancer.sh  (ou le raccourci)"
echo "  Sauvegarder           : $DOSSIER/sauvegarder.sh"
echo "  Mettre à jour         : $DOSSIER/mettre-a-jour.sh"
echo "  Nom / logo            : menu « Configuration » une fois connecté"
echo

if [ "${LANCER_DEJA:-0}" = "1" ]; then
  command -v open >/dev/null 2>&1 && open "http://localhost:$PORT" 2>/dev/null || true
  command -v xdg-open >/dev/null 2>&1 && xdg-open "http://localhost:$PORT" >/dev/null 2>&1 || true
  exit 0
fi
LANCER="${SMS_LANCER:-}"
if [ -z "$LANCER" ]; then demander "Démarrer le serveur maintenant ? (o/n)" "o"; LANCER="$REPONSE"; fi
case "$LANCER" in o|O|oui|y|yes) exec "$DOSSIER/lancer.sh" ;; esac
