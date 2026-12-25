"""mDOSBOX, document « Guide de l'utilisateur » (FR | EN)."""
from socle_pdf import *

d = Doc("guide", ("Guide de l'utilisateur", "User guide"), "cover-guide.jpg")
d.cover(("Installer l'appli, ajouter des jeux, les régler et garder captures et sauvegardes.",
         "Install the app, add games, set them up and keep your captures and saves."))
d.toc()

A = ("Démarrer", "Start")
d.opener("1", ("Prise en main", "Getting started"), ("De l'installation au premier jeu.", "From install to first game."), "start.jpg", A)

d.add(title(A, ("Installation", "Installation")) +
      steps([("Sur github.com/starbudweiser/mDOSBOX, ouvrez la dernière version et téléchargez l'archive .zip pour Mac.",
              "On github.com/starbudweiser/mDOSBOX, open the latest release and download the Mac .zip archive."),
             ("Décompressez-la et glissez mDOSBOX dans le dossier Applications. La mise à jour automatique en a besoin.",
              "Unzip it and drag mDOSBOX into your Applications folder. Automatic updates require it."),
             ("Ouvrez l'appli. Il faut macOS 15 ou plus sur un Mac Apple Silicon.",
              "Open the app. It needs macOS 15 or later on an Apple Silicon Mac.")]) +
      shot("welcome", ("Au premier lancement, la bibliothèque est vide.", "On first launch, the library is empty.")),
      A)

d.add(title(A, ("La fenêtre principale", "The main window")) +
      shot_marked("main", [(36, 2.7), (2, 42), (66, 13.2), (27, 21), (69, 95)],
                  [("État du moteur DOSBox Staging.", "DOSBox Staging engine status."),
                   ("Liste des jeux, avec recherche (⌘F) et filtres.", "Game list, with search (⌘F) and filters."),
                   ("Lancer (⌘R), Config Auto, éditeur .conf et menu ⋯.", "Launch (⌘R), Auto Config, .conf editor and the ⋯ menu."),
                   ("Quatre cartes : vidéo, audio, processeur, lecteurs.", "Four cards: video, audio, processor, drives."),
                   ("Mapper le clavier, captures et sauvegardes, journal.", "Key mapper, captures and saves, log.")]),
      A)

B = ("Ajouter", "Add")
d.opener("2", ("Ajouter des jeux", "Adding games"), ("Un par un ou tout un dossier.", "One at a time or a whole folder."), "why.jpg", B, right=True)

d.add(title(B, ("Un jeu à la fois", "One game at a time")) +
      shot("add", ("La fiche d'ajout après le choix d'un dossier.", "The add sheet after choosing a folder."), width="88mm") +
      bullets([("Cliquez sur <b>Ajouter un jeu</b> (⌘N), puis choisissez un dossier ou une archive .ZIP. L'archive est extraite dans le dossier DOS par défaut quand vous validez l'ajout, et reste intacte.",
                "Click <b>Add Game</b> (⌘N), then choose a folder or a .ZIP archive. The archive is extracted into the default DOS folder when you confirm, and left untouched."),
               ("Vérifiez le nom et l'exécutable. Ajoutez une image .ISO ou .CUE si le jeu a un CD.",
                "Check the name and the executable. Add an .ISO or .CUE image if the game has a CD."),
               ("Un préréglage matériel choisi dans la liste remplace les réglages de Config Auto.",
                "A hardware preset picked from the list replaces the Auto Config settings.")]),
      B)

d.add(title(B, ("Scanner un dossier", "Scanning a folder")) +
      text("<b>Scanner un dossier</b> ajoute chaque sous-dossier qui contient un programme DOS et le règle avec Config Auto. Les sous-dossiers dont le nom commence par _ ou un point sont ignorés. Les jeux déjà présents ne sont pas ajoutés deux fois.",
           "<b>Scan Folder</b> adds every subfolder that contains a DOS program and sets it up with Auto Config. Subfolders whose names start with _ or a dot are ignored. Games already listed are not added twice.", tags=True) +
      text("Si le dossier choisi est lui-même un jeu, il est ajouté seul. Si un jeu de ce dossier a été supprimé ou renommé sur le disque, le scan le retire de la bibliothèque.",
           "If the chosen folder is itself a game, it is added on its own. If a game in that folder has been deleted or renamed on disk, the scan removes it from the library.") +
      h3(("Config Auto", "Auto Config")) +
      text("Config Auto reconnaît un jeu à ses fichiers, à ses exécutables et au nom du dossier. S'il est absent de la base, l'appli cherche un moteur connu (Doom, Build, SCUMM, Sierra SCI, DOS/4GW), sinon applique des réglages équilibrés. Si un jeu demande le MT-32 et que les ROMs manquent, FluidSynth prend le relais.",
           "Auto Config recognizes a game from its files, its executables and the folder name. If it is not in the database, the app looks for a known engine (Doom, Build, SCUMM, Sierra SCI, DOS/4GW), otherwise it applies balanced settings. If a game wants the MT-32 and the ROMs are missing, FluidSynth takes over.") +
      h3(("Dossiers GOG", "GOG folders")) +
      text("Quand un dossier contient un fichier dosbox*.conf, l'ajout y lit l'exécutable et l'image CD.",
           "When a folder contains a dosbox*.conf file, adding it reads the executable and the CD image from it."),
      B)

C = ("Jouer", "Play")
d.opener("3", ("Régler et jouer", "Set up and play"), ("Les quatre cartes, le lancement et l'éditeur.", "The four cards, launching and the editor."), "play.jpg", C)

d.add(title(C, ("Les réglages d'un jeu", "Game settings")) +
      table((["Carte", "Réglages"], ["Card", "Settings"]),
            [(["Vidéo", "shader (CRT, VGA restauré, gouache, HD-2D, pixels nets, aucun), ratio 4:3, entier ou plein cadre, fenêtre 1280 × 960 ou plein écran, VSync"],
              ["Video", "shader (CRT, restored VGA, gouache, HD-2D, sharp, none), 4:3, integer or fill aspect, 1280 × 960 window or full screen, VSync"]),
             (["Audio", "Sound Blaster 16 ou Pro 2, AdLib, Gravis, haut-parleur PC ; FluidSynth, MT-32, CoreAudio ; effets ; volume"],
              ["Audio", "Sound Blaster 16 or Pro 2, AdLib, Gravis, PC speaker; FluidSynth, MT-32, CoreAudio; effects; volume"]),
             (["Processeur", "cœur, architecture du 286 au Pentium, cycles, mémoire de 4 à 64 Mo"],
              ["Processor", "core, architecture from 286 to Pentium, cycles, 4 to 64 MB of memory"]),
             (["Lecteurs", "dossier C:\\, image CD D:\\ (cliquez pour la choisir), exécutable et arguments"],
              ["Drives", "C:\\ folder, D:\\ CD image (click to choose it), executable and arguments"])]) +
      text("L'exécutable et les arguments se modifient dans l'éditeur .conf.", "Change the executable and arguments in the .conf editor.") +
      note(("Changer une carte régénère le fichier .conf. S'il avait été modifié à la main, une copie .conf.bak est gardée à côté.",
            "Changing a card regenerates the .conf file. If you had edited it by hand, a .conf.bak copy is kept next to it.")),
      C)

d.add(title(C, ("Lancer", "Launching")) +
      bullets([("<b>Lancer</b> (⌘R) démarre le jeu, <b>Arrêter</b> le ferme. Par défaut, mDOSBOX se masque pendant la partie puis revient.",
                "<b>Launch</b> (⌘R) starts the game and <b>Stop</b> closes it. By default mDOSBOX hides while you play, then comes back."),
               ("Lancer un autre jeu ferme celui qui tourne.", "Launching another game closes the running one."),
               ("<b>Invite C:\\&gt;</b> (⌘T) ouvre DOS dans le dossier DOS par défaut.", "<b>C:\\&gt; Prompt</b> (⌘T) opens DOS in the default DOS folder."),
               ("<b>Mapper clavier</b> ouvre l'outil de DOSBox Staging pour les touches et la manette.", "<b>Key Mapper</b> opens the DOSBox Staging tool for keys and controller."),
               ("Le temps de jeu et la date du dernier lancement s'affichent sur la fiche.", "Playtime and last launch date appear on the game page."),
               ("Le menu ⋯ gère les favoris, le dossier dans le Finder, la copie du profil et le retrait de la bibliothèque. Retirer un jeu ne supprime pas ses fichiers.",
                "The ⋯ menu handles favorites, the folder in Finder, duplicating the profile and removing it from the library. Removing a game does not delete its files.")]) +
      h3(("Docteur DOS", "DOS Doctor")) +
      text("Le pied de fiche signale ce que l'appli prend en charge au lancement : Gravis UltraSound, configuration sonore Sierra réparée dans une copie, image CD montée sur D:. Les fichiers du jeu ne sont pas modifiés.",
           "The footer lists what the app handles at launch: Gravis UltraSound, a Sierra sound setup repaired in a copy, a CD image mounted on D:. Game files are not changed."),
      C)

d.add(title(C, ("L'éditeur .conf et le journal", "The .conf editor and the log")) +
      shot("conf", ("La liste de gauche indique les sections et leur nombre de lignes.", "The list on the left shows the sections and their line counts.")) +
      text("<b>Enregistrer</b> garde votre version pour les lancements suivants. <b>Réinitialiser</b> revient au fichier généré.",
           "<b>Save</b> keeps your version for later launches. <b>Reset</b> goes back to the generated file."),
      C)

K = ("Conserver", "Keep")
d.opener("4", ("Captures et sauvegardes", "Captures and saves"), ("Ce que chaque jeu garde.", "What each game keeps."), "keep.jpg", K, right=True)

d.add(title(K, ("Captures et sauvegardes", "Captures and saves")) +
      shot("media", ("Captures, instantanés, carnet et enregistrements d'un jeu fictif.", "Screenshots, snapshots, notebook and recordings of a fictitious game.")) +
      bullets([("En jeu : ⌘F5 pour une capture, ⌘F7 pour démarrer ou arrêter une vidéo (.AVI), ⌘F6 pour le son (.WAV).",
                "In game: ⌘F5 takes a screenshot, ⌘F7 starts or stops a video (.AVI), ⌘F6 records sound (.WAV)."),
               ("<b>OCR</b> lit le texte d'une capture sur le Mac.", "<b>OCR</b> reads the text in a screenshot, on your Mac."),
               ("Le carnet s'enregistre pendant la frappe.", "The notebook saves as you type.")]),
      K)

d.add(title(K, ("Les instantanés", "Snapshots")) +
      text("Un instantané est une archive .ZIP du dossier du jeu. Créez-en un quand vous voulez. Après une partie d'au moins 30 secondes, l'appli en fait un toute seule et garde les dix derniers.",
           "A snapshot is a .ZIP archive of the game folder. Make one whenever you like. After a session of at least 30 seconds the app makes one by itself and keeps the last ten.", tags=True) +
      text("<b>Restaurer</b> remplace les fichiers du jeu par ceux de l'archive, après confirmation. Les fichiers ajoutés depuis restent en place.",
           "<b>Restore</b> overwrites the game files with those in the archive, after a confirmation. Files added since then stay.") +
      note(("<b>Supprimer</b> efface l'instantané immédiatement, sans demande de confirmation.",
            "<b>Delete</b> erases the snapshot at once, without asking for confirmation.")) +
      note(("Avec un gros jeu, chaque instantané prend de la place : surveillez le dossier backups.",
            "For a large game each snapshot takes space: keep an eye on the backups folder.")),
      K)

S = ("Réglages", "Settings")
d.opener("5", ("Réglages et aide", "Settings and help"), ("Préférences, moteur, son, mises à jour et dépannage.", "Preferences, engine, sound, updates and troubleshooting."), "settings.jpg", S)

d.add(title(S, ("Général et moteur", "General and engine")) +
      shot("set-general", ("Onglet Général.", "General tab."), width="92mm") +
      text("<b>Général</b> : thème, arrondis, langue, dossier DOS par défaut, masquage pendant le jeu. <b>Moteur</b> : binaire embarqué ou externe, shader et plein écran des nouveaux jeux.",
           "<b>General</b>: theme, roundness, language, default DOS folder, hiding while playing. <b>Engine</b>: bundled or external binary, shader and full screen for new games."),
      S)

d.add(title(S, ("Audio et ROMs", "Audio and ROMs")) +
      shot("set-audio", ("Onglet Audio & ROMs.", "Audio & ROMs tab."), width="88mm") +
      text("Importez vos ROMs MT-32 (MT32_CONTROL.ROM et MT32_PCM.ROM, ou les deux fichiers CM32L). Le SoundFont TimGM6mb est inclus ; GeneralUser GS et FluidR3 GM se téléchargent ici, et vous pouvez importer vos .SF2.",
           "Import your MT-32 ROMs (MT32_CONTROL.ROM and MT32_PCM.ROM, or the two CM32L files). The TimGM6mb SoundFont is included; GeneralUser GS and FluidR3 GM can be downloaded here, and you can import your own .SF2 files."),
      S)

d.add(title(S, ("Mises à jour et fichiers", "Updates and files")) +
      text("mDOSBOX cherche une nouvelle version sur GitHub une fois par jour et peut l'installer seul, jamais pendant une partie.",
           "mDOSBOX checks GitHub for a new version once a day and can install it by itself, never during a game.", tags=True) +
      text("Tout est rangé dans <b>~/Library/Application Support/mDOSBOX</b> : bibliothèque, profils .conf, captures, instantanés (backups), notes, ROMs et SoundFonts.",
           "Everything lives in <b>~/Library/Application Support/mDOSBOX</b>: library, .conf profiles, captures, snapshots (backups), notes, ROMs and SoundFonts.") +
      h3(("Dépannage", "Troubleshooting")) +
      table((["Problème", "Que faire"], ["Problem", "What to do"]),
            [(["Moteur introuvable", "Réglages > Moteur : revenez sur Embarqué."], ["Engine not found", "Settings > Engine: switch back to Bundled."]),
             (["« Programme Windows »", "Choisissez la version DOS du jeu."], ["“Windows program”", "Use the DOS version of the game."]),
             (["DOSBox s'arrête avec un code", "Ouvrez le journal du jeu."], ["DOSBox exits with a code", "Open the game log."]),
             (["Pas de musique MT-32", "Importez les ROMs ou passez sur FluidSynth."], ["No MT-32 music", "Import the ROMs or switch to FluidSynth."]),
             (["Mise à jour refusée", "Placez l'appli dans Applications."], ["Update refused", "Move the app to Applications."])]),
      S)

d.chapter("6", ("Licence et soutien", "License and support"))
d.add(title(("Licence et soutien", "License and support"), ("Libre et gratuit", "Free and open source")) +
      identity("mDOSBOX fait partie du DESKTOP MAC TOOLKIT.", "mDOSBOX is part of the DESKTOP MAC TOOLKIT.") +
      text("Licence <b>MIT</b>, en l'état et sans garantie. Code source : <b>github.com/starbudweiser/mDOSBOX</b>.",
           "<b>MIT</b> license, as is and without warranty. Source code: <b>github.com/starbudweiser/mDOSBOX</b>.", tags=True) +
      note(("<b>♥ Soutenir le projet</b> : facultatif. github.com/sponsors/starbudweiser",
            "<b>♥ Support the project</b>: optional. github.com/sponsors/starbudweiser")),
      ("Licence", "License"))
