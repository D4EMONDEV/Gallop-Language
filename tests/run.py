#!/usr/bin/env python3
"""Suite de tests de Gallop.

  tests/ok/X.gp       doit s'exécuter, afficher exactement X.out, sans fuite mémoire ;
                      X.in, s'il existe, est fourni sur l'entrée standard ; X.args donne un
                      argument par ligne, où $TMP est un dossier vide propre au test ; X.err est
                      ce qui doit aller sur la sortie d'erreur, rien s'il n'existe pas
  tests/erreurs/X.gp  doit être refusé ; chaque ligne fautive porte « //! texte attendu »
                      (plusieurs textes séparés par « | »), et aucune autre erreur n'est admise ;
                      les fichiers du dossier X/, que X.gp importe, suivent la même règle
  tests/panique/X.gp  doit s'arrêter avec le code 101 et le message « //! texte »

Usage : run.py COMPILATEUR [--sanitize] [filtre]
"""
import os
import re
import signal
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent
args = [a for a in sys.argv[1:] if a != "--sanitize"]
gallop = str(Path(args[0]).resolve())
pattern = args[1] if len(args) > 1 else ""
env = dict(os.environ, NO_COLOR="1", LC_ALL="C.UTF-8")
if "--sanitize" in sys.argv:
    env["GALLOP_CFLAGS"] = "-g -fsanitize=address,undefined -fno-sanitize-recover=all"


def run(*cmd, stdin=b"", **extra_env):
    p = subprocess.Popen([gallop, *cmd], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env | extra_env,
                         cwd=ROOT, start_new_session=True)
    try:
        out, err = p.communicate(stdin, timeout=60)
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)  # gallop, et le programme qu'il a lancé
        p.wait()
        return "aucun", "", "ne se termine pas\n"
    return p.returncode, out.decode(errors="replace"), err.decode(errors="replace")


def test_ok(path):
    given = path.with_suffix(".in")
    given_args = path.with_suffix(".args")
    with tempfile.TemporaryDirectory() as tmp:
        extra = [a.replace("$TMP", tmp) for a in given_args.read_text().splitlines()] if given_args.exists() else []
        code, out, err = run("run", "--leak-check", str(path), *extra, stdin=given.read_bytes() if given.exists() else b"")
    expected = path.with_suffix(".out").read_text()
    expected_err = path.with_suffix(".err")
    if code or err != (expected_err.read_text() if expected_err.exists() else ""):
        return f"code {code}\n{err}"
    if out != expected:
        return f"sortie inattendue\n--- attendu\n{expected}--- obtenu\n{out}"


def test_error(path):
    expected = []
    for file in [path, *(p for p in path.with_suffix("").rglob("*.gp") if p.is_file())]:
        for n, line in enumerate(file.read_text(errors="replace").split("\n"), 1):
            if "//!" in line:
                expected += [(f"{file.name}:{n}", t.strip()) for t in line.split("//!")[1].split("|")]
    code, _, err = run("check", str(path))
    found = [(f"{Path(f).name}:{l}", m)
             for m, f, l in re.findall(r"^(?:erreur|attention): (.*)\n +--> (.*):(\d+):\d+$", err, re.M)]
    if code != 1:
        return f"code {code} au lieu de 1\n{err}"
    missing = list(expected)
    extra = []
    for line, message in found:
        hit = next((e for e in missing if e[0] == line and e[1] in message), None)
        missing.remove(hit) if hit else extra.append((line, message))
    if missing or extra:
        return f"manquantes : {missing}\nen trop : {extra}"


def test_panic(path):
    expected = re.search(r"//! (.*)", path.read_text()).group(1)
    # Un arrêt sur erreur ne libère pas les objets : ce n'est pas une fuite.
    code, _, err = run("run", str(path), ASAN_OPTIONS="detect_leaks=0")
    if code != 101 or expected not in err:
        return f"code {code}, attendu 101 et « {expected} »\n{err}"


jobs = [(f, p) for d, f in (("ok", test_ok), ("erreurs", test_error), ("panique", test_panic))
        for p in sorted((ROOT / d).glob("*.gp")) if pattern in str(p)]
with ThreadPoolExecutor(os.cpu_count()) as pool:
    results = list(pool.map(lambda j: j[0](j[1]), jobs))
failed = 0
for (_, path), problem in zip(jobs, results):
    if problem:
        failed += 1
        print(f"ÉCHEC {path.relative_to(ROOT)}\n    " + problem.strip().replace("\n", "\n    "))
print(f"{len(jobs) - failed}/{len(jobs)} tests réussis")
sys.exit(failed > 0 or not jobs)
