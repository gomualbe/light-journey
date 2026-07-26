# ============================================================================
#  Scintilla.gd  —  "Light Journey"  —  FASE 4
#  Frammento di luce lasciato cadere da un nemico morto. Ora CADE: schizza via
#  dal punto di morte, subisce la gravità, rimbalza una volta sul terreno e si
#  posa. Solo da posata riprende il galleggiamento. Il player la raccoglie
#  camminandoci sopra e recupera un po' di luce.
# ----------------------------------------------------------------------------
#  Resta un'Area2D (Layer vuoto, Mask = 1 Player): non serve un corpo fisico per
#  quattro pixel di caduta. La collisione col terreno la risolvo a mano con due
#  raycast (verticale + orizzontale) contro il solo layer Environment. Costo:
#  2 query per frame per scintilla, contro l'overhead di un RigidBody2D.
# ============================================================================
extends Area2D


@export var luce_valore: float = 8.0     # quanta luce restituisce al player
@export var durata: float      = 8.0     # dopo quanti secondi svanisce, se non raccolta
@export var gravita: float     = 900.0   # px/s² (più bassa del player: sembra "leggera")
@export var spinta_x: float    = 90.0    # schizzo orizzontale casuale ±
@export var spinta_y: float    = 220.0   # schizzo verso l'alto
@export var rimbalzo: float    = 0.35    # 0 = si posa secca, 1 = rimbalza all'infinito
@export var raggio: float      = 5.0     # semi-altezza usata per appoggiarsi al suolo

# Layer 2 = "Environment": è l'unica cosa che la ferma.
const MASCHERA_AMBIENTE: int = 2
const SOGLIA_RIMBALZO: float = 140.0     # sotto questa velocità d'impatto si posa

var _tempo: float   = 0.0                # accumulatore: serve a durata e oscillazione
var _base_y: float  = 0.0                # quota di riposo, per l'oscillazione
var _vel: Vector2   = Vector2.ZERO
var _a_terra: bool  = false


func _ready() -> void:
	_base_y = global_position.y
	body_entered.connect(_on_body_entered)
	# Schizzo iniziale: direzione orizzontale casuale, spinta verso l'alto
	# variabile. Due scintille dallo stesso nemico non finiscono sovrapposte.
	_vel = Vector2(
		randf_range(-spinta_x, spinta_x),
		-randf_range(spinta_y * 0.5, spinta_y)
	)


func _physics_process(delta: float) -> void:
	_tempo += delta

	# Svanisce dopo 'durata' secondi, così il livello non si riempie di scintille.
	if _tempo >= durata:
		queue_free()
		return

	# Ultimo secondo: dissolvenza, così non sparisce di colpo.
	var restante: float = durata - _tempo
	modulate.a = clampf(restante, 0.0, 1.0)

	if _a_terra:
		# Posata: galleggiamento di ±3 px attorno alla quota d'appoggio.
		global_position.y = _base_y + sin(_tempo * 4.0) * 3.0
		return

	_vel.y += gravita * delta
	_vel.x = move_toward(_vel.x, 0.0, 60.0 * delta)   # attrito dell'aria
	_muovi(delta)


# ═════════════════════════════════════════════════════════════════════════
#  Movimento con collisione manuale, asse per asse (come fa move_and_slide,
#  ma su un'Area2D). Il raggio si somma al passo così il raycast "sente" il
#  terreno un attimo prima di infilarcisi dentro.
# ═════════════════════════════════════════════════════════════════════════
func _muovi(delta: float) -> void:
	var spazio := get_world_2d().direct_space_state
	var passo: Vector2 = _vel * delta

	# ── verticale ─────────────────────────────────────────────────────────
	if not is_zero_approx(passo.y):
		var verso: float = signf(passo.y)
		var meta := global_position + Vector2(0.0, passo.y + verso * raggio)
		var q := PhysicsRayQueryParameters2D.create(global_position, meta, MASCHERA_AMBIENTE)
		q.collide_with_areas = false
		var colpo := spazio.intersect_ray(q)
		if colpo.is_empty():
			global_position.y += passo.y
		else:
			global_position.y = colpo.position.y - verso * raggio
			if verso > 0.0 and absf(_vel.y) > SOGLIA_RIMBALZO:
				_vel.y = -_vel.y * rimbalzo   # primo impatto: rimbalzino
				_vel.x *= 0.6
			else:
				_posati()                     # troppo lenta (o soffitto): si ferma
				return

	# ── orizzontale ───────────────────────────────────────────────────────
	if not is_zero_approx(passo.x):
		var verso_x: float = signf(passo.x)
		var meta_x := global_position + Vector2(passo.x + verso_x * raggio, 0.0)
		var qx := PhysicsRayQueryParameters2D.create(global_position, meta_x, MASCHERA_AMBIENTE)
		qx.collide_with_areas = false
		var colpo_x := spazio.intersect_ray(qx)
		if colpo_x.is_empty():
			global_position.x += passo.x
		else:
			global_position.x = colpo_x.position.x - verso_x * raggio
			_vel.x = -_vel.x * 0.4   # rimbalza contro il muro, smorzata


func _posati() -> void:
	_vel = Vector2.ZERO
	_a_terra = true
	_base_y = global_position.y


func _on_body_entered(body: Node2D) -> void:
	# Solo il player, e solo se sa ricaricarsi (metodo esposto in Player.gd).
	if body.is_in_group("player") and body.has_method("ricarica_luce"):
		body.ricarica_luce(luce_valore)   # modifica_luce clampa comunque a 40
		queue_free()                       # raccolta → sparisce
