#!/usr/bin/env python3
"""Ce que gdb montre d'un programme fait avec « --debug » : les noms, les lignes, les variables et leurs valeurs.

    python3 tests/debogage.py ./gallop [--ecrire] [n]

Les programmes de tests/debogage sont suivis pas à pas, et ce qu'affiche gdb est comparé au fichier .out (--ecrire le remplace). Ensuite, chaque programme de
tests/ok avance de n pas (25 sans autre indication), en montrant ses variables à chacun : gdb ne doit jamais se plaindre.
"""
import os, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from systeme import skipped

ROOT = Path(__file__).resolve().parent.parent
gallop = str(Path(sys.argv[1]).resolve())
only = {a.split("=")[1] for a in sys.argv if a.startswith("--seul=")}
steps = next((int(a) for a in sys.argv[2:] if a.isdigit()), 25)
if shutil.which("gdb") is None:
    skipped("débogage : gdb n'est pas installé, rien n'est vérifié")
    sys.exit(0)

# gdb sans les réglages de l'ordinateur, sans réseau, et sans fenêtre.
SETTINGS = ["set debuginfod enabled off", "set pagination off", "set confirm off", "set width 0", "set style enabled off", "set print address on"]
env = os.environ | {"LC_ALL": "C.UTF-8", "SDL_VIDEO_DRIVER": "dummy", "SDL_AUDIO_DRIVER": "dummy", "NO_COLOR": "1"}


def debug(program, commands, folder, timeout):
    """Ce qu'affiche gdb, et s'il a fallu l'arrêter : il avance instruction par instruction dans une ligne où tourne une longue boucle."""
    script = folder / "commandes.gdb"
    script.write_text("\n".join(SETTINGS + commands) + "\n")
    try:
        # Un programme arrêté en route laisse son dossier provisoire : il sera dans celui-ci, qui s'efface.
        r = subprocess.run(["gdb", "-nx", "-q", "-batch", "-x", str(script), str(program)], cwd=folder, env=env | {"TMPDIR": str(folder)}, stdin=subprocess.DEVNULL,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        return r.stdout.decode(errors="replace"), False
    except subprocess.TimeoutExpired as e:
        return (e.stdout or b"").decode(errors="replace"), True


def build(source, target):
    r = subprocess.run([gallop, "build", "--debug", str(source), "-o", str(target)], cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    return None if r.returncode == 0 else r.stdout.decode(errors="replace")


failures = 0
cut = []


def failure(name, text):
    global failures
    failures += 1
    print(f"ÉCHEC {name}\n    " + "\n    ".join(text.strip().split("\n")[:12]))


with tempfile.TemporaryDirectory(prefix="gallop-gdb-") as t:
    base = Path(t)
    exact = sorted((ROOT / "tests/debogage").glob("*.gdb"))
    for script in exact:
        source = script.with_suffix(".gp")
        program = base / source.stem
        problem = build(source, program)
        if problem:
            failure(script.name, problem)
            continue
        shown, is_cut = debug(program, script.read_text().split("\n"), base, 60)
        shown = re.sub(r"0x[0-9a-f]{3,}", "0x…", shown).replace(str(ROOT) + "/", "").replace(str(ROOT), "").replace(str(base) + "/", "")
        shown = re.sub(r"(process|Thread) [0-9x…]+( \(LWP \d+\))?", r"\1 …", shown)
        shown = "\n".join(l for l in shown.split("\n") if "libthread_db" not in l and "Using host" not in l)
        expected = script.with_suffix(".out")
        if "--ecrire" in sys.argv:
            expected.write_text(shown)
        elif expected.read_text() != shown:
            old, new = expected.read_text().split("\n"), shown.split("\n")
            i = next((i for i, (a, b) in enumerate(zip(old, new)) if a != b), min(len(old), len(new)))
            failure(script.name, f"ligne {i + 1}, attendu :\n{old[i:i + 1]}\nreçu :\n{new[i:i + 1]}")

    # Des défauts que gdb annonce lui-même, ou une variable qu'il ne sait pas lire.
    complaint = re.compile(r"internal-error|DWARF|dwarf|warning:|Cannot access memory|cannot|Error in sourced|<error|No line number|corrupt|incomplete type|in \?\? \(")

    def walk(source):
        name = str(source.relative_to(ROOT / "tests"))
        folder = base / ("pas-" + source.stem)
        folder.mkdir()
        problem = build(source, folder / "programme")
        if problem:
            return name, problem
        tables = subprocess.run(["readelf", "-S", "-s", "--debug-dump=info,abbrev,decodedline,frames", str(folder / "programme")], stdout=subprocess.DEVNULL,
                                stderr=subprocess.PIPE).stderr.decode(errors="replace")
        tables = "\n".join(l for l in tables.split("\n") if ".dynamic" not in l)       # cette partie est là, mais readelf voudrait aussi son nom
        if tables.strip():
            return name, "readelf : " + tables
        given = source.with_suffix(".in")
        run = "run" + (f" < '{given}'" if given.exists() else "") + " > /dev/null 2>&1"
        commands = ["set print elements 40", "set max-value-size unlimited", "break main", run]
        commands += ["python", "import gdb", f"for i in range({steps}):", "    try:", "        gdb.selected_frame()", "    except gdb.error:", "        break",
                     "    gdb.execute('info args'); gdb.execute('info locals')", "    if gdb.selected_frame().older() is not None: gdb.execute('bt 3')",
                     "    gdb.execute('step' if i % 3 else 'next')", "end"]
        shown, is_cut = debug(folder / "programme", commands, folder, 10)
        bad = [l for l in shown.split("\n") if complaint.search(l)]
        if bad:
            return name, "\n".join(bad)
        if "Breakpoint 1, " not in shown:
            return name, "gdb ne s'est pas arrêté dans main :\n" + shown[-400:]
        shutil.rmtree(folder)
        cut.append(name) if is_cut else None
        return name, None

    sources = [s for s in sorted((ROOT / "tests/ok").glob("*.gp")) if not only or s.stem in only]
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        for name, problem in pool.map(walk, sources):
            if problem:
                failure(name, problem)
    total = len(exact) + len(sources)
print(f"débogage : {total - failures}/{total} programmes" + (f", dont {len(cut)} suivis pendant 10 secondes seulement" if cut else ""))
sys.exit(1 if failures else 0)
