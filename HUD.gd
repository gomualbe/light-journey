# ============================================================================
#  HUD.gd  —  "Light Journey"  —  Interfaccia di gioco (in alto a sinistra)
#  Mostra la LUCE: barra colorata + secondi rimanenti (il "Count Down").
# ----------------------------------------------------------------------------
#  Perché CanvasLayer? Disegna in spazio SCHERMO, non nel mondo. Il Player ha
#  una Camera2D che si muove: un elemento UI messo nel mondo scivolerebbe via
#  con la camera. Sul CanvasLayer l'HUD resta inchiodato al suo posto.
#
#  L'HUD NON tocca la logica: si limita ad ASCOLTARE il segnale `luce_cambiata`
#  che il Player emette già dalla Fase 1, e a disegnare. Disaccoppiamento puro:
#  se domani cambi come si consuma la luce, l'HUD non se ne accorge nemmeno.
# ============================================================================
extends CanvasLayer


@onready var barra: ProgressBar = $MarginContainer/VBox/BarraLuce
@onready var tempo: Label       = $MarginContainer/VBox/Tempo

var _fill: StyleBoxFlat   # stile del riempimento della barra, per colorarlo a runtime


func _ready() -> void:
	_prepara_barra()

	# Trovo il Player tramite il gruppo "player" (lo stesso usato dai nemici in
	# Fase 3). get_first_node_in_group restituisce il primo nodo di quel gruppo.
	# `as Player` lo tipizza (funziona grazie al class_name Player).
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		push_warning("HUD: nessun nodo nel gruppo 'player'. La barra non si aggiornerà.")
		return

	# Mi aggancio al segnale: da ora, ogni volta che la luce cambia, Godot chiama
	# il mio _su_luce_cambiata con i valori aggiornati.
	player.luce_cambiata.connect(_su_luce_cambiata)
	# Mostro subito il valore iniziale (nel caso il primo emit sia già passato
	# prima che io mi collegassi).
	_su_luce_cambiata(player.current_light, Player.MAX_LIGHT)


func _prepara_barra() -> void:
	barra.show_percentage = false
	var sfondo := StyleBoxFlat.new()
	sfondo.bg_color = Color(0.08, 0.08, 0.10)          # parte vuota, scura
	barra.add_theme_stylebox_override("background", sfondo)
	_fill = StyleBoxFlat.new()
	barra.add_theme_stylebox_override("fill", _fill)   # ne coloro il riempimento sotto


# Chiamato a ogni variazione di luce (il Player fa `luce_cambiata.emit(...)`).
func _su_luce_cambiata(attuale: float, massimo: float) -> void:
	barra.max_value = massimo
	barra.value = attuale

	var r: float = attuale / massimo
	# Bianco caldo quando è piena → rosso quando sta per spegnersi: comunica
	# l'urgenza del countdown. lerp(rosso, bianco, r): r=1 bianco, r=0 rosso.
	_fill.bg_color = Color(0.95, 0.25, 0.20).lerp(Color(1.0, 0.97, 0.80), r)

	# La luce È il tempo: 1.0 = 1 secondo. ceili = arrotonda per eccesso all'intero.
	tempo.text = "%d s" % ceili(attuale)
