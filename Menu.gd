# ============================================================================
#  Menu.gd  —  "Light Journey"  —  MENU PRINCIPALE
#  Nome del gioco, bottone Gioca, bottone Comandi. Bottoni animati + suoni 8-bit.
# ----------------------------------------------------------------------------
#  Control vs Node2D: i Control sono i nodi dell'INTERFACCIA (vivono nello
#  spazio schermo, si dispongono con ancore e container), i Node2D vivono nel
#  mondo di gioco. Un menu è tutto Control.
# ============================================================================
extends Control


# @export_file filtra la scelta ai soli .tscn: nell'Inspector scegli Livello.tscn.
@export_file("*.tscn") var scena_gioco: String = ""

# Riferimenti ai nodi figli (i nomi devono combaciare con l'albero — vedi guida).
@onready var play_button: Button          = $CenterColumn/PlayButton
@onready var comandi_button: Button       = $CenterColumn/ComandiButton
@onready var comandi_panel: Control       = $ComandiPanel
@onready var close_button: Button         = $ComandiPanel/CloseButton
@onready var sfx_hover: AudioStreamPlayer = $SfxHover
@onready var sfx_click: AudioStreamPlayer = $SfxClick
@onready var title: RichTextLabel         = $Title
@onready var center_column: VBoxContainer = $CenterColumn
# get_node_or_null: se non hai ancora aggiunto il nodo "MusicaMenu" resta null e
# non crasha (vedi guida). Dev'essere un AudioStreamPlayer chiamato "MusicaMenu".
@onready var musica: AudioStreamPlayer    = get_node_or_null("MusicaMenu")


func _ready() -> void:
	comandi_panel.hide()   # il pannello dei comandi parte nascosto

	for b in [play_button, comandi_button, close_button]:
		# 1) VIA IL CONTORNO GRIGIO del focus: lo sostituisco con uno stile VUOTO.
		#    La selezione resta ben visibile grazie all'animazione (pop + tinta)
		#    che scatta sul focus qui sotto — così mouse e pad si equivalgono e
		#    non resta a schermo un riquadro "da tastiera" fuori posto.
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		# 2) Il MOUSE non anima direttamente: sposta il FOCUS. Così c'è UNA sola
		#    fonte di verità (il focus) e non capita mai di avere due bottoni
		#    "accesi" insieme (uno sotto il mouse, uno selezionato dal pad).
		b.mouse_entered.connect(_prendi_focus.bind(b))
		# 3) È il FOCUS a guidare animazione + suono, sia da mouse che da controller.
		b.focus_entered.connect(_on_hover.bind(b))
		b.focus_exited.connect(_on_exit.bind(b))

	play_button.pressed.connect(_on_play)
	comandi_button.pressed.connect(_on_comandi)
	close_button.pressed.connect(_on_close)

	# Avvio la musica del menu (va in loop se il file è importato con Loop=Forward).
	# Vive su QUESTA scena: cambiando scena il nodo muore e la musica si ferma da sola.
	if musica != null:
		musica.play()

	# NIENTE focus all'avvio: non voglio né evidenziazione né suono a menu appena
	# aperto. La selezione compare solo al PRIMO input reale (vedi _input sotto),
	# o quando passi col mouse su un bottone (mouse_entered → _prendi_focus).


# ── ANIMAZIONE DEI BOTTONI ────────────────────────────────────────────────
func _on_hover(b: Button) -> void:
	sfx_hover.play()
	# pivot al CENTRO del bottone: senza, lo scale ingrandirebbe dall'angolo in
	# alto a sinistra. Lo imposto qui (non in _ready) perché ora la dimensione
	# del bottone è già stata calcolata dal container.
	b.pivot_offset = b.size / 2.0
	var t := create_tween()
	# parallel(): le due animazioni (ingrandimento + tinta calda) vanno INSIEME.
	t.tween_property(b, "scale", Vector2(1.08, 1.08), 0.08)
	t.parallel().tween_property(b, "modulate", Color(1.0, 0.92, 0.6), 0.08)

func _on_exit(b: Button) -> void:
	var t := create_tween()
	t.tween_property(b, "scale", Vector2.ONE, 0.08)
	t.parallel().tween_property(b, "modulate", Color.WHITE, 0.08)


# ── AZIONI ────────────────────────────────────────────────────────────────
func _on_comandi() -> void:
	sfx_click.play()
	title.hide()            # nascondo il titolo...
	center_column.hide()    # ...e la colonna dei bottoni
	comandi_panel.show()    # e mostro il pannello dei comandi
	# Il bottone focato era dentro CenterColumn, ora nascosto: SENZA questa riga
	# il controller resterebbe senza nulla di selezionato. Sposto il focus su Chiudi.
	close_button.grab_focus()

func _on_close() -> void:
	sfx_click.play()
	comandi_panel.hide()    # chiudo il pannello dei comandi
	title.show()            # e rimostro titolo...
	center_column.show()    # ...e colonna dei bottoni
	# Riporto il focus sul bottone Comandi, da dove eri arrivato.
	comandi_button.grab_focus()

func _on_play() -> void:
	sfx_click.play()
	# Piccola pausa perché il "click" si senta prima di lasciare il menu.
	await get_tree().create_timer(0.12).timeout

	if scena_gioco == "":
		push_warning("Menu: assegna la Scena Gioco (Livello.tscn) nell'Inspector.")
		return
	# Sostituisce la scena corrente (il menu) con quella del gioco.
	get_tree().change_scene_to_file(scena_gioco)


# Il mouse muove soltanto il FOCUS; a evidenziare (pop + tinta + suono) ci pensa
# focus_entered. Così mouse e controller condividono la stessa, unica selezione.
func _prendi_focus(b: Button) -> void:
	b.grab_focus()


# Primo input reale da controller/tastiera: se nessun bottone è selezionato,
# evidenzio il primo (che così fa pop + suono — ora VOLUTI, perché stai davvero
# navigando). Il mouse prende il focus da sé con mouse_entered.
func _input(event: InputEvent) -> void:
	if get_viewport().gui_get_focus_owner() != null:
		return   # c'è già qualcosa di selezionato: non intervengo
	if (event is InputEventJoypadButton and event.pressed) \
		or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down") \
		or event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		play_button.grab_focus()
