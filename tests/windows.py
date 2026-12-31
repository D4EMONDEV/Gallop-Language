#!/usr/bin/env python3
"""Les programmes de tests/ok et de tests/panique, faits pour Windows et lancés par Wine, ou par un vrai Windows : ils doivent afficher la même
chose que sous Linux, et rendre toute leur mémoire.

  python3 tests/windows.py ./gallop [mot...]     seulement ceux dont le nom contient l'un de ces mots ; sous Windows, avec gallop.exe

Il faut Wine, ou une commande qui le remplace, donnée par WINE. Ceux qui parlent à Linux ont leur pendant dans tests/windows ; un programme qui se
sert d'un fichier C, ou d'une bibliothèque sans dire comment Windows la nomme, est sauté.
"""
import os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from cadres import a_plat, cadres
from systeme import ON_WINDOWS, WINE, refused, runs_windows, skipped

ROOT = Path(__file__).resolve().parent.parent
# Wine 10 s'arrête s'il trouve TMPDIR ; et HOME, que Windows n'a pas, vient du terminal de git.
ENVIRONMENT = {k: v for k, v in os.environ.items() if k != "TMPDIR" and not (ON_WINDOWS and k == "HOME")}
# Ce qui n'existe que sous Linux, et dont ces programmes se servent.
LINUX = {
    "chemin_debut": "la racine", "corbeille": "sh", "dossier_provisoire": "sh", "dossiers": "ln", "dossiers_entiers": "sh", "executable": "sh",
    "heure": "date", "liens_droits_dates": "ln", "octets": "mkfifo", "systeme": "sh", "taches_copies": "/etc", "taches_hasard": "/proc", "taches_programmes": "sh",
}
# Une fonction qui manque à une DLL : sous Windows, Gallop lit cette DLL, et le dit donc sans attendre que le programme démarre.
SOONER = {"dll_sans_nom": "n'existe pas dans « kernel32.dll »"}


def expected(source, end):
    file = source.with_suffix(end)
    return file.read_bytes() if file.exists() else None


def run(gallop, source, folder):
    """None si tout va bien, sinon ce qui ne va pas ; « saut » s'il ne peut pas être fait pour Windows."""
    name = source.stem
    folder = folder / source.parent.name
    folder.mkdir(exist_ok=True)
    if name in LINUX and source.parent.name == "ok":
        return "saut"
    exe = folder / f"{name}.exe"
    made = subprocess.run([gallop, "build", "--windows", "--leak-check", source, "-o", exe], capture_output=True)
    if made.returncode != 0:
        said = made.stderr.decode()
        if ON_WINDOWS and name in SOONER and SOONER[name] in a_plat(said):
            return None
        return "saut" if "est une bibliothèque de Linux" in a_plat(said) or "ne peut pas se servir d'un fichier C" in a_plat(said) else said
    if problem := refused(exe):
        return problem
    own = folder / name
    own.mkdir()
    args = [a.replace("$TMP", str(own)).replace("$EXE", str(exe)) for a in (expected(source, ".args") or b"").decode().splitlines()]
    # 60 secondes : Wine est lent à lancer des tâches quand la machine est occupée.
    # Dans des fichiers : le service de Wine, que lance le premier programme, garderait un tube ouvert après lui.
    out, err = folder / f"{name}.sortie", folder / f"{name}.erreurs"
    # Un signal de Linux, que ne verrait pas un programme de Windows : c'est Wine qui tombe, une fois sur quelques milliers, quand un fil finit en
    # même temps que le programme. Un programme en C de dix lignes le fait aussi. Tombé deux fois, ce ne serait plus un hasard.
    try:
        for _ in range(2):
            with out.open("wb") as o, err.open("wb") as e:
                done = subprocess.run([*WINE, exe, *args], cwd=ROOT / "tests", input=expected(source, ".in") or b"", stdout=o, stderr=e, timeout=60, env=ENVIRONMENT)
            if done.returncode >= 0 or os.name == "nt":
                break
    except subprocess.TimeoutExpired:
        return "ne finit pas"
    except OSError as error:
        return f"Windows ne veut pas le lancer : {error}"
    done.stdout, done.stderr = out.read_bytes(), err.read_bytes()
    problems = []
    is_panic = source.parent.name == "panique" or source.parent.name == "windows" and "//! " in source.read_text()
    code = int((expected(source, ".code") or (b"101" if is_panic else b"0")).decode())
    told = [f"{path.split('/')[-1]}:{row} {text}".replace(f"{ROOT.as_posix()}/", "") for _, path, row, _, text in cadres(done.stderr.decode(errors="replace"))]
    for line in source.read_text().splitlines():
        wanted = re.sub(r"(\.gp:\d+):\d+", r"\1", line.partition("//! ")[2])      # un exécutable ne donne que la ligne
        if is_panic and not any(wanted in t for t in told):
            problems.append(f"il devait dire « {wanted} », et a dit :\n{done.stderr.decode(errors='replace')[:600]}")
    if b"fuite m" in done.stderr:
        problems.append(done.stderr.decode()[-300:])
    if done.returncode != code:
        problems.append(f"code {done.returncode} au lieu de {code}\n{done.stderr.decode(errors='replace')[:600]}")
    for end, got in [(".out", done.stdout), (".err", done.stderr)]:
        wanted = expected(source, end)
        if wanted is None or got == wanted:
            continue
        a, b = wanted.decode().splitlines(), got.decode(errors="replace").splitlines()
        i = next((i for i in range(min(len(a), len(b))) if a[i] != b[i]), min(len(a), len(b)))
        problems.append(f"{end}, ligne {i + 1} :\n  attendu : {(a + ['(fin)'])[i][:200]}\n  obtenu  : {(b + ['(fin)'])[i][:200]}")
    exe.unlink()
    return "\n".join(problems) or None


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    if not runs_windows():
        return skipped("windows : sauté, Wine n'est pas installé")
    gallop = Path(sys.argv[1]).resolve()
    sources = [s for d in ["windows", "ok", "panique"] for s in sorted((ROOT / "tests" / d).glob("*.gp")) if not sys.argv[2:] or any(w in s.stem for w in sys.argv[2:])]
    with tempfile.TemporaryDirectory(prefix="gallop-windows-", dir=os.environ.get("TMPDIR")) as folder, ThreadPoolExecutor(6) as pool:
        results = list(pool.map(lambda s: run(gallop, s, Path(folder)), sources))
    failed = [(s, r) for s, r in zip(sources, results) if r not in (None, "saut")]
    for s, r in failed:
        print(f"✗ {s.parent.name}/{s.stem}\n    " + r.replace("\n", "\n    "))
    print(f"windows : {results.count(None)}/{len(results) - results.count('saut')} programmes, {results.count('saut')} sautés")
    sys.exit(1 if failed else 0)


main()
