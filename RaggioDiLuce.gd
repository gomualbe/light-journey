# ============================================================================
#  RaggioDiLuce.gd  —  "Light Journey"  —  FASE 4
#  Il checkpoint: un raggio di luce che scende dal soffitto. Mentre il player è
#  dentro il raggio, la sua luce si ricarica gradualmente fino al massimo, e il
#  raggio diventa il nuovo punto di rinascita.
# ----------------------------------------------------------------------------
#  Radice Area2D (rileva il player). Layer/Mask (nella scena): Layer vuoto,
#  Mask = 1 Player. Nodi figli attesi: "SpawnPoint" (Marker2D, dove rinasci) e,
#  facoltativo, "PointLight2D" (per accendersi quando è attivo).
# ============================================================================
extends Area2D


@export var velocita_ricarica: float = 20.0   # luce al secondo mentre sei nel raggio

var _player: Node2D = null   # il player, se attualmente dentro il raggio

# get_node_or_null: se il nodo manca, torna null invece di dare errore → robusto.
@onready var spawn_point: Node2D    = get_node_or_null("SpawnPoint")
@onready var luce: PointLight2D     = get_node_or_null("PointLight2D")


func _ready() -> void:
	body_entered.connect(_on_entrato)
	body_exited.connect(_on_uscito)


func _physics_process(delta: float) -> void:
	# Ricarica graduale finché il player è nel raggio. ricarica_luce → modifica_luce,
	# che clampa a 40: non serve controllare il massimo qui.
	if _player != null and is_instance_valid(_player):
		_player.ricarica_luce(velocita_ricarica * delta)


func _on_entrato(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	_player = body

	# Registro questo raggio come punto di rinascita nel GameManager (autoload).
	# Uso lo SpawnPoint se c'è (posizione precisa a terra), altrimenti la mia.
	var pos: Vector2 = spawn_point.global_position if spawn_point != null else global_position
	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		gm.imposta_respawn(pos)

	_attiva_visuale()


func _on_uscito(body: Node2D) -> void:
	if body == _player:
		_player = null   # uscito dal raggio → smette di ricaricare


# Feedback visivo: quando diventa il checkpoint attivo, il raggio si accende di più.
func _attiva_visuale() -> void:
	if luce != null:
		luce.energy = 2.0
