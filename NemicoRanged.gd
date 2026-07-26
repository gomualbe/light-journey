# ============================================================================
#  NemicoRanged.gd  —  "Light Journey"
#  Scagnozzo a distanza: mira al player a 360°, controlla di avere la LINEA DI
#  TIRO libera e, se è ostruita da terreno o piattaforme, si RIPOSIZIONA finché
#  non la riapre.
# ----------------------------------------------------------------------------
#  MACCHINA A STATI implicita, due soli rami:
#    linea libera + angolo accettabile  →  COMBATTE (kiting + fuoco mirato)
#    linea ostruita                     →  RIPOSIZIONA (avanza, salta i muri,
#                                          si sblocca se resta incastrato)
#  Niente navigazione a grafo: su un platform 2D "muoviti verso il player e
#  scavalca ciò che trovi" riapre la linea di tiro nella quasi totalità dei
#  casi, e costa zero setup di NavigationRegion.
#  CONTRATTO SCENA: figlio "FirePoint" (Marker2D).
# ============================================================================
extends Nemico


@export var proiettile_nemico_scene: PackedScene   # assegna ProiettileNemico.tscn
@export var distanza_minima: float  = 160.0        # sotto questa arretra (kiting)
@export var distanza_ideale: float  = 360.0        # oltre questa si riavvicina
@export var velocita_animazione: float = 1.8       # >1 = idle più rapida → spara più spesso
@export var intervallo_fuoco: float = 0.7          # fallback SENZA sprite (a timer)
@export var cooldown_minimo: float  = 0.45         # anti-raffica: cadenza massima reale
@export var angolo_massimo: float   = 60.0         # gradi sopra/sotto l'orizzonte: oltre, si sposta
@export var altezza_mira: float     = -8.0         # punta al "petto" del player, non ai piedi
@export var forza_salto: float      = 520.0        # per scavalcare gradini e piattaforme
@export var tempo_bloccato: float   = 0.6          # secondi fermo prima di tentare lo sblocco
@export var sporgenza_sonda: float  = 20.0         # quanto avanti guarda per vedere il bordo
@export var profondita_sicura: float = 40.0        # px di pavimento accettabili sotto: oltre = vuoto
@export var velocita_rientro: float = 0.7          # frazione di 'velocita' nel ritorno a casa

# Layer 2 = "Environment" (vedi project.godot → layer_names). La maschera di un
# layer N vale 2^(N-1): Environment = 2. La linea di tiro la ostruisce SOLO il
# terreno; nemici e player non contano.
const MASCHERA_AMBIENTE: int = 2

var _fuoco_left: float  = 0.0
var _ultimo_frame: int  = 0
var _cooldown: float    = 0.0
var _mira: Vector2      = Vector2.RIGHT   # direzione di tiro calcolata ogni frame
var _linea_libera: bool = false
var _fermo_da: float    = 0.0
var _ultima_x: float    = 0.0

@onready var fire_point: Marker2D = $FirePoint


func _ready() -> void:
	super()   # esegue Nemico._ready()
	# Accelero l'animazione idle: siccome sparo sul suo frame 0, idle più veloce
	# = fuoco più frequente = sfida più dura.
	if sprite != null:
		sprite.speed_scale = velocita_animazione
	_ultima_x = global_position.x


# ═════════════════════════════════════════════════════════════════════════
#  Comportamento (chiamato dalla base solo con un bersaglio valido)
# ═════════════════════════════════════════════════════════════════════════
func _comportamento(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)

	# La bocca da fuoco segue l'orientamento (facing lo aggiorna la classe base).
	fire_point.position.x = absf(fire_point.position.x) * facing

	var origine: Vector2  = fire_point.global_position
	var bersaglio_pos: Vector2 = bersaglio.global_position + Vector2(0.0, altezza_mira)
	var verso: Vector2 = bersaglio_pos - origine
	_mira = verso.normalized() if verso.length_squared() > 0.001 else Vector2(facing, 0.0)

	_linea_libera = _tiro_pulito(origine, bersaglio_pos)

	if _linea_libera:
		_combatti(delta)
	else:
		_riposizionati()

	_aggiorna_stallo(delta)


# ── COMBATTIMENTO: tiene la distanza e spara lungo _mira ─────────────────
func _combatti(delta: float) -> void:
	var dist: float = global_position.distance_to(bersaglio.global_position)
	if dist < distanza_minima:
		_avanza(-facing)                # kiting: arretra (ma non oltre il bordo)
	elif dist > distanza_ideale:
		_avanza(facing, 0.6)            # troppo lontano: si riavvicina piano
	else:
		velocity.x = 0.0                # distanza buona: pianta i piedi e spara
	_gestisci_fuoco(delta)


# ── RIPOSIZIONAMENTO: la linea è ostruita, cerca un angolo di tiro ───────
func _riposizionati() -> void:
	_avanza(facing)   # avanza verso il player: è ciò che riapre la linea

	if vola or not is_on_floor():
		return

	# Ostacolo davanti (gradino, piattaforma, parete) o stallo prolungato:
	# salto. Con la gravità della base, salire di un piano è spesso quanto basta
	# perché il muro smetta di coprire il player.
	if _muro_davanti() or _fermo_da >= tempo_bloccato:
		velocity.y = -forza_salto
		_fermo_da = 0.0


# Rileva lo stallo confrontando la x fra un frame e l'altro: se non avanza
# (bloccato contro uno spigolo) il contatore sale e fa scattare il salto.
func _aggiorna_stallo(delta: float) -> void:
	if absf(global_position.x - _ultima_x) < 1.0:
		_fermo_da += delta
	else:
		_fermo_da = 0.0
	_ultima_x = global_position.x


# ═════════════════════════════════════════════════════════════════════════
#  LINEA DI TIRO — raycast contro il solo layer Environment.
#  intersect_ray restituisce un dizionario VUOTO se non ha colpito nulla:
#  vuoto = strada libera. In più scarto gli angoli assurdi (tiro quasi
#  verticale): meglio spostarsi che sparare in cielo.
# ═════════════════════════════════════════════════════════════════════════
func _tiro_pulito(da: Vector2, a: Vector2) -> bool:
	if absf(_mira.y) > sin(deg_to_rad(angolo_massimo)):
		return false
	var query := PhysicsRayQueryParameters2D.create(da, a, MASCHERA_AMBIENTE)
	query.collide_with_areas = false
	return get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _muro_davanti() -> bool:
	var da: Vector2 = global_position + Vector2(0.0, 6.0)
	var a: Vector2  = da + Vector2(facing * 24.0, 0.0)
	var query := PhysicsRayQueryParameters2D.create(da, a, MASCHERA_AMBIENTE)
	query.collide_with_areas = false
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


# ═════════════════════════════════════════════════════════════════════════
#  BORDO — sonda verticale un passo più avanti dei piedi. Se non trova
#  pavimento entro 'profondita_sicura', davanti c'è il vuoto (o un salto che
#  non tornerebbe più indietro): non ci si mette piede.
#  Questo è ciò che gli impedisce di suicidarsi arretrando in kiting su una
#  piattaforma corta — il caso che lo faceva cadere più spesso.
# ═════════════════════════════════════════════════════════════════════════
func _terreno_avanti(direzione: int) -> bool:
	var da: Vector2 = global_position + Vector2(direzione * sporgenza_sonda, 4.0)
	var a: Vector2  = da + Vector2(0.0, profondita_sicura)
	var query := PhysicsRayQueryParameters2D.create(da, a, MASCHERA_AMBIENTE)
	query.collide_with_areas = false
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


# Unico punto in cui il nemico si muove in orizzontale: così il controllo del
# bordo non può essere dimenticato in uno dei rami del comportamento.
func _avanza(direzione: int, fattore: float = 1.0) -> void:
	if direzione == 0:
		velocity.x = 0.0
		return
	# In aria lo lascio muovere: bloccarlo a mezz'aria sembrerebbe un bug.
	if not vola and is_on_floor() and not _terreno_avanti(direzione):
		velocity.x = 0.0
		return
	velocity.x = direzione * velocita * fattore


# ═════════════════════════════════════════════════════════════════════════
#  RIENTRO — scaduta la memoria d'inseguimento torna dove era, camminando, e
#  sempre col controllo del bordo: se per riavvicinarsi dovesse scavalcare un
#  vuoto, resta dov'è. Meglio un nemico fuori posto che uno in fondo al burrone.
# ═════════════════════════════════════════════════════════════════════════
func _riposo(_delta: float) -> void:
	var dx: float = posizione_iniziale.x - global_position.x
	if absf(dx) < 10.0:
		velocity.x = 0.0
		return
	facing = 1 if dx > 0.0 else -1
	_avanza(facing, velocita_rientro)


# ═════════════════════════════════════════════════════════════════════════
#  FUOCO — sincronizzato al frame 0 dell'idle (come prima), ma con un
#  cooldown minimo che impedisce le raffiche quando l'idle è molto veloce.
# ═════════════════════════════════════════════════════════════════════════
func _gestisci_fuoco(delta: float) -> void:
	var idle_multiframe: bool = sprite != null and sprite.sprite_frames != null \
		and sprite.sprite_frames.get_frame_count(sprite.animation) > 1
	if idle_multiframe:
		if sprite.frame == 0 and _ultimo_frame != 0 and _cooldown <= 0.0:
			_spara()
		_ultimo_frame = sprite.frame
	else:
		_fuoco_left -= delta
		if _fuoco_left <= 0.0:
			_spara()
			_fuoco_left = intervallo_fuoco


func _spara() -> void:
	if proiettile_nemico_scene == null:
		return   # nessuna scena assegnata → non spara (evita il crash)
	_cooldown = cooldown_minimo
	var dardo = proiettile_nemico_scene.instantiate()
	get_tree().current_scene.add_child(dardo)
	dardo.global_position = fire_point.global_position
	if dardo.has_method("inizializza"):
		dardo.inizializza(_mira)   # mira a 360° verso il player
