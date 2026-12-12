# mDOSBOX

macOS interface to organize, configure and launch DOS games with DOSBox Staging.

## About

- **Authors:** Starbudweiser & Antigravity (Google DeepMind)
- **License:** MIT License. © 2026 Starbudweiser.
- **Disclaimer:** Provided as is, without warranty.
- **Origin:** Built around [DOSBox Staging](https://github.com/dosbox-staging/dosbox-staging), with no affiliation with its authors. Part of the **DESKTOP MAC TOOLKIT**.
- Open **mDOSBOX > About mDOSBOX** inside the app for build details.

## Fonctionnalités

- Bibliothèque de jeux DOS avec filtres rapides (`Tous`, `Favoris`, `Récents`, `MT-32`) et recherche instantanée.
- Bouton **Config Auto** relié à une base embarquée de profils DOSBox Staging : identifie le jeu à partir de ses fichiers et exécutables, détecte les moteurs courants (Doom, Build, SCUMM, Sierra SCI, DOS/4GW) et applique les réglages vidéo, audio, CPU et mémoire adaptés (avec repli sur FluidSynth si les ROMs Roland MT-32 sont absentes).
- Moteur DOSBox Staging (Apple Silicon / Universal) embarqué dans le paquet, avec possibilité de sélectionner un binaire externe dans les réglages.
- Réglages matériels par jeu : shaders CRT adaptatifs OpenGL, Sound Blaster 16 / Pro 2 / AdLib / GUS, Roland MT-32 / FluidSynth `.SF2`, cœur CPU et cycles, montage `C:\` et image CD `D:\` (`.ISO` / `.CUE`).
- Éditeur `.conf` isolé par jeu avec navigation par sections et journal DOSBox Staging en direct.
- Galerie des captures d'écran et vidéos (`Ctrl+F5` / `Ctrl+Alt+F5`) et instantanés `.ZIP` des sauvegardes.
- Interface disponible en français, anglais, espagnol et italien, en thèmes sombre et clair sable.

## Compilation locale

```zsh
./scripts/fetch_dosbox_staging.sh
./build_app.sh
```

Pour une édition de test isolée (données remises à zéro) :

```zsh
DEV=1 ./build_app.sh
```

## Support / Soutenir

If you find mDOSBOX useful, you can support the project on GitHub Sponsors: https://github.com/sponsors/starbudweiser

Si mDOSBOX vous est utile, vous pouvez soutenir le projet sur GitHub Sponsors : https://github.com/sponsors/starbudweiser
