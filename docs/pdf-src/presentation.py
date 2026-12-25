"""mDOSBOX, document « Présentation » (FR | EN)."""
from socle_pdf import *

SEC = ("Présentation", "Overview")
d = Doc("presentation", SEC, "cover-presentation.jpg")
d.cover(("Ranger, régler et lancer ses jeux DOS sur Mac avec DOSBox Staging.",
         "Organize, set up and launch your DOS games on the Mac with DOSBox Staging."))
d.toc()

d.opener("1", ("Pourquoi mDOSBOX", "Why mDOSBOX"),
         ("Faire tourner un jeu DOS demande souvent d'écrire un fichier de configuration à la main. mDOSBOX l'écrit à votre place et garde un réglage par jeu.",
          "Running a DOS game often means writing a configuration file by hand. mDOSBOX writes it for you and keeps one setup per game."),
         "why.jpg", SEC)

d.add(title(SEC, ("La bibliothèque", "The library")) +
      shot("main", ("La liste à gauche, la fiche du jeu au centre avec ses quatre cartes de réglages. Jeux fictifs.",
                    "The list on the left, the game page in the middle with its four settings cards. Fictitious games.")),
      SEC)

d.add(title(SEC, ("Ce que fait l'appli", "What the app does")) +
      cards([("Ajout et scan", "Ajoutez un dossier ou une archive .ZIP, ou scannez tout un dossier de jeux. Les exécutables DOS sont détectés et les programmes Windows signalés.",
              "Add and scan", "Add a folder or a .ZIP archive, or scan a whole games folder. DOS executables are detected and Windows programs are flagged."),
             ("Config Auto", "Une base embarquée de plus de 70 jeux et la détection des moteurs courants choisissent vidéo, son, processeur et mémoire.",
              "Auto Config", "A built-in database of more than 70 games, plus detection of common engines, picks video, sound, processor and memory."),
             ("Moteur inclus", "DOSBox Staging est livré dans l'appli. Vous pouvez aussi désigner un autre binaire dans les réglages.",
              "Engine included", "DOSBox Staging ships inside the app. You can also point to another binary in Settings."),
             ("Captures et sauvegardes", "Galerie par jeu, lecture du texte des captures, carnet de notes et instantanés .ZIP du dossier du jeu.",
              "Captures and saves", "A gallery for each game, text reading from screenshots, a notebook and .ZIP snapshots of the game folder.")]),
      SEC)

d.opener("2", ("En pratique", "In practice"),
         ("Ajouter, régler, lancer.", "Add, adjust, launch."), "play.jpg", SEC, right=True)

d.add(title(SEC, ("Un fichier .conf par jeu", "One .conf file per game")) +
      shot("conf", ("L'éditeur affiche le fichier généré. Le journal de DOSBox Staging s'écrit en dessous pendant la partie.",
                    "The editor shows the generated file. The DOSBox Staging log appears underneath while you play.")),
      SEC)

d.add(title(SEC, ("Fiche technique", "Facts and limits")) +
      table((["Sujet", "Détail"], ["Topic", "Detail"]),
            [(["Version", "1.1.6, licence MIT"], ["Version", "1.1.6, MIT license"]),
             (["Système", "macOS 15 ou plus, Apple Silicon"], ["System", "macOS 15 or later, Apple Silicon"]),
             (["Langues", "français, anglais, espagnol, italien"], ["Languages", "French, English, Spanish, Italian"]),
             (["Thèmes", "clair, sombre ou automatique"], ["Themes", "light, dark or automatic"]),
             (["Réseau", "recherche de mise à jour et téléchargement de SoundFonts"], ["Network", "update check and SoundFont downloads"])]) +
      h3(("Ce que mDOSBOX ne fournit pas", "What mDOSBOX does not provide")) +
      bullets([("Aucun jeu. Vous apportez les vôtres.", "No games. You bring your own."),
               ("Aucune ROM Roland MT-32 ou CM-32L. Sans elles, Config Auto passe sur FluidSynth.", "No Roland MT-32 or CM-32L ROMs. Without them, Auto Config switches to FluidSynth."),
               ("Pas d'émulation de Windows : les programmes Windows sont refusés.", "No Windows emulation: Windows programs are rejected.")]),
      SEC)

d.chapter("3", ("Licence et soutien", "License and support"))
d.add(title(("Licence et soutien", "License and support"), ("Libre et gratuit", "Free and open source")) +
      identity("mDOSBOX fait partie du DESKTOP MAC TOOLKIT.", "mDOSBOX is part of the DESKTOP MAC TOOLKIT.") +
      text("mDOSBOX est publié sous <b>licence MIT</b>, en l'état et sans garantie. Il s'appuie sur DOSBox Staging, sans lien avec ses auteurs. Code source : <b>github.com/starbudweiser/mDOSBOX</b>.",
           "mDOSBOX is released under the <b>MIT license</b>, as is and without warranty. It is built around DOSBox Staging, with no affiliation with its authors. Source code: <b>github.com/starbudweiser/mDOSBOX</b>.", tags=True) +
      note(("<b>♥ Soutenir le projet</b> : facultatif, aucune fonction n'est bloquée. github.com/sponsors/starbudweiser",
            "<b>♥ Support the project</b>: optional, nothing is locked. github.com/sponsors/starbudweiser")),
      ("Licence", "License"))
