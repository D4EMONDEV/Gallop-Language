#!/usr/bin/env python3
"""Des méthodes qui s'appellent sans fin : le programme doit s'arrêter tout de suite, dire laquelle et à quelle ligne, quelle que soit la place que
prend chaque appel, dans le programme comme dans une tâche.

  python3 tests/recursions.py ./gallop [--windows] [--debug]

Avec --windows, les programmes sont faits pour Windows, et lancés par Wine ou par un vrai Windows. Wine 10 oublie la place qu'un programme demande de
garder pour cela, au bout de sa pile : il l'arrête alors sans le prévenir, ou reste bloqué. Un programme en C y a le même sort. Seuls les plus petits
appels, hors d'une tâche, y sont donc essayés.
"""
import os, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from cadres import a_plat
from systeme import ON_WINDOWS, WINE, runs_windows, skipped

IS_WINDOWS = "--windows" in sys.argv
LAUNCH = WINE if IS_WINDOWS else []
OPTIONS = [o for o in ("--windows", "--debug") if o in sys.argv]
SIZES = [0, 3, 40, 500, 2_000, 9_000, 16_384]      # le nombre de cases d'un tableau rangé dans la pile, à chaque appel

# Comment on y arrive.
PLACES = {
    "directe": "println(descend(1));",
    "tâche": "println(start(() => descend(1)).wait());",
    "tâche d'une tâche": "println(start(() => start(() => descend(1)).wait()).wait());",
    "à plusieurs": "println((1..8).parallelMap(n => descend(n)));",
    "après une première": 'let vide = start(() => 1).wait(); println(start(() => descend(vide)).wait());',
}
# Ce qu'elle fait à chaque appel : seule, à deux, ou avec un objet à rendre.
KINDS = {
    "seule": "method(int) descend(n: int) {{ {here} return descend(n + 1) + {use}; }}",
    "à deux": "method(int) descend(n: int) {{ {here} return monte(n + 1) + {use}; }} method(int) monte(n: int) {{ return descend(n * 2 % 1000) + 1; }}",
    "avec un texte": 'method(int) descend(n: int) {{ {here} let mot = "n${{n}}"; return descend(n + 1) + mot.length + {use}; }}',
}


def program(kind, size, place):
    here = f"var t: int[{size}] = [n; {size}]; t[n % {size}] = n;" if size else ""
    return KINDS[kind].format(here=here, use=f"t[(n + 1) % {size}]" if size else "1") + f'\nmethod main() {{\n    println("avant");\n    {PLACES[place]}\n}}\n'


def attempt(gallop, folder, name, source):
    """None si tout va bien, sinon ce qui ne va pas."""
    file = folder / f"p{abs(hash(name))}.gp"
    file.write_text(source)
    exe = file.with_suffix(".exe")
    made = subprocess.run([gallop, "build", *OPTIONS, str(file), "-o", str(exe)], capture_output=True)
    if made.returncode != 0:
        return made.stderr.decode()
    # Dans des fichiers : le service de Wine garderait un tube ouvert.
    with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
        env = {k: v for k, v in os.environ.items() if k != "TMPDIR"} | {"NO_COLOR": "1"}
        try:
            code = subprocess.run([*LAUNCH, str(exe)], stdin=subprocess.DEVNULL, stdout=out, stderr=err, timeout=40, env=env).returncode
        except subprocess.TimeoutExpired:
            code = "ne finit pas"
        out.seek(0), err.seek(0)
        out, err = out.read().decode(errors="replace"), a_plat(err.read().decode(errors="replace"))
    exe.unlink()
    if code == 101 and out == "avant\n" and f"{file.name}:1 :" in err.replace(":1:", ":1 :") and "s'appelle" in err and "trop de fois" in err:
        return None
    return f"code {code}, sortie {out[:200]!r}, erreurs {err[:400]!r}"


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    if IS_WINDOWS and not runs_windows():
        return skipped("récursions : sautées, Wine n'est pas installé")
    gallop = str(Path(sys.argv[1]).resolve())
    is_wine = IS_WINDOWS and not ON_WINDOWS
    places = ["directe"] if is_wine else PLACES
    sizes = SIZES[:3] if is_wine else SIZES
    jobs = [(f"{kind}, {size} cases, {place}", program(kind, size, place)) for kind in KINDS for size in sizes for place in places]
    with tempfile.TemporaryDirectory(prefix="gallop-recursions-") as folder, ThreadPoolExecutor(min(os.cpu_count() or 2, 6)) as pool:
        found = list(pool.map(lambda job: attempt(gallop, Path(folder), *job), jobs))
    for (name, source), problem in zip(jobs, found):
        if problem:
            print(f"✗ {name}\n    {problem}\n    " + source.replace("\n", "\n    "))
    bad = sum(p is not None for p in found)
    print(f"récursions : {len(jobs) - bad}/{len(jobs)} s'arrêtent bien")
    sys.exit(1 if bad else 0)


main()
