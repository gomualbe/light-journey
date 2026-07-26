#!/usr/bin/env python3
# ============================================================================
#  genera_mappa.py  —  "Light Journey"
#  Costruisce il livello dentro livello1_nomap.tscn: tilemap, nemici,
#  checkpoint, lampade e zona di caduta.
# ----------------------------------------------------------------------------
#  Perché uno script e non l'editor: il percorso viene VERIFICATO. Ogni salto
#  del tracciato è confrontato con la balistica reale del player (le costanti
#  di Player.gd), quindi non esiste un salto impossibile per costruzione.
#  Rilanciarlo con un SEED diverso rigenera un livello diverso ma sempre valido.
#
#  USO:  python3 tools/genera_mappa.py [seed]
# ============================================================================
import base64
import math
import random
import re
import struct
import sys

# ── Costanti copiate da Player.gd: la verifica vale solo se combaciano ──────
SPEED, GRAVITY, JUMP_V = 300.0, 1400.0, 480.0
CELLA = 16          # px per tile nell'atlas
SCALA = 2           # scale del TileMapLayer -> 32 px di mondo per cella
PASSO = CELLA * SCALA

# ── Tile (source, atlas_x, atlas_y) ────────────────────────────────────────
T_SUP   = (2, 11, 5)   # superficie calpestabile (striscia ciano)
T_FILL  = (2, 6, 9)    # riempimento scuro
T_LAMPA = (2, 5, 2)    # lampada 2x2, decorativa (niente collisione)

MARGINE = 16.0         # px di sicurezza richiesti su ogni salto
SPESSORE_TERRENO = 15  # il terreno e' un MASSICCIO, non una lastra sospesa
SPESSORE_SOSPESA = 2

FILE = "livello1_nomap.tscn"
PORTA_X, PORTA_Y = 19331.0, 1180.0     # Traguardo già presente: non si tocca


# ═══════════════════════════════════════════════════════════════════════════
#  BALISTICA — quanto lontano arriva un salto che deve anche SALIRE di dy px.
#  Moto: x = v*t ;  y = -JUMP_V*t + g*t²/2. Risolvo per il tempo in cui la
#  quota torna a -dy e moltiplico per la velocità orizzontale.
# ═══════════════════════════════════════════════════════════════════════════
def _tempo_volo(dy: float, v0: float, y0: float = 0.0) -> float | None:
    # (g/2)t² - v0 t + (dy - y0) = 0
    a, b, c = GRAVITY / 2.0, -v0, dy - y0
    disc = b * b - 4 * a * c
    if disc < 0:
        return None
    return (-b + math.sqrt(disc)) / (2 * a)


def portata(dy: float, doppio: bool) -> float:
    """Distanza orizzontale massima per atterrare dy px PIU' IN ALTO."""
    if not doppio:
        t = _tempo_volo(dy, JUMP_V)
        return 0.0 if t is None else SPEED * t
    # secondo salto sparato all'apice del primo
    t1 = JUMP_V / GRAVITY
    apice = JUMP_V * JUMP_V / (2 * GRAVITY)      # quota guadagnata col primo
    t2 = _tempo_volo(dy, JUMP_V, apice)
    return 0.0 if t2 is None else SPEED * (t1 + t2)


def salto_valido(celle_vuote: int, salita_righe: int) -> bool:
    if salita_righe > 4:
        return False
    richiesta = PASSO * (celle_vuote + 1) + MARGINE
    return portata(salita_righe * PASSO, doppio=True) >= richiesta


# ═══════════════════════════════════════════════════════════════════════════
#  TRACCIATO — sequenza ordinata di appoggi (x0, x1, riga, sospesa)
#  Il livello scende a denti di sega: ogni fase punta a una quota bersaglio,
#  alternando discese e risalite, per il "salire e scendere" richiesto.
# ═══════════════════════════════════════════════════════════════════════════
FASI = [
    # (col_fine, riga_bersaglio, stile,       largh_min, largh_max, gap_max)
    (  32,  1, "piano",       12, 18, 0),   # tutorial: nessun vuoto
    (  95, 10, "gradoni",      7, 12, 3),
    ( 165,  0, "salita",       5,  9, 4),
    ( 225, 15, "pozzo",        6, 11, 4),
    ( 285,  4, "salita",       4,  8, 5),
    ( 345, 20, "pozzo",        5, 10, 5),
    ( 405,  8, "salita",       4,  7, 5),
    ( 465, 26, "pozzo",        4,  9, 6),
    ( 520, 14, "salita",       4,  7, 6),
    ( 575, 32, "pozzo",        4,  9, 6),
    ( 592, 37, "gradoni",      5,  9, 3),
    ( 614, 37, "piano",       22, 22, 0),   # sala della porta
]

COL_INIZIO, RIGA_INIZIO = -18, 1


def costruisci_tracciato(rng: random.Random) -> list[tuple[int, int, int, bool]]:
    percorso: list[tuple[int, int, int, bool]] = []
    x, riga = COL_INIZIO, RIGA_INIZIO
    for col_fine, riga_bers, stile, wmin, wmax, gmax in FASI:
        while x < col_fine:
            largh = rng.randint(wmin, wmax)
            largh = min(largh, col_fine - x)
            if largh < 1:
                break
            sospesa = stile in ("salita", "pozzo") and rng.random() < 0.34 and percorso
            percorso.append((x, x + largh - 1, riga, bool(sospesa)))
            x += largh

            if x >= col_fine:
                break

            # quanto manca alla quota bersaglio: mi ci avvicino a piccoli passi
            resta = riga_bers - riga
            passi = max(1, (col_fine - x) // ((wmin + wmax) // 2 + 2))
            ideale = resta / passi
            delta = int(round(ideale + rng.uniform(-1.4, 1.4)))
            if stile in ("salita", "gradoni") and rng.random() < 0.28:
                delta = -rng.randint(3, 4)     # picco: obbliga al doppio salto
            delta = max(-4, min(6, delta))     # -4 = sale di 4 righe, +6 = scende

            salita = -delta if delta < 0 else 0
            gap = rng.randint(1 if salita > 2 else 0, max(1, gmax))
            # riduco il vuoto finché il salto non è certificato fattibile
            while gap > 1 and not salto_valido(gap, salita):
                gap -= 1
            if not salto_valido(gap, salita):  # nemmeno con 1 cella: abbasso il gradino
                delta, salita = -2, 2
            riga += delta
            riga = max(-6, min(44, riga))
            x += gap
    return percorso


# ═══════════════════════════════════════════════════════════════════════════
#  TILE
# ═══════════════════════════════════════════════════════════════════════════
def disegna(percorso) -> dict[tuple[int, int], tuple[int, int, int]]:
    celle: dict[tuple[int, int], tuple[int, int, int]] = {}
    for x0, x1, riga, sospesa in percorso:
        spess = SPESSORE_SOSPESA if sospesa else SPESSORE_TERRENO
        for cx in range(x0, x1 + 1):
            celle[(cx, riga)] = T_SUP
            for k in range(1, spess + 1):
                celle[(cx, riga + k)] = T_FILL
    return celle


def soffitti(celle, percorso, rng) -> None:
    """Volte di roccia. A 9+ righe di altezza non possono ostruire nessun salto
    (il doppio salto arriva a 5,1 righe), quindi chiudono la caverna a costo zero
    di giocabilità. Il corridoio BASSO (4 righe) è raro e solo su terreno lungo:
    lì devi passare rasoterra, sotto il tiro."""
    for x0, x1, riga, sospesa in percorso:
        if sospesa or (x1 - x0) < 6:
            continue
        stretto = (x1 - x0) >= 9 and rng.random() < 0.2
        if stretto:                       # corridoio basso: si passa rasoterra
            for cx in range(x0 + 3, x1 - 2):
                for k in range(2):
                    celle[(cx, riga - 4 - k)] = T_FILL
            continue
        alt = rng.randint(9, 11)          # 9 righe = 288 px: il doppio salto ne fa 165
        for cx in range(x0, x1 + 1):
            for k in range(5):
                celle[(cx, riga - alt - k)] = T_FILL


def codifica(celle) -> str:
    dati = bytearray(struct.pack("<H", 0))
    for (cx, cy), (src, ax, ay) in sorted(celle.items()):
        dati += struct.pack("<hhHhhH", cx, cy, src, ax, ay, 0)
    return base64.b64encode(bytes(dati)).decode()


# ═══════════════════════════════════════════════════════════════════════════
#  POPOLAMENTO
# ═══════════════════════════════════════════════════════════════════════════
def cima(riga: int) -> float:
    return riga * PASSO


def centro_x(cx: int) -> float:
    return cx * PASSO + PASSO / 2.0


def popola(percorso, rng):
    """Densità crescente. I fantasmi sono l'elemento pericoloso (volano e
    attraversano i muri): pochi e distanziati, o il livello diventa ingiocabile."""
    checkpoint, nemici, lampade = [], [], []
    ultimo_cp, ultimo_fantasma = -10**9, -10**9
    for i, (x0, x1, riga, sospesa) in enumerate(percorso):
        largh = x1 - x0 + 1
        avanz = i / len(percorso)

        # ── checkpoint: ogni ~45 colonne, su un appoggio decente ─────────
        if largh >= 5 and x0 - ultimo_cp >= 45:
            checkpoint.append((centro_x(x0 + largh // 2), cima(riga)))
            ultimo_cp = x0

        # ── nemici ───────────────────────────────────────────────────────
        if i > 1 and rng.random() < 0.20 + 0.34 * avanz:
            appoggio_ok = largh >= 5
            if appoggio_ok and rng.random() < 0.68:
                nemici.append(("ranged", centro_x(rng.randint(x0 + 2, x1 - 2)),
                               cima(riga) - 22.0))
            elif x0 - ultimo_fantasma >= 26:
                nemici.append(("melee", centro_x(rng.randint(x0, x1)),
                               cima(riga) - rng.uniform(70.0, 150.0)))
                ultimo_fantasma = x0

        # ── lampade: servono a VEDERE, non solo a decorare ────────────────
        if largh >= 4 and rng.random() < 0.5:
            lampade.append((centro_x(rng.randint(x0 + 1, x1 - 1)),
                            cima(riga) - rng.uniform(55.0, 105.0)))
    return checkpoint, nemici, lampade


def baratri(percorso):
    """Fasce di morte 10 righe sotto il punto più basso di ogni tratto."""
    zone, blocco = [], []
    for seg in percorso:
        blocco.append(seg)
        if len(blocco) >= 8:
            zone.append(blocco); blocco = []
    if blocco:
        zone.append(blocco)
    out = []
    for blocco in zone:
        x_min = min(s[0] for s in blocco); x_max = max(s[1] for s in blocco)
        giu = max(s[2] for s in blocco) + 11
        larg = (x_max - x_min + 3) * PASSO
        out.append((centro_x(x_min) + larg / 2 - PASSO, cima(giu) + 200.0, larg, 400.0))
    return out


# ═══════════════════════════════════════════════════════════════════════════
#  SCENA
# ═══════════════════════════════════════════════════════════════════════════
def scrivi(sorgente: str, dati_b64: str, player, checkpoint, nemici, lampade, zone) -> str:
    # unique_id: le scene format=4 li portano su ogni nodo. Ne assegno di nuovi
    # e deterministici ai nodi che creo, per non lasciarne nessuno senza.
    contatore = iter(range(2000001, 2999999))
    uid = lambda: f" unique_id={next(contatore)}"
    testa = sorgente.split('[node name="Node2D"')[0].rstrip()

    testa = testa.replace(
        '[ext_resource type="AudioStream"',
        '[ext_resource type="Script" path="res://Baratro.gd" id="9_barat"]\n'
        '[ext_resource type="AudioStream"', 1)

    testa += """

[sub_resource type="Gradient" id="Gradient_lampada"]
colors = PackedColorArray(1, 1, 1, 1, 1, 1, 1, 0)

[sub_resource type="GradientTexture2D" id="GradientTexture2D_lampada"]
gradient = SubResource("Gradient_lampada")
width = 256
height = 256
fill = 1
fill_from = Vector2(0.5, 0.5)
fill_to = Vector2(0.5, 0)
"""
    for i, (_, _, w, h) in enumerate(zone):
        testa += f'\n[sub_resource type="RectangleShape2D" id="Rect_baratro{i}"]\nsize = Vector2({w}, {h})\n'

    r = [testa, '\n[node name="Node2D" type="Node2D" unique_id=1199030584]\n']
    r.append('\n[node name="CanvasModulate" type="CanvasModulate" parent="." unique_id=1024191664]\n'
             'color = Color(0.101960786, 0.101960786, 0.15686275, 1)\n')
    r.append('\n[node name="World" type="TileMapLayer" parent="." unique_id=1640336927]\n'
             f'texture_filter = 1\nscale = Vector2({SCALA}, {SCALA})\n'
             f'tile_map_data = PackedByteArray("{dati_b64}")\n'
             'tile_set = SubResource("TileSet_yljsd")\n')
    r.append('\n[node name="Player" parent="." unique_id=1383715177 groups=["player"] '
             'instance=ExtResource("1_n5ajh")]\n'
             f'position = Vector2({player[0]}, {player[1]})\ncollision_mask = 2\n')

    for i, (x, y) in enumerate(checkpoint):
        r.append(f'\n[node name="Luce{i}" parent="."{uid()} instance=ExtResource("5_ctnai")]\n'
                 f'position = Vector2({x}, {y})\n')
    for i, (tipo, x, y) in enumerate(nemici):
        res = "4_ctnai" if tipo == "ranged" else "3_gkg3d"
        r.append(f'\n[node name="Nemico{i}_{tipo}" parent="."{uid()} instance=ExtResource("{res}")]\n'
                 f'position = Vector2({x}, {y})\n')
    for i, (x, y) in enumerate(lampade):
        r.append(f'\n[node name="Lampada{i}" type="PointLight2D" parent="."{uid()}]\n'
                 f'position = Vector2({x}, {y})\n'
                 'color = Color(0.8629238, 0.9649169, 0.9696608, 1)\n'
                 'energy = 0.55\ntexture_scale = 1.7\n'
                 'texture = SubResource("GradientTexture2D_lampada")\n')

    r.append(f'\n[node name="Baratro" type="Area2D" parent="."{uid()}]\n'
             'collision_layer = 0\nscript = ExtResource("9_barat")\n')
    for i, (x, y, _, _) in enumerate(zone):
        r.append(f'\n[node name="Zona{i}" type="CollisionShape2D" parent="Baratro"{uid()}]\n'
                 f'position = Vector2({x}, {y})\n'
                 f'shape = SubResource("Rect_baratro{i}")\n')

    r.append('\n[node name="HUD" parent="." unique_id=1626747958 instance=ExtResource("6_lkhak")]\n')
    r.append('\n[node name="Traguardo" parent="." unique_id=569543276 instance=ExtResource("7_3refv")]\n'
             f'position = Vector2({PORTA_X}, {PORTA_Y})\n')
    r.append('\n[node name="MusicaGioco" type="AudioStreamPlayer" parent="." unique_id=1305970982]\n'
             'stream = ExtResource("8_j1ufl")\nautoplay = true\nbus = &"InGame Music"\n')
    r.append('\n[node name="Sfondo" type="Polygon2D" parent="." unique_id=1553344062]\n'
             'z_index = -10\ncolor = Color(0.08235294, 0.06666667, 0.13725491, 1)\n'
             'polygon = PackedVector2Array(-61395, -39361, 63732, -39361, 63732, 36862, -61395, 36862)\n')
    return "".join(r)


# ═══════════════════════════════════════════════════════════════════════════
def main() -> None:
    seed = int(sys.argv[1]) if len(sys.argv) > 1 else 7
    rng = random.Random(seed)

    percorso = costruisci_tracciato(rng)

    # ── VERIFICA: nessun salto oltre la portata reale del player ──────────
    errori, max_gap, max_salita = [], 0, 0
    for (ax0, ax1, ar, _), (bx0, bx1, br, _) in zip(percorso, percorso[1:]):
        gap = bx0 - ax1 - 1
        salita = ar - br
        max_gap = max(max_gap, gap)
        max_salita = max(max_salita, salita)
        if gap > 0 and not salto_valido(gap, max(0, salita)):
            errori.append(f"  col {ax1}->{bx0}: vuoto {gap}, salita {salita}")
        if gap == 0 and salita > 2:
            errori.append(f"  col {ax1}->{bx0}: gradino di {salita} righe (max 2)")

    print(f"seed {seed} | appoggi: {len(percorso)} | "
          f"vuoto max {max_gap} celle | salita max {max_salita} righe")
    print(f"portata salto singolo (piano): {portata(0, False):.0f} px "
          f"| doppio: {portata(0, True):.0f} px | doppio +4 righe: {portata(4*PASSO, True):.0f} px")
    if errori:
        print("SALTI IMPOSSIBILI:"); print("\n".join(errori)); sys.exit(1)
    print("verifica percorso: OK, nessun salto impossibile")

    celle = disegna(percorso)
    soffitti(celle, percorso, rng)
    dati = codifica(celle)

    x0, _, riga0, _ = percorso[0]
    player = (centro_x(x0 + 4), cima(riga0) - 26.0)
    checkpoint, nemici, lampade = popola(percorso, rng)
    # checkpoint iniziale garantito accanto al player
    checkpoint.insert(0, (centro_x(x0 + 2), cima(riga0)))
    zone = baratri(percorso)

    sorgente = open(FILE, encoding="utf-8").read()
    open(FILE, "w", encoding="utf-8").write(
        scrivi(sorgente, dati, player, checkpoint, nemici, lampade, zone))

    ranged = sum(1 for n in nemici if n[0] == "ranged")
    print(f"tile: {len(celle)} | checkpoint: {len(checkpoint)} | "
          f"nemici: {len(nemici)} ({ranged} ranged, {len(nemici)-ranged} fantasmi) | "
          f"lampade: {len(lampade)} | zone di caduta: {len(zone)}")
    ux0, ux1, ur, _ = percorso[-1]
    print(f"sala finale: colonne {ux0}..{ux1} riga {ur} "
          f"(pavimento y={cima(ur)}, porta a y={PORTA_Y}, colonna {PORTA_X/PASSO:.0f})")
    print(f"colonne {percorso[0][0]}..{percorso[-1][1]} | "
          f"righe {min(s[2] for s in percorso)}..{max(s[2] for s in percorso)}")
    print(f"scritto {FILE}")


if __name__ == "__main__":
    main()
