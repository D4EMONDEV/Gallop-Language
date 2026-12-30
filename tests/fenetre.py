#!/usr/bin/env python3
"""Les fenêtres, les images, les textes et les sons, sans écran ni haut-parleur.

usage : tests/fenetre.py ./gallop [--debug] [--ecrire] [--windows] [partie...]

  1. tests/fenetre/fenetres.gp, où pousse.gp joue le rôle de l'utilisateur ; la sortie attendue est fenetres.txt (--ecrire la refait)
  2. tests/fenetre/fichiers.gp : des images, des sons et des polices fabriqués ici, corrects ou abîmés

Les parties : fenetres, choix, images, textes, sons, taches, memoire, absents ; toutes si aucune n'est nommée.
Avec --windows, ce sont des programmes Windows, lancés par Wine ou par un vrai Windows ; il leur faut un écran, même invisible, où personne ne
touche à rien. Un vrai Windows ne dit pas ce qu'entendent les haut-parleurs, et personne n'y choisit de fichier : ces parties y sont réduites.
Le dessin lui-même se vérifie au pixel près dans tests/ok/dessin.gp.
"""
import base64
import ctypes
import os
import random
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import wave
import zlib
from itertools import zip_longest
from math import pi, sin
from pathlib import Path

from cadres import a_plat
from systeme import ON_WINDOWS, WINE, memory, skipped

ROOT = Path(__file__).resolve().parent.parent
IS_WINDOWS = "--windows" in sys.argv
LAUNCH = WINE if IS_WINDOWS else []
EXE = ".exe" if IS_WINDOWS else ""
POUSSEUR = ["x86_64-w64-mingw32-gcc", "-O1", "-static"]
failures = []
count = 0


def check(name, wanted, got):
    """Compare ; `wanted` peut être une expression régulière compilée."""
    global count
    count += 1
    good = bool(wanted.fullmatch(got)) if isinstance(wanted, re.Pattern) else wanted == got
    if not good:
        shown = wanted.pattern if isinstance(wanted, re.Pattern) else wanted
        failures.append(name)
        print(f"ÉCHEC {name}\n    attendu : {repr(shown)[:900]}\n    obtenu  : {repr(got)[:900]}")


SILENT = "pas de son : cet ordinateur n'a pas de sortie de son\n"


def unspoken(said):
    """Un vrai Windows prêté par GitHub n'a pas de haut-parleur, et les programmes le disent. Sous Linux et sous Wine, ce serait une faute."""
    return said.replace(SILENT, "") if ON_WINDOWS else said


def has(library):
    try:
        ctypes.CDLL(library)
        return True
    except OSError:
        return False


# --- Images ---

def png(width, height, kind, depth, rows, extra=b""):
    """Un fichier .png : `kind` 0 gris, 2 couleurs, 3 palette, 6 couleurs et opacité."""
    def chunk(name, data):
        return struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))

    data = zlib.compress(b"".join(b"\0" + r for r in rows))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, depth, kind, 0, 0, 0)) + extra + chunk(b"IDAT", data) + chunk(b"IEND", b"")


def palette():
    def chunk(name, data):
        return struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))
    return chunk(b"PLTE", bytes([1, 2, 3, 250, 128, 7])) + chunk(b"tRNS", bytes([255, 0]))


def bmp(width, height, rows):
    body = b"".join(b"".join(bytes([b, g, r]) for r, g, b in row).ljust((width * 3 + 3) // 4 * 4, b"\0") for row in reversed(rows))
    return b"BM" + struct.pack("<IHHI", 54 + len(body), 0, 0, 54) + struct.pack("<IiiHHIIiiII", 40, width, height, 1, 24, 0, len(body), 2835, 2835, 0, 0) + body


JPEG = base64.b64decode(
    "/9j/4AAQSkZJRgABAgAAAQABAAD/2wBDAAgYGBwYHCEhISEhISckJygoKCcnJycoKCgrKyszMzMrKysoKCsrMDAzMzc5NzQ0MzQ5OTw8PEhIRUVUVFdnZ3z/xABWAAEBAAAAAAAAAAAAAAAAAAAABg"
    "EBAAMBAQAAAAAAAAAAAAAAAAIDCAYHEAEAAAAAAAAAAAAAAAAAAAAAEQACAwEBAAAAAAAAAAAAAAABAHExsQIy/8AAEQgAEAAgAwESAAISAAMSAP/aAAwDAQACEQMRAD8Aixyaff0hIWJGoWJGtfVG"
    "F1RhkBqXnyIC58iA5xNmTqNmTqFiYp//2Q==")


def image_tests(ask, folder):
    def read(name, data):
        (folder / name).write_bytes(data)
        return ask("image", str(folder / name))

    check("png couleurs et opacité", "2x1\n255,0,0,255 0,255,0,128\n", read("a.png", png(2, 1, 6, 8, [bytes([255, 0, 0, 255, 0, 255, 0, 128])])))
    check("png transparent", "2x1\n0,0,0,0 9,8,7,255\n", read("a.png", png(2, 1, 6, 8, [bytes([50, 60, 70, 0, 9, 8, 7, 255])])))
    check("png sans opacité", "1x2\n1,2,3,255\n4,5,6,255\n", read("a.png", png(1, 2, 2, 8, [bytes([1, 2, 3]), bytes([4, 5, 6])])))
    check("png palette", "2x1\n1,2,3,255 0,0,0,0\n", read("a.png", png(2, 1, 3, 8, [bytes([0, 1])], palette())))
    check("png noir et blanc", "8x1\n" + " ".join("255,255,255,255" if b == "1" else "0,0,0,255" for b in "10110001") + "\n", read("a.png", png(8, 1, 0, 1, [bytes([0b10110001])])))
    check("png lu quel que soit son nom", "1x1\n1,2,3,255\n", read("photo.jpg", png(1, 1, 2, 8, [bytes([1, 2, 3])])))
    good = png(2, 1, 2, 8, [bytes(6)])
    check("png coupé", re.compile("panne : impossible de lire l'image « .*a.png » : .+\n"), read("a.png", good[:-30]))
    check("png abîmé", re.compile("panne : impossible de lire l'image « .*a.png » : .+\n"), read("a.png", good[:20] + b"\xff" + good[21:]))
    check("png trop grand", "panne : taille impossible : 20000 x 1 ; chaque côté va de 1 à 16384\n", read("a.png", png(20000, 1, 0, 1, [bytes(2500)])))
    check("dossier", re.compile("panne : impossible de lire l'image « .* » : .+\n"), ask("image", str(folder)))
    for data in b"", b"bonjour":
        check("pas une image", re.compile("panne : impossible de lire l'image « .*a.txt » : .+\n"), read("a.txt", data))
    check("enregistrer", "3x2\n230,41,55,255 10,199,30,128 0,0,0,0\n0,0,0,0 0,0,0,0 0,0,0,0\n"
          "3x2\n255,255,255,255 255,255,255,255 255,255,255,255\n255,255,255,255 255,255,255,255 0,110,230,255\n", ask("enregistre", str(folder / "été.png")))
    check("enregistrer nulle part", re.compile("panne : impossible d'écrire l'image « /absent/a.png » : .+\n"), ask("enregistre", "/absent/a.png"))
    four = png(4, 2, 2, 8, [bytes([200, 0, 0] * 2 + [0, 0, 100] * 2)] * 2)
    (folder / "quatre.png").write_bytes(four)
    for size, wanted in (("2", "2"), "2x1\n200,0,0,255 0,0,100,255\n"), (("9", "1"), "2x1\n200,0,0,255 0,0,100,255\n"), (("1", "9"), "1x1\n100,0,50,255\n"):
        check("réduite " + "x".join(size), wanted, ask("réduite", str(folder / "quatre.png"), *size))
    (folder / "longue.png").write_bytes(png(8, 1, 2, 8, [bytes([9, 9, 9] * 8)]))
    check("toujours un pixel", "1x1\n9,9,9,255\n", ask("réduite", str(folder / "longue.png"), "1", "1"))
    check("jamais agrandie", ask("image", str(folder / "quatre.png")), ask("réduite", str(folder / "quatre.png"), "100", "2"))
    check("réduite à rien", "panne : taille impossible : 0 x 5 ; chaque côté va de 1 à 16384\n", ask("réduite", str(folder / "quatre.png"), "0", "5"))
    check("réduite absente", re.compile("panne : impossible de lire l'image « .*absente.png » : ce fichier n'existe pas\n"), ask("réduite", str(folder / "absente.png"), "5", "5"))
    if IS_WINDOWS or has("libgdk_pixbuf-2.0.so.0"):
        # une photo de 32 x 16, rouge à gauche et bleue à droite, telle quelle puis prise debout (orientation 6)
        (folder / "photo.jpg").write_bytes(JPEG)
        (folder / "debout.jpg").write_bytes(JPEG[:2] + b"\xff\xe1\0\x22Exif\0\0II*\0\x08\0\0\0\x01\0\x12\x01\x03\0\x01\0\0\0\x06\0\0\0\0\0\0\0" + JPEG[2:])
        for name, box, wanted in ("photo.jpg", (8, 8), "8x4 rouge bleu"), ("debout.jpg", (8, 8), "4x8 rouge rouge"), ("debout.jpg", (99, 8), "4x8 rouge rouge"), \
                                 ("debout.jpg", (2, 99), "2x4 rouge rouge"), ("photo.jpg", (99, 99), "32x16 rouge bleu"):
            size, *rows = ask("réduite", str(folder / name), *map(str, box)).split("\n")
            first = [[int(n) for n in pixel.split(",")] for pixel in rows[0].split(" ")]
            check(f"{name} dans {box}", wanted, " ".join([size] + ["rouge" if p[0] > p[2] else "bleu" for p in (first[0], first[-1])]))
        check("bmp", "3x2\n1,2,3,255 4,5,6,255 7,8,9,255\n10,11,12,255 13,14,15,255 16,17,18,255\n",
              read("a.bmp", bmp(3, 2, [[(1, 2, 3), (4, 5, 6), (7, 8, 9)], [(10, 11, 12), (13, 14, 15), (16, 17, 18)]])))
    dice, names = random.Random(4), []
    big = png(40, 30, 6, 8, [bytes(dice.randrange(256) for _ in range(160)) for _ in range(30)])
    for i in range(60):
        data = bytearray(big)
        for _ in range(dice.choice([1, 2, 10])):
            data[dice.randrange(8, len(data))] = dice.randrange(256)
        names.append(folder / f"abime{i}.png")
        names[-1].write_bytes(data[:dice.choice([len(data), dice.randrange(8, len(data))])])
    check("images abîmées", re.compile(r"[+-]{60}\n"), ask("abimees", *map(str, names)))


# --- Polices ---

def font(wide=False, long=False, damage=""):
    """Une police .ttf de 1000 unités : A, un carré ; B, un carré troué ; é, fait de A et d'un accent ; o, un rond tout en courbes ; z, vide.

    `damage` : « sans fin », où é se contient lui-même ; « contour », où celui de B finit après ses points."""
    def simple(contours):
        points = [p for c in contours for p in c]
        ends, n = b"", -1
        for c in contours:
            n += len(c)
            ends += struct.pack(">H", n + (30000 if damage == "contour" and c is square and len(contours) > 1 else 0))
        xs, ys, lx, ly = b"", b"", 0, 0
        for x, y, _ in points:
            xs += struct.pack(">h", x - lx)
            ys += struct.pack(">h", y - ly)
            lx, ly = x, y
        box = min(p[0] for p in points), min(p[1] for p in points), max(p[0] for p in points), max(p[1] for p in points)
        data = struct.pack(">hhhhh", len(contours), *box) + ends + struct.pack(">H", 0) + bytes(p[2] for p in points) + xs + ys
        return data + b"\0" * (-len(data) % 4)

    square = [(0, 0, 1), (0, 600, 1), (600, 600, 1), (600, 0, 1)]
    hole = [(200, 200, 1), (400, 200, 1), (400, 400, 1), (200, 400, 1)]
    accent = [(0, 0, 1), (0, 100, 1), (200, 100, 1), (200, 0, 1)]
    circle = [(0, 0, 0), (0, 800, 0), (800, 800, 0), (800, 0, 0)]
    both = struct.pack(">hhhhh", -1, 0, 0, 600, 800) + struct.pack(">HHhh", 0x23, 1, 0, 0) \
        + struct.pack(">HHhh", 0x03, 4 if damage == "sans fin" else 3, 200, 700)
    glyphs = [b"", simple([square]), simple([square, hole]), simple([accent]), both, simple([circle]), b""]
    widths = [500, 700, 700, 700, 700, 900]      # la dernière sert aussi pour le signe d'après, z
    names = {" ": 6, "A": 1, "B": 2, "o": 5, "z": 6, "é": 4, "\u00a0": 6}
    codes = sorted((ord(c), g) for c, g in names.items())
    if wide:
        cmap = struct.pack(">HHIII", 12, 0, 16 + 12 * len(codes), 0, len(codes)) + b"".join(struct.pack(">III", c, c, g) for c, g in codes)
    else:
        ends = [c for c, _ in codes] + [0xFFFF]
        deltas = [(g - c) & 0xFFFF for c, g in codes] + [1]
        n = len(ends)
        cmap = struct.pack(">HHHHHHH", 4, 16 + 8 * n, 0, 2 * n, 0, 0, 0) + struct.pack(f">{n}H", *ends) + b"\0\0" + struct.pack(f">{n}H", *ends) \
            + struct.pack(f">{n}H", *deltas) + bytes(2 * n)
    places = [0]
    for g in glyphs:
        places.append(places[-1] + len(g))
    tables = {
        b"cmap": struct.pack(">HHHHI", 0, 1, 3, 10 if wide else 1, 12) + cmap,
        b"glyf": b"".join(glyphs),
        b"head": struct.pack(">IIIIHH", 0x10000, 0, 0, 0x5F0F3CF5, 0, 1000) + bytes(16) + struct.pack(">hhhhHHhhh", 0, 0, 1000, 1000, 0, 8, 2, int(long), 0),
        b"hhea": struct.pack(">IhhhH", 0x10000, 800, -200, 100, 900) + bytes(22) + struct.pack(">H", len(widths)),
        b"hmtx": b"".join(struct.pack(">Hh", w, 0) for w in widths),
        b"loca": b"".join(struct.pack(">I", p) if long else struct.pack(">H", p // 2) for p in places),
        b"maxp": struct.pack(">IH", 0x10000, len(glyphs)) + bytes(26),
    }
    head, body, at = struct.pack(">IHHHH", 0x10000, len(tables), 0, 0, 0), b"", 12 + 16 * len(tables)
    for name, data in tables.items():
        head += name + struct.pack(">III", 0, at + len(body), len(data))
        body += data + b"\0" * (-len(data) % 4)
    return head + body




def text_tests(ask, folder):
    shown = None
    for wide in False, True:
        for long in False, True:
            path = folder / f"police{wide:d}{long:d}.ttf"
            path.write_bytes(font(wide, long))
            got = ask("texte", str(path))
            shown = shown or got
            check(f"texte, cmap {12 if wide else 4}, loca {'long' if long else 'court'}", shown, got)
    path = str(folder / "police00.ttf")
    check("texte", (ROOT / "tests/fenetre/textes.txt").read_text() if (ROOT / "tests/fenetre/textes.txt").exists() else "", shown)
    if "--ecrire" in sys.argv:
        (ROOT / "tests/fenetre/textes.txt").write_text(shown)
    lines = ask("ronde", path).split("\n")
    # Un rond de 800 unités, à 20 pixels : 16 pixels de large ; quatre courbes sans aucun point sur elles.
    check("courbes", (16, 0, True), (max(len(l.strip(".")) for l in lines), sum(l[::-1].replace(".", "") != l.replace(".", "") for l in lines), lines[8][:3] == "+##" or lines[8][:2] == "##"))
    lines = ask("places", path).split("\n")
    check("à un demi-pixel", ("#######...+#####+...", "true true true true true"), (lines[4], lines[8]))
    for damage in "sans fin", "contour":
        (folder / "abimee.ttf").write_bytes(font(damage=damage))
        check(f"police abîmée : {damage}", "+\n", ask("abimee", str(folder / "abimee.ttf")))
    many = b"ttcf" + struct.pack(">III", 0x10000, 1, 16)
    whole = bytearray(font())
    for i in range(7):
        at = 12 + i * 16 + 8
        whole[at:at + 4] = struct.pack(">I", struct.unpack(">I", whole[at:at + 4])[0] + 16)
    (folder / "plusieurs.ttc").write_bytes(many + whole)
    check("plusieurs polices dans un fichier", shown, ask("texte", str(folder / "plusieurs.ttc")))
    (folder / "faux.ttf").write_bytes(b"bonjour" * 100)
    check("pas une police", f"panne : « {folder / 'faux.ttf'} » n'est pas une police .ttf\n", ask("texte", str(folder / "faux.ttf")))
    check("police absente", "panne : impossible de lire la police « /absent.ttf » : ce fichier n'existe pas\n", ask("texte", "/absent.ttf"))
    check("police habituelle", "true true true\ntrue true\n", ask("habituelle"))
    dice = random.Random(3)
    system = [p for p in map(Path, ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf")) if p.exists()]
    for turn in range(8):
        names = []
        for i in range(30):
            data = bytearray(system[0].read_bytes() if system and i % 10 == 0 else font(i % 2, i % 3 == 0))
            for _ in range(dice.choice([1, 3, 20, len(data) // 50])):
                data[dice.randrange(len(data))] = dice.choice([0, 1, 127, 128, 255, dice.randrange(256)])
            names.append(folder / f"abimee{turn}_{i}.ttf")
            names[-1].write_bytes(data[:len(data) if dice.random() < 0.8 else dice.randrange(len(data))])
        check(f"polices abîmées {turn}", re.compile(r"[+-]{30}\n"), ask("abimee", *map(str, names)))


# --- Sons ---

def prepare_sounds(env, folder):
    """Un son d'essai. Pour Wine, aussi une carte son qui écrit dans des fichiers ce qu'elle reçoit."""
    rate, n = 22050, 22050 * 3 // 10
    with wave.open(str(folder / "bip.wav"), "wb") as w:
        w.setparams((1, 2, rate, n, "NONE", ""))
        w.writeframes(b"".join(struct.pack("<h", int(8000 * sin(2 * pi * 440 * i / rate))) for i in range(n)))
    if IS_WINDOWS and not ON_WINDOWS:
        (folder / "alsa.conf").write_text(f'''pcm.!default {{ type file  slave.pcm {{ type null }}  file "{folder}/sortie%p.raw"  format "raw" }}
ctl.!default {{ type null }}''')
        env["ALSA_CONFIG_PATH"] = str(folder / "alsa.conf")


def heard_tests(ask, folder, bip, wanted):
    """Ce que Wine envoie à la fausse carte son."""
    check("sons", wanted, ask("sons", bip))
    # Chaque lecture a sa propre sortie, que Windows mélange aux autres.
    peaks = set()
    for file in folder.glob("sortie*.raw"):
        data = file.read_bytes()
        values = struct.unpack(f"<{len(data) // 2}h", data[:len(data) // 2 * 2])
        peaks |= {round(max(map(abs, values[i:i + 2000]), default=0), -2) for i in range(0, len(values), 2000)}
    check("volumes entendus", (True, True), (800 in peaks, bool(peaks & {4000, 8000})))
    check("sans haut-parleur", "continue\npas de son : cet ordinateur n'a pas de sortie de son\n", ask("son", bip, ALSA_CONFIG_PATH="/absent"))


def sound_tests(ask, folder):
    bip = str(folder / "bip.wav")
    wanted = "true true false\ntrue false\n"
    if IS_WINDOWS:
        if not ON_WINDOWS:
            heard_tests(ask, folder, bip, wanted)
        (folder / "faux.wav").write_bytes(b"RIFF" + bytes(50))
        check("pas un son", re.compile("panne : « .*faux.wav » n'est pas un son .wav : .+\n"), ask("son", str(folder / "faux.wav")))
        check("son absent", "panne : impossible de lire le son « /absent.wav » : ce fichier n'existe pas\n", ask("son", "/absent.wav"))
        if not ON_WINDOWS:
            kinds_tests(ask, folder)
        return
    check("sons", wanted, ask("sons", bip, SDL_AUDIO_DRIVER="dummy"))
    # Ce que les haut-parleurs auraient reçu : deux fois le son ensemble, à 1 et 0,5, puis une boucle à 0,1.
    check("sons, dans un fichier", re.compile(wanted + "(ERROR: .*\n)*"), ask("sons", bip, SDL_AUDIO_DRIVER="disk", SDL_AUDIO_DISK_OUTPUT_FILE=str(folder / "sortie.raw")))
    data = (folder / "sortie.raw").read_bytes()
    values = struct.unpack(f"<{len(data) // 2}h", data[:len(data) // 2 * 2])
    peaks = [max(map(abs, values[i:i + 2000]), default=0) for i in range(0, len(values), 2000)]
    check("volumes entendus", (True, True, True), (11000 < max(peaks) < 12500, 18 <= sum(700 < p < 900 for p in peaks) <= 28, peaks.count(0) >= 1))
    check("sans haut-parleur", "continue\npas de son : Audio target 'absent' not available\n", ask("son", bip, SDL_AUDIO_DRIVER="absent"))
    (folder / "faux.wav").write_bytes(b"RIFF" + bytes(50))
    check("pas un son", re.compile("panne : « .*faux.wav » n'est pas un son .wav : .+\n"), ask("son", str(folder / "faux.wav"), SDL_AUDIO_DRIVER="dummy"))
    check("son absent", "panne : impossible de lire le son « /absent.wav » : ce fichier n'existe pas\n", ask("son", "/absent.wav", SDL_AUDIO_DRIVER="dummy"))


def kinds_tests(ask, folder):
    """Toutes les sortes de .wav : nous les lisons nous-mêmes. Un même son, écrit de chaque façon, doit donner les mêmes nombres."""
    rate, heights = 8000, [int(8000 * sin(2 * pi * 250 * i / 8000)) for i in range(1600)]
    ways = {
        (1, 8): lambda v: bytes([(v >> 8) + 128]), (1, 16): lambda v: struct.pack("<h", v), (1, 24): lambda v: struct.pack("<i", v << 8)[:3],
        (1, 32): lambda v: struct.pack("<i", v << 16), (3, 32): lambda v: struct.pack("<f", v / 32768), (3, 64): lambda v: struct.pack("<d", v / 32768),
    }
    for (sort, bits), way in ways.items():
        for voices in 1, 2, 6:
            for is_long in False, True:
                form = struct.pack("<HHIIHH", 0xFFFE if is_long else sort, voices, rate, rate * voices * bits // 8, voices * bits // 8, bits)
                if is_long:
                    form += struct.pack("<HHIH", 22, bits, 0, sort) + bytes.fromhex("000000001000800000aa00389b71")
                data = b"".join(way(v) * voices for v in heights)
                body = b"WAVEfmt " + struct.pack("<I", len(form)) + form + b"LIST" + struct.pack("<I", 3) + b"abc\0" + b"data" + struct.pack("<I", len(data)) + data
                (folder / "sorte.wav").write_bytes(b"RIFF" + struct.pack("<I", len(body)) + body)
                if voices == 2 or is_long and voices == 1:
                    for file in folder.glob("sortie*.raw"):
                        file.unlink()
                    check(f"wav {sort} {bits} {voices}", "fini\n", ask("entier", str(folder / "sorte.wav")))
                    raw = max((f.read_bytes() for f in folder.glob("sortie*.raw")), key=len, default=b"")
                    values = struct.unpack(f"<{len(raw) // 2}h", raw[:len(raw) // 2 * 2])
                    check(f"wav {sort} {bits} {voices}, entendu", True, 7700 < max(map(abs, values), default=0) < 8300)
    dice, names = random.Random(5), []
    whole = (folder / "sorte.wav").read_bytes()[:3000]
    for i in range(60):
        data = bytearray(whole)
        for _ in range(dice.choice([1, 2, 5])):
            data[dice.randrange(80)] = dice.choice([0, 1, 255, dice.randrange(256)])
        names.append(folder / f"abime{i}.wav")
        names[-1].write_bytes(data[:dice.choice([len(data), dice.randrange(100)])])
    check("sons abîmés", re.compile(r"[+-]{60}\n"), ask("abimes", *map(str, names)))


def task_tests(build, env, folder):
    """Un son sert à plusieurs tâches ; une fenêtre reste au programme principal."""
    subprocess.run([*build, "tests/fenetre/taches.gp", "-o", str(folder / f"taches{EXE}")], cwd=ROOT, env=env, check=True)
    env = env | {"SDL_AUDIO_DRIVER": "dummy", "SDL_VIDEO_DRIVER": "dummy"}
    ask = lambda *a: subprocess.run([*LAUNCH, str(folder / f"taches{EXE}"), *a], env=env, capture_output=True, text=True, timeout=60)
    p = ask("sons", str(folder / "bip.wav"))
    plays = "false" if SILENT in p.stderr else "true"
    check("sons dans des tâches", (0, f"{plays}\nfalse\n{plays}\n[" + ", ".join(["false"] * 8) + "]\n", ""), (p.returncode, p.stdout, unspoken(p.stderr)))
    p = ask("fenetre")
    check("fenêtre dans une tâche", (101, "5 false false true 0 5 true\n"), (p.returncode, p.stdout))
    check("fenêtre dessinée par une tâche", re.compile(r"Erreur, .*taches.gp:[0-9]+ : Une fenêtre ne se dessine que dans le programme principal\. Pourquoi : .*\n"), a_plat(p.stderr))


def memory_test(ask, folder):
    """Trois cents tours, avec des images et des polices refusées : la mémoire ne doit pas s'accumuler."""
    (folder / "grande.png").write_bytes(png(20000, 1, 0, 1, [bytes(2500)]) + bytes(2_000_000))
    (folder / "ok.png").write_bytes(png(1000, 800, 2, 8, [bytes(3000)] * 800))
    with wave.open(str(folder / "long.wav"), "wb") as w:
        w.setparams((2, 2, 44100, 500_000, "NONE", ""))
        w.writeframes(bytes(2_000_000))
    command = ["tours", *(str(folder / f) for f in ("ok.png", "grande.png", "police00.ttf", "long.wav"))]
    p = subprocess.Popen([*LAUNCH, str(folder / f"fichiers{EXE}"), *command], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=ask.env | {"SDL_AUDIO_DRIVER": "dummy"})
    got = p.stdout.read().decode()
    if ON_WINDOWS:
        status = p.wait()
        size = memory(p)[1]             # Windows répond encore après la fin du programme
    else:
        _, status, usage = os.wait4(p.pid, 0)
        p.returncode, size = status, usage.ru_maxrss
    most = 140_000 if IS_WINDOWS else 50_000        # Wine compte aussi ses propres bibliothèques
    check("trois cents tours", ("fini true\n", 0, True), (unspoken(got), status, size < most or size))


def choice_tests(env, folder):
    """Le choix d'un fichier. SDL le demande au programme « zenity » : un faux prend sa place, note ce qu'on lui demande et répond."""
    if not has("libSDL3.so.0"):
        return
    fake = folder / "faux" / "zenity"
    fake.parent.mkdir()
    fake.write_text('''#!/bin/sh
[ "$1" = "--version" ] && { echo 4.0; exit 0; }
echo "$@" | tr '\\n' ' ' >> "$DEMANDES"; echo >> "$DEMANDES"
sleep "$ATTENTE"
R=$(cat "$REPONSE")
[ "$R" = "-" ] && exit 1
printf '%s\\n' "$R"
''')
    fake.chmod(0o755)
    asked = folder / "demandes.txt"
    (folder / "reponse.txt").write_text("/tmp/trop tard")
    env = env | {"PATH": f"{fake.parent}:{env['PATH']}", "SDL_FILE_DIALOG_DRIVER": "zenity", "DBUS_SESSION_BUS_ADDRESS": "unix:path=/absent",
                 "DEMANDES": str(asked), "REPONSE": str(folder / "reponse.txt"), "ATTENTE": "0.05"}

    def ask(*command, **variables):
        r = subprocess.run([str(folder / "choix"), *command], capture_output=True, timeout=60, env=env | variables)
        return r.stdout.decode() + r.stderr.decode() + (f"code {r.returncode}" if r.returncode else "")

    check("choix abandonné", "rien false\nrien\n", ask("ferme", "0", ATTENTE="0.5"))
    check("choix, réponse tardive", "rien false\nrien\n", ask("ferme", "1.2", ATTENTE="0.5"))
    check("choix impossible", re.compile("panne : impossible d'ouvrir le choix d'un fichier : .+\n"), ask("echec", SDL_FILE_DIALOG_DRIVER="absent"))
    asked.write_text("")
    good = "".join(f"{what} : /tmp/été à Noël.json\n{what} : rien\n" for what in ("fichier", "json ou csv", "nouveau", "dossier"))
    check("choix d'un fichier", good + "abc false false true\nrien\nabc false false true\nabcd false false true\ntrue\n", ask("tous"))
    lines = [line.split() for line in asked.read_text().splitlines()]
    check("choix, ce qui est demandé", [["--file-selection", "--separator="]] * 2
          + [["--file-selection", "--separator=", "--file-filter=.json,", ".csv", "|", "*.json", "*.csv"]] * 2
          + [["--file-selection", "--separator=", "--save", "--confirm-overwrite", "--filename", "budget", "2026.json"]] * 2
          + [["--file-selection", "--separator=", "--directory"]] * 2 + [["--file-selection", "--separator="]], lines)


def real_choice_tests(env, folder):
    """De même sous Windows, avec la vraie fenêtre du système : xdotool y tape au clavier."""
    if ON_WINDOWS:
        return print("le choix d'un fichier n'est vérifié qu'avec Wine")
    if not shutil.which("xdotool"):
        return skipped("xdotool manque : le choix d'un fichier n'est pas vérifié")
    place = folder / "été à Noël"
    place.mkdir()
    for name in "a.txt", "b.json":
        (folder / name).write_text("x")
    shown = "Z:" + str(place)
    p = subprocess.Popen([*LAUNCH, str(folder / "choisit.exe"), shown], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env)
    seen, before = [], None
    typed = shown.replace("/", "\\").replace("été à Noël", "")       # xdotool tape mal les accents dans Wine
    for keys in ([typed + "a.txt"], ["\x1b"], [typed + "b.json"], [], [typed], ["\x1b"]):
        for _ in range(100):        # chaque question a sa propre fenêtre
            found = subprocess.run(["xdotool", "search", "--onlyvisible", "--name", "^(Open|Save|Select Folder|Ouvrir|Enregistrer.*)$"], capture_output=True, text=True).stdout.split()
            if found and found[-1] != before:
                break
            time.sleep(0.05)
        else:
            break
        before = found[-1]
        time.sleep(0.4)
        seen.append(subprocess.run(["xdotool", "getwindowname", before], capture_output=True, text=True).stdout.strip())
        subprocess.run(["xdotool", "windowfocus", before])
        for text in keys:
            subprocess.run(["xdotool", "key", "Escape"] if text == "\x1b" else ["xdotool", "type", "--delay", "3", text])
        if keys != ["\x1b"]:
            subprocess.run(["xdotool", "key", "Return"])
    try:
        got = p.communicate(timeout=10)[0].decode()
    except subprocess.TimeoutExpired:
        p.kill()
        got = p.communicate()[0].decode() + "(bloqué)"
    base = "Z:" + str(folder)
    check("choix d'un fichier", f"fichier : {base}/a.txt\nrenonce : rien\njson : {base}/b.json\nnouveau : {shown}/neuf.json\ndossier : {base}\ndossier : rien\ntrue\n", got)
    check("les fenêtres du système", ["Open", "Open", "Open", "Save", "Select Folder", "Select Folder"], seen)


def missing_tests(env, folder):
    """Sur un ordinateur où ces bibliothèques manquent : leurs noms sont changés dans l'exécutable."""
    names = "libSDL3.", "libpng16.", "libgdk_pixbuf", "/share/fonts", "Sans.ttf", "Regular.ttf"
    code = (folder / "fichiers").read_bytes()
    for name in names:
        assert name.encode() in code, name
        code = code.replace(name.encode(), b"absent".ljust(len(name), b"_"))
    (folder / "absent").write_bytes(code)
    (folder / "absent").chmod(0o755)
    (folder / "absent.txt").write_text("bonjour")
    empty = env | {"HOME": str(folder)}
    (folder / "a.png").write_bytes(png(1, 1, 2, 8, [bytes(3)]))
    for arguments, wanted in {
        ("fenetre",): "les fenêtres et les sons demandent SDL3, qui n'est pas installée (sudo apt install libsdl3-0)",
        ("son", "/absent.wav"): "les fenêtres et les sons demandent SDL3, qui n'est pas installée (sudo apt install libsdl3-0)",
        ("image", str(folder / "a.png")): "les images .png demandent libpng, qui n'est pas installée (sudo apt install libpng16-16)",
        ("image", str(folder / "absent.txt")): f"« {folder}/absent.txt » : seules les images .png se lisent sans gdk-pixbuf (sudo apt install libgdk-pixbuf-2.0-0)",
        ("habituelle",): "aucune police trouvée pour écrire du texte (sudo apt install fonts-dejavu-core)",
    }.items():
        r = subprocess.run([str(folder / "absent"), *arguments], env=empty, capture_output=True, text=True, timeout=60)
        check(f"sans bibliothèque : {arguments[0]}", f"panne : {wanted}\n", r.stdout + r.stderr)


def main():
    gallop, *parts = [a for a in sys.argv[1:] if not a.startswith("--")]
    gallop = str(Path(gallop).resolve())
    asks = lambda name: not parts or name in parts
    env = {k: v for k, v in os.environ.items() if not k.startswith("SDL_")} | {"NO_COLOR": "1", "LC_ALL": "C.UTF-8", "SDL_VIDEO_DRIVER": "dummy"}
    options = [o for o in ("--debug", "--windows") if o in sys.argv]
    build = [gallop, "build", "--leak-check", *options]
    if IS_WINDOWS:
        env.pop("TMPDIR", None)         # Wine n'en veut pas
    missing = [name for name in ("libSDL3.so.0", "libpng16.so.16") if not IS_WINDOWS and not has(name)]
    if missing:
        return skipped(f"{', '.join(missing)} manque sur cet ordinateur : les fenêtres ne sont pas vérifiées")
    with tempfile.TemporaryDirectory(prefix="gallop-fenetre-") as name:
        folder = Path(name)
        sources, launch = ROOT / "tests/fenetre", LAUNCH
        programs = ["fenetres", "fichiers", "choix"]
        if IS_WINDOWS:                  # c'est un autre programme qui joue le rôle de l'utilisateur
            sources = folder / "sources"
            shutil.copytree(ROOT / "tests/fenetre", sources)
            shutil.copy(sources / "windows/pousse.gp", sources / "pousse.gp")
            shutil.copy(sources / "windows/touches.gp", sources)
            programs = ["fenetres", "fichiers", "choisit", "touches"]
            if ready := os.environ.get("POUSSE_EXE"):       # déjà fait, pour un ordinateur sans compilateur C
                shutil.copy(ready, folder / "pousse.exe")
            else:
                subprocess.run([*POUSSEUR, "-o", str(folder / "pousse.exe"), str(sources / "windows/pousse.c"), "-lws2_32", "-lgdi32"], check=True)
            enlarged = int(subprocess.run([*LAUNCH, str(folder / "pousse.exe")], capture_output=True, text=True, env=env, check=True).stdout)
            launch = [*LAUNCH, str(folder / "pousse.exe")]
        for program in programs:
            subprocess.run([*build, str(sources / f"{program}.gp"), "-o", str(folder / f"{program}{EXE}")], cwd=ROOT, env=env, check=True)

        def ask(*command, **variables):
            r = subprocess.run([*LAUNCH, str(folder / f"fichiers{EXE}"), *command], capture_output=True, timeout=120, env=env | variables)
            errors = re.sub("(?m)^ALSA lib .*\n", "", r.stderr.decode())
            return r.stdout.decode() + errors + (f"code {r.returncode}" if r.returncode else "")

        if asks("fenetres"):
            (folder / "champs.ttf").write_bytes(font())
            reference = ROOT / "tests/fenetre/fenetres.txt"
            same = lambda text: text
            if IS_WINDOWS and enlarged != 96:       # il y a plus de pixels ; et la cinquième lettre d'un champ de quatre lettres et demie se voit plus ou moins
                same = lambda text: re.sub(r"(?m)^(.{20} [AB.]{4})[AB.] \[", r"\1? [", text.replace("\n400 x 200\n", f"\n{400 * enlarged // 96} x {200 * enlarged // 96}\n"))
            # Sur un vrai écran, le bureau s'en mêle : il peut donner ou reprendre le clavier en pleine épreuve. Une vraie faute, elle, revient toujours.
            for _ in range(3 if IS_WINDOWS else 1):
                r = subprocess.run([*launch, str(folder / f"fenetres{EXE}"), str(folder / "champs.ttf")], capture_output=True, text=True, timeout=120, env=env)
                if same(r.stdout) == same(reference.read_text()):
                    break
            if "--ecrire" in sys.argv:
                reference.write_text(r.stdout)
            wanted, got = same(reference.read_text()).split("\n"), same(r.stdout + r.stderr).split("\n")
            for i in range(max(len(wanted), len(got))):
                check(f"fenetres.txt, ligne {i + 1}", wanted[i] if i < len(wanted) else None, got[i] if i < len(got) else None)
            if IS_WINDOWS:
                wanted = (ROOT / "tests/fenetre/windows/touches.txt").read_text()
                if ON_WINDOWS:          # où le 7 du pavé numérique donne aussi son texte
                    wanted = wanted.replace('["Digit7", "Left"] []', '["Digit7", "Left"] [7]')
                for _ in range(3):
                    r = subprocess.run([*launch, str(folder / "touches.exe")], capture_output=True, text=True, timeout=60, env=env)
                    if r.stdout == wanted:
                        break
                for line, a, b in zip_longest(range(1, 100), wanted.split("\n"), (r.stdout + r.stderr).split("\n")):
                    if a or b:
                        check(f"touches.txt, ligne {line}", a, b)
        if asks("fenetres") and not ON_WINDOWS:         # qui en a toujours un
            r = subprocess.run([*LAUNCH, str(folder / f"fichiers{EXE}"), "fenetre"], capture_output=True, text=True, env=env | {"SDL_VIDEO_DRIVER": "absent", "DISPLAY": ":absent"})
            check("sans écran", re.compile("panne : impossible d'ouvrir une fenêtre : .+ ; ce programme a-t-il un écran \\?\n"), r.stdout + r.stderr)
        if asks("choix"):
            (real_choice_tests if IS_WINDOWS else choice_tests)(env, folder)
        if asks("images"):
            image_tests(ask, folder)
        if asks("textes"):
            text_tests(ask, folder)
        prepare_sounds(env, folder)
        if asks("sons"):
            sound_tests(ask, folder)
        if asks("taches"):
            task_tests([gallop, "build", *options], env, folder)
        ask.env = env
        if asks("memoire"):
            (folder / "police00.ttf").write_bytes(font())
            memory_test(ask, folder)
        if asks("absents") and not IS_WINDOWS:
            missing_tests(env, folder)
    print(f"fenêtres : {count - len(failures)}/{count} vérifications")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
