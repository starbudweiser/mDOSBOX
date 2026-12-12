# Architecture de mDOSBOX

## 1. Vue d'ensemble

`mDOSBOX` est une application macOS native (Swift 5.9+, SwiftUI + AppKit, sans dépendance externe) qui encapsule **DOSBox Staging** (binaire Universal/ARM64 embarqué dans le bundle `.app` avec option de binaire externe personnalisé).

- **Design** : Socle **Flat Round** (sombre pastel `#84c2ff`, clair sable orange `#e78a4e`, surfaces mates `#131316`/`#1c1c1f`/`#232327` et `#ece3d0`/`#f7f1e3`, barre de titre compacte 36 px).
- **Emplacement** : `/Volumes/OWC 6To/TAF/DEV/APPLICATIONS/mDOSBOX` (famille DESKTOP MAC TOOLKIT, installé dans `~/Applications/Applications Personnelles`).
- **Identifiants de paquet** :
  - Production : `fr.stephan.mdosbox`
  - Développement / test isolé : `fr.stephan.mdosbox.dev` (dossier de données et préférences séparés, remis à zéro à chaque build de test).
- **Langues** : français (`fr`), anglais (`en`), espagnol (`es`), italien (`it`), sélection automatique selon le système (repli anglais) + surcharge dans Réglages.
- **Auteurs (« À propos »)** : `Starbudweiser & Antigravity (Google DeepMind)`.

---

## 2. Intégration du moteur DOSBox Staging

1. **Binaire embarqué (`Contents/Resources/dosbox-staging/`)** :
   - Le script `scripts/fetch_dosbox_staging.sh` télécharge la dernière release officielle macOS Universal (`dosbox-staging-*.dmg`) depuis `github.com/dosbox-staging/dosbox-staging/releases`, vérifie l'intégrité, extrait le binaire `dosbox`, ses bibliothèques dynamiques (`.dylib`) et ses ressources (`resources/glshaders`, `resources/translations`, `resources/freedos-keyboard`, etc.) dans `Resources/dosbox-staging/`.
   - Lors de la signature (`sign_app.sh`), les bibliothèques et le binaire embarqué sont signés avec le certificat Developer ID (hardened runtime compatible).
2. **Option binaire externe** :
   - Dans `Réglages > Moteur`, l'utilisateur peut choisir un binaire externe (détection auto de `/opt/homebrew/bin/dosbox`, `/usr/local/bin/dosbox` ou sélection manuelle).
   - `EngineManager` vérifie l'exécutabilité et lit `dosbox --version` au démarrage pour afficher le statut réel dans la barre de titre.
3. **Isolation des configurations** :
   - Chaque jeu possède son propre `.conf` généré dans `~/Library/Application Support/mDOSBOX/profiles/<id>.conf` (ou `mDOSBOX-dev` en `.dev`).
   - DOSBox Staging est lancé via `Process` avec `--noprimaryconf --nolocalconf --conf <profil.conf> --working-dir <dossier_jeu>`, sans jamais polluer `~/Library/Preferences/dosbox-staging.conf`.
   - Les flux `stdout` et `stderr` sont capturés en temps réel par `ProcessRunner` pour le journal en direct, le temps de jeu est mesuré entre lancement et arrêt, et le code de sortie est journalisé.

---

## 3. Modules Swift (`Sources/`)

| Module | Responsabilité |
|---|---|
| `mDOSBOXApp.swift` | Point d'entrée SwiftUI/AppKit, `AppDelegate`, fenêtre principale centrée (`fullSizeContentView`, `NSToolbar` unifiée compacte 36 px), raccourcis clavier (`⌘N`, `⌘R`, `⌘,`, `⌘T`), mode `--silent` pour les tests sans prise de focus. |
| `Theme.swift` | Tokens Flat Round (Sombre pastel / Clair sable), niveaux d'arrondis réglables (`Doux`, `Rond`, `Très rond`), modificateurs `.flatCard()`, `.brandTitle()` (`m` coloré `#f59e0b` / `#c25e1a`), styles de boutons centrés. |
| `Localization.swift` | Chargement des 4 dictionnaires (`Resources/Locales/{fr,en,es,it}.json`), clé de traduction `L("...")`, détection langue système + surcharge réglages, vérification exhaustive en tests unitaires. |
| `Models.swift` | `GameProfile` (id, titre, studio, année, genre, icône/couleur pastel, chemin `C:\`, image `D:\`, exécutable, arguments, réglages vidéo/audio/CPU/RAM, temps de jeu, favori, dernier lancement), `AppSettings`, `EngineStatus`, `HardwarePreset`. |
| `LibraryStore.swift` | Persistance JSON atomique (`library.json`), filtrage (`Tous`, `Favoris`, `Récents`, `MT-32`), recherche, import de dossier / `.ZIP` / `.ISO` / `.CUE` / dossier GOG avec scan automatique des `.EXE`/`.COM`/`.BAT`. |
| `ConfGenerator.swift` | Sérialisation bidirectionnelle entre `GameProfile` et le fichier `dosbox-staging` `.conf` (`[sdl]`, `[render]`, `[cpu]`, `[mixer]`, `[midi]`, `[sblaster]`, `[joystick]`, `[autoexec]`), prise en charge des surcharges manuelles dans l'éditeur `.conf`. |
| `EngineManager.swift` | Résolution du binaire embarqué vs externe, détection des ROMs Roland MT-32 (`MT32_CONTROL.ROM`, `MT32_PCM.ROM`, `CM32L_*`) et des SoundFonts `.SF2`, lancement d'un jeu ou de l'invite `C:\>`, capture des logs en direct, mesure du temps de jeu. |
| `MediaAndSavesManager.swift` | Indexation des captures PNG/MP4 générées par DOSBox Staging par jeu, création et restauration d'instantanés `.ZIP` des fichiers de sauvegarde du jeu (sans toucher aux fichiers d'origine sans confirmation). |
| `MainView.swift` | Écran principal (barre de titre compacte 36 px, colonne latérale 288 px + recherche + filtres 2×2 + liste + résumé centré ; fiche jeu + grille 2×2 matérielle + barre de pied) et vue premier lancement. |
| `AddGameSheet.swift` | Feuille modale rayon 26 sur fond opaque Flat Round : glisser-déposer dossier/archive, détection des exécutables, préréglages matériels, choix couleur pastel. |
| `ConfEditorView.swift` | Éditeur `.conf` avec navigation par sections, coloration basique, validation et journal DOSBox Staging en direct. |
| `MediaSavesView.swift` | Galerie des captures/vidéos et gestion des instantanés de sauvegardes par jeu. |
| `SettingsView.swift` | Fenêtre de réglages 640 px à 4 onglets (`Général`, `Moteur`, `Audio & ROMs`, `Mises à jour`), centrée sur la fenêtre principale. |
| `AboutWindow.swift` | Fenêtre « À propos » conforme au modèle Socle (`356 px`, auteurs `Starbudweiser & Antigravity (Google DeepMind)`, lien `♥ Soutenir le projet`). |
| `Updater.swift` | Recherche quotidienne de mises à jour GitHub Releases (`starbudweiser/mDOSBOX`), vérification signature Developer ID, remplacement et relance (bloqué pendant qu'un jeu tourne). |

---

## 4. Stockage et flux de données

```text
~/Library/Application Support/mDOSBOX/   (mDOSBOX-dev en mode .dev)
├── library.json           # Liste des GameProfile (écriture atomique)
├── settings.json          # Préférences utilisateur (thème, arrondis, moteur, langue)
├── profiles/
│   └── <game-id>.conf     # Configuration DOSBox Staging générée/éditée
├── captures/
│   └── <game-id>/         # Captures écran PNG & vidéos MP4 (capture_dir)
├── backups/
│   └── <game-id>/         # Instantanés ZIP de sauvegardes
├── mt32-roms/             # ROMs Roland MT-32 / CM-32L copiées par l'utilisateur
└── soundfonts/            # Fichiers .SF2 pour FluidSynth
```

Flux principal de lancement :
1. L'utilisateur clique sur **Lancer** (`GameProfile`).
2. `ConfGenerator` écrit/synchronise `profiles/<id>.conf` (en injectant `capture_dir`, `romdir` MT-32 et `soundfont` configurés).
3. `EngineManager` lance le binaire `dosbox` en sous-processus, met à jour l'état actif et diffuse la sortie vers le journal.
4. À la sortie du jeu, `LibraryStore` incrémente `playtimeSeconds`, met à jour `lastPlayedAt` et réindexe `captures/<id>/`.

---

## 5. Build, tests et distribution

- `Package.swift` : cible exécutable `mDOSBOX` + cible `mDOSBOXTests` (tests unitaires : génération `.conf`, scan exécutables, persistance `LibraryStore`, exhaustivité des clés `fr`/`en`/`es`/`it`, résolution moteur).
- `scripts/build.sh` : assemble `mDOSBOX.app` (et `mDOSBOX.dev.app` avec `--dev`, données remises à zéro), embarque le binaire DOSBox Staging + ressources + icône plate `assets/AppIcon.icns`, puis signe via `/Volumes/OWC 6To/TAF/DEV/_TOOLS/sign_app.sh`.
- `scripts/release.sh` : tests, build release, notarisation via `notarize_app.sh`, création de l'archive `.zip` pour GitHub Releases.
- Icône : icône d'appli plate 1024 px (motif blanc clair sur fond coloré ambre CRT, compatible mode sombre macOS) + icône de dossier bleu nuit via `Socle/outils/icone_dossier.sh`.
