# ============================================================================
#  GameManager.gd  —  "Light Journey"  —  AUTOLOAD (singleton globale)
#  Coordina: checkpoint/respawn, morte, vittoria (normale e pacifica) e musica
#  di quelle schermate. Mette in PAUSA il gioco quando appare una schermata:
#  così nemici, proiettili e i loro SUONI si fermano (niente più suono infinito).
# ----------------------------------------------------------------------------
#  SETUP: Project Settings → Autoload → aggiungi GameManager.gd con nome "GameManager".
# ============================================================================
extends Node


var punto_respawn: Vector2 = Vector2.ZERO   # dove rinasce il player
var respawn_impostato: bool = false         # ha già toccato almeno un checkpoint?

var _player: Node = null                    # riferimento al player, per la rinascita
var _stato: String = ""                     # "" | "morte" | "vittoria" | "vittoria_pace"
var _musica: AudioStreamPlayer              # musica di morte/vittoria (creata a runtime)
var _font: Font = null                      # PressStart2P per le schermate finali

# REGISTRO DEI NEMICI. Ogni nemico si iscrive in _ready(). Serve perché il
# respawn dal checkpoint NON ricarica la scena: senza registro, i nemici uccisi
# resterebbero morti e gli altri fermi dove li avevi lasciati, rendendo ogni
# tentativo successivo più facile del precedente.
# Tengo anche la scena d'origine: chi è stato ucciso va RICREATO, non spostato.
var _nemici: Array[Dictionary] = []
var _ripristino_in_corso: bool = false      # evita la doppia iscrizione dei ricreati


func _ready() -> void:
	# PROCESS_MODE_ALWAYS: continuo a girare anche col gioco in pausa, così posso
	# leggere l'input per il restart/menu mentre tutto il resto è fermo.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_musica = AudioStreamPlayer.new()
	add_child(_musica)
	# Font pixel per le schermate finali (se presente nel progetto).
	if ResourceLoader.exists("res://PressStart2P.ttf"):
		_font = load("res://PressStart2P.ttf")


# Chiamato dai RaggioDiLuce quando il player ci entra.
func imposta_respawn(posizione: Vector2) -> void:
	punto_respawn = posizione
	respawn_impostato = true


# ═════════════════════════════════════════════════════════════════════════
#  REGISTRO NEMICI
# ═════════════════════════════════════════════════════════════════════════
func registra_nemico(nemico: Node2D) -> void:
	if _ripristino_in_corso:
		return   # è uno che sto ricreando io: il suo record esiste già
	_nemici.append({
		"nodo": nemico,
		"pos": nemico.global_position,
		"scena": nemico.scene_file_path,      # res://NemicoRanged.tscn, ecc.
		"genitore": nemico.get_parent(),
	})


func azzera_registro() -> void:
	_nemici.clear()   # cambio scena: i vecchi riferimenti non valgono più


# Vivi → rimessi al loro posto. Morti → ricreati dalla scena d'origine.
func ripristina_nemici() -> void:
	_ripristino_in_corso = true
	for record in _nemici:
		var nodo = record["nodo"]
		if is_instance_valid(nodo):
			if nodo.has_method("reimposta"):
				nodo.reimposta()
			continue
		var genitore = record["genitore"]
		var percorso: String = record["scena"]
		if percorso == "" or not is_instance_valid(genitore):
			continue
		var nuovo = load(percorso).instantiate()
		# La posizione va messa PRIMA di add_child: è add_child a far scattare
		# _ready(), ed è lì che il nemico memorizza la propria posizione iniziale.
		# Assegnandola dopo, ogni nemico ricreato crederebbe di essere nato in (0,0)
		# e tenterebbe di "tornare a casa" all'origine della mappa.
		nuovo.position = record["pos"]
		genitore.add_child(nuovo)
		nuovo.global_position = record["pos"]
		nuovo.posizione_iniziale = record["pos"]   # ridondante ma a prova di genitori traslati
		record["nodo"] = nuovo
	_ripristino_in_corso = false
	_pulisci_proiettili()


# I dardi già in volo al momento della morte resterebbero congelati in aria e
# ti colpirebbero appena rinato. Li elimino insieme al ripristino.
func _pulisci_proiettili() -> void:
	var scena := get_tree().current_scene
	if scena == null:
		return
	for figlio in scena.get_children():
		if figlio is Area2D and figlio.has_method("inizializza"):
			figlio.queue_free()


# Chiamato da Player.muori().
func player_morto(player: Node) -> void:
	_player = player
	_mostra_schermata("morte")


# Chiamato dal Traguardo. pacifista = il player non ha mai sparato (easter egg).
func vittoria(pacifista: bool) -> void:
	_mostra_schermata("vittoria_pace" if pacifista else "vittoria")


# ═════════════════════════════════════════════════════════════════════════
#  Schermata (morte / vittoria / vittoria pacifica)
# ═════════════════════════════════════════════════════════════════════════
func _mostra_schermata(stato: String) -> void:
	if _stato != "":
		return
	_stato = stato
	get_tree().paused = true   # FERMA gioco, nemici, proiettili e suoni

	var titolo := ""
	var sottotitolo := ""
	var musica_path := ""
	match stato:
		"morte":
			titolo = "THE DARKNESS TOOK YOU"
			# Dico ESPLICITAMENTE dove si riparte: senza questa riga il giocatore
			# non sa se "RESTART" gli fa perdere tutti i progressi del livello.
			if respawn_impostato:
				sottotitolo = "CONTINUE TO RETURN TO YOUR LAST CHECKPOINT\nALL ENEMIES WILL BE RESTORED"
			else:
				sottotitolo = "NO CHECKPOINT REACHED YET\nYOU WILL RESTART FROM THE BEGINNING"
			musica_path = "res://musica_morte.wav"
		"vittoria":
			titolo = "YOU ESCAPED THE DARK"
			musica_path = "res://musica_vittoria.wav"
		"vittoria_pace":
			titolo = "ONLY LIGHT, NO HARM\nA peaceful escape."
			musica_path = "res://musica_vittoria.wav"

	var azione := "CONTINUE" if stato == "morte" and respawn_impostato else "RESTART"
	_costruisci_overlay(titolo, sottotitolo, azione, stato == "morte")
	_suona_musica(musica_path)


# Overlay costruito al volo in codice (zero setup nell'editor).
func _costruisci_overlay(titolo: String, sottotitolo: String, azione: String, scuro: bool) -> void:
	var strato := CanvasLayer.new()
	strato.name = "OverlayGM"

	var sfondo := ColorRect.new()
	sfondo.color = Color(0, 0, 0, 0.88) if scuro else Color(0.02, 0.02, 0.06, 0.9)
	sfondo.set_anchors_preset(Control.PRESET_FULL_RECT)
	strato.add_child(sfondo)

	var testo := Label.new()
	# Uso trattini semplici: PressStart2P è un font pixel con pochi glifi (niente em-dash).
	var righe := titolo
	if sottotitolo != "":
		righe += "\n\n" + sottotitolo
	# Stessa nomenclatura del pannello COMMANDS del menu iniziale: "A (Xbox) /
	# Cross (PS)". Chiamare lo stesso tasto in due modi diversi nello stesso
	# gioco è il modo più rapido per confondere chi ti sta giudicando.
	righe += "\n\nA (XBOX) / CROSS (PS) / R  -  " + azione
	righe += "\nX (XBOX) / SQUARE (PS) / ESC  -  MENU"
	testo.text = righe
	testo.set_anchors_preset(Control.PRESET_FULL_RECT)
	testo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	testo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	testo.add_theme_color_override("font_color", Color(1, 1, 1))
	testo.add_theme_font_size_override("font_size", 16)
	if _font != null:
		testo.add_theme_font_override("font", _font)   # PressStart2P
	strato.add_child(testo)

	add_child(strato)


func _suona_musica(path: String) -> void:
	if not ResourceLoader.exists(path):
		return   # se non hai (ancora) il file, resta muto
	_musica.stream = load(path)
	_musica.play()


# ═════════════════════════════════════════════════════════════════════════
#  Input della schermata: A/R = restart, B/Esc = menu (sempre disponibili).
# ═════════════════════════════════════════════════════════════════════════
func _process(_delta: float) -> void:
	if _stato == "":
		return
	# is_action_just_pressed (fronte di salita) e non is_key_pressed (tasto
	# premuto): con il secondo, morire mentre tieni giù il tasto faceva ripartire
	# il livello nello stesso istante in cui compariva la schermata.
	# "ui_accept"  = A (Xbox) / Cross (PS), Invio, Spazio, R
	# "menu"       = X (Xbox) / Square (PS), Esc   → definita in project.godot
	if Input.is_action_just_pressed("ui_accept"):
		_riavvia()
	elif Input.is_action_just_pressed("menu"):
		_torna_menu()


func _pulisci() -> void:
	get_tree().paused = false
	_musica.stop()
	var ov := get_node_or_null("OverlayGM")
	if ov != null:
		ov.queue_free()


# Restart: dopo la MORTE riprendi dal checkpoint (se raggiunto), altrimenti dall'
# inizio mappa. Dopo la VITTORIA riparte il livello da capo.
func _riavvia() -> void:
	var era_morte := _stato == "morte"
	var da_checkpoint := respawn_impostato and is_instance_valid(_player)
	_stato = ""
	_pulisci()
	if era_morte and da_checkpoint:
		ripristina_nemici()            # nemici di nuovo al loro posto, e vivi
		_player.rinasci(punto_respawn)
	else:
		respawn_impostato = false
		punto_respawn = Vector2.ZERO
		azzera_registro()              # la scena si ricarica: i vecchi nodi non esistono più
		get_tree().reload_current_scene()


# Torna alla schermata iniziale (il menu).
func _torna_menu() -> void:
	_stato = ""
	_pulisci()
	respawn_impostato = false
	punto_respawn = Vector2.ZERO
	azzera_registro()
	get_tree().change_scene_to_file("res://Menu.tscn")
