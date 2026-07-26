# ============================================================================
#  Traguardo.gd  —  "Light Journey"
#  Punto d'arrivo del livello. Quando il player lo tocca → VITTORIA.
#  Se il player non ha MAI sparato durante la run → vittoria PACIFICA (easter egg).
# ----------------------------------------------------------------------------
#  Radice Area2D. Layer/Mask (nella scena): Layer vuoto, Mask = 1 Player.
# ============================================================================
extends Area2D


func _ready() -> void:
	body_entered.connect(_on_entrato)


func _on_entrato(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return

	# body è il Player (class_name Player) → leggo se ha sparato.
	var p := body as Player
	var pacifista: bool = (p == null) or (not p.ha_sparato)

	var gm := get_node_or_null("/root/GameManager")
	if gm != null:
		gm.vittoria(pacifista)
