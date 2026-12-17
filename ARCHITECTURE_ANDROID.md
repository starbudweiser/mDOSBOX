# Architecture de mDOSBOX Android

## 1. Appareils visés

- **Appareils** : tablettes et téléphones Android, `arm64-v8a`, Android 10 (API 29) ou plus, OpenGL ES 3.0.
- **Écran** : toute taille et toute résolution. Mise en page à deux colonnes à partir de 600 dp de large en paysage, une colonne sinon. La résolution et la fréquence affichées sont lues sur l'appareil.
- **Saisie** : doigt (pavé tactile ou clic direct) et, si l'appareil en a un, stylet (survol, gomme ou bouton = clic droit). Rien n'exige un stylet.

---

## 2. Moteur d'émulation embarqué

Deux options possibles (à valider avant codage) :

1. **Option recommandée — Cœur natif `dosbox-pure` (libretro `arm64-v8a`) embarqué dans l'APK (`libdosbox_pure.so`)** :
   - Moteur DOSBox moderne C++ complet en une seule bibliothèque `.so` ARM64 (0 dépendance externe, 100 % hors ligne).
   - Lance directement dossiers, `.ZIP`, `.ISO`/`.CUE`, gère CPU dynamique ARM64, Sound Blaster 16/Pro/AdLib/GUS, Roland MT-32, FluidSynth `.SF2`, et **save states instantanés** (idéal sur tablette !).
   - Piloté par un pont JNI C++ léger (`native/dosbox_bridge.cpp`) connecté à :
     - `GLSurfaceView` (OpenGL ES 3.0 avec shaders CRT adaptatif / Sharp / ratio 4:3)
     - `AudioTrack` / `AAudio` stéréo 48 kHz faible latence
     - Entrées natives Android : **stylet (si présent)** (survol = souris DOS absolue/précise, pointe = clic gauche, bouton stylet = clic droit), tactile (trackpad relatif ou clic direct), clavier MS-DOS virtuel escamotable, pad virtuel et manettes Bluetooth/USB.
2. **Option alternative — Compilation croisée NDK de `dosbox-staging` C++23 + SDL2** :
   - Beaucoup plus complexe (pas de support Android officiel upstream, ~10 dépendances C/C++ à cross-compiler en ARM64 NDK, pas de save states).

---

## 3. Structure du projet (`android/`)

Le code Android vit dans `/Volumes/OWC 6To/TAF/DEV/APPLICATIONS/mDOSBOX/android/` et **réutilise directement** :
- `Sources/mDOSBOXCore/Resources/Database/game_profiles.json` (les 59 profils **Config Auto**),
- Les 4 traductions (`fr`, `en`, `es`, `it`).

```text
android/
├── settings.gradle.kts
├── build.gradle.kts
└── app/
    ├── build.gradle.kts
    └── src/main/
        ├── AndroidManifest.xml          # Permissions stockage /sdcard/DOS, paysage & portrait
        ├── assets/
        │   ├── game_profiles.json       # Copié depuis mDOSBOXCore
        │   └── locales/{fr,en,es,it}.json
        ├── jniLibs/arm64-v8a/
        │   └── libdosbox_pure.so        # Cœur DOSBox ARM64 embarqué
        ├── cpp/
        │   ├── CMakeLists.txt
        │   ├── libretro.h
        │   └── dosbox_bridge.cpp        # Pont JNI (vidéo GLES3, audio, souris stylet, clavier, save states)
        └── java/fr/stephan/mdosbox/
            ├── MainActivity.kt          # Point d'entrée Compose (paysage & mode carnet portrait)
            ├── PlayActivity.kt          # Activité plein écran en jeu (GLSurfaceView + stylet EMR + overlays)
            ├── theme/FlatRoundTheme.kt  # Tokens Socle Flat Round (Sombre pastel / Clair sable)
            ├── core/
            │   ├── Models.kt
            │   ├── Localization.kt
            │   ├── DOSExecutableInspector.kt  # Détection MZ vs Windows PE/NE
            │   ├── GameDatabase.kt            # Config Auto (59 profils + moteurs)
            │   ├── LibraryRepository.kt       # Scan /sdcard/DOS, dossiers + .ZIP + JSON
            │   └── EngineBridge.kt            # Interface Kotlin <-> JNI
            └── ui/
                ├── LibraryScreen.kt     # Écrans 1 (paysage) & 3 (portrait)
                ├── AddGameDialog.kt     # Import dossier/.ZIP + Config Auto
                ├── GameOverlay.kt       # Rails latéraux + Clavier MS-DOS + D-Pad + Save/Load
                ├── SettingsScreen.kt    # Écran 4 (Thème, Langue, Stylet, ROMs/SF2)
                └── AboutDialog.kt       # À propos (Starbudweiser & Antigravity, MIT, Soutenir)
```

---

## 4. Chaîne de compilation et déploiement

- Prérequis à installer sur le Mac (une seule fois) : `openjdk@21`, Android SDK command-line tools (`platforms;android-35`, `build-tools;35.0.0`, `ndk;27.2.12479018`, `cmake;3.22.1`).
- Build APK : `./gradlew assembleDebug` (ou `assembleRelease`).
- Installation directe sur un appareil connecté en USB : `adb install -r app/build/outputs/apk/debug/app-debug.apk`.
- Transfert des jeux MS-DOS : dossier `/sdcard/DOS/` (accessible depuis le Mac via **mMTP** ou `adb push`).
