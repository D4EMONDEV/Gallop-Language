"""Vérifie ce que --leak-check dit des objets qui se retiennent en rond.

    python3 tests/hasard_fuites.py COMPILATEUR [nombre] [graine]

Chaque programme crée des objets et les relie au hasard, par des champs, des tableaux, des dictionnaires, des struct et des fonctions. On calcule
ici lesquels ne peuvent pas disparaître, et l'on vérifie que Gallop en annonce autant, que chaque rond annoncé existe, et que suivre ses conseils,
l'un après l'autre, finit par ne plus rien laisser.
"""
import collections
import concurrent.futures
import os
import random
import re
import subprocess
import sys
import tempfile
from pathlib import Path

NAMES = ["Alpha", "Beta", "Gamma", "Delta"]
# Pour chaque façon de retenir : la déclaration, le code qui relie « a » à « b », et comment elle se lit dans l'explication.
WAYS = {
    "champ": ("var {f}: {t}? = null;", "{a}.{f} = {b};", ".{f}"),
    "tableau": ("let {f}: {t}[] = [];", "{a}.{f}.push({b});", ".{f}[...]"),
    "fixe": ("var {f}: {t}?[2] = [null; 2];", "{a}.{f}[1] = {b};", ".{f}[...]"),
    "dictionnaire": ("let {f}: {t}[string] = [];", '{a}.{f}["k${{{a}.{f}.length}}"] = {b};', ".{f}[...]"),
    "cle": ("let {f}: int[{t}] = [];", "{a}.{f}[{b}] = 1;", ".{f}[clé]"),
    "struct": ("var {f}: Lien{t}? = null;", "{a}.{f} = Lien{t} {{ vers: {b}, poids: 2 }};", ".{f}.vers"),
    "enum": ("var {f}: Cas{t} = Cas{t}.Vide;", "{a}.{f} = Cas{t}.Plein(3, {b});", None),
    "fonction": ("var {f}: () => int = () => 0;", "{a}.{f} = () => {b}.n;", None),
}
ONE = {"champ", "fixe", "struct", "enum", "fonction"}       # n'en retient qu'un : le suivant prend sa place


def program(r):
    classes = NAMES[:r.randint(1, 4)]
    fields = {c: [(f"{'abcd'[i]}{c[0].lower()}", r.choice(list(WAYS)), r.choice(classes)) for i in range(r.randint(1, 4))] for c in classes}
    objects = [r.choice(classes) for _ in range(r.randint(2, 12))]
    links = []
    for _ in range(r.randint(1, 2 * len(objects))):
        a = r.randrange(len(objects))
        f, way, wanted = r.choice(fields[objects[a]])
        targets = [i for i, c in enumerate(objects) if c == wanted]
        if targets:
            links.append((a, f, way, r.choice(targets)))
    return classes, fields, objects, links


def write(p, weak):
    classes, fields, objects, links = p
    out = []
    for c in classes:
        inside = []
        for f, way, t in fields[c]:
            text = WAYS[way][0].format(f=f, t=t)
            inside.append("weak " + text if (c, f) in weak else text)
        out.append(f"class {c} {{ let n: int; {' '.join(inside)} }}")
        out.append(f"struct Lien{c} {{ {'weak var' if ('Lien' + c) in weak else ''} vers: {c}?; poids: int; }}")
        out.append(f"enum Cas{c} {{ Vide, Plein(n: int, qui: {c}) }}")
    out.append("method main() {")
    out += [f"    let o{i} = {c} {{ n: {i} }};" for i, c in enumerate(objects)]
    out += ["    " + WAYS[way][1].format(a=f"o{a}", b=f"o{b}", f=f, t=objects[b]) for a, f, way, b in links]
    return "\n".join(out + ["}"]) + "\n"


def lost(p, weak):
    """Les objets qu'un rond retient, et qui retient qui."""
    classes, fields, objects, links = p
    held = collections.defaultdict(dict)
    for i, (a, f, way, b) in enumerate(links):
        held[a][(f, way, 0 if way in ONE else b)] = b
    edges = {a: {(f, way, b) for (f, way, _), b in e.items() if (objects[a], f) not in weak} for a, e in held.items()}
    count = collections.Counter(b for e in edges.values() for _, _, b in e)
    waiting = [i for i in range(len(objects)) if count[i] == 0]
    gone = set()
    while waiting:
        i = waiting.pop()
        gone.add(i)
        for _, _, b in edges.get(i, ()):
            count[b] -= 1
            if count[b] == 0:
                waiting.append(b)
    return [i for i in range(len(objects)) if i not in gone], edges


def step_text(objects, a, f, way):
    c = objects[a]
    return {"enum": f"{c}.{f} → CasX.Plein.qui", "fonction": f"{c}.{f} → fonction"}.get(way) or c + WAYS[way][2].format(f=f)


def exists(steps, last, objects, left, edges):
    """Suivre ces étapes ramène-t-il à l'objet de départ ? « et ainsi de suite » : après un ou plusieurs tours."""
    for start in left:
        here = {start}
        for _ in range(len(left) if "ainsi de suite" in last else 1):
            for s in steps:
                here = {b for a in here for f, way, b in edges.get(a, ()) if b in left and step_text(objects, a, f, way) == s}
            if start in here:
                return True
    return False


def run(compiler, folder, text):
    path = Path(folder, "x.gp")
    path.write_text(text)
    done = subprocess.run([compiler, "run", "--leak-check", "x.gp"], cwd=folder, capture_output=True, text=True, timeout=60)
    return done.returncode, done.stderr


def check(compiler, seed):
    p = program(random.Random(seed))
    classes, fields, objects, _ = p
    weak = set()
    circles = 0
    with tempfile.TemporaryDirectory() as folder:
        while True:
            text = write(p, weak)
            code, errors = run(compiler, folder, text)
            where = f"graine {seed}\n{text}\n{errors}"
            left, edges = lost(p, weak)
            if code != 0:
                return f"ne tourne pas : {where}", 0
            told = {m[2]: int(m[1]) for m in re.finditer(r"fuite mémoire : (\d+) objet\(s\) « (\w+) »", errors)}
            told = {c: n for c, n in told.items() if c in classes}
            if told != dict(collections.Counter(objects[i] for i in left)):
                return f"objets perdus : {left} attendus ; {where}", 0
            if not left:
                return ("rien n'est perdu, mais il dit quelque chose : " + where if errors else None), circles
            if "aucun autre" in errors:
                return f"un objet que rien ne retient : {where}", 0
            found = re.findall(r"^    (\S.*→.*?)(?: \(\d+ fois\))?\n      (.*)$", errors, re.M)
            if not found:
                return f"aucun rond : {where}", 0
            before = len(weak)
            for line, advice in found:
                circles += 1
                line = re.sub(r"Cas\w+\.Plein", "CasX.Plein", re.sub(r"fonction \(x\.gp:\d+\) qui garde « o\d+ »", "fonction", line))
                *steps, last = line.split(" → ")
                joined = []
                for s in steps:
                    if joined and s in ("fonction", "CasX.Plein.qui"):
                        joined[-1] += " → " + s
                    else:
                        joined.append(s)
                if "…" not in line and not exists(joined, last, objects, left, edges):
                    return f"ce rond n'existe pas : {line} ; {where}", 0
                m = re.match(r"« weak var » pour (\w+)\.(\w+)", advice)
                if m:
                    way, t = next((w, t) for f, w, t in fields[m[1]] if f == m[2])
                    if way == "struct":         # la référence est dans la struct
                        fields[m[1]] = [(f, "champ" if f == m[2] else w, t) for f, w, t in fields[m[1]]]
                        for i, (a, f, w, b) in enumerate(p[3]):
                            if objects[a] == m[1] and f == m[2]:
                                p[3][i] = (a, f, "champ", b)
                    elif way != "champ":
                        return f"« {m[2]} » ne peut pas être « weak » : {where}", 0
                    weak.add((m[1], m[2]))
                else:       # vider ce champ
                    c, f = re.match(r"(\w+)\.(\w+)", steps[0]).groups()
                    p[3][:] = [l for l in p[3] if not (objects[l[0]] == c and l[1] == f)]
                    weak.add((c, f, "vide"))
            if len(weak) == before:
                return f"suivre les conseils ne change rien : {where}", 0


def main():
    compiler = os.path.abspath(sys.argv[1])
    number = int(sys.argv[2]) if len(sys.argv) > 2 else 200
    seed = int(sys.argv[3]) if len(sys.argv) > 3 else random.randrange(1 << 30)
    faults = circles = 0
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        for fault, seen in pool.map(lambda s: check(compiler, s), range(seed, seed + number)):
            circles += seen
            if fault:
                faults += 1
                if faults <= 3:
                    print("ÉCHEC", fault)
    print(f"fuites expliquées : {number} programmes à partir de la graine {seed}, {circles} ronds, " + (f"{faults} défauts" if faults else "aucun défaut"))
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
