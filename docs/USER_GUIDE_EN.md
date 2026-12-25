# mDOSBOX: user guide

Version 1.1.6 · macOS 15 or later, Apple Silicon · DESKTOP MAC TOOLKIT

mDOSBOX organizes, sets up and launches your DOS games with DOSBox Staging, which ships inside the app. No games are included. The screenshots in this guide show fictitious games.

## Installation

1. On [github.com/starbudweiser/mDOSBOX](https://github.com/starbudweiser/mDOSBOX/releases), download the Mac .zip archive of the latest release.
2. Unzip it and drag mDOSBOX into your Applications folder. Automatic updates require it.
3. Open the app.

![First launch](img/welcome-en.png)

## The main window

![Main window](img/main-en.png)

- Top: engine status, C:\> prompt, folder scan, add a game, settings.
- Left: search (⌘F) by title, genre, studio or executable, the All, Favorites, Recent and MT-32 filters, and the game list.
- Middle: the game page and four settings cards.
- Bottom: key mapper, captures and saves, log.

## Adding games

### One game (⌘N)

![Add a game](img/add-en.png)

- Choose a folder or a .ZIP archive. The archive is extracted into the default DOS folder when you confirm, and left untouched.
- Check the name, executable (.EXE, .COM, .BAT), genre, year and color.
- Add an .ISO or .CUE image if the game has a CD.
- A hardware preset picked from the list replaces the Auto Config settings.
- For a GOG folder, the executable and CD image are read from its `dosbox*.conf` file.

### A whole folder

**Scan Folder** adds every subfolder that contains a DOS program. Names starting with `_` or a dot are ignored, and games already listed are not added twice. If the chosen folder is itself a game, it is added on its own. A game in that folder that was deleted or renamed on disk is removed from the library.

### Auto Config

Auto Config recognizes a game from its files, executables and folder name, using a database of more than 70 games. Otherwise the app looks for a known engine (Doom, Build, SCUMM, Sierra SCI, DOS/4GW) or applies balanced settings. Without MT-32 ROMs, FluidSynth takes over.

## Setting up a game

| Card | Settings |
| --- | --- |
| Video | shader, 4:3, integer or fill aspect, window or full screen, VSync |
| Audio | sound card, MIDI synth (FluidSynth, MT-32, CoreAudio), effects, volume |
| Processor | core, architecture, cycles, 4 to 64 MB of memory |
| Drives | C:\ folder, D:\ CD image, executable, arguments |

Change the executable and arguments in the .conf editor. Changing a card regenerates the .conf file; if you had edited it by hand, a `.conf.bak` copy is kept next to it.

## Playing

- **Launch** (⌘R) and **Stop**. By default mDOSBOX hides while you play.
- Launching another game closes the running one.
- **C:\> Prompt** (⌘T) opens DOS in the default DOS folder.
- **Key Mapper** sets up keys and controller.
- The ⋯ menu handles favorites, the folder in Finder, duplicating the profile and removing it from the library (game files stay).

The footer lists what the app handles at launch (DOS Doctor): Gravis UltraSound, a Sierra sound setup repaired in a copy, a CD image mounted on D:. Game files are not changed.

## The .conf editor and the log

![.conf editor](img/conf-en.png)

The list on the left shows the sections. **Save** keeps your version for later launches, **Reset** goes back to the generated file. The DOSBox Staging log appears underneath and can be copied or cleared.

## Captures and saves

![Captures and saves](img/media-en.png)

- In game: ⌘F5 (screenshot), ⌘F7 (.AVI video), ⌘F6 (.WAV sound).
- **OCR** reads the text in a screenshot, on your Mac.
- The investigation notebook saves as you type.
- A snapshot is a .ZIP archive of the game folder. The app makes one after a session of at least 30 seconds and keeps the last ten automatic ones.
- **Restore** overwrites the game files after a confirmation; files added since then stay.
- **Delete** erases the snapshot at once, without confirmation.

## Settings (⌘,)

![Settings, General tab](img/set-general-en.png)

- General: theme, roundness, language (French, English, Spanish, Italian), DOS folder, hiding while playing.
- Engine: bundled or external binary, shader and full screen for new games.
- Audio & ROMs: MT-32 or CM-32L ROM import, included TimGM6mb SoundFont, GeneralUser GS and FluidR3 GM downloads, .SF2 import.
- Updates: daily GitHub check, automatic install outside games.

## Your files

Everything is in `~/Library/Application Support/mDOSBOX/`: library, profiles, captures, snapshots (`backups`), notes, ROMs, SoundFonts. The network is used to check for updates and to download SoundFonts.

## Troubleshooting

| Problem | What to do |
| --- | --- |
| Engine not found | Settings > Engine, switch back to Bundled |
| Windows program rejected | Use the DOS version of the game |
| DOSBox exits with a code | Read the game log |
| No MT-32 music | Import the ROMs or switch to FluidSynth |
| Update refused | Move the app to Applications |

## License and support

MIT license, as is, without warranty. Built around DOSBox Staging, with no affiliation with its authors.
♥ Support the project (optional): [github.com/sponsors/starbudweiser](https://github.com/sponsors/starbudweiser)
