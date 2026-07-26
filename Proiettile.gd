# ============================================================================
#  Proiettile.gd  —  "Light Journey"
#  Il dardo di luce. Riutilizzato anche dai nemici Ranged (scena diversa: altri
#  layer, colore, danno). Ora con: range massimo, dimensione, orientamento alla
#  direzione, animazione di impatto e suono di colpo sui bersagli.
# ============================================================================
extends Area2D


@export var speed: float = 700.0        # velocità di volo (px/s)
@export var danno: float = 10.0         # danno inflitto
@export var portata_max: float = 400.0  # RANGE massimo in pixel: niente volo infinito
@export var dimensione: float = 1.3     # scala del dardo (leggermente più grande)
const LIFETIME: float = 3.0             # rete di sicurezza a tempo

var direction: int   = 1                # 1 = destra, -1 = sinistra (retro-compatibilità)
var life_left: float = LIFETIME
var _distanza: float = 0.0              # pixel percorsi finora (per il range)
var _impattato: bool = false            # guardia anti doppio-impatto
var _dir: Vector2 = Vector2.RIGHT       # direzione REALE di volo (normalizzata)

# La sprite del dardo è animata (volo + impatto). Guardata: null se non c'è.
@onready var sprite: AnimatedSprite2D       = get_node_or_null("Sprite")
@onready var suono_colpo: AudioStreamPlayer = get_node_or_null("SuonoColpo")


# Accetta SIA un int/float (±1 = orizzontale, come prima) SIA un Vector2 (mira
# libera a 360°). Retro-compatibile: Player.gd continua a passare 'facing'.
func inizializza(dir) -> void:
	if dir is Vector2:
		_dir = (dir as Vector2).normalized()
		if _dir == Vector2.ZERO:
			_dir = Vector2.RIGHT
	else:
		_dir = Vector2.RIGHT if float(dir) >= 0.0 else Vector2.LEFT
	direction = 1 if _dir.x >= 0.0 else -1
	_orienta()


# Ruoto la RADICE lungo la direzione di volo. Per i tiri verso sinistra la
# rotazione (> 90°) capovolgerebbe la sprite: flip_v la rimette dritta.
# La collisione è un cerchio, quindi la rotazione non la altera.
func _orienta() -> void:
	rotation = _dir.angle()
	if sprite != null:
		sprite.flip_h = false
		sprite.flip_v = _dir.x < 0.0


func _ready() -> void:
	scale = Vector2(dimensione, dimensione)   # leggermente più grande (sprite + collisione)
	body_entered.connect(_on_impatto)
	area_entered.connect(_on_impatto)


func _physics_process(delta: float) -> void:
	life_left -= delta
	if life_left <= 0.0:
		queue_free()
		return

	var passo: Vector2 = _dir * speed * delta
	position += passo
	_distanza += passo.length()
	if _distanza >= portata_max:   # raggiunto il range massimo → sparisce
		queue_free()


func _on_impatto(cosa: Node) -> void:
	if _impattato:
		return
	_impattato = true

	# Danno + suono di colpo SOLO se ho centrato un bersaglio (che ha vita):
	# il dardo del player colpisce i nemici, quello nemico colpisce il player.
	if cosa.has_method("subisci_danno"):
		cosa.subisci_danno(danno)
		if suono_colpo != null:
			suono_colpo.play()

	# Fermo il dardo e spengo la collisione, poi mostro l'impatto e sparisco.
	set_physics_process(false)
	set_deferred("monitoring", false)   # deferred: non si può cambiare durante il segnale

	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation("impatto"):
		sprite.play("impatto")
		await sprite.animation_finished       # aspetto la fine dell'animazione d'impatto
	elif suono_colpo != null and suono_colpo.playing:
		await suono_colpo.finished             # niente anim ma c'è il suono: lascialo finire

	queue_free()
