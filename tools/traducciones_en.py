# Traducción al inglés de los textos de la app. Clave: el texto en español tal como está en el código.
# Genera Resources/en.lproj y es.lproj/Localizable.strings:  python3 tools/traducciones_en.py
# Comprueba que no falta ninguno:  ./scripts/comprobar-traducciones.sh
EN = {
    "Todos": "All",
    "100 KB": "100 KB", "1 MB": "1 MB", "10 MB": "10 MB", "100 MB": "100 MB",
    "Buscar": "Search",
    "Idénticos: mismo contenido byte a byte. Parecidas: fotos que se ven casi iguales.":
        "Identical: same content byte for byte. Similar: photos that look almost the same.",
    "Idénticos": "Identical",
    "Fotos parecidas": "Similar Photos",
    "Historial": "History",
    "Lo que se ha movido a la Papelera y cómo restaurarlo": "What has been moved to the Trash and how to restore it",
    "Carpetas": "Folders",
    "Opciones": "Options",
    "Qué foto se queda": "Which photo to keep",
    "Qué archivo se queda": "Which file to keep",
    "Añade carpetas o discos, o arrástralos aquí.": "Add folders or disks, or drag them here.",
    "Añadir carpeta…": "Add Folder…",
    "Quitar": "Remove",
    "Quitar %@": "Remove %@",
    "Añadir": "Add",
    "Elige las carpetas o discos donde buscar duplicados.": "Choose the folders or disks to search for duplicates.",
    "Tamaño mínimo": "Minimum size",
    "Incluir archivos ocultos": "Include hidden files",
    "Disco lento (mecánico o de red)": "Slow disk (hard drive or network)",
    "Lee un archivo cada vez. Más lento en SSD, más rápido en discos de platos.":
        "Reads one file at a time. Slower on SSDs, faster on spinning disks.",
    "Regla": "Rule",
    "La de mayor resolución": "Highest resolution",
    "La más antigua": "Oldest",
    "Elegir…": "Choose…",
    "Ninguna elegida": "None chosen",
    "Elegir": "Choose",
    "Si un duplicado está en esta carpeta, se queda ese.": "If a duplicate is in this folder, that one is kept.",
    "Cancelar": "Cancel",
    "Buscar duplicados": "Find Duplicates",
    "Buscar fotos parecidas": "Find Similar Photos",
    "Busca archivos repetidos": "Find repeated files",
    "Añade una o varias carpetas a la izquierda y pulsa Buscar. No se mueve ni se borra nada.":
        "Add one or more folders on the left and click Find Duplicates. Nothing is moved or deleted.",
    "Pulsa Buscar duplicados (⌘↩). No se mueve ni se borra nada.":
        "Click Find Duplicates (⌘↩). Nothing is moved or deleted.",
    "%@: %lld de %lld": "%@: %lld of %lld",
    "Empezando…": "Starting…",
    "%@: %lld archivos": "%@: %lld files",
    "Filtrar por nombre o ruta": "Filter by name or path",
    "No hay duplicados": "No duplicates",
    "Nada coincide con «%@»": "Nothing matches “%@”",
    "Restablecer elección": "Reset Choices",
    "Vuelve a aplicar la regla en todos los grupos": "Apply the rule again to every group",
    "recuperables": "reclaimable",
    "grupos": "groups",
    "archivos revisados": "files checked",
    "tiempo": "time",
    "1 fototeca excluida": "1 Photos library skipped",
    "%lld fototecas excluidas": "%lld Photos libraries skipped",
    "%lld sin leer": "%lld unreadable",
    "Fototecas de Fotos excluidas": "Photos libraries skipped",
    "Para los duplicados de dentro, usa el álbum Duplicados de la app Fotos.":
        "For duplicates inside them, use the Duplicates album in the Photos app.",
    "No se pudieron leer": "Could not be read",
    "…y %lld más": "…and %lld more",
    "Conservar este": "Keep This One",
    "Vista rápida": "Quick Look",
    "Mostrar en el Finder": "Show in Finder",
    "Copiar ruta": "Copy Path",
    "%lld copias · %@ cada una": "%lld copies · %@ each",
    "elegido a mano": "chosen by hand",
    "Recuperable: %@": "Reclaimable: %@",
    "No tocar": "Don’t touch",
    "Este grupo no se moverá a la Papelera": "This group won’t be moved to the Trash",
    "Este se queda": "This one is kept",
    "Conservar este en lugar del marcado": "Keep this one instead of the marked one",
    "Se queda: %@": "Kept: %@",
    "Conservar %@": "Keep %@",
    "SE QUEDA": "KEEP",
    "a la Papelera": "to Trash",
    "enlace duro": "hard link",
    "clon APFS": "APFS clone",
    "Creado %@": "Created %@",
    "Modificado %@": "Modified %@",
    "Listando archivos": "Listing files",
    "Comparando inicios": "Comparing beginnings",
    "Comparando contenido completo": "Comparing full contents",
    "Terminado": "Done",
    "El más antiguo": "The oldest",
    "El de ruta más corta": "The one with the shortest path",
    "El de una carpeta concreta": "The one in a specific folder",
    "Buscando fotos": "Finding photos",
    "Leyendo medidas y fechas": "Reading sizes and dates",
    "Analizando fotos": "Analyzing photos",
    "Comparando": "Comparing",
    "Preparando la verificación": "Preparing verification",
    "No se puede leer como imagen.": "Can’t be read as an image.",
    "No se pudo analizar la imagen.": "The image could not be analyzed.",
    "La foto que se queda ha cambiado durante el movimiento; se ha parado este grupo.":
        "The photo being kept changed while moving; this group was stopped.",
    "Ha cambiado o ya no está desde el análisis; no se ha movido.":
        "Changed or missing since the analysis; not moved.",
    "La foto que se queda ya no está o ha cambiado; no se ha movido nada de este grupo.":
        "The photo being kept is missing or changed; nothing in this group was moved.",
    "Plan incoherente (la que se queda está marcada o hay fotos de otro grupo); no se ha movido nada de este grupo.":
        "Inconsistent plan (the kept photo is marked, or photos from another group are included); nothing in this group was moved.",
    "No se pudo guardar el registro: %@. Se ha parado para no mover nada sin poder deshacerlo.":
        "The log could not be saved: %@. Stopped so that nothing is moved without a way to undo it.",
    "Busca fotos parecidas": "Find similar photos",
    "Ráfagas, copias redimensionadas o recomprimidas, la misma foto en otro formato. Se analizan en este Mac con Vision. Pulsa Buscar fotos parecidas (⌘↩). No se marca nada para la Papelera hasta que tú lo elijas.":
        "Bursts, resized or recompressed copies, the same photo in another format. They are analyzed on this Mac with Vision. Click Find Similar Photos (⌘↩). Nothing is marked for the Trash until you choose it.",
    "Ráfagas, copias redimensionadas o recomprimidas, la misma foto en otro formato. Se analizan en este Mac con Vision. Añade carpetas a la izquierda. No se marca nada para la Papelera hasta que tú lo elijas.":
        "Bursts, resized or recompressed copies, the same photo in another format. They are analyzed on this Mac with Vision. Add folders on the left. Nothing is marked for the Trash until you choose it.",
    "%@: %lld": "%@: %lld",
    "Mueve el deslizador hacia «Más flexible» para ver parecidas más lejanas.":
        "Move the slider towards “Looser” to see less similar photos.",
    "No hay fotos parecidas con este umbral": "No similar photos at this threshold",
    "¿Mover 1 foto a la Papelera?": "Move 1 photo to the Trash?",
    "¿Mover %lld fotos a la Papelera?": "Move %lld photos to the Trash?",
    "Casi idénticas": "Nearly identical",
    "Más flexible": "Looser",
    "Distancia de Vision: cuanto más a la derecha, más diferencias se aceptan.":
        "Vision distance: the further right, the more differences are accepted.",
    "Por defecto": "Default",
    "%lld": "%lld",
    "grupo": "group",
    "Imágenes que no se pudieron leer o analizar": "Images that could not be read or analyzed",
    "Comprobando y moviendo…": "Checking and moving…",
    "Marca las fotos que quieras mover. Ninguna viene marcada.":
        "Mark the photos you want to move. None are marked for you.",
    "Marcadas %lld · %@": "%lld marked · %@",
    "Mover a la Papelera…": "Move to Trash…",
    "Mover a la Papelera": "Move to Trash",
    "Son fotos parecidas, no idénticas: lo que tengan de distinto (encuadre, nitidez, metadatos) se va con ellas. Antes de mover se comprueba que ninguna ha cambiado desde el análisis. Podrás deshacerlo o restaurarlas desde el Historial.":
        "These photos are similar, not identical. Whatever is different about them (framing, sharpness, metadata) goes with them. Before moving, each one is checked to make sure it hasn’t changed since the analysis. You can undo this or restore them from History.",
    "\n\nAtención: hay fotos en iCloud Drive u otra carpeta sincronizada. Al moverlas se quitan también de tus otros dispositivos.":
        "\n\nWarning: some photos are in iCloud Drive or another synced folder. Moving them also removes them from your other devices.",
    "Conservar esta": "Keep This One",
    "%lld fotos parecidas": "%lld similar photos",
    "elegida a mano": "chosen by hand",
    "Marcar todas menos la que se queda": "Mark all except the kept one",
    "Esta se queda": "This one is kept",
    "Papelera": "Trash",
    "La que se queda no se puede mover": "The kept photo can’t be moved",
    "Mover esta foto a la Papelera": "Move this photo to the Trash",
    "Mover %@ a la Papelera": "Move %@ to the Trash",
    "%lld × %lld · %@": "%lld × %lld · %@",
    "%lld × %lld · %@ · tomada %@": "%lld × %lld · %@ · taken %@",
    "1 foto movida a la Papelera (%@). El espacio se libera al vaciarla.":
        "1 photo moved to the Trash (%@). The space is freed when you empty it.",
    "%lld fotos movidas a la Papelera (%@). El espacio se libera al vaciarla.":
        "%lld photos moved to the Trash (%@). The space is freed when you empty it.",
    "1 foto devuelta a su carpeta. Vuelve a buscar para verla en la lista.":
        "1 photo put back in its folder. Search again to see it in the list.",
    "%lld fotos devueltas a su carpeta. Vuelve a buscar para verlas en la lista.":
        "%lld photos put back in their folders. Search again to see them in the list.",
    "No se ha movido ni restaurado nada.": "Nothing was moved or restored.",
    "%lld sin mover": "%lld not moved",
    "Deshacer": "Undo",
    "No se han movido o restaurado": "Not moved or restored",
    "La Papelera no devolvió la nueva ruta": "The Trash did not return the new path",
    "El registro estaba dañado; se ha guardado aparte en %@ y se ha empezado uno nuevo.":
        "The log was damaged; it was saved separately at %@ and a new one was started.",
    "El archivo que se queda ha cambiado durante el movimiento; se ha parado este grupo.":
        "The file being kept changed while moving; this group was stopped.",
    "Ha cambiado o ya no está desde la búsqueda; no se ha movido.":
        "Changed or missing since the search; not moved.",
    "El archivo que se queda ya no está o ha cambiado; no se ha movido nada de este grupo.":
        "The file being kept is missing or changed; nothing in this group was moved.",
    "No se pudo guardar el registro: %@. Se ha parado para no mover nada sin poder deshacerlo; lo ya movido está en la Papelera.":
        "The log could not be saved: %@. Stopped so that nothing is moved without a way to undo it; what was already moved is in the Trash.",
    "No se pudo actualizar el registro: %@": "The log could not be updated: %@",
    "Ese movimiento no está en el registro; no se ha restaurado nada.":
        "That move isn’t in the log; nothing was restored.",
    "Ya hay un archivo con ese nombre; el de la Papelera se queda allí.":
        "A file with that name already exists; the one in the Trash stays there.",
    "Ya no está en la Papelera.": "It’s no longer in the Trash.",
    "El archivo de la Papelera no es el que se movió; no se ha restaurado.":
        "The file in the Trash isn’t the one that was moved; not restored.",
    "¿Mover 1 archivo a la Papelera?": "Move 1 file to the Trash?",
    "¿Mover %lld archivos a la Papelera?": "Move %lld files to the Trash?",
    "Nada que mover": "Nothing to move",
    "Se moverá 1 archivo · %@": "1 file will be moved · %@",
    "Se moverán %lld archivos · %@": "%lld files will be moved · %@",
    "Para después del archivo actual. Lo ya movido se puede deshacer.":
        "Stops after the current file. What was already moved can be undone.",
    "Se quedan los marcados con ✓ y los grupos con «No tocar». Antes de mover cada archivo se comprueba que sigue siendo idéntico al que se queda. Podrás deshacerlo o restaurarlo desde el Historial. Ocuparán espacio hasta que vacíes la Papelera (%@).":
        "Files marked with ✓ and groups set to “Don’t touch” are kept. Before each file is moved, it is checked to make sure it is still identical to the one being kept. You can undo this or restore from History. They take up space until you empty the Trash (%@).",
    "\n\nAtención: hay archivos en iCloud Drive u otra carpeta sincronizada. Al moverlos se quitan también de tus otros dispositivos.":
        "\n\nWarning: some files are in iCloud Drive or another synced folder. Moving them also removes them from your other devices.",
    "1 archivo movido a la Papelera (%@). El espacio se libera al vaciarla.":
        "1 file moved to the Trash (%@). The space is freed when you empty it.",
    "%lld archivos movidos a la Papelera (%@). El espacio se libera al vaciarla.":
        "%lld files moved to the Trash (%@). The space is freed when you empty it.",
    "1 archivo devuelto a su carpeta. Vuelve a buscar para verlo en la lista.":
        "1 file put back in its folder. Search again to see it in the list.",
    "%lld archivos devueltos a su carpeta. Vuelve a buscar para verlos en la lista.":
        "%lld files put back in their folders. Search again to see them in the list.",
    "%lld sin restaurar: %@": "%lld not restored: %@",
    "Todavía no se ha movido nada": "Nothing has been moved yet",
    "Historial de la Papelera": "Trash History",
    "Mostrar registro en el Finder": "Show Log in Finder",
    "Restaurado": "Restored",
    "Restaurar": "Restore",
    "1 archivo · %@": "1 file · %@",
    "%lld archivos · %@": "%lld files · %@",
    "Restaurar devuelve cada archivo a su carpeta si sigue en la Papelera y no hay otro con el mismo nombre.":
        "Restore puts each file back in its folder if it is still in the Trash and there is no other file with the same name.",
    "Cerrar": "Close",
    "Duplicados": "Duplicados",
}

if __name__ == "__main__":
    import os
    def esc(s): return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    base = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", "Resources"))
    for lang, value in (("en", lambda k: EN[k]), ("es", lambda k: k)):
        path = os.path.join(base, f"{lang}.lproj", "Localizable.strings")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write("/* Generado por tools/traducciones_en.py: no editar a mano. */\n\n")
            for k in sorted(EN):
                f.write(f'"{esc(k)}" = "{esc(value(k))}";\n')
        print(f"{len(EN)} textos → {path}")
