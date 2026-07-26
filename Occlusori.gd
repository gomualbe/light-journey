# ============================================================================
#  Occlusori.gd  —  "Light Journey"  —  OPZIONALE
#  Genera gli OCCLUSORI di luce del TileMapLayer copiando le poligonali di
#  COLLISIONE già presenti nel TileSet. Risultato: i blocchi solidi proiettano
#  ombra, quindi tutto ciò che sta oltre un muro (le "zone basse") resta nero
#  davvero, invece di essere illuminato attraverso il terreno.
# ----------------------------------------------------------------------------
#  USO: attacca questo script al nodo TileMapLayer "World" di livello1.tscn.
#  Il TileSet è una sub-risorsa della scena e viene modificato SOLO in memoria:
#  non tocca nulla su disco, e disattivando il flag torni allo stato di prima.
#
#  ATTENZIONE (jam): è la modifica a più alto rischio del lotto. Provala per
#  ultima. Se i frame calano nell'export web, metti genera_occlusori = false
#  nell'Inspector e hai finito: il resto del gioco non ne dipende.
# ============================================================================
extends TileMapLayer


@export var genera_occlusori: bool = true    # copia collisioni → occlusori
@export var attiva_ombre: bool     = true    # accende shadow_enabled su tutte le PointLight2D
@export var ammorbidisci: float    = 0.0     # shadow_filter_smooth delle luci (0 = ombre nette)

const LAYER_OCCLUSIONE: int = 0
const LAYER_FISICA: int     = 0


func _ready() -> void:
	if genera_occlusori:
		_costruisci_occlusori()
	if attiva_ombre:
		_accendi_ombre(get_tree().current_scene)


# ═════════════════════════════════════════════════════════════════════════
#  Ogni tile con una poligonale di collisione ne riceve una identica come
#  occlusore. Zero lavoro manuale nell'editor: la forma dell'ombra coincide
#  per costruzione con la forma solida, quindi luce e fisica non divergono mai.
# ═════════════════════════════════════════════════════════════════════════
func _costruisci_occlusori() -> void:
	if tile_set == null:
		return

	if tile_set.get_occlusion_layers_count() == 0:
		tile_set.add_occlusion_layer()
		tile_set.set_occlusion_layer_light_mask(LAYER_OCCLUSIONE, 1)

	var creati: int = 0
	for i in tile_set.get_source_count():
		var sorgente := tile_set.get_source(tile_set.get_source_id(i)) as TileSetAtlasSource
		if sorgente == null:
			continue
		for t in sorgente.get_tiles_count():
			var coord: Vector2i = sorgente.get_tile_id(t)
			for a in sorgente.get_alternative_tiles_count(coord):
				var alt: int = sorgente.get_alternative_tile_id(coord, a)
				var dati := sorgente.get_tile_data(coord, alt)
				if dati == null:
					continue
				if dati.get_collision_polygons_count(LAYER_FISICA) == 0:
					continue   # tile decorativo/sfondo: NON deve fare ombra
				var punti: PackedVector2Array = dati.get_collision_polygon_points(LAYER_FISICA, 0)
				if punti.size() < 3:
					continue
				var occ := OccluderPolygon2D.new()
				occ.polygon = punti
				occ.closed = true
				_applica_occlusore(dati, occ)
				creati += 1

	# Forzo la ricostruzione interna del layer: il TileSet è cambiato DOPO
	# che TileMapLayer lo aveva già digerito.
	var ts := tile_set
	tile_set = null
	tile_set = ts
	print("[Occlusori] generati: ", creati)


# L'API di TileData per gli occlusori è cambiata fra le minor di Godot 4
# (singolo occlusore → lista di occlusori). Provo la via nuova, poi la vecchia.
func _applica_occlusore(dati: TileData, occ: OccluderPolygon2D) -> void:
	if dati.has_method("set_occluder_polygons_count") and dati.has_method("set_occluder_polygon"):
		dati.call("set_occluder_polygons_count", LAYER_OCCLUSIONE, 1)
		dati.call("set_occluder_polygon", LAYER_OCCLUSIONE, 0, occ)
	elif dati.has_method("set_occluder"):
		dati.call("set_occluder", LAYER_OCCLUSIONE, occ)


# ═════════════════════════════════════════════════════════════════════════
#  Le ombre 2D si vedono solo se la LUCE le proietta: shadow_enabled è per
#  singola PointLight2D e di default è spento. Le accendo tutte in un colpo.
# ═════════════════════════════════════════════════════════════════════════
func _accendi_ombre(nodo: Node) -> void:
	if nodo == null:
		return
	if nodo is PointLight2D:
		var l := nodo as PointLight2D
		l.shadow_enabled = true
		l.shadow_filter = Light2D.SHADOW_FILTER_PCF5 if ammorbidisci > 0.0 else Light2D.SHADOW_FILTER_NONE
		l.shadow_filter_smooth = ammorbidisci
	for figlio in nodo.get_children():
		_accendi_ombre(figlio)
