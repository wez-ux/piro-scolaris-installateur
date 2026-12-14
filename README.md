# PIRO SCOLARIS : installateur

Ce dépôt installe **PIRO SCOLARIS**, l'application de gestion scolaire (bulletins, notes, promotions…), sur l'ordinateur d'un établissement. Une seule commande suffit.

Le script :

1. installe **Git** et **Python 3.12** s'ils manquent ;
2. télécharge l'application depuis GitHub ;
3. crée l'environnement Python et installe les dépendances ;
4. crée une **base de données neuve et vide**, propre à l'établissement ;
5. demande le **nom**, la **ville** et le **logo** de l'établissement, puis le compte administrateur ;
6. crée les raccourcis (Bureau, démarrage automatique) ;
7. démarre le serveur local, accessible depuis tous les PC du réseau de l'établissement.

## Installation

### Windows 10 / 11

**Option 1 (un clic)** : téléchargez `installer.bat`, puis double-cliquez dessus.

**Option 2 (une commande)** : ouvrez PowerShell et collez :

```powershell
irm https://raw.githubusercontent.com/wez-ux/piro-scolaris-installateur/main/installer.ps1 | iex
```

### macOS / Linux

```bash
curl -fsSL https://raw.githubusercontent.com/wez-ux/piro-scolaris-installateur/main/install.sh | bash
```

> **Dépôt privé** : si le dépôt de l'application est privé, Git demande de se connecter à GitHub pendant l'installation. Sous Windows, une fenêtre de connexion s'ouvre. Sous macOS/Linux, il faut saisir un *token* GitHub à la place du mot de passe.

## Après l'installation

| Action | Windows | macOS / Linux |
|---|---|---|
| Démarrer | icône **PIRO SCOLARIS** sur le Bureau | `~/PiroScolaris/lancer.sh` (ou raccourci) |
| Sauvegarder | icône **PIRO SCOLARIS - Sauvegarde** | `~/PiroScolaris/sauvegarder.sh` |
| Mettre à jour | `PiroScolaris\mettre-a-jour.bat` | `~/PiroScolaris/mettre-a-jour.sh` |

- **Sur l'ordinateur serveur**, ouvrez http://localhost:8000.
- **Sur les autres PC du réseau**, ouvrez `http://<IP du serveur>:8000`. L'adresse s'affiche dans la fenêtre du serveur.
- **Nom, logo, ville, en-têtes des bulletins** : connectez-vous en administrateur, puis ouvrez le menu **Configuration**.

Relancer l'installateur sert aussi de **mise à jour**. Il fait une sauvegarde automatique avant, et les données sont conservées.

## Suivi des installations

Chaque installation, mise à jour (réussie ou en échec) et chaque démarrage, au plus une fois par jour, est :

- **noté sur le PC** dans `donnees/journal.txt`, consultable aussi dans l'application (menu **Configuration → Historique**) ;
- **envoyé au tableau de bord web de l'auteur** quand internet est disponible : établissement, nom du PC, utilisateur, version, résultat. Aucune donnée d'élève n'est envoyée.

Le tableau de bord est une application séparée (dépôt `piro-scolaris-suivi`, déployée sur Vercel). Son README explique le déploiement et l'URL à mettre dans `installer.ps1` et `install.sh` (`TelemetrieUrl` / `TELEMETRIE_URL`).

## Organisation des fichiers

```
PiroScolaris/
├── app/            le code (mis à jour par Git, ne rien y modifier)
│   └── .env        réglages générés : clé secrète, dossier des données…
├── donnees/        LES DONNÉES DE L'ÉTABLISSEMENT
│   ├── db.sqlite3  base de données
│   ├── media/      photos, logos, QR codes
│   └── journal.txt historique des installations / mises à jour
├── sauvegardes/    sauvegardes .zip (les 20 dernières sont gardées)
├── lancer.(bat|sh)
├── sauvegarder.(bat|sh)
└── mettre-a-jour.(bat|sh)
```

Les données (`donnees/`) sont séparées du code (`app/`). Une mise à jour ne touche donc jamais aux notes ni aux élèves.

**Conseil** : copiez régulièrement le dossier `sauvegardes/` sur une clé USB.

### Restaurer une sauvegarde

1. Arrêtez le serveur (fermez sa fenêtre).
2. Ouvrez le `.zip` voulu dans `sauvegardes/`.
3. Remplacez `donnees/db.sqlite3` et `donnees/media/` par ceux du zip.
4. Relancez PIRO SCOLARIS.

## Installation sans questions (automatisation)

Toutes les réponses peuvent être fournies par variables d'environnement :

```bash
SMS_NOM="LYCÉE DE SOTOUBOUA" SMS_VILLE="Sotouboua" SMS_LOGO="$HOME/logo.png" \
SMS_ADMIN_EMAIL="proviseur@lycee.tg" SMS_ADMIN_PASSWORD="********" \
SMS_AUTOSTART=o SMS_LANCER=o \
bash install.sh
```

Autres variables :

- `SMS_DOSSIER` : dossier d'installation ;
- `SMS_REPO` : dépôt de l'application ;
- `SMS_BRANCHE` : branche (`main` par défaut) ;
- `SMS_PORT` : port (`8000` par défaut).

## Dépannage

- **Les autres PC ne se connectent pas** :
  - vérifiez qu'ils sont sur le même réseau (Wi-Fi ou câble) ;
  - sous Windows, acceptez l'autorisation du pare-feu au premier lancement.
- **« Port déjà utilisé »** : PIRO SCOLARIS tourne déjà, par exemple via le démarrage automatique. Ouvrez simplement http://localhost:8000.
- **Mot de passe administrateur oublié** : dans le dossier `app`, lancez :

  ```
  .venv\Scripts\python manage.py creer_administrateur --email admin@... --password NOUVEAU
  ```

  Sous macOS/Linux, utilisez `.venv/bin/python` à la place de `.venv\Scripts\python`.
