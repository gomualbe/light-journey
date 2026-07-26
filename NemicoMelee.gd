# ============================================================================
#  NemicoMelee.gd  —  "Light Journey"
#  Il FANTASMA: fluttua e insegue il player in 2D, attraversando il terreno.
# ----------------------------------------------------------------------------
#  Eredita da Nemico. Da segnaposto a fantasma vero: non cammina più (vola,
#  niente gravità), non si ferma addosso al player ma lo ATTRAVERSA e riemerge
#  dall'altra parte (passate continue), e lo prosciuga a contatto. Se resti
#  fermo ti raggiunge → devi continuare a muoverti.
# ============================================================================
extends Nemico


@export var danno_contatto: float   = 8.0    # luce tolta al player a ogni contatto
@export var raggio_attacco: float   = 46.0   # distanza entro cui infligge danno
@export var attacco_cooldown: float = 0.8    # secondi fra un colpo e il successivo
@export var velocita_ritorno: float = 0.45   # frazione di 'velocita' nel rientro (più lento = più spettrale)
@export var tolleranza_rientro: float = 6.0  # px entro cui considera di essere a casa

var _cooldown_left: float = 0.0
var _dir: Vector2 = Vector2.ZERO   # direzione di volo "impegnata" (per attraversare)


func _ready() -> void:
	super()             # esegue Nemico._ready() (vita, barra, rilevamento)
	vola = true         # il fantasma fluttua: niente gravità
	collision_mask = 0  # attraversa muri e terreno come un vero fantasma


# Sovrascrive il metodo virtuale della base (chiamato solo con bersaglio valido).
func _comportamento(_delta: float) -> void:
	var verso: Vector2 = bersaglio.global_position - global_position

	# Finché non sono a contatto punto verso il player. QUANDO sono a contatto
	# MANTENGO la rotta: così lo attraverso e riemergo oltre, invece di
	# incastrarmi addosso. Poi, uscito dal raggio, ricalcolo e torno indietro.
	if verso.length() > raggio_attacco or _dir == Vector2.ZERO:
		_dir = verso.normalized()
	velocity = _dir * velocita

	if _cooldown_left > 0.0:
		_cooldown_left -= _delta
	if verso.length() <= raggio_attacco and _cooldown_left <= 0.0:
		bersaglio.subisci_danno(danno_contatto)
		_cooldown_left = attacco_cooldown


# ═════════════════════════════════════════════════════════════════════════
#  RIENTRO — scaduta la memoria d'inseguimento, il fantasma torna a fluttuare
#  dove è nato. Più lento della caccia: la ritirata deve leggersi a colpo
#  d'occhio, così capisci di esserti messo in salvo. Volando e ignorando i
#  muri (collision_mask = 0) la rotta diretta è sempre percorribile.
# ═════════════════════════════════════════════════════════════════════════
func _riposo(_delta: float) -> void:
	_dir = Vector2.ZERO          # dimentico la rotta d'attacco: la ricalcolerò
	var verso: Vector2 = posizione_iniziale - global_position
	if verso.length() <= tolleranza_rientro:
		global_position = posizione_iniziale   # arrivato: si rimette in posa
		velocity = Vector2.ZERO
		return
	velocity = verso.normalized() * velocita * velocita_ritorno
	facing = 1 if verso.x > 0.0 else -1
