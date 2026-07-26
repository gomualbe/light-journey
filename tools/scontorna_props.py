#!/usr/bin/env python3
# ============================================================================
#  scontorna_props.py  —  "Light Journey"  —  OPZIONALE
#  I props del tileset (lampada, torcia, fogliame...) sono stati disegnati SOPRA
#  uno sfondo opaco #151123: non sono ritagliati. Per questo si vede il loro
#  rettangolo quando li appoggi sul vuoto.
#  Questo script rende trasparente quello sfondo con un flood fill che parte dal
#  BORDO del riquadro: i pixel scuri racchiusi DENTRO il disegno (contorni,
#  ombre interne) non vengono toccati, quindi non buca la grafica.
# ----------------------------------------------------------------------------
#  USO (dalla cartella del progetto):
#     python3 tools/scontorna_props.py --dry      # mostra solo cosa farebbe
#     python3 tools/scontorna_props.py            # applica (crea un .bak)
#  Le coordinate sono in CELLE da 16px: "x,y,larghezza,altezza" come le vedi
#  nell'editor del TileSet. Aggiungi qui sotto i props che ti servono.
#
#  SERVE SOLO se vuoi il vuoto NERO dietro i props. Se invece tieni lo sfondo
#  Polygon2D "Sfondo" del livello (colore #151123), i props si fondono già da
#  soli e questo script non ti serve.
# ============================================================================
import sys
from collections import deque
from PIL import Image

SFONDO = (21, 17, 35, 255)   # #151123: il colore cotto nei props
CELLA  = 16

# file -> lista di (x, y, larghezza, altezza) in celle
BERSAGLI = {
    "Assets/Environment/Layers/tileset-2.png": [
        (5, 2, 2, 2),    # lampada / sfera luminosa
        (7, 2, 2, 2),    # sfera nella cornice
        (1, 1, 4, 4),    # fogliame grande
        (10, 2, 2, 2),   # fogliame piccolo
        (8, 5, 1, 1),    # ciuffo
    ],
    "Assets/Environment/Layers/tileset.png": [
        (6, 4, 1, 2),    # torcia
        (1, 4, 4, 2),    # props vari
        (1, 7, 2, 2),    # roccia
        (3, 7, 3, 1),    # meccanismi
    ],
}


def scontorna(img: Image.Image, cx: int, cy: int, w: int, h: int) -> int:
    """Flood fill dello sfondo partendo dai bordi del riquadro. Ritorna i px svuotati."""
    px = img.load()
    x0, y0 = cx * CELLA, cy * CELLA
    x1, y1 = x0 + w * CELLA, y0 + h * CELLA

    coda = deque()
    for x in range(x0, x1):
        coda.append((x, y0)); coda.append((x, y1 - 1))
    for y in range(y0, y1):
        coda.append((x0, y)); coda.append((x1 - 1, y))

    visti = set()
    svuotati = 0
    while coda:
        x, y = coda.popleft()
        if (x, y) in visti or not (x0 <= x < x1 and y0 <= y < y1):
            continue
        visti.add((x, y))
        if px[x, y] != SFONDO:
            continue
        px[x, y] = (0, 0, 0, 0)
        svuotati += 1
        coda.extend([(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)])
    return svuotati


def main() -> None:
    dry = "--dry" in sys.argv
    for percorso, rettangoli in BERSAGLI.items():
        img = Image.open(percorso).convert("RGBA")
        totale = 0
        for (cx, cy, w, h) in rettangoli:
            n = scontorna(img, cx, cy, w, h)
            totale += n
            print(f"  {percorso} {cx}:{cy} ({w}x{h}) -> {n} px resi trasparenti")
        if dry:
            print(f"[dry] {percorso}: {totale} px (non salvato)")
            continue
        Image.open(percorso).save(percorso + ".bak")
        img.save(percorso)
        print(f"OK  {percorso}: {totale} px. Backup in {percorso}.bak")
    if not dry:
        print("Rientra in Godot: reimporta i .png da solo.")


if __name__ == "__main__":
    main()
