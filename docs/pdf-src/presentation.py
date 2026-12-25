"""mISO, document « Présentation » (FR | EN)."""
from socle_pdf import *

d = Doc("presentation", ("Présentation", "Overview"), "cover-presentation.jpg")
d.cover(("Les images disque sur Mac : monter, créer, convertir, extraire et vérifier dans une seule appli.",
         "Disk images on Mac: mount, create, convert, extract and verify in one app."))
d.toc()

W = ("Présentation", "Overview")
d.opener("1", ("Pourquoi mISO", "Why mISO"),
         ("Le Finder ouvre les .DMG et les .ISO. Un vieux .CUE, un .NRG ou un disque de machine virtuelle demandent d'autres outils. mISO les réunit.",
          "Finder opens .DMG and .ISO files. An old .CUE, an .NRG or a virtual machine disk need other tools. mISO puts them in one place."),
         "start.jpg", W)

d.add(title(W, ("Ce que fait mISO", "What mISO does")) +
      cards([("Monter", ".ISO, .DMG, .IMG et .CDR directement ; .CUE, .MDF, .NRG, .CCD, .ISZ et .ECM décodés par l'appli.",
              "Mount", ".ISO, .DMG, .IMG and .CDR directly; .CUE, .MDF, .NRG, .CCD, .ISZ and .ECM decoded by the app."),
             ("Créer", "Une image .ISO, .DMG, .IMG, .CDR, .CUE/.BIN ou .SPARSE à partir d'un dossier, avec chiffrement AES pour .DMG et .SPARSE.",
              "Create", "An .ISO, .DMG, .IMG, .CDR, .CUE/.BIN or .SPARSE image from a folder, with AES encryption for .DMG and .SPARSE."),
             ("Convertir et extraire", "Une file d'images, un dossier de destination. Les pistes audio d'un .CUE sortent en .WAV.",
              "Convert and extract", "One queue of images, one destination folder. Audio tracks from a .CUE come out as .WAV."),
             ("Garder sous la main", "Bibliothèque avec recherche et épingles, icône dans la barre de menus, clic droit dans le Finder.",
              "Keep it handy", "A library with search and pins, a menu bar icon, right-click in Finder.")]), W)

F = ("En images", "In pictures")
d.opener("2", ("En images", "In pictures"),
         ("Les trois écrans de l'appli.", "The three screens of the app."), "create.jpg", F, right=True)
d.add(title(F, ("Bibliothèque", "Library")) +
      shot("library", ("La bibliothèque : filtres, liste et fiche de l'image choisie.", "The library: filters, list and details of the selected image.")), F)
d.add(title(F, ("Créer", "Create")) +
      shot("create", ("Trois sources possibles, six formats, cinq préréglages.", "Three kinds of source, six formats, five presets.")), F)
d.add(title(F, ("Convertir", "Convert")) +
      shot("convert", ("Convertir, extraire ou calculer le SHA-256 en lot.", "Convert, extract or compute SHA-256 in batches.")), F)

B = ("En bref", "At a glance")
d.opener("3", ("En bref", "At a glance"),
         ("La fiche technique et les limites de la version 1.1.0.", "Facts and limits of version 1.1.0."), "convert.jpg", B)
d.add(title(B, ("Fiche technique", "Facts and limits")) +
      table((["Sujet", "Détail"], ["Topic", "Detail"]),
            [(["Version", "1.1.0 · licence MIT"], ["Version", "1.1.0 · MIT license"]),
             (["Système", "macOS 15 ou plus récent · Apple Silicon"], ["System", "macOS 15 or later · Apple silicon"]),
             (["Langues", "français, anglais, espagnol, italien"], ["Languages", "French, English, Spanish, Italian"]),
             (["Moteurs", "hdiutil et diskutil de macOS, décodeurs de l'appli ; qemu-img, 7zz et chdman en option"], ["Engines", "macOS hdiutil and diskutil, built-in decoders; qemu-img, 7zz and chdman optional"]),
             (["Lecture", "police très lisible, texte et interface agrandis"], ["Readability", "highly legible font, larger text and interface"])]) +
      h3(("Limites", "Limits")) +
      bullets([("Les images vierges ne se créent qu'en .ISO ou .CUE/.BIN.", "Blank images can only be created as .ISO or .CUE/.BIN."),
               ("Une conversion remplace tout fichier de même nom à destination, image source comprise.", "A conversion replaces any file with the same name at the destination, the source included."),
               ("Le SHA-256 est calculé, sans comparaison automatique.", "SHA-256 is computed, with no automatic comparison."),
               ("mISO ne grave pas de disque.", "mISO does not burn discs.")]), B)

L = ("Licence", "License")
d.chapter("4", ("Licence et soutien", "License and support"))
d.add(title(("Licence et soutien", "License and support"), ("Libre et gratuit", "Free and open source")) +
      identity("mISO fait partie du DESKTOP MAC TOOLKIT.", "mISO is part of the DESKTOP MAC TOOLKIT.") +
      text("mISO est publié sous <b>licence MIT</b>, en l'état et sans garantie. Le code source est sur <b>github.com/starbudweiser/mISO</b>. Soutien facultatif : github.com/sponsors/starbudweiser.",
           "mISO is released under the <b>MIT license</b>, as is and without warranty. Source code is at <b>github.com/starbudweiser/mISO</b>. Optional support: github.com/sponsors/starbudweiser.", tags=True) +
      shot("about", ("La fenêtre « À propos ».", "The About window."), width="52mm"), L)
