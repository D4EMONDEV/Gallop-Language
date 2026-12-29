#!/usr/bin/env python3
"""Les conseils de « gallop check » disent-ils vrai ?

usage : python3 tests/conseils.py COMPILATEUR [nombre de changements] [graine]

1. Aucun n'est faux. On les suit tous, dans chaque programme du dépôt : « var » devient « let », l'import disparaît, la variable s'appelle « _ ».
   Le programme doit rester correct, et ceux de tests/ok afficher la même chose.
2. Aucun n'est oublié. On ajoute au hasard une variable que rien ne lit, un « var » inutile ou un import inutile à un programme : il doit le
   signaler, là où il est, et rien d'autre de plus.
"""
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from cadres import cadres

ROOT = Path(__file__).resolve().parent.parent
GALLOP = str(Path(sys.argv[1]).resolve())
COUNT = int(sys.argv[2]) if len(sys.argv) > 2 else 300
SEED = int(sys.argv[3]) if len(sys.argv) > 3 else 1
ENV = dict(os.environ, NO_COLOR="1", LC_ALL="C.UTF-8")
WORKERS = min(6, os.cpu_count() or 1)
ADVICE = re.compile(r"« [^»]+ » (ne change jamais|reçoit des valeurs)|Tu ne te sers jamais de « |Tu importes « ")


def advice_of(folder, main):
    """Le code de fin, et chaque conseil : son texte, son fichier, sa ligne et sa colonne."""
    done = subprocess.run([GALLOP, "check", str(main)], cwd=folder, env=ENV, capture_output=True, text=True, timeout=60)
    return done.returncode, [(t, p, l, c) for title, p, l, c, t in cadres(done.stderr) if title != "Erreur" and ADVICE.match(t)], done.stderr


def follow(folder, advice):
    """Suit ces conseils, du dernier au premier de chaque fichier. Renvoie combien l'ont été."""
    count = 0
    for path in {p for _, p, _, _ in advice}:
        assert folder.resolve() in (folder / path).resolve().parents, f"« {path} » n'est pas dans la copie"
        lines = (folder / path).read_text().split("\n")
        for text, _, row, column in sorted((a for a in advice if a[1] == path), key=lambda a: a[2:], reverse=True):
            line, name = lines[row - 1], re.search("« ([^»]+) »", text)[1]
            before, after = line[:column - 1], line[column - 1:]
            assert after.startswith(name), f"{path}:{row}:{column} ne montre pas « {name} »"
            if text.startswith("Tu importes"):
                rest = after[len(name):].lstrip()
                assert before.endswith("import ") and rest.startswith(";"), line
                lines[row - 1] = before[:-7] + rest[1:]
            elif "ne change jamais" in text:
                assert re.search(r"\bvar\s+$", before), line
                lines[row - 1] = re.sub(r"var(\s+)$", r"let\1", before) + after
            elif text.startswith("Tu ne te sers jamais"):
                lines[row - 1] = re.sub(r"\bvar(\s+)$", r"let\1", before) + "_" + after[len(name):]
            else:
                continue        # des affectations seraient aussi à retirer
            count += 1
        (folder / path).write_text("\n".join(lines))
    return count


def programs(folder):
    ok = sorted((folder / "tests/ok").glob("*.gp"))
    others = [p for name in ("examples", "tests/essais", "tests/panique", "benchmarks") for p in sorted((folder / name).glob("**/*.gp"))]
    return ok + others + [folder / "compiler/gallop.gp", folder / "compiler/tests.gp"] + sorted((folder / "tests").glob("*.gp")) + sorted((folder / "applications").glob("*/*.gp"))


def answer(folder, main):
    """Ce qu'affiche un programme de tests/ok qui se lance sans rien d'autre."""
    beside = [main.with_suffix(e) for e in (".in", ".args", ".code", ".err")]
    if main.parent.name != "ok" or any(b.exists() for b in beside):
        return None
    done = subprocess.run([GALLOP, "run", "--leak-check", str(main)], cwd=folder / "tests", env=ENV, capture_output=True, stdin=subprocess.DEVNULL, timeout=60)
    return done.returncode, done.stdout, done.stderr


def check_followed(folder, main):
    """« _ » peut manquer deux fois dans un même bloc, et retirer un nom en libère parfois un autre : on recommence."""
    relative = main.relative_to(folder)
    code, advice, text = advice_of(folder, relative)
    if code != 0 or not advice:
        return 0, 0, None
    with tempfile.TemporaryDirectory(prefix="gallop-conseils-") as place:
        copy = Path(place)
        top = relative.parts[0]
        shutil.copytree(folder / top, copy / top, symlinks=True)
        if top in ("tests", "applications"):        # qui se servent de ces fichiers
            shutil.copytree(folder / "compiler", copy / "compiler")
        before = answer(copy, copy / relative)
        count = follow(copy, advice)
        code, left, text = advice_of(copy, relative)
        if any(title == "Erreur" and not t.startswith("« _ » est déjà déclaré") for title, _, _, _, t in cadres(text)):
            return count, 0, f"{relative} : conseils suivis, le programme est refusé\n{text[:1500]}"
        same = [a[0] for a in left if (a[0], a[1]) in {(b[0], b[1]) for b in advice} and "reçoit" not in a[0]]
        if code == 0 and same:
            return count, 0, f"{relative} : conseil suivi, mais toujours donné : {same[:3]}"
        after = answer(copy, copy / relative) if code == 0 else None
        if before is not None and after is not None and before != after:
            return count, 1, f"{relative} : conseils suivis, le programme n'affiche plus la même chose\n{after[1][-300:]}\n{after[2][-300:]}"
        return count, 1 if after else 0, None


DECLARED = re.compile(r"^( *)let (\w+)(: [^=\n]+)? = [^\n]*;$", re.M)


def is_field(text, m):
    """Cette déclaration est-elle dans un type, et non dans une méthode ? Celle qui la contient est la première, au-dessus, moins en retrait."""
    if m[1] == "":
        return True
    for line in reversed(text[:m.start()].split("\n")):
        if line.strip() and len(line) - len(line.lstrip()) < len(m[1]):
            return re.match(r"\s*((private|abstract) )*(class|struct|enum|interface|exception|extern)\b", line) is not None
    return True


def check_added(folder, mains, number):
    """Ajoute une chose inutile à l'un de ces programmes : est-elle signalée ?"""
    rnd = random.Random(f"{SEED}:{number}")
    main = rnd.choice(mains)
    text = main.read_text()
    places = [m for m in DECLARED.finditer(text) if not is_field(text, m) and "=>" not in m[0]]
    if not places:
        return 0, None
    relative = main.relative_to(folder)
    code, known, _ = advice_of(folder, relative)
    if code != 0:
        return 0, None
    m = rnd.choice(places)
    row = text.count("\n", 0, m.start()) + 1
    way = rnd.choice(["lue", "affectée", "var", "import"])
    if way == "lue":
        new, wanted, at = text[:m.start()] + f"{m[1]}let inutile = {rnd.choice(['1', chr(34) + 'a' + chr(34), '[1, 2]', '2.5'])};\n" + text[m.start():], "Tu ne te sers jamais de « inutile ».", (row, len(m[1]) + 5)
    elif way == "affectée":
        new, wanted, at = text[:m.start()] + f"{m[1]}var inutile = 1; inutile = 2; inutile += 3; inutile++;\n" + text[m.start():], "« inutile » reçoit des valeurs", (row, len(m[1]) + 5)
    elif way == "var":
        new, wanted, at = text[:m.start()] + m[1] + "var" + text[m.start() + len(m[1]) + 3:], (f"« {m[2]} » ne change jamais.", f"Tu ne te sers jamais de « {m[2]} »."), (row, len(m[1]) + 5)
    else:
        new, wanted, at = "import inutile_ici;\n" + text, "Tu importes « inutile_ici »", (1, 8)
    with tempfile.TemporaryDirectory(prefix="gallop-conseils-") as place:
        copy = Path(place) / "essai"
        shutil.copytree(main.parent, copy, symlinks=True)
        (copy / main.name).write_text(new)
        (copy / "inutile_ici.gp").write_text("method jamais_appelee() { }\n")
        code, found, errors = advice_of(copy, Path(main.name))
    if code != 0:
        # Une règle du langage l'interdit parfois ici, comme une variable après la fin du bloc, ou une fonction qui verrait changer ce « var ».
        return 0, None if way == "var" else f"{number} {relative} : {way} : refusé\n{errors[:600]}"
    if not any(t.startswith(wanted) and p == main.name and (l, c) == at for t, p, l, c in found):
        return 0, f"{number} {relative}:{row} : {way} : rien n'est dit de « {m[2]} »"
    if len(found) - len(known) not in (0, 1):
        return 0, f"{number} {relative}:{row} : {way} : {len(found)} conseils au lieu de {len(known) + 1}"
    return 1, None


def main():
    folder = ROOT
    failures = []
    with ThreadPoolExecutor(WORKERS) as pool:
        mains = programs(folder)
        followed = list(pool.map(lambda p: check_followed(folder, p), mains))
        failures += [f for _, _, f in followed if f]
        print(f"conseils suivis : {sum(n for n, _, _ in followed)}, dans {sum(n > 0 for n, _, _ in followed)} programmes sur {len(mains)} ; relancés : {sum(r for _, r, _ in followed)}")
        small = [p for p in mains if p.parent.name in ("ok", "examples") and p.stat().st_size < 60000]
        added = list(pool.map(lambda n: check_added(folder, small, n), range(COUNT)))
        failures += [f for _, f in added if f]
        print(f"choses inutiles ajoutées, et signalées : {sum(n for n, _ in added)}")
    for f in failures[:20]:
        print("ÉCHEC", f)
    print(f"conseils : {'aucun défaut' if not failures else f'{len(failures)} défauts'}")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
