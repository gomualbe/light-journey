# ============================================================================
#  Baratro.gd  —  "Light Journey"
#  Zona di morte sotto il livello. Senza di lei, cadere in un buco significa
#  precipitare nel vuoto per ~2 minuti finché la luce non si esaurisce: una
#  punizione lunghissima per un errore istantaneo.
#  Con lei, la caduta è morte immediata → schermata → ripartenza dal checkpoint.
# ----------------------------------------------------------------------------
#  Radice Area2D larga quanto la mappa, posta sotto il pavimento più basso.
#  Layer vuoto, Mask = 1 (Player).
# ============================================================================
extends Area2D


func _ready() -> void:
	body_entered.connect(_on_entrato)


func _on_entrato(body: Node2D) -> void:
	if body.is_in_group("player") and body.has_method("muori"):
		body.muori()
