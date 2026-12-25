# mDOSBOX : guide utilisateur

Version 1.1.6 · macOS 15 ou plus, Apple Silicon · DESKTOP MAC TOOLKIT

mDOSBOX range, règle et lance vos jeux DOS avec DOSBox Staging, livré dans l'appli. Aucun jeu n'est fourni. Les captures de ce guide montrent des jeux fictifs.

## Installation

1. Sur [github.com/starbudweiser/mDOSBOX](https://github.com/starbudweiser/mDOSBOX/releases), téléchargez l'archive .zip pour Mac de la dernière version.
2. Décompressez-la et glissez mDOSBOX dans le dossier Applications. La mise à jour automatique en a besoin.
3. Ouvrez l'appli.

![Premier lancement](img/welcome-fr.png)

## La fenêtre principale

![Fenêtre principale](img/main-fr.png)

- En haut : état du moteur, invite C:\>, scan d'un dossier, ajout d'un jeu, réglages.
- À gauche : recherche (⌘F) par titre, genre, studio ou exécutable, filtres Tous, Favoris, Récents et MT-32, liste des jeux.
- Au centre : la fiche du jeu et quatre cartes de réglages.
- En bas : mapper clavier, captures et sauvegardes, journal.

## Ajouter des jeux

### Un jeu (⌘N)

![Ajouter un jeu](img/add-fr.png)

- Choisissez un dossier ou une archive .ZIP. L'archive est extraite dans le dossier DOS par défaut quand vous validez l'ajout, et reste intacte.
- Vérifiez le nom, l'exécutable (.EXE, .COM, .BAT), le genre, l'année et la couleur.
- Ajoutez une image .ISO ou .CUE si le jeu a un CD.
- Un préréglage matériel choisi dans la liste remplace les réglages de Config Auto.
- Dans un dossier GOG, l'exécutable et l'image CD sont lus dans le fichier `dosbox*.conf`.

### Un dossier entier

**Scanner un dossier** ajoute chaque sous-dossier contenant un programme DOS. Les noms commençant par `_` ou un point sont ignorés, et les jeux déjà présents ne sont pas ajoutés deux fois. Si le dossier choisi est lui-même un jeu, il est ajouté seul. Un jeu de ce dossier supprimé ou renommé sur le disque est retiré de la bibliothèque.

### Config Auto

Config Auto reconnaît un jeu à ses fichiers, à ses exécutables et au nom du dossier, dans une base de plus de 70 jeux. Sinon l'appli cherche un moteur connu (Doom, Build, SCUMM, Sierra SCI, DOS/4GW), ou applique des réglages équilibrés. Sans ROM MT-32, FluidSynth prend le relais.

## Régler un jeu

| Carte | Réglages |
| --- | --- |
| Vidéo | shader, ratio 4:3, entier ou plein cadre, fenêtre ou plein écran, VSync |
| Audio | carte son, synthé MIDI (FluidSynth, MT-32, CoreAudio), effets, volume |
| Processeur | cœur, architecture, cycles, mémoire de 4 à 64 Mo |
| Lecteurs | dossier C:\, image CD D:\, exécutable, arguments |

L'exécutable et les arguments se modifient dans l'éditeur .conf. Changer une carte régénère le fichier .conf ; s'il avait été modifié à la main, une copie `.conf.bak` est gardée à côté.

## Jouer

- **Lancer** (⌘R) et **Arrêter**. Par défaut, mDOSBOX se masque pendant la partie.
- Lancer un autre jeu ferme celui qui tourne.
- **Invite C:\>** (⌘T) ouvre DOS dans le dossier DOS par défaut.
- **Mapper clavier** règle les touches et la manette.
- Le menu ⋯ gère les favoris, le dossier dans le Finder, la copie du profil et le retrait de la bibliothèque (les fichiers du jeu restent).

Le pied de fiche signale ce que l'appli prend en charge au lancement (Docteur DOS) : Gravis UltraSound, configuration sonore Sierra réparée dans une copie, image CD montée sur D:. Les fichiers du jeu ne sont pas modifiés.

## Éditeur .conf et journal

![Éditeur .conf](img/conf-fr.png)

La liste de gauche indique les sections. **Enregistrer** garde votre version pour les lancements suivants, **Réinitialiser** revient au fichier généré. Le journal de DOSBox Staging s'affiche en dessous et peut être copié ou effacé.

## Captures et sauvegardes

![Captures et sauvegardes](img/media-fr.png)

- En jeu : ⌘F5 (capture), ⌘F7 (vidéo .AVI), ⌘F6 (son .WAV).
- **OCR** lit le texte d'une capture, sur le Mac.
- Le carnet d'enquête s'enregistre pendant la frappe.
- Un instantané est une archive .ZIP du dossier du jeu. L'appli en crée un après une partie d'au moins 30 secondes et garde les dix derniers automatiques.
- **Restaurer** remplace les fichiers du jeu après confirmation ; les fichiers ajoutés depuis restent.
- **Supprimer** efface l'instantané tout de suite, sans confirmation.

## Réglages (⌘,)

![Réglages, onglet Général](img/set-general-fr.png)

- Général : thème, arrondis, langue (français, anglais, espagnol, italien), dossier DOS, masquage pendant le jeu.
- Moteur : binaire embarqué ou externe, shader et plein écran des nouveaux jeux.
- Audio & ROMs : import des ROMs MT-32 ou CM-32L, SoundFont TimGM6mb inclus, téléchargement de GeneralUser GS et FluidR3 GM, import de .SF2.
- Mises à jour : recherche quotidienne sur GitHub, installation automatique hors partie.

## Vos fichiers

Tout est dans `~/Library/Application Support/mDOSBOX/` : bibliothèque, profils, captures, instantanés (`backups`), notes, ROMs, SoundFonts. Le réseau sert à chercher les mises à jour et à télécharger les SoundFonts.

## Dépannage

| Problème | Que faire |
| --- | --- |
| Moteur introuvable | Réglages > Moteur, revenir sur Embarqué |
| Programme Windows refusé | Utiliser la version DOS du jeu |
| DOSBox s'arrête avec un code | Lire le journal du jeu |
| Pas de musique MT-32 | Importer les ROMs ou passer sur FluidSynth |
| Mise à jour refusée | Placer l'appli dans Applications |

## Licence et soutien

Licence MIT, en l'état, sans garantie. Basé sur DOSBox Staging, sans lien avec ses auteurs.
♥ Soutenir le projet (facultatif) : [github.com/sponsors/starbudweiser](https://github.com/sponsors/starbudweiser)
