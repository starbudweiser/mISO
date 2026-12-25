# mISO 1.1.0 : guide de l'utilisateur

mISO monte, crée, convertit, extrait et vérifie des images disque. Il faut macOS 15 ou plus récent sur un Mac Apple Silicon.

## Installation

1. Téléchargez `mISO.zip` depuis les [Releases](https://github.com/starbudweiser/mISO/releases).
2. Décompressez l'archive et glissez mISO dans Applications.
3. Ouvrez l'appli. Dans les Réglages, « Extensions… » ouvre les Réglages Système : activez l'extension Finder de mISO.

Outils facultatifs, à installer avec Homebrew : `qemu-img` (disques virtuels), `7zz` (extraction des .DMG et des disques virtuels), `chdman` (.CHD).

## La bibliothèque

![La bibliothèque](img/library-fr.png)

- Filtres : toutes, montées, épinglées, récentes (30 jours), et quatre familles de formats.
- Recherche par nom, format ou volume.
- Un double-clic monte l'image ou ouvre son volume.
- Le clic droit permet aussi d'épingler ou de retirer une image de la liste. Le fichier reste sur le disque.

## Monter une image

Glissez l'image sur la fenêtre ou sur l'icône du Dock, choisissez « Ouvrir… » (⌘O), ou faites un clic droit dans le Finder. Le volume est monté en lecture seule. mISO demande le mot de passe d'une image chiffrée.

| Formats | Comment |
| --- | --- |
| .ISO .UDF .DMG .CDR .TOAST .IMG .RAW .SPARSEIMAGE .SPARSEBUNDLE | par macOS |
| .CUE/.BIN .MDF/.MDS .NRG .CCD .ISZ .ECM | décodés par mISO en ISO temporaire |
| .VHD .VHDX .VMDK .QCOW2 .VDI | avec `qemu-img` |
| .CHD | avec `chdman` |

Les .ISZ chiffrés ou compressés en bzip2 ne sont pas pris en charge.

## Créer une image

![L'écran Créer](img/create-fr.png)

1. Ajoutez un dossier ou des fichiers, ou choisissez « Depuis un volume ».
2. Choisissez le format : .ISO, .DMG, .IMG, .CDR, .CUE/.BIN ou .SPARSE.
3. Vérifiez le nom du volume et « Enregistrer sous », puis « Créer l'image ».

Cinq préréglages : archive universelle (.ISO), conteneur Mac compressé (.DMG), coffre chiffré AES-256 (.DMG modifiable), master optique (.CUE/.BIN), disque brut (.IMG). Le chiffrement AES-128 ou AES-256 existe pour les .DMG et .SPARSE.

Attention :

- Si un fichier porte déjà le nom choisi, mISO demande avant de le remplacer : garder les deux, remplacer ou annuler. Un fichier source n'est jamais remplacé.
- En 1.1.0, « Image vierge » ne fonctionne qu'en .ISO et .CUE/.BIN.
- Le choix « Système de fichiers » est sans effet sur une image créée depuis un dossier.

## Convertir, extraire, vérifier

![L'écran Convertir](img/convert-fr.png)

Ajoutez les images à la file, choisissez l'opération et le dossier de destination, puis lancez.

- Convertir vers .ISO, .DMG, .IMG, .CDR, ou .VHD et .QCOW2 avec `qemu-img`. Depuis un .CUE vers .ISO, les pistes audio peuvent sortir en .WAV.
- Extraire le contenu dans un sous-dossier au nom de l'image, sans montage.
- Vérifier SHA-256 : mISO calcule l'empreinte mais ne la compare pas à une valeur de référence.

« Annuler » arrête la file après l'image en cours.

La conversion et l'extraction ne remplacent aucun fichier. Si le nom est pris, y compris par l'image d'origine, mISO crée « nom 2 », « nom 3 » et ainsi de suite. Le résultat n'arrive à destination qu'une fois terminé sans erreur.

Un .ISO tiré d'un .DMG garde le système de fichiers Mac.

## Finder et barre de menus

Sur une image disque, le clic droit propose Monter, Convertir et Extraire le contenu. Sur un dossier ou un autre fichier, il propose de créer une image. « Monter » et « Créer » existent aussi dans le menu Services. L'icône de la barre de menus affiche le nombre d'images montées et permet de les éjecter.

Raccourcis : ⌘O monter, ⌘N créer, ⌥⌘E tout éjecter, ⌘, réglages, ⌥+ ⌥− ⌥0 taille de l'interface.

## Réglages

![Les réglages](img/settings-fr.png)

Présence (Dock, barre de menus), thème, police très lisible, taille du texte et de l'interface, langue (français, anglais, espagnol, italien), ouverture du volume après montage, cache, moteurs détectés, mises à jour.

## Dépannage

| Problème | Solution |
| --- | --- |
| Un outil est demandé | installez `qemu-img` ou `chdman` avec Homebrew |
| Pas de menu mISO au clic droit | activez l'extension dans les Réglages Système |
| « Fichier introuvable » | reconnectez le disque qui contient l'image |
| Échec sur un .CUE, .MDF ou .CCD | gardez le fichier de données (.bin, .mdf, .img) dans le même dossier |
| Un .CHD ne s'extrait pas | convertissez-le d'abord en .ISO |

La liste est enregistrée dans `~/Library/Application Support/mISO`, les images décodées dans `~/Library/Caches/mISO`.

## Licence

MIT, en l'état et sans garantie. mISO fait partie du DESKTOP MAC TOOLKIT. Soutien facultatif : [GitHub Sponsors](https://github.com/sponsors/starbudweiser).
