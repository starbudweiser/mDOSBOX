package fr.stephan.mdosbox.core

import android.content.Context
import org.json.JSONObject
import java.util.Locale

object Localization {
    private val supported = listOf("fr", "en", "es", "it")
    private val tables = mutableMapOf<String, Map<String, String>>()
    var currentLanguage: String = resolveSystemLanguage()
        private set

    fun init(context: Context, preference: String = "system") {
        if (tables.isEmpty()) {
            for (lang in supported) {
                try {
                    val text = context.assets.open("locales/$lang.json").bufferedReader().use { it.readText() }
                    val json = JSONObject(text)
                    val map = mutableMapOf<String, String>()
                    val keys = json.keys()
                    while (keys.hasNext()) {
                        val k = keys.next()
                        map[k] = json.getString(k)
                    }
                    tables[lang] = map
                } catch (_: Exception) {
                }
            }
        }
        setLanguagePreference(preference)
    }

    fun resolveSystemLanguage(): String {
        val code = Locale.getDefault().language.lowercase()
        return if (code in supported) code else "en"
    }

    fun setLanguagePreference(pref: String) {
        currentLanguage = if (pref == "system" || pref !in supported) resolveSystemLanguage() else pref
    }

    fun t(key: String, vararg args: Any): String {
        val raw = tables[currentLanguage]?.get(key)
            ?: tables["en"]?.get(key)
            ?: tables["fr"]?.get(key)
            ?: key
        if (args.isEmpty()) return raw
        val normalized = raw.replace("%@", "%s")
        return try {
            String.format(Locale(currentLanguage), normalized, *args)
        } catch (_: Exception) {
            raw
        }
    }

    // Textes complémentaires propres à Android / Huion Note E (4 langues)
    fun androidString(key: String): String {
        val fr = mapOf(
            "and.stylus.ready" to "DOSBox Pure · ARM64 · Stylet PW510 prêt",
            "and.stylus.hint" to "Stylet PW510 : survol = curseur · pointe = clic gauche · bouton = clic droit",
            "and.stylus.mode.direct" to "Stylet Souris Directe",
            "and.stylus.mode.touch" to "Trackpad Tactile",
            "and.stylus.mode.pad" to "Pad / Manette",
            "and.storage.title" to "Stockage Huion Note E",
            "and.storage.perm" to "Autoriser l'accès aux fichiers DOS",
            "and.storage.rescan" to "Scanner le dossier DOS",
            "and.rail.stylus" to "Stylet",
            "and.rail.kb" to "Clavier",
            "and.rail.pad" to "Pad",
            "and.rail.crt" to "CRT",
            "and.rail.save" to "Save 1",
            "and.rail.load" to "Load 1",
            "and.rail.pause" to "Pause",
            "and.rail.quit" to "Quitter",
            "and.saved" to "État sauvegardé (slot 1)",
            "and.loaded" to "État chargé (slot 1)",
            "and.settings.stylus" to "Stylet Huion PW510 (EMR)",
            "and.settings.stylusSub" to "Survol = déplacement précis de la souris DOS",
            "and.settings.stylusBtn" to "Bouton latéral = Clic droit",
            "and.settings.stylusBtnSub" to "Utile pour les jeux d'aventure et STR",
            "and.settings.autoscan" to "Scanner automatiquement le dossier DOS",
            "and.settings.autoscanSub" to "Détecte dossiers DOS et archives .ZIP",
            "and.card.input" to "Stylet Huion & Lancement",
            "and.card.inputSub" to "PW510 EMR · Survol actif",
            "and.inputMode" to "Mode d'entrée",
            "and.orientation" to "Orientation",
            "and.landscape" to "Paysage verrouillé",
            "and.addHint" to "Placez vos dossiers DOS ou .ZIP dans votre dossier DOS puis scannez, ou ajoutez un chemin.",
            "and.dosFolder" to "Dossier des jeux DOS",
            "and.backLibrary" to "← Bibliothèque",
            "and.audio.download" to "Télécharger",
            "and.audio.active" to "Actif",
            "and.audio.use" to "Utiliser",
            "and.audio.included" to "Inclus",
            "and.audio.dlError" to "Échec du téléchargement",
            "and.audio.pack.timgm" to "Banque GM légère incluse d'office",
            "and.audio.pack.generaluser" to "Banque Roland SC-55 / GS haute fidélité",
            "and.audio.pack.fluidr3" to "Banque symphonique General MIDI complète",
            "and.rail.notebook" to "Carnet",
            "and.rail.magnifier" to "Loupe",
            "and.rail.tm" to "Time M.",
            "and.rail.audio" to "Audio",
            "and.notebook.title" to "Carnet d'Enquête (Stylet PW510)",
            "and.notebook.eraser" to "Gomme",
            "and.notebook.bgGame" to "Capture",
            "and.notebook.bgGrid" to "Grille",
            "and.notebook.undo" to "Annuler",
            "and.notebook.clear" to "Effacer",
            "and.notebook.save" to "Enreg.",
            "and.magnifier.title" to "Loupe HD · Lecture texte DOS",
            "and.magnifier.annotate" to "Annoter",
            "and.tm.title" to "Time Machine · Pellicule de partie",
            "and.tm.captureNow" to "+ Instantané",
            "and.tm.empty" to "Aucun instantané. Sauvegarde auto toutes les 5 min.",
            "and.ost.title" to "Audio à chaud & Enregistreur OST",
            "and.ost.recTitle" to "Enregistrer la musique en cours",
            "and.ost.rec" to "● REC OST",
            "and.ost.stop" to "■ Arrêter",
            "and.ost.saved" to "OST enregistré",
            "and.ost.bank" to "BANQUE MIDI (.SF2)",
            "and.ost.moreInSettings" to "D'autres banques (.SF2) sont téléchargeables dans Réglages.",
            "and.scanFolder" to "Scanner un dossier…",
            "and.doctor" to "Docteur DOS",
            "and.scanning.start" to "Analyse du dossier DOS…",
            "and.scanning.item" to "Analyse : %1\$s…",
            "and.upd.title" to "Mises à jour de mDOSBOX",
            "and.upd.auto" to "Vérifier automatiquement",
            "and.upd.autoSub" to "Recherche quotidienne via GitHub Releases",
            "and.upd.current" to "Version actuelle : %1\$s",
            "and.upd.check" to "Rechercher",
            "and.upd.checking" to "Recherche en cours…",
            "and.upd.upToDate" to "Application à jour.",
            "and.upd.available" to "Version %1\$s disponible",
            "and.upd.install" to "Installer %1\$s",
            "and.upd.downloading" to "Téléchargement… %1\$d%%",
            "and.upd.permNeeded" to "Autorisez « Sources inconnues » puis relancez l'installation."
        )
        val en = mapOf(
            "and.stylus.ready" to "DOSBox Pure · ARM64 · PW510 Stylus ready",
            "and.stylus.hint" to "PW510 Stylus: hover = cursor · tip = left click · button = right click",
            "and.stylus.mode.direct" to "Direct Stylus Mouse",
            "and.stylus.mode.touch" to "Touch Trackpad",
            "and.stylus.mode.pad" to "Gamepad / Touch Pad",
            "and.storage.title" to "Huion Note E Storage",
            "and.storage.perm" to "Grant DOS file access",
            "and.storage.rescan" to "Scan DOS folder",
            "and.rail.stylus" to "Stylus",
            "and.rail.kb" to "Keys",
            "and.rail.pad" to "Pad",
            "and.rail.crt" to "CRT",
            "and.rail.save" to "Save 1",
            "and.rail.load" to "Load 1",
            "and.rail.pause" to "Pause",
            "and.rail.quit" to "Quit",
            "and.saved" to "State saved (slot 1)",
            "and.loaded" to "State loaded (slot 1)",
            "and.settings.stylus" to "Huion PW510 Stylus (EMR)",
            "and.settings.stylusSub" to "Hover moves DOS mouse cursor accurately",
            "and.settings.stylusBtn" to "Side button = Right click",
            "and.settings.stylusBtnSub" to "Ideal for adventure and strategy games",
            "and.settings.autoscan" to "Auto-scan DOS folder",
            "and.settings.autoscanSub" to "Detects DOS folders and .ZIP archives",
            "and.card.input" to "Huion Stylus & Launch",
            "and.card.inputSub" to "PW510 EMR · Hover active",
            "and.inputMode" to "Input Mode",
            "and.orientation" to "Orientation",
            "and.landscape" to "Landscape locked",
            "and.addHint" to "Copy your DOS folders or .ZIP files into your DOS folder and tap Scan.",
            "and.dosFolder" to "DOS Games Folder",
            "and.backLibrary" to "← Library",
            "and.audio.download" to "Download",
            "and.audio.active" to "Active",
            "and.audio.use" to "Use",
            "and.audio.included" to "Bundled",
            "and.audio.dlError" to "Download failed",
            "and.audio.pack.timgm" to "Lightweight GM bank bundled by default",
            "and.audio.pack.generaluser" to "High-fidelity Roland SC-55 / GS bank",
            "and.audio.pack.fluidr3" to "Full symphonic General MIDI bank",
            "and.rail.notebook" to "Notes",
            "and.rail.magnifier" to "Zoom",
            "and.rail.tm" to "Time M.",
            "and.rail.audio" to "Audio",
            "and.notebook.title" to "Investigation Notebook (PW510 Stylus)",
            "and.notebook.eraser" to "Eraser",
            "and.notebook.bgGame" to "Frame",
            "and.notebook.bgGrid" to "Grid",
            "and.notebook.undo" to "Undo",
            "and.notebook.clear" to "Clear",
            "and.notebook.save" to "Save",
            "and.magnifier.title" to "HD Magnifier · DOS Text Reader",
            "and.magnifier.annotate" to "Annotate",
            "and.tm.title" to "Time Machine · Visual Roll",
            "and.tm.captureNow" to "+ Snapshot",
            "and.tm.empty" to "No snapshots yet. Auto-captured every 5 min.",
            "and.ost.title" to "Live Audio Switcher & OST Recorder",
            "and.ost.recTitle" to "Record current game music",
            "and.ost.rec" to "● REC OST",
            "and.ost.stop" to "■ Stop",
            "and.ost.saved" to "OST saved",
            "and.ost.bank" to "MIDI BANK (.SF2)",
            "and.ost.moreInSettings" to "More .SF2 banks can be downloaded in Settings.",
            "and.scanFolder" to "Scan Folder…",
            "and.doctor" to "DOS Doctor",
            "and.scanning.start" to "Scanning DOS folder…",
            "and.scanning.item" to "Scanning: %1\$s…",
            "and.upd.title" to "mDOSBOX Updates",
            "and.upd.auto" to "Check automatically",
            "and.upd.autoSub" to "Daily check via GitHub Releases",
            "and.upd.current" to "Current version: %1\$s",
            "and.upd.check" to "Check",
            "and.upd.checking" to "Checking…",
            "and.upd.upToDate" to "Up to date.",
            "and.upd.available" to "Version %1\$s available",
            "and.upd.install" to "Install %1\$s",
            "and.upd.downloading" to "Downloading… %1\$d%%",
            "and.upd.permNeeded" to "Allow unknown app installs then tap Install again."
        )
        val es = mapOf(
            "and.stylus.ready" to "DOSBox Pure · ARM64 · Lápiz PW510 listo",
            "and.stylus.hint" to "Lápiz PW510: flotar = cursor · punta = clic izq. · botón = clic der.",
            "and.stylus.mode.direct" to "Lápiz Ratón Directo",
            "and.stylus.mode.touch" to "Trackpad Táctil",
            "and.stylus.mode.pad" to "Mando / Pad",
            "and.storage.title" to "Almacenamiento Huion Note E",
            "and.storage.perm" to "Permitir acceso a archivos DOS",
            "and.storage.rescan" to "Escanear carpeta DOS",
            "and.rail.stylus" to "Lápiz",
            "and.rail.kb" to "Teclas",
            "and.rail.pad" to "Pad",
            "and.rail.crt" to "CRT",
            "and.rail.save" to "Guardar",
            "and.rail.load" to "Cargar",
            "and.rail.pause" to "Pausa",
            "and.rail.quit" to "Salir",
            "and.saved" to "Estado guardado (ranura 1)",
            "and.loaded" to "Estado cargado (ranura 1)",
            "and.settings.stylus" to "Lápiz Huion PW510 (EMR)",
            "and.settings.stylusSub" to "Flotar mueve el puntero del ratón DOS",
            "and.settings.stylusBtn" to "Botón lateral = Clic derecho",
            "and.settings.stylusBtnSub" to "Útil para aventuras gráficas y estrategia",
            "and.settings.autoscan" to "Escanear carpeta DOS automáticamente",
            "and.settings.autoscanSub" to "Detecta carpetas DOS y archivos .ZIP",
            "and.card.input" to "Lápiz Huion y Arranque",
            "and.card.inputSub" to "PW510 EMR · Flotado activo",
            "and.inputMode" to "Modo de entrada",
            "and.orientation" to "Orientación",
            "and.landscape" to "Horizontal bloqueado",
            "and.addHint" to "Coloca tus carpetas DOS o .ZIP en tu carpeta DOS y pulsa Escanear.",
            "and.dosFolder" to "Carpeta de juegos DOS",
            "and.backLibrary" to "← Biblioteca",
            "and.audio.download" to "Descargar",
            "and.audio.active" to "Activo",
            "and.audio.use" to "Usar",
            "and.audio.included" to "Incluido",
            "and.audio.dlError" to "Error de descarga",
            "and.audio.pack.timgm" to "Banco GM ligero incluido por defecto",
            "and.audio.pack.generaluser" to "Banco Roland SC-55 / GS de alta fidelidad",
            "and.audio.pack.fluidr3" to "Banco sinfónico General MIDI completo",
            "and.rail.notebook" to "Notas",
            "and.rail.magnifier" to "Lupa",
            "and.rail.tm" to "Time M.",
            "and.rail.audio" to "Audio",
            "and.notebook.title" to "Cuaderno de Investigación (Lápiz PW510)",
            "and.notebook.eraser" to "Borrador",
            "and.notebook.bgGame" to "Captura",
            "and.notebook.bgGrid" to "Cuadrícula",
            "and.notebook.undo" to "Deshacer",
            "and.notebook.clear" to "Limpiar",
            "and.notebook.save" to "Guardar",
            "and.magnifier.title" to "Lupa HD · Lectura de texto DOS",
            "and.magnifier.annotate" to "Anotar",
            "and.tm.title" to "Time Machine · Tira visual",
            "and.tm.captureNow" to "+ Instantánea",
            "and.tm.empty" to "Sin instantáneas. Captura automática cada 5 min.",
            "and.ost.title" to "Audio en vivo y Grabador OST",
            "and.ost.recTitle" to "Grabar la música actual",
            "and.ost.rec" to "● REC OST",
            "and.ost.stop" to "■ Parar",
            "and.ost.saved" to "OST guardado",
            "and.ost.bank" to "BANCO MIDI (.SF2)",
            "and.ost.moreInSettings" to "Más bancos .SF2 disponibles en Ajustes.",
            "and.scanFolder" to "Escanear carpeta…",
            "and.doctor" to "Doctor DOS",
            "and.scanning.start" to "Escaneando carpeta DOS…",
            "and.scanning.item" to "Analizando: %1\$s…",
            "and.upd.title" to "Actualizaciones de mDOSBOX",
            "and.upd.auto" to "Comprobar automáticamente",
            "and.upd.autoSub" to "Búsqueda diaria en GitHub Releases",
            "and.upd.current" to "Versión actual: %1\$s",
            "and.upd.check" to "Buscar",
            "and.upd.checking" to "Buscando…",
            "and.upd.upToDate" to "Aplicación actualizada.",
            "and.upd.available" to "Versión %1\$s disponible",
            "and.upd.install" to "Instalar %1\$s",
            "and.upd.downloading" to "Descargando… %1\$d%%",
            "and.upd.permNeeded" to "Permite instalar aplicaciones desconocidas y reintenta."
        )
        val it = mapOf(
            "and.stylus.ready" to "DOSBox Pure · ARM64 · Stilo PW510 pronto",
            "and.stylus.hint" to "Stilo PW510: hover = cursore · punta = clic sx · tasto = clic dx",
            "and.stylus.mode.direct" to "Stilo Mouse Diretto",
            "and.stylus.mode.touch" to "Trackpad Touch",
            "and.stylus.mode.pad" to "Pad / Controller",
            "and.storage.title" to "Archivio Huion Note E",
            "and.storage.perm" to "Consenti accesso ai file DOS",
            "and.storage.rescan" to "Scansiona cartella DOS",
            "and.rail.stylus" to "Stilo",
            "and.rail.kb" to "Tasti",
            "and.rail.pad" to "Pad",
            "and.rail.crt" to "CRT",
            "and.rail.save" to "Salva 1",
            "and.rail.load" to "Carica 1",
            "and.rail.pause" to "Pausa",
            "and.rail.quit" to "Esci",
            "and.saved" to "Stato salvato (slot 1)",
            "and.loaded" to "Stato caricato (slot 1)",
            "and.settings.stylus" to "Stilo Huion PW510 (EMR)",
            "and.settings.stylusSub" to "Il passaggio muove il cursore DOS",
            "and.settings.stylusBtn" to "Tasto laterale = Clic destro",
            "and.settings.stylusBtnSub" to "Ideale per avventure e strategici",
            "and.settings.autoscan" to "Scansione automatica cartella DOS",
            "and.settings.autoscanSub" to "Rileva cartelle DOS e archivi .ZIP",
            "and.card.input" to "Stilo Huion e Avvio",
            "and.card.inputSub" to "PW510 EMR · Hover attivo",
            "and.inputMode" to "Modalità input",
            "and.orientation" to "Orientamento",
            "and.landscape" to "Orizzontale bloccato",
            "and.addHint" to "Copia le cartelle DOS o i .ZIP nella cartella DOS e tocca Scansiona.",
            "and.dosFolder" to "Cartella giochi DOS",
            "and.backLibrary" to "← Libreria",
            "and.audio.download" to "Scarica",
            "and.audio.active" to "Attivo",
            "and.audio.use" to "Usa",
            "and.audio.included" to "Incluso",
            "and.audio.dlError" to "Download non riuscito",
            "and.audio.pack.timgm" to "Banco GM leggero incluso di serie",
            "and.audio.pack.generaluser" to "Banco Roland SC-55 / GS ad alta fedeltà",
            "and.audio.pack.fluidr3" to "Banco sinfonico General MIDI completo",
            "and.rail.notebook" to "Note",
            "and.rail.magnifier" to "Lente",
            "and.rail.tm" to "Time M.",
            "and.rail.audio" to "Audio",
            "and.notebook.title" to "Taccuino d'Indagine (Stilo PW510)",
            "and.notebook.eraser" to "Gomma",
            "and.notebook.bgGame" to "Schermata",
            "and.notebook.bgGrid" to "Griglia",
            "and.notebook.undo" to "Annulla",
            "and.notebook.clear" to "Cancella",
            "and.notebook.save" to "Salva",
            "and.magnifier.title" to "Lente HD · Lettura testo DOS",
            "and.magnifier.annotate" to "Annota",
            "and.tm.title" to "Time Machine · Pellicola visiva",
            "and.tm.captureNow" to "+ Istantanea",
            "and.tm.empty" to "Nessuna istantanea. Salvataggio auto ogni 5 min.",
            "and.ost.title" to "Audio live e Registratore OST",
            "and.ost.recTitle" to "Registra la musica corrente",
            "and.ost.rec" to "● REC OST",
            "and.ost.stop" to "■ Stop",
            "and.ost.saved" to "OST salvato",
            "and.ost.bank" to "BANCO MIDI (.SF2)",
            "and.ost.moreInSettings" to "Altri banchi .SF2 scaricabili nelle Impostazioni.",
            "and.scanFolder" to "Scansiona cartella…",
            "and.doctor" to "Dottor DOS",
            "and.scanning.start" to "Scansione cartella DOS…",
            "and.scanning.item" to "Analisi: %1\$s…",
            "and.upd.title" to "Aggiornamenti di mDOSBOX",
            "and.upd.auto" to "Controlla automaticamente",
            "and.upd.autoSub" to "Controllo quotidiano su GitHub Releases",
            "and.upd.current" to "Versione attuale: %1\$s",
            "and.upd.check" to "Controlla",
            "and.upd.checking" to "Controllo in corso…",
            "and.upd.upToDate" to "Applicazione aggiornata.",
            "and.upd.available" to "Versione %1\$s disponibile",
            "and.upd.install" to "Installa %1\$s",
            "and.upd.downloading" to "Download… %1\$d%%",
            "and.upd.permNeeded" to "Consenti l'installazione da origini sconosciute e riprova."
        )
        val table = when (currentLanguage) {
            "fr" -> fr
            "es" -> es
            "it" -> it
            else -> en
        }
        return table[key] ?: en[key] ?: fr[key] ?: key
    }
}
