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
            "and.audio.pack.fluidr3" to "Banque symphonique General MIDI complète"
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
            "and.audio.pack.fluidr3" to "Full symphonic General MIDI bank"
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
            "and.audio.pack.fluidr3" to "Banco sinfónico General MIDI completo"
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
            "and.audio.pack.fluidr3" to "Banco sinfonico General MIDI completo"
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
