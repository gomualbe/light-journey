# ============================================================================
#  Player.gd  —  "Light Journey"  —  FASE 1
#  Essere di luce: movimento + sistema di luce (Timer / Salute / Munizioni / Visione)
# ----------------------------------------------------------------------------
#  Come si "attacca" uno script in Godot:
#  In Python erediteresti da una classe: `class Player(CharacterBody2D):`.
#  In Godot lo script E' la classe: `extends CharacterBody2D` significa che
#  QUESTO file È la definizione della classe del nodo radice della scena.
#  Le variabili che dichiari qui sono attributi dell'istanza (come `self.x`),
#  ma `self` è implicito: puoi scrivere `velocity` invece di `self.velocity`.
# ============================================================================
class_name Player
extends CharacterBody2D
#  ^ class_name Player: registra il tipo globale "Player" (come per Nemico), così
#    altri script — es. la Cutscene della Fase 5 — possono tipizzare un
#    riferimento come `Player` e chiamarne i metodi (congela/avvia).
#  ^ CharacterBody2D = corpo fisico pensato per personaggi controllati a mano.
#    Non è simulato dalla fisica (non "cade" da solo): TU imposti `velocity`
#    e chiami move_and_slide(), che sposta il corpo e gestisce le collisioni.


# ─────────────────────────────────────────────────────────────────────────
#  SEGNALI (Signals)
#  Concetto Godot puro. Un segnale è un "evento" che questo nodo può
#  EMETTERE; altri nodi possono "connettersi" per reagire, SENZA che questo
#  nodo li conosca. È il pattern Observer / le callback di Python, ma nativo.
#  Perché ci serve: l'HUD (barra della luce, Fase futura) ascolterà
#  `luce_cambiata` e si aggiornerà da solo. Così il Player non deve avere un
#  riferimento diretto alla UI → codice disaccoppiato.
# ─────────────────────────────────────────────────────────────────────────
signal luce_cambiata(valore_attuale: float, valore_massimo: float)  # per l'HUD
signal morto                                                        # per il Game Over (Fase 4)


# ─────────────────────────────────────────────────────────────────────────
#  COSTANTI DI MOVIMENTO
#  `const` = come una costante Python in MAIUSCOLO, ma qui è imposta dal
#  linguaggio (non riassegnabile). Le tengo tutte in cima: sono le "manopole"
#  che regolerai a occhio finché il feeling non è giusto (game feel).
#
#  IMPORTANTE sul sistema di coordinate 2D di Godot:
#  L'asse Y cresce verso il BASSO. Quindi "andare su" = Y NEGATIVA.
#  Per questo JUMP_VELOCITY è negativa e GRAVITY è positiva.
# ─────────────────────────────────────────────────────────────────────────
const SPEED: float            = 300.0    # velocità orizzontale (pixel/secondo)
const GRAVITY: float          = 1400.0   # accelerazione verso il basso (px/s²)
const JUMP_VELOCITY: float    = -480.0   # spinta del salto (negativa = verso l'alto)
const MAX_JUMPS: int          = 2        # 2 = salto normale + un salto in aria (doppio salto)

# Dash (scatto orizzontale rapido)
const DASH_SPEED: float       = 900.0    # velocità durante lo scatto
const DASH_DURATION: float    = 0.15     # quanti secondi dura lo scatto
const DASH_COOLDOWN: float    = 0.6      # attesa prima di poter ri-scattare

# Muro (wall slide + wall jump)
const WALL_SLIDE_SPEED: float = 70.0     # velocità MAX di scivolamento sul muro (px/s)
const WALL_JUMP_PUSH: float   = 380.0    # spinta orizzontale lontano dal muro
const WALL_JUMP_VELOCITY: float = -450.0 # spinta verticale del wall jump
const WALL_JUMP_LOCK: float   = 0.18     # secondi in cui l'input orizzontale è "bloccato"
										 # dopo un wall jump (vedi nota sotto: senza questo
										 # il wall jump sembra debole)

# Coyote time (qualità della vita — cancellabile se non lo vuoi)
const COYOTE_TIME: float      = 0.10     # finestra in cui puoi ancora saltare DOPO
										 # esser scivolato oltre il bordo di una piattaforma

const MUZZLE_OFFSET: float    = 22.0     # distanza del punto di sparo dal centro del corpo


# ─────────────────────────────────────────────────────────────────────────
#  COSTANTI DEL SISTEMA DI LUCE
#  La luce è UNA sola risorsa che fa da: Timer + Salute + Munizioni + Visione.
# ─────────────────────────────────────────────────────────────────────────
const MAX_LIGHT: float        = 120.0     # 40.0 = 40 secondi di vita (drena 1.0/sec, vedi sotto)
const SHOOT_COST: float       = 3.0      # luce consumata da ogni colpo
const SHOOT_THRESHOLD: float  = 15.0     # sotto questa soglia NON puoi più sparare
const SHOOT_COOLDOWN: float   = 0.25     # cadenza di fuoco minima (secondi tra due colpi)
const DAMAGE_ON_HIT: float    = 5.0      # (usata dai nemici in Fase 3 tramite subisci_danno)


# ─────────────────────────────────────────────────────────────────────────
#  STATO (variabili d'istanza mutabili)
#  `var` = variabile normale. L'annotazione di tipo (`: float`) è opzionale ma
#  la metto ovunque: dà errori a compile-time e velocizza il codice (come i
#  type hints Python, ma qui il motore li USA davvero).
# ─────────────────────────────────────────────────────────────────────────
var current_light: float = MAX_LIGHT     # luce residua adesso
var facing: int          = 1             # 1 = guarda a destra, -1 = a sinistra
var jumps_left: int      = MAX_JUMPS     # salti ancora disponibili prima di toccare terra

var is_dashing: bool     = false         # sto scattando in questo momento?
var dash_time_left: float = 0.0          # quanto manca alla fine dello scatto
var dash_cooldown_left: float = 0.0      # quanto manca prima di poter ri-scattare

var wall_jump_lock_left: float = 0.0     # timer del "blocco input" post wall jump
var coyote_left: float   = 0.0           # timer della finestra coyote
var shoot_cooldown_left: float = 0.0     # timer della cadenza di fuoco
var is_morto: bool       = false         # per non eseguire muori() più volte


# ─────────────────────────────────────────────────────────────────────────
#  RIFERIMENTI AI NODI FIGLI
#  `@export` espone la variabile nell'Inspector dell'editor: ci trascinerai
#  dentro qualcosa col mouse. Qui la scena del proiettile — che NON esiste
#  ancora (la creerai in FASE 2). Per ora resta `null` e spara() lo gestisce.
#
#  `@onready var x = $Nodo` = "assegna x quando il nodo è pronto".
#  `$PointLight2D` è una scorciatoia per get_node("PointLight2D"): cerca un
#  figlio con QUEL nome esatto. Se rinomini il nodo nell'editor, aggiorna qui.
#  (Il perché di @onready: alla creazione dell'oggetto i figli non esistono
#  ancora; @onready aspetta che l'albero della scena sia costruito.)
# ─────────────────────────────────────────────────────────────────────────
@export var projectile_scene: PackedScene          # assegnata in FASE 2
@onready var point_light: PointLight2D = $PointLight2D
@onready var muzzle: Marker2D          = $Muzzle
# FASE SPRITE: grafica animata opzionale. get_node_or_null → se non hai ancora
# messo l'AnimatedSprite2D chiamato "Sprite", resta null e le animazioni sono
# semplicemente saltate (il gioco funziona identico a prima).
@onready var sprite: AnimatedSprite2D = get_node_or_null("Sprite")
# Suoni del personaggio (opzionali, guardati): assegnaci i WAV del pack ansimuz.
@onready var suono_salto: AudioStreamPlayer  = get_node_or_null("SuonoSalto")
@onready var suono_sparo: AudioStreamPlayer  = get_node_or_null("SuonoSparo")
@onready var suono_ferito: AudioStreamPlayer = get_node_or_null("SuonoFerito")

# Timer che blocca le animazioni di movimento mentre gira una one-shot (sparo/ferito).
var _anim_lock: float = 0.0
# Vero mentre il player scivola su un muro (esposto qui così l'animazione lo legge).
var is_wall_sliding: bool = false
# Run pacifica (easter egg): diventa true appena spari il primo proiettile.
var ha_sparato: bool = false


# ═════════════════════════════════════════════════════════════════════════
#  _ready()  →  come __init__, ma chiamato dal motore quando il nodo entra
#  nella scena ed è pronto. Qui inizializziamo lo stato visibile.
# ═════════════════════════════════════════════════════════════════════════
func _ready() -> void:
	# Passando 0.0 non cambiamo la luce, ma forziamo un primo aggiornamento
	# della visuale e un primo `luce_cambiata.emit(...)` per l'HUD futuro.
	modifica_luce(0.0)

	# Guardia difensiva: il PointLight2D emette luce SOLO se ha una texture.
	# È l'errore #1 dei principianti ("perché la luce non si vede?").
	if point_light.texture == null:
		push_warning("PointLight2D senza texture: assegna un gradiente radiale (vedi la guida FASE_1).")


# ═════════════════════════════════════════════════════════════════════════
#  _physics_process(delta)  →  IL CUORE DEL GIOCO
#
#  Differenza chiave Godot (non esiste in Python puro):
#   • _process(delta)          gira a OGNI frame renderizzato (framerate variabile).
#   • _physics_process(delta)  gira a passo FISSO (default 60 volte/sec).
#  Tutto ciò che tocca fisica/movimento va in _physics_process: è deterministico
#  e indipendente dagli FPS. `delta` = secondi trascorsi dall'ultimo passo
#  (~0.0166 a 60 Hz). Moltiplicare per delta rende tutto "per secondo".
# ═════════════════════════════════════════════════════════════════════════
func _physics_process(delta: float) -> void:

	# ── 1) COUNTDOWN DELLA LUCE (il "Count Down" del tema) ────────────────
	# Drena `delta` a ogni passo → 60 passi/sec × 0.0166 = 1.0 al secondo.
	# Quindi MAX_LIGHT = 40.0 dà esattamente 40 secondi. Tutte le variazioni
	# di luce passano da modifica_luce(): UNICA fonte di verità (vedi sotto).
	modifica_luce(-delta)

	# ── 2) Aggiorno i timer (contano alla rovescia in secondi) ────────────
	if dash_cooldown_left > 0.0:  dash_cooldown_left  -= delta
	if wall_jump_lock_left > 0.0: wall_jump_lock_left -= delta
	if coyote_left > 0.0:         coyote_left         -= delta
	if shoot_cooldown_left > 0.0: shoot_cooldown_left -= delta

	# ── 3) DASH IN CORSO: ha la precedenza su tutto il resto ──────────────
	# Durante lo scatto ignoriamo gravità e controllo normale: velocità fissa.
	if is_dashing:
		dash_time_left -= delta
		if dash_time_left <= 0.0:
			is_dashing = false                       # scatto finito, si torna normali
		else:
			velocity = Vector2(facing * DASH_SPEED, 0.0)  # orizzontale puro, niente gravità
			move_and_slide()                         # applica e gestisci collisioni
			return                                   # esci dal frame: nient'altro da fare

	# ── 4) INPUT ORIZZONTALE ──────────────────────────────────────────────
	# Input.get_axis(neg, pos) restituisce un float in [-1, 1]:
	#  +1 se premi solo "move_right", -1 se solo "move_left", 0 se nulla/entrambi.
	# È la scorciatoia di: strength("right") - strength("left").
	var direction: float = Input.get_axis("move_left", "move_right")

	# Aggiorno la direzione in cui "guarda" il personaggio (serve a dash e sparo).
	if direction > 0.0:
		facing = 1
	elif direction < 0.0:
		facing = -1
	# Sposto il punto di sparo davanti al corpo, dal lato giusto.
	muzzle.position.x = MUZZLE_OFFSET * facing

	# ── 5) LETTURA STATO COLLISIONI ───────────────────────────────────────
	# Questi metodi leggono il risultato dell'ULTIMO move_and_slide().
	#  is_on_floor()      → true se c'è pavimento sotto.
	#  is_on_wall_only()  → true se tocca un muro laterale MA non il pavimento.
	var on_floor: bool = is_on_floor()
	var on_wall: bool  = is_on_wall_only()

	# Toccando terra: ricarico i salti e riapro la finestra coyote.
	if on_floor:
		jumps_left = MAX_JUMPS
		coyote_left = COYOTE_TIME

	# ── 6) WALL SLIDE (scivolamento sul muro) ─────────────────────────────
	# Condizioni: sono su un muro, in aria, sto scendendo, e sto SPINGENDO
	# verso il muro. get_wall_normal() è il vettore che punta LONTANO dal muro:
	# se il muro è a destra, normal.x = -1. Spingo verso il muro quando il
	# segno del mio input è opposto al segno della normale.
	var wall_normal: Vector2 = get_wall_normal()
	is_wall_sliding = false
	if on_wall and not on_floor and velocity.y > 0.0:
		if direction != 0.0 and signf(direction) == -signf(wall_normal.x):
			is_wall_sliding = true

	# ── 7) GRAVITÀ ────────────────────────────────────────────────────────
	if is_wall_sliding:
		# Scivolo lento: la gravità agisce ma la velocità di caduta è "tappata"
		# a WALL_SLIDE_SPEED. minf() = il minore fra due float.
		velocity.y = minf(velocity.y + GRAVITY * delta, WALL_SLIDE_SPEED)
	elif not on_floor:
		velocity.y += GRAVITY * delta          # caduta normale in aria

	# ── 8) SALTO / DOPPIO SALTO / WALL JUMP ───────────────────────────────
	# is_action_just_pressed = true SOLO nel frame in cui premi (fronte di
	# salita), non mentre tieni premuto → un salto per pressione.
	if Input.is_action_just_pressed("jump"):
		if on_floor or coyote_left > 0.0:
			# Salto da terra (o entro la finestra coyote).
			velocity.y = JUMP_VELOCITY
			jumps_left = MAX_JUMPS - 1              # ho usato il primo salto
			coyote_left = 0.0
			_suona(suono_salto)
		elif on_wall and not on_floor:
			# WALL JUMP: mi stacco saltando all'indietro rispetto al muro.
			velocity.x = wall_normal.x * WALL_JUMP_PUSH   # spinta LONTANO dal muro
			velocity.y = WALL_JUMP_VELOCITY               # e verso l'alto
			wall_jump_lock_left = WALL_JUMP_LOCK          # blocca l'input orizzontale un attimo
			jumps_left = MAX_JUMPS - 1                    # mi resta un salto in aria
			facing = 1 if wall_normal.x > 0.0 else -1     # giro lo sguardo via dal muro
			_suona(suono_salto)
		elif jumps_left > 0:
			# Salto in aria (doppio salto).
			velocity.y = JUMP_VELOCITY
			jumps_left -= 1
			_suona(suono_salto)

	# ── 9) APPLICO IL MOVIMENTO ORIZZONTALE ───────────────────────────────
	# Se ho appena fatto un wall jump, NON sovrascrivo velocity.x per qualche
	# istante: altrimenti, tenendo premuto verso il muro, annullerei subito la
	# spinta e il wall jump sembrerebbe "morto". Questo è il classico trucco.
	if wall_jump_lock_left <= 0.0:
		velocity.x = direction * SPEED

	# ── 10) TRIGGER DEL DASH ──────────────────────────────────────────────
	if Input.is_action_just_pressed("dash") and dash_cooldown_left <= 0.0 and not is_dashing:
		is_dashing = true
		dash_time_left = DASH_DURATION
		dash_cooldown_left = DASH_COOLDOWN
		velocity = Vector2(facing * DASH_SPEED, 0.0)   # parte subito in questo frame

	# ── 11) TRIGGER DELLO SPARO ───────────────────────────────────────────
	# is_action_pressed = true FINCHÉ tieni premuto → fuoco automatico,
	# limitato dalla cadenza (shoot_cooldown_left) gestita dentro spara().
	if Input.is_action_pressed("shoot") and shoot_cooldown_left <= 0.0:
		spara()

	# ── 12) MUOVI IL CORPO ────────────────────────────────────────────────
	# move_and_slide() legge la proprietà `velocity`, sposta il corpo e, se
	# incontra ostacoli, lo fa "scivolare" lungo di essi invece di bloccarlo.
	# (In Godot 3 si passava la velocità come argomento; in Godot 4 si imposta
	#  la proprietà e si chiama senza argomenti — è LA differenza da ricordare.)
	move_and_slide()


# ═════════════════════════════════════════════════════════════════════════
#  ANIMAZIONI (FASE SPRITE)
#  In _process (ogni frame renderizzato): sono pura grafica, quindi le tengo
#  FUORI dalla fisica. Leggo lo stato (velocity, is_dashing, ...) e scelgo cosa
#  mostrare. Se non hai ancora aggiunto lo Sprite, non fa nulla.
# ═════════════════════════════════════════════════════════════════════════
func _process(delta: float) -> void:
	# Scorre il timer dell'animazione one-shot (sparo/ferito).
	if _anim_lock > 0.0:
		_anim_lock -= delta
	_aggiorna_animazioni()

func _aggiorna_animazioni() -> void:
	if sprite == null:
		return
	# Specchio la sprite in base alla direzione. flip_h NON tocca la fisica né
	# la posizione della Muzzle (quella la gestisce già 'facing' nel codice).
	if facing != 0:
		sprite.flip_h = facing < 0

	# Se sta girando una one-shot (sparo/ferito), non la sovrascrivo con le
	# animazioni di movimento finché non scade il suo tempo.
	if _anim_lock > 0.0:
		return

	# Scelgo l'animazione dallo stato attuale (priorità dall'alto in basso).
	# 'salto' mentre sali, 'caduta' mentre scendi/atterri (velocity.y > 0).
	var anim := "idle"
	if is_dashing:
		anim = "dash"
	elif is_wall_sliding:
		anim = "muro"
	elif not is_on_floor():
		anim = "salto" if velocity.y < 0.0 else "caduta"
	elif absf(velocity.x) > 10.0:
		anim = "corsa"

	# Cambio solo se serve, e solo se quell'animazione ESISTE nel SpriteFrames:
	# così non crasha se ancora te ne manca qualcuna.
	if sprite.sprite_frames != null and sprite.sprite_frames.has_animation(anim):
		if sprite.animation != anim or not sprite.is_playing():
			sprite.play(anim)


# Riproduce un'animazione "una tantum" (sparo, ferito): ha la precedenza per
# 'durata' secondi, poi si torna alle animazioni di movimento. Guardata.
func _gioca_una_volta(nome: String, durata: float) -> void:
	if sprite == null or sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(nome):
		return
	_anim_lock = durata
	sprite.play(nome)

# Suona un AudioStreamPlayer se esiste (guardia per i nodi non ancora aggiunti).
func _suona(p: AudioStreamPlayer) -> void:
	if p != null:
		p.play()


# ═════════════════════════════════════════════════════════════════════════
#  SISTEMA DI LUCE — UNICA FONTE DI VERITÀ
#  Ogni variazione di luce (drenaggio, danno, sparo, ricarica) DEVE passare
#  di qui. Motivo architetturale: se sparpagli `current_light -= ...` nel
#  codice, prima o poi HUD e luce visiva vanno fuori sincrono e passi ore a
#  cercare il bug. Un solo punto = un solo posto dove clampare, notificare e
#  controllare la morte.
# ═════════════════════════════════════════════════════════════════════════
func modifica_luce(quantita: float) -> void:
	# clampf(v, min, max) = tiene v dentro [min, max]. Impedisce luce negativa
	# o oltre il massimo (es. una fontana che ricarica non deve sforare 40).
	current_light = clampf(current_light + quantita, 0.0, MAX_LIGHT)

	aggiorna_visuale_luce()                       # la luce visiva segue il valore
	luce_cambiata.emit(current_light, MAX_LIGHT)  # avviso l'HUD (pattern Observer)

	if current_light <= 0.0 and not is_morto:
		muori()                                   # luce esaurita → inghiottito dal buio


# Collega il VALORE della luce all'ASPETTO del PointLight2D:
# meno luce → alone più piccolo e più fioco (la "Visione" del brief).
func aggiorna_visuale_luce() -> void:
	var t: float = current_light / MAX_LIGHT      # rapporto 0.0 (spento) → 1.0 (pieno)
	# lerpf(a, b, t) = interpolazione lineare: a quando t=0, b quando t=1.
	point_light.energy        = lerpf(0.2, 1.5, t)  # luminosità (regola i due estremi a gusto)
	point_light.texture_scale = lerpf(0.3, 1.0, t)  # raggio dell'alone

	# Il personaggio stesso si affievolisce con la luce: lego la "luminosita" dello
	# shader silhouette alla vita residua (piena = bianco pieno, bassa = verso il
	# buio). Guardo che ci sia un ShaderMaterial: se non hai messo lo shader, salto.
	if sprite != null and sprite.material is ShaderMaterial:
		(sprite.material as ShaderMaterial).set_shader_parameter("luminosita", lerpf(0.25, 1.0, t))


# ═════════════════════════════════════════════════════════════════════════
#  SPARO
#  Nota sul tuo piano di fasi: lo sparo è in FASE 1 ma il proiettile in FASE 2.
#  Quindi questa funzione è COMPLETA ma resta inerte finché non assegni la
#  PackedScene nell'Inspector (guardia `null` qui sotto): non è un bug.
# ═════════════════════════════════════════════════════════════════════════
func spara() -> void:
	if projectile_scene == null:
		return                                    # FASE 1: nessun proiettile → non fa nulla
	if current_light <= SHOOT_THRESHOLD:
		return                                    # troppa poca luce per sparare

	ha_sparato = true                             # da qui la run NON è più "pacifica"
	shoot_cooldown_left = SHOOT_COOLDOWN          # riparte la cadenza di fuoco
	modifica_luce(-SHOOT_COST)                    # sparare CONSUMA luce (le "munizioni")
	_gioca_una_volta("sparo", 0.25)               # animazione di sparo (se presente)
	_suona(suono_sparo)                           # suono di sparo (se assegnato)

	# instantiate() crea un'istanza viva dalla scena-modello (PackedScene).
	# In Godot 3 il metodo si chiamava instance(); in Godot 4 è instantiate().
	# NB: lascio la variabile SENZA tipo esplicito. instantiate() ritorna un
	# `Node` generico e, se lo tipizzassi `Node`, GDScript darebbe errore su
	# `.global_position` (che vive su Node2D). Senza tipo la risolve a runtime.
	var proiettile = projectile_scene.instantiate()

	# Lo aggiungo alla scena del MONDO, non come figlio del Player: così resta
	# fermo nel livello mentre io mi muovo (se fosse figlio, mi seguirebbe).
	get_tree().current_scene.add_child(proiettile)

	# global_position = posizione in coordinate del mondo (assolute), a
	# differenza di position che è relativa al genitore. Lo faccio nascere
	# esattamente sulla bocca da fuoco (Marker2D).
	proiettile.global_position = muzzle.global_position

	# Passo la direzione al proiettile, SE espone quel metodo (lo scriverai in
	# FASE 2). has_method() evita un crash finché il metodo non esiste.
	if proiettile.has_method("inizializza"):
		proiettile.inizializza(facing)


# ═════════════════════════════════════════════════════════════════════════
#  API PUBBLICA per gli altri sistemi (Fasi successive)
# ═════════════════════════════════════════════════════════════════════════

# Chiamato dai NEMICI in FASE 3 quando ti colpiscono (il danno è luce persa).
func subisci_danno(danno: float) -> void:
	modifica_luce(-danno)
	_gioca_una_volta("ferito", 0.3)   # animazione di "ferito" (se presente)
	_suona(suono_ferito)              # suono di dolore (se assegnato)

# Chiamato dalle FONTANE DI LUCE in FASE 4 per ricaricarti.
func ricarica_luce(quantita: float) -> void:
	modifica_luce(quantita)


# Morte: in FASE 4 il Player NON gestisce più il Game Over. Non deve sapere dove
# sono i checkpoint né com'è fatta la schermata di fine: delega tutto al
# GameManager (autoload). Così resta disaccoppiato dal resto del gioco.
func muori() -> void:
	is_morto = true
	morto.emit()
	set_physics_process(false)     # spengo il loop fisico: il corpo si ferma
	visible = false                # sparisce nel buio

	# Un autoload vive in /root/<Nome>. Uso get_node_or_null così, se non hai
	# ancora registrato l'autoload, il gioco non crasha (fa un fallback).
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		gm.player_morto(self)              # sarà lui a decidere: rinascita o Game Over
	else:
		get_tree().reload_current_scene()  # fallback minimo senza GameManager

# Rinascita: la chiama il GameManager quando esiste un checkpoint attivo.
func rinasci(posizione: Vector2) -> void:
	global_position = posizione    # teletrasporto al raggio di luce
	velocity = Vector2.ZERO        # azzero l'inerzia
	is_morto = false
	visible = true
	set_physics_process(true)      # riaccendo il loop fisico (riprende il countdown)
	current_light = MAX_LIGHT      # luce piena
	modifica_luce(0.0)             # aggiorna barra/alone senza cambiare il valore


# ═════════════════════════════════════════════════════════════════════════
#  CONTROLLO CUTSCENE (FASE 5)
#  La cutscene iniziale usa questi due metodi per "spegnere" e "riaccendere" il
#  Player. Spegnere _physics_process ferma TUTTO in un colpo: movimento, input
#  e — soprattutto — il countdown della luce (che vive lì dentro). Così il timer
#  non parte finché non sei precipitato nell'oscurità.
# ═════════════════════════════════════════════════════════════════════════
func congela() -> void:
	set_physics_process(false)   # niente controllo né countdown durante l'intro

func avvia() -> void:
	set_physics_process(true)    # inizia il gameplay: il countdown della luce parte ORA
