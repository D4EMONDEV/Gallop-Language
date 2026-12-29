#!/usr/bin/env python3
"""Compare chaque programme de tests/ok et de tests/panique, fait pour x86-64 et pour ARM64 : les deux doivent afficher et renvoyer la même chose.

    python3 tests/arm64.py ./gallop [--debug] [filtre] [k/n]

Celui pour ARM64 est lancé par QEMU, qui imite ce processeur : la variable GALLOP_QEMU dit où il est, sinon c'est « qemu-aarch64 ». k/n n'essaie qu'un
programme sur n. Ceux qui se servent de la bibliothèque du C demandent aussi :
  QEMU_LD_PREFIX   le dossier qui contient lib/ld-linux-aarch64.so.1, comme /usr/aarch64-linux-gnu
  GALLOP_ARM_CC    un compilateur C pour ARM64, comme aarch64-linux-gnu-gcc
Sans eux, ces programmes sont comptés à part.

Sur un vrai ordinateur ARM64, « make test » vérifie bien plus : QEMU ne montre pas dans quel ordre deux processeurs voient ce que fait l'autre.
"""
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent
QEMU = os.environ.get("GALLOP_QEMU") or shutil.which("qemu-aarch64")
PREFIX, CC = os.environ.get("QEMU_LD_PREFIX"), os.environ.get("GALLOP_ARM_CC")
LOADER = b"/lib/ld-linux-aarch64.so.1"
# Ceux-ci regardent ce que QEMU ne montre pas comme un vrai ordinateur : ils se relancent par /proc, mesurent leur mémoire, ou partent du dossier « / ».
APART = {"ok/corbeille", "ok/dossier_provisoire", "ok/taches_memoire", "ok/chemin_debut", "ok/dossiers"}


class Alone(Exception):
    """Ce programme demande la bibliothèque du C pour ARM64, que l'on n'a pas."""


def content(path):
    return path.read_bytes() if path.exists() else b""


# Ce que fait ce programme : son code de fin, ce qu'il affiche, et ses messages d'erreur.
def outcome(gallop, options, source, is_arm):
    with tempfile.TemporaryDirectory(prefix="gallop-arm64-") as folder:
        base = Path(folder)
        for name in ("provisoire", "maison"):
            (base / name).mkdir()
        env = {k: v for k, v in os.environ.items() if not k.startswith("XDG") and k != "QEMU_LD_PREFIX"}
        env |= {"NO_COLOR": "1", "LC_ALL": "C.UTF-8", "TMPDIR": str(base / "provisoire"), "HOME": str(base / "maison"), "SDL_VIDEO_DRIVER": "dummy",
                "SDL_AUDIO_DRIVER": "dummy"}
        if is_arm and CC:
            env["GALLOP_CC"] = CC
        exe = base / "x"
        relative = source.relative_to(ROOT)
        leaks = [] if relative.parts[0] == "panique" else ["--leak-check"]
        uses_c = is_arm and not CC and re.search(rb'extern "[^"]+\.[ch]"', content(source))
        if uses_c:
            raise Alone
        built = subprocess.run([gallop, "build", *(["--arm64"] if is_arm else []), *options, *leaks, str(relative), "-o", str(exe)], cwd=ROOT, env=env,
                               capture_output=True, timeout=60)
        if built.returncode:
            return "refusé", built.returncode, built.stderr.decode(errors="replace")
        if is_arm and not PREFIX and LOADER in exe.read_bytes()[:65536]:
            raise Alone
        if is_arm and PREFIX:
            env["QEMU_LD_PREFIX"] = PREFIX
        args = [a.replace("$TMP", str(base / "provisoire")) for a in content(source.with_suffix(".args")).decode().splitlines()]
        try:
            done = subprocess.run([*([QEMU] if is_arm else []), str(exe), *args], cwd=ROOT, env=env, input=content(source.with_suffix(".in")),
                                  capture_output=True, timeout=60)
        except subprocess.TimeoutExpired:
            return "trop long", 0, ""
        return done.returncode, *(t.decode(errors="replace").replace(folder, "DOSSIER") for t in (done.stdout, done.stderr))


# Ce qui diffère ; None si rien ne diffère, et « seul » s'il lui faut la bibliothèque du C.
def compare(gallop, options, source):
    try:
        there = outcome(gallop, options, source, True)
    except Alone:
        return "seul"
    here = outcome(gallop, options, source, False)
    if here == there:
        return None
    if here[0] != there[0]:
        return f"code {here[0]} avec x86-64, {there[0]} avec ARM64\n{there[2][:600]}"
    kind = 1 if here[1] != there[1] else 2
    a, b = here[kind].split("\n"), there[kind].split("\n")
    line = next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
    return f"ligne {line + 1}\n    x86-64 : {''.join(a[line:line + 1])}\n    ARM64  : {''.join(b[line:line + 1])}"


def main():
    for s in (signal.SIGINT, signal.SIGQUIT):       # ignorés d'avance, QEMU ne les montrerait pas aux programmes
        signal.signal(s, signal.SIG_DFL)
    if not QEMU:
        print("arm64 : « qemu-aarch64 » n'est pas installé, rien n'est vérifié")
        return 1 if os.environ.get("TOUT_VERIFIER") else 0
    gallop = os.path.abspath(sys.argv[1])
    words = sys.argv[2:]
    options = [w for w in words if w == "--debug"]
    part = next((w for w in words if re.fullmatch(r"\d+/\d+", w)), "0/1")
    wanted = next((w for w in words if w not in options and w != part), "")
    every = sorted([*(ROOT / "ok").glob("*.gp"), *(ROOT / "panique").glob("*.gp")])
    every = [p for p in every if wanted in str(p) and str(p.relative_to(ROOT).with_suffix("")) not in APART]
    k, n = map(int, part.split("/"))
    every = every[k::n]
    with ThreadPoolExecutor(int(os.environ.get("N", "6"))) as pool:
        found = list(zip(every, pool.map(lambda p: compare(gallop, options, p), every)))
    alone = sum(1 for _, what in found if what == "seul")
    faults = [(p, what) for p, what in found if what not in (None, "seul")]
    for p, what in faults:
        print(f"ÉCHEC {p.relative_to(ROOT)} : {what}")
    print(f"arm64{' --debug' if options else ''} : {len(every) - alone} programmes comparés, {len(faults) or 'aucune'} différence{'s' if len(faults) > 1 else ''}"
          + (f" ; {alone} sans la bibliothèque du C" if alone else ""))
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
