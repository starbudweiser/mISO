"""mISO, document « Guide de l'utilisateur » (FR | EN)."""
from socle_pdf import *

d = Doc("guide", ("Guide de l'utilisateur", "User guide"), "cover-guide.jpg")
d.cover(("Monter, créer, convertir et vérifier des images disque sur Mac.",
         "Mount, create, convert and verify disk images on Mac."))
d.toc()

S = ("Démarrer", "Start")
d.opener("1", ("Prise en main", "Getting started"),
         ("Installer mISO, activer le menu du Finder et reconnaître la fenêtre.",
          "Install mISO, turn on the Finder menu and get to know the window."), "start.jpg", S)

d.add(title(("Installation", "Installation"), ("Installer mISO", "Install mISO")) +
      steps([("Téléchargez <b>mISO.zip</b> sur github.com/starbudweiser/mISO, rubrique Releases.",
              "Download <b>mISO.zip</b> from the Releases section of github.com/starbudweiser/mISO."),
             ("Décompressez l'archive et glissez <b>mISO</b> dans le dossier Applications.",
              "Unzip it and drag <b>mISO</b> into your Applications folder."),
             ("Ouvrez l'appli. Dans <b>Réglages</b>, « Extensions… » ouvre les Réglages Système : activez l'extension Finder de mISO.",
              "Open the app. In <b>Settings</b>, “Extensions…” opens System Settings: turn on the mISO Finder extension.")]) +
      note(("Il faut macOS 15 ou plus récent sur un Mac Apple Silicon.",
            "You need macOS 15 or later on an Apple silicon Mac.")) +
      h3(("Outils facultatifs", "Optional tools")) +
      table((["Outil", "Sert à"], ["Tool", "Used for"]),
            [(["qemu-img", ".VHD, .VHDX, .VMDK, .QCOW2, .VDI"], ["qemu-img", ".VHD, .VHDX, .VMDK, .QCOW2, .VDI"]),
             (["7zz", "extraire .DMG et disques virtuels"], ["7zz", "extracting .DMG and virtual disks"]),
             (["chdman", ".CHD"], ["chdman", ".CHD"])]) +
      text("Ils s'installent avec Homebrew. Les Réglages indiquent ceux que mISO a trouvés.",
           "Install them with Homebrew. Settings shows which ones mISO found."), S)

d.add(title(("Fenêtre", "Window"), ("La bibliothèque", "The library")) +
      shot_marked("library", [(20, 3.7), (10, 29), (47, 19), (86, 40), (86, 89)],
                  [("Les trois écrans : Bibliothèque, Créer, Convertir.", "The three screens: Library, Create, Convert."),
                   ("Filtres : toutes, montées, épinglées, récentes (30 jours), puis quatre familles de formats.", "Filters: all, mounted, pinned, recent (30 days), then four format families."),
                   ("La liste, avec la recherche au-dessus. Un double-clic monte l'image ou ouvre son volume.", "The list, with search above it. Double-click mounts an image or opens its volume."),
                   ("La fiche : état, format, accès, SHA-256, partitions et pistes.", "Details: status, format, access, SHA-256, partitions and tracks."),
                   ("Les actions sur l'image choisie.", "Actions for the selected image.")]), S)

M = ("Monter", "Mount")
d.chapter("2", ("Monter une image", "Mounting an image"))
d.add(title(M, ("Monter une image", "Mounting an image")) +
      bullets([("Glissez l'image sur la fenêtre ou sur l'icône du Dock.", "Drag the image onto the window or the Dock icon."),
               ("Ou choisissez <b>Ouvrir…</b> (<kbd>⌘O</kbd>).", "Or choose <b>Open…</b> (<kbd>⌘O</kbd>)."),
               ("Ou faites un clic droit dans le Finder : « Monter avec mISO ».", "Or right-click in Finder: “Mount with mISO”.")]) +
      text("Le volume est monté en lecture seule. Si l'image est chiffrée, mISO demande son mot de passe. Pour éjecter : le bouton « Éjecter le volume », « Tout éjecter » (<kbd>⌥⌘E</kbd>) ou l'icône de la barre de menus. Les images montées depuis le Finder apparaissent aussi dans la liste.",
           "The volume is mounted read-only. If the image is encrypted, mISO asks for its password. To eject, use “Eject Volume”, “Eject All” (<kbd>⌥⌘E</kbd>) or the menu bar icon. Images mounted from Finder show up in the list too.") +
      h3(("Formats reconnus", "Supported formats")) +
      table((["Formats", "Comment"], ["Formats", "How"]),
            [([".ISO .UDF .DMG .CDR .TOAST .IMG .RAW .SPARSEIMAGE .SPARSEBUNDLE", "par macOS"], [".ISO .UDF .DMG .CDR .TOAST .IMG .RAW .SPARSEIMAGE .SPARSEBUNDLE", "by macOS"]),
             ([".CUE/.BIN .MDF/.MDS .NRG .CCD .ISZ .ECM", "décodés par mISO en ISO temporaire"], [".CUE/.BIN .MDF/.MDS .NRG .CCD .ISZ .ECM", "decoded by mISO to a temporary ISO"]),
             ([".VHD .VHDX .VMDK .QCOW2 .VDI", "avec qemu-img"], [".VHD .VHDX .VMDK .QCOW2 .VDI", "with qemu-img"]),
             ([".CHD", "avec chdman"], [".CHD", "with chdman"])]) +
      note(("Les .ISZ chiffrés ou compressés en bzip2 ne sont pas pris en charge.", "Encrypted or bzip2-compressed .ISZ files are not supported.")), M)

C = ("Créer", "Create")
d.opener("3", ("Créer une image", "Creating an image"),
         ("À partir d'un dossier, de fichiers ou d'un volume.", "From a folder, files or a volume."), "create.jpg", C, right=True)

d.add(title(C, ("L'écran Créer", "The Create screen")) +
      shot("create", ("Préréglages à gauche, sources au centre, format à droite.", "Presets on the left, sources in the middle, format on the right.")) +
      steps([("Ajoutez un dossier ou des fichiers, ou choisissez « Depuis un volume ».", "Add a folder or files, or choose “From Volume”."),
             ("Choisissez le format : .ISO, .DMG, .IMG, .CDR, .CUE/.BIN ou .SPARSE.", "Pick a format: .ISO, .DMG, .IMG, .CDR, .CUE/.BIN or .SPARSE."),
             ("Vérifiez le nom du volume et « Enregistrer sous », puis cliquez sur <b>Créer l'image</b>.", "Check the volume name and “Save As”, then click <b>Create Image</b>.")]), C)

d.add(title(C, ("Préréglages et options", "Presets and options")) +
      table((["Préréglage", "Résultat"], ["Preset", "Result"]),
            [(["Archive universelle", ".ISO lisible sur Mac, Windows et Linux"], ["Universal archive", ".ISO readable on Mac, Windows and Linux"]),
             (["Conteneur Mac compressé", ".DMG en LZFSE"], ["Compressed Mac container", "LZFSE .DMG"]),
             (["Coffre chiffré", ".DMG modifiable, AES-256"], ["Encrypted vault", "writable .DMG, AES-256"]),
             (["Master optique", "paire .CUE/.BIN"], ["Optical master", ".CUE/.BIN pair"]),
             (["Disque brut", ".IMG"], ["Raw disk", ".IMG"])]) +
      text("Le chiffrement AES-128 ou AES-256 existe pour les .DMG et .SPARSE. La compression ne concerne que le .DMG. Trois cases règlent la suite : monter l'image, calculer son SHA-256, l'ajouter à la bibliothèque.",
           "AES-128 or AES-256 encryption is available for .DMG and .SPARSE. Compression applies to .DMG only. Three checkboxes decide what happens next: mount the image, compute its SHA-256, add it to the library.") +
      note(("Si un fichier porte déjà le nom choisi, mISO demande avant de le remplacer : garder les deux, remplacer ou annuler. Un fichier source n'est jamais remplacé.", "If a file already has the chosen name, mISO asks before replacing it: keep both, replace or cancel. A source file is never replaced.")) +
      note(("En 1.1.0, « Image vierge » ne fonctionne qu'en .ISO et .CUE/.BIN. Le choix « Système de fichiers » est sans effet sur une image créée depuis un dossier.",
            "In 1.1.0, “Blank Image” only works as .ISO or .CUE/.BIN. The “File System” choice has no effect on an image created from a folder.")), C)

V = ("Convertir", "Convert")
d.opener("4", ("Convertir, extraire, vérifier", "Convert, extract, verify"),
         ("Traiter plusieurs images à la suite, avec une seule file.", "Process several images in one queue."), "convert.jpg", V)

d.add(title(V, ("L'écran Convertir", "The Convert screen")) +
      shot("convert", ("La file à gauche, l'opération et la cible à droite.", "The queue on the left, operation and target on the right.")) +
      steps([("Ajoutez ou déposez vos images dans la file.", "Add or drop your images into the queue."),
             ("Choisissez Convertir, Extraire le contenu ou Vérifier SHA-256.", "Choose Convert, Extract Contents or Verify SHA-256."),
             ("Choisissez le dossier de destination, puis lancez.", "Choose the destination folder, then start.")]), V)

d.add(title(V, ("Les trois opérations", "The three operations")) +
      cards([("Convertir", "Vers .ISO, .DMG, .IMG, .CDR, ou .VHD et .QCOW2 avec qemu-img. Depuis un .CUE vers .ISO, les pistes audio peuvent sortir en .WAV.",
              "Convert", "To .ISO, .DMG, .IMG, .CDR, or .VHD and .QCOW2 with qemu-img. From .CUE to .ISO, audio tracks can be saved as .WAV."),
             ("Extraire", "Les fichiers arrivent dans un sous-dossier au nom de l'image, sans montage. Il faut 7zz pour les .DMG et les disques virtuels.",
              "Extract", "Files land in a subfolder named after the image, without mounting. .DMG and virtual disks need 7zz."),
             ("Vérifier SHA-256", "Calcule l'empreinte. mISO ne la compare pas à une valeur de référence : faites-le vous-même.",
              "Verify SHA-256", "Computes the hash. mISO does not compare it with a reference value, so check it yourself."),
             ("Annuler", "La file s'arrête après l'image en cours.", "Cancel", "The queue stops after the current image.")]) +
      note(("La conversion et l'extraction ne remplacent aucun fichier. Si le nom est pris, y compris par l'image d'origine, mISO crée « nom 2 », « nom 3 » et ainsi de suite. Le résultat n'arrive à destination qu'une fois terminé sans erreur.",
            "Converting and extracting never replace a file. If the name is taken, including by the original image, mISO creates “name 2”, “name 3” and so on. The result reaches the destination only once it has finished without error.")) +
      note(("Un .ISO tiré d'un .DMG garde le système de fichiers Mac : un PC ne le lira pas forcément.",
            "An .ISO made from a .DMG keeps the Mac file system, so a PC may not be able to read it.")), V)

O = ("Réglages", "Settings")
d.opener("5", ("Finder et réglages", "Finder and settings"),
         ("Le clic droit, la barre de menus et vos préférences.", "Right-click, the menu bar and your preferences."), "options.jpg", O, right=True)

d.add(title(("Intégration", "Integration"), ("Finder et barre de menus", "Finder and menu bar")) +
      table((["Dans le Finder, sur", "Le menu propose"], ["In Finder, on", "The menu offers"]),
            [(["une image disque", "Monter, Convertir…, Extraire le contenu…"], ["a disk image", "Mount, Convert…, Extract Contents…"]),
             (["un dossier ou un fichier", "Créer une image disque…"], ["a folder or a file", "Create Disk Image…"])]) +
      text("« Monter » et « Créer » existent aussi dans le menu Services. L'icône de la barre de menus affiche le nombre d'images montées ; son menu permet de les éjecter, de monter un fichier, de créer ou de convertir.",
           "“Mount” and “Create” are also in the Services menu. The menu bar icon shows how many images are mounted; its menu ejects them, mounts a file, or starts creating or converting.") +
      h3(("Raccourcis", "Shortcuts")) +
      table((["Touches", "Action"], ["Keys", "Action"]),
            [(["⌘O", "Monter un fichier"], ["⌘O", "Mount a file"]),
             (["⌘N", "Créer une image"], ["⌘N", "Create an image"]),
             (["⌥⌘E", "Tout éjecter"], ["⌥⌘E", "Eject all"]),
             (["⌘,", "Réglages"], ["⌘,", "Settings"]),
             (["⌥+ ⌥− ⌥0", "Taille de l'interface"], ["⌥+ ⌥− ⌥0", "Interface size"])]), O)

d.add(title(O, ("Les réglages", "Settings")) +
      shot_side("settings",
          "<p>Présence dans le Dock, la barre de menus ou les deux.</p><p>Thème sombre, clair ou système.</p><p>Police très lisible, texte de 100 à 150 %, interface de 90 à 150 %.</p><p>Langue : français, anglais, espagnol, italien.</p><p>Ouverture du volume dans le Finder après montage.</p><p>Cache des images décodées, à vider quand il grossit.</p><p>Moteurs détectés et mises à jour (vérification quotidienne, installation automatique facultative).</p>",
          "<p>Show mISO in the Dock, the menu bar or both.</p><p>Dark, light or system theme.</p><p>Highly legible font, text from 100 to 150%, interface from 90 to 150%.</p><p>Language: French, English, Spanish, Italian.</p><p>Open the volume in Finder after mounting.</p><p>Cache of decoded images, to clear when it grows.</p><p>Detected engines and updates (daily check, optional automatic install).</p>", width="66mm"), O)

A = ("Dépannage", "Troubleshooting")
d.chapter("6", ("Dépannage", "Troubleshooting"))
d.add(title(A, ("En cas de problème", "If something goes wrong")) +
      table((["Ce que vous voyez", "Que faire"], ["What you see", "What to do"]),
            [(["« L'outil … est nécessaire »", "Installez qemu-img ou chdman avec Homebrew, puis recommencez."], ["“The tool … is required”", "Install qemu-img or chdman with Homebrew, then try again."]),
             (["Pas de menu mISO au clic droit", "Activez l'extension dans Réglages Système (bouton « Extensions… »)."], ["No mISO menu on right-click", "Turn on the extension in System Settings (the “Extensions…” button)."]),
             (["« Fichier introuvable »", "Reconnectez le disque qui contient l'image."], ["“File not found”", "Reconnect the drive that holds the image."]),
             (["Échec sur un .CUE, .MDF ou .CCD", "Le fichier de données (.bin, .mdf, .img) doit être dans le même dossier."], ["A .CUE, .MDF or .CCD fails", "The data file (.bin, .mdf, .img) must be in the same folder."]),
             (["Extraction d'un .CHD impossible", "Convertissez-le d'abord en .ISO."], ["A .CHD cannot be extracted", "Convert it to .ISO first."])]) +
      h3(("Vos données", "Your data")) +
      text("La liste est enregistrée dans <code>~/Library/Application Support/mISO</code>, les images décodées dans <code>~/Library/Caches/mISO</code>. « Retirer de la bibliothèque » ne supprime pas le fichier.",
           "The list is stored in <code>~/Library/Application Support/mISO</code>, decoded images in <code>~/Library/Caches/mISO</code>. “Remove from library” does not delete the file."), A)

L = ("Licence", "License")
d.chapter("7", ("Licence et soutien", "License and support"))
d.add(title(("Licence et soutien", "License and support"), ("Libre et gratuit", "Free and open source")) +
      identity("mISO fait partie du DESKTOP MAC TOOLKIT.", "mISO is part of the DESKTOP MAC TOOLKIT.") +
      text(["mISO est publié sous <b>licence MIT</b>, en l'état et sans garantie. Code source : <b>github.com/starbudweiser/mISO</b>.",
            "Soutien facultatif : github.com/sponsors/starbudweiser."],
           ["mISO is released under the <b>MIT license</b>, as is and without warranty. Source code: <b>github.com/starbudweiser/mISO</b>.",
            "Optional support: github.com/sponsors/starbudweiser."], tags=True), L)
