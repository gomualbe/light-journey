# ============================================================================
#  Nemico.gd  —  "Light Journey"  —  FASE 3
#  CLASSE BASE degli scagnozzi del Re delle Ombre.
# ----------------------------------------------------------------------------
#  Architettura: Melee e Ranged condividono quasi tutto (vita, barra della
#  vita, rilevamento del player, danno, morte). Quindi metto il comune QUI e
#  faccio ereditare le due varianti. È l'ereditarietà di Python:
#      class Nemico(CharacterBody2D): ...
#      class NemicoMelee(Nemico): ...
#  In GDScript la riga `class_name Nemico` registra questo tipo a livello
#  globale, così i figli possono scrivere `extends Nemico`.
# ----------------------------------------------------------------------------
#  CONTRATTO CON LE SCENE: ogni scena-nemico DEVE contenere due nodi figli con
#  questi nomi esatti (li cerco con $): "HealthBar" (ProgressBar) e
#  "DetectionArea" (Area2D con dentro un CollisionShape2D).
# ============================================================================
class_name Nemico
extends CharacterBody2D


# ─────────────────────────────────────────────────────────────────────────
#  PARAMETRI comuni (esportati = regolabili nell'Inspector di OGNI nemico)
# ─────────────────────────────────────────────────────────────────────────
@export var vita_massima: float = 30.0   # 30 = 3 colpi da 10 del dardo del player
@export var velocita: float     = 90.0   # velocità di movimento (px/s)
@export var scintilla_scene: PackedScene # FASE 4: scintilla di luce lasciata cadere alla morte
@export var vola: bool = false           # true = ignora la gravità (nemici volanti, es. fantasma)
@export var guarda_a_destra: bool = false # la sprite "a riposo" guarda a destra? (per orientarla verso il player)
@export var memoria_inseguimento: float = 2.7  # secondi di caccia DOPO che il player è uscito dal raggio
const GRAVITY: float = 1400.0            # stessa gravità del player, per coerenza


# ─────────────────────────────────────────────────────────────────────────
#  STATO — tre situazioni, non più due:
#    player nel raggio            →  insegue/attacca
#    player appena uscito         →  lo insegue ancora per 'memoria_inseguimento'
#    memoria scaduta              →  _riposo(): torna al posto (virtuale)
#  La memoria evita il comportamento da automa che si spegne appena esci di
#  un pixel dal cerchio di rilevamento.
# ─────────────────────────────────────────────────────────────────────────
var vita: float       = 0.0     # vita attuale (impostata in _ready)
var bersaglio: Node2D = null    # il player, finché lo insegue (raggio o memoria)
var facing: int       = 1       # 1 = guarda a destra, -1 = a sinistra
var posizione_iniziale: Vector2 = Vector2.ZERO   # dove è nato: ci torna, e ci rinasce

var _fill_style: StyleBoxFlat   # stile del riempimento barra, per cambiarne il colore
var _memoria_left: float = 0.0  # secondi di caccia residui col player fuori raggio
var _nel_raggio: bool = false   # il player è ADESSO dentro la DetectionArea?
var _riscan: float = 0.0        # timer del ricontrollo periodico delle sovrapposizioni

# @onready: assegnati quando i figli esistono (vedi Fase 1). $Nome cerca il figlio.
@onready var health_bar: ProgressBar = $HealthBar
@onready var detection_area: Area2D  = $DetectionArea
# FASE SPRITE: grafica animata opzionale (null finché non aggiungi lo "Sprite").
@onready var sprite: AnimatedSprite2D = get_node_or_null("Sprite")


# ═════════════════════════════════════════════════════════════════════════
#  _ready()
# ═════════════════════════════════════════════════════════════════════════
func _ready() -> void:
	vita = vita_massima
	posizione_iniziale = global_position
	_prepara_barra()
	_aggiorna_barra()

	# Segnali dell'area-trigger: Godot mi avvisa quando un corpo ENTRA o ESCE
	# dal raggio di rilevamento. Collego i due eventi ai miei metodi.
	detection_area.body_entered.connect(_on_corpo_entrato)
	detection_area.body_exited.connect(_on_corpo_uscito)

	# Mi iscrivo al registro del GameManager: quando il player muore, tutti i
	# nemici (compresi quelli che ha ucciso) tornano al posto di partenza.
	var gm := get_node_or_null("/root/GameManager")
	if gm != null and gm.has_method("registra_nemico"):
		gm.registra_nemico(self)


# ═════════════════════════════════════════════════════════════════════════
#  _physics_process(delta) — scheletro comune del comportamento.
#  Gestisce gravità, orientamento e movimento; DELEGA l'azione vera e propria
#  al metodo virtuale _comportamento(), diverso per Melee e Ranged.
# ═════════════════════════════════════════════════════════════════════════
func _physics_process(delta: float) -> void:
	# Gravità: i nemici camminano e stanno sul terreno. Chi "vola" (il fantasma)
	# la ignora e resta in aria.
	if not vola and not is_on_floor():
		velocity.y += GRAVITY * delta

	# I segnali dell'Area2D danno la reazione immediata, ma si perdono quando un
	# nodo viene teletrasportato (respawn, ripristino): 5 volte al secondo
	# ricontrollo chi ho davvero dentro il raggio e riallineo lo stato.
	_riscan -= delta
	if _riscan <= 0.0:
		_riscan = 0.2
		_sincronizza_rilevamento()

	# is_instance_valid: se il player è stato distrutto (es. respawn in Fase 4),
	# il riferimento diventa invalido; lo controllo per non crashare.
	if bersaglio != null and not is_instance_valid(bersaglio):
		bersaglio = null

	# Player fuori dal raggio: consumo la memoria. A zero, smetto di inseguire.
	if bersaglio != null and not _nel_raggio:
		_memoria_left -= delta
		if _memoria_left <= 0.0:
			bersaglio = null

	if bersaglio != null:
		# oriento il nemico verso il bersaglio
		facing = 1 if bersaglio.global_position.x > global_position.x else -1
		_comportamento(delta)   # ← comportamento specifico della sottoclasse
	else:
		_riposo(delta)          # ← rientro alla posizione iniziale (virtuale)

	move_and_slide()


# ═════════════════════════════════════════════════════════════════════════
#  _comportamento(delta) — METODO VIRTUALE.
#  Qui è vuoto: la classe base non attacca. Melee e Ranged lo SOVRASCRIVONO.
#  (GDScript non ha la keyword `abstract`, ma l'override funziona: se il figlio
#  ridefinisce questo metodo, viene eseguito il suo al posto di questo.)
# ═════════════════════════════════════════════════════════════════════════
func _comportamento(_delta: float) -> void:
	pass


# ═════════════════════════════════════════════════════════════════════════
#  _riposo(delta) — METODO VIRTUALE: cosa faccio quando NON sto inseguendo.
#  Default prudente: resto fermo. Chi sa tornare a casa (il fantasma, che vola
#  e ignora i muri) lo sovrascrive.
# ═════════════════════════════════════════════════════════════════════════
func _riposo(_delta: float) -> void:
	velocity.x = 0.0


# ═════════════════════════════════════════════════════════════════════════
#  reimposta() — riporta il nemico allo stato di partenza SENZA ricrearlo.
#  La chiama il GameManager quando il player muore e riparte dal checkpoint.
# ═════════════════════════════════════════════════════════════════════════
func reimposta() -> void:
	global_position = posizione_iniziale
	velocity = Vector2.ZERO
	vita = vita_massima
	bersaglio = null
	_memoria_left = 0.0
	_nel_raggio = false
	_aggiorna_barra()


# ═════════════════════════════════════════════════════════════════════════
#  DANNO e MORTE — condivisi da tutti i nemici.
#  subisci_danno() è il metodo che il DARDO DEL PLAYER chiama (via duck typing).
# ═════════════════════════════════════════════════════════════════════════
func subisci_danno(quantita: float) -> void:
	vita = maxf(vita - quantita, 0.0)   # non scendere sotto 0
	_aggiorna_barra()
	if vita <= 0.0:
		muori()

func muori() -> void:
	# FASE 4: lascio cadere una scintilla di luce nel punto in cui muoio.
	if scintilla_scene != null:
		var scintilla = scintilla_scene.instantiate()
		get_tree().current_scene.add_child(scintilla)   # nel mondo, non come mio figlio
		scintilla.global_position = global_position     # dove sono caduto
	queue_free()   # poi sparisco


# ═════════════════════════════════════════════════════════════════════════
#  BARRA DELLA VITA (ProgressBar sopra la testa)
#  Verde (piena) → rossa (vuota). Ancorata a sinistra: la ProgressBar si
#  riempie da sinistra a destra, quindi calando svuota da destra e la parte
#  piena si rimpicciolisce VERSO SINISTRA — esattamente il pivot richiesto.
# ═════════════════════════════════════════════════════════════════════════
func _prepara_barra() -> void:
	health_bar.min_value = 0.0
	health_bar.max_value = vita_massima
	health_bar.show_percentage = false   # nascondo il testo "%"

	# Sfondo scuro (la parte vuota della barra).
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.12, 0.12, 0.12)
	health_bar.add_theme_stylebox_override("background", bg)

	# Riempimento: creo il mio StyleBoxFlat e ne tengo il riferimento, così ne
	# cambio il colore a runtime. add_theme_stylebox_override sostituisce il
	# pezzo "fill" del tema della ProgressBar (in Godot 3 era add_stylebox_override).
	_fill_style = StyleBoxFlat.new()
	health_bar.add_theme_stylebox_override("fill", _fill_style)

func _aggiorna_barra() -> void:
	health_bar.value = vita
	var rapporto: float = vita / vita_massima
	# lerp fra due colori: rosso a 0, verde a 1 (passando per il giallo).
	_fill_style.bg_color = Color.RED.lerp(Color.GREEN, rapporto)


# ═════════════════════════════════════════════════════════════════════════
#  RILEVAMENTO DEL PLAYER (segnali dell'Area2D "DetectionArea")
#  Il player va messo nel GRUPPO "player" (i gruppi sono come i tag: un'etichetta
#  per riconoscere un nodo senza conoscerne la classe). Vedi la guida FASE_3.
# ═════════════════════════════════════════════════════════════════════════
func _on_corpo_entrato(body: Node2D) -> void:
	if body.is_in_group("player"):
		bersaglio = body                        # aggro: inizia a inseguire/attaccare
		_nel_raggio = true
		_memoria_left = memoria_inseguimento

func _on_corpo_uscito(body: Node2D) -> void:
	if body == bersaglio:
		# NON smetto subito: parte il conto alla rovescia della memoria. Il
		# bersaglio si azzera in _physics_process quando scade.
		_nel_raggio = false
		_memoria_left = memoria_inseguimento


# Verità di riferimento sullo stato di rilevamento: interrogo direttamente
# l'area invece di fidarmi della cronologia dei segnali.
func _sincronizza_rilevamento() -> void:
	var dentro: Node2D = null
	for corpo in detection_area.get_overlapping_bodies():
		if corpo.is_in_group("player"):
			dentro = corpo
			break
	_nel_raggio = dentro != null
	if dentro != null:
		bersaglio = dentro
		_memoria_left = memoria_inseguimento


# ── ANIMAZIONE (FASE SPRITE) ─────────────────────────────────────────────
# Pura grafica in _process: "idle" da fermo, "corsa" mentre si muove. flip_h
# specchia la sprite senza toccare la barra della vita sopra la testa. Salta
# tutto se non hai ancora aggiunto lo "Sprite". (Melee/Ranged possono aggiungere
# un'animazione d'attacco nel loro _comportamento, se vuoi.)
func _process(_delta: float) -> void:
	if sprite == null:
		return
	# Oriento la sprite verso il player. guarda_a_destra dice come è disegnata la
	# sprite "a riposo", così il flip la punta SEMPRE verso il bersaglio.
	if facing != 0:
		var deve_destra: bool = facing > 0
		sprite.flip_h = (deve_destra != guarda_a_destra)

	# Se 'corsa' non esiste (nemici con la sola idle), ripiego su 'idle'.
	var anim := "corsa" if absf(velocity.x) > 5.0 else "idle"
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(anim):
		anim = "idle"
	# Chiamo play() anche se l'animazione è GIÀ quella ma NON sta girando: era il
	# motivo per cui l'idle restava ferma sul primo fotogramma.
	if sprite.sprite_frames != null and sprite.sprite_frames.has_animation(anim):
		if sprite.animation != anim or not sprite.is_playing():
			sprite.play(anim)
