#!/usr/bin/env python3
"""« valeur ?? return », throw, break et continue, au milieu d'expressions tirées au hasard.

Chaque méthode est écrite deux fois : en une seule expression, puis une étape après l'autre avec « if (x == null) { ... } ». Les deux
doivent afficher la même chose, dans le même ordre, et libérer tous leurs objets.

Usage : hasard_sorties.py GALLOP [nombre de programmes] [graine]
"""
import concurrent.futures
import os
import random
import subprocess
import sys
import tempfile
from pathlib import Path

GALLOP = str(Path(sys.argv[1]).resolve())
COUNT = int(sys.argv[2]) if len(sys.argv) > 2 else 60
SEED = int(sys.argv[3]) if len(sys.argv) > 3 else random.randrange(10**6)
METHODS = 14

START = """
class Objet {
    static var vivants: int = 0;
    let nom: string;
    constructor(nom: string) { this.nom = nom; Objet.vivants += 1; }
    destructor() { Objet.vivants -= 1; }
}
struct Grand { a: string; o: Objet; n: int; }
exception Rate { nom: string; o: Objet; }

method dit(s: string) { println(s); }
method(string) texte(n: int) { dit("t${n}"); return "t${n}"; }
method(string?) texteOu(n: int) { dit("t?${n}"); return if (n % 3 == 0) null else "t${n}"; }
method(int) entier(n: int) { dit("i${n}"); return n * 7; }
method(int?) entierOu(n: int) { dit("i?${n}"); return if (n % 3 == 0) null else n * 5; }
method(Objet) objet(n: int) { dit("o${n}"); return Objet("o${n}"); }
method(Objet?) objetOu(n: int) { dit("o?${n}"); return if (n % 3 == 0) null else Objet("o${n}"); }
method(Grand) grand(n: int) { dit("g${n}"); return Grand { a: "g${n}", o: Objet("g"), n: n }; }
method(Grand?) grandOu(n: int) { dit("g?${n}"); return if (n % 3 == 0) null else Grand { a: "g${n}", o: Objet("g"), n: n }; }
method(string) joint(a: string, b: string) { dit("joint ${a} ${b}"); return a + "," + b; }
method(string) decrit(o: Objet, n: int, s: string) { dit("décrit ${o.nom}"); return "${o.nom}/${n}/${s}"; }
method(Objet) marie(a: Objet, b: Objet) { dit("marie ${a.nom} ${b.nom}"); return Objet("${a.nom}&${b.nom}"); }
method(Grand) range(o: Objet, s: string, n: int) { return Grand { a: s, o: o, n: n }; }
method(int) compte(l: string[]) { dit("compte ${l}"); return l.length; }
method(int) somme(a: int, b: int) { return (a * 31 + b) % 1000; }
"""

# type : ce que l'on peut écrire, et le type de chaque morceau
SHAPES = {
    "string": [("joint({}, {})", "string string"), ("decrit({}, {}, {})", "Objet int string"), ("({} + {})", "string string"),
               ("{}.nom", "Objet"), ("{}.a", "Grand"), ('"<${{{}}}|${{{}}}>"', "int string"), ("[{}, {}].join(\"-\")", "string string"),
               ("[{}: {}].keys()[0]", "string int")],
    "int": [("somme({}, {})", "int int"), ("compte([{}, {}, {}])", "string string string"), ("{}.length", "string"), ("{}.n", "Grand"),
            ("[{}, {}][0]", "int int"), ("[{}, {}].length", "Objet Objet")],
    "Objet": [("marie({}, {})", "Objet Objet"), ("Objet({})", "string"), ("{}.o", "Grand"), ("[{}, {}][1]", "Objet Objet")],
    "Grand": [("range({}, {}, {})", "Objet string int"), ("Grand {{ a: {}, o: {}, n: {} }}", "string Objet int"), ("({} with {{ a: {} }})", "Grand string")],
}
LEAF = {"string": "texte", "int": "entier", "Objet": "objet", "Grand": "grand"}


class Maker:
    def __init__(self, seed):
        self.r = random.Random(seed)
        self.n = 0

    def number(self):
        return self.r.randrange(1, 40)

    def expr(self, kind, depth, inside):
        """Un arbre : (forme, morceaux) ou (forme, morceaux, sortie)."""
        x = self.r.random()
        if x < 0.28 and depth < 5:
            return (f"{LEAF[kind]}Ou({self.number()})", [], self.leave(depth, inside))
        if x < 0.4 or depth > 3:
            return (f"{LEAF[kind]}({self.number()})", [])
        shape, parts = self.r.choice(SHAPES[kind])
        return (shape, [self.expr(k, depth + 1, inside) for k in parts.split()])

    def leave(self, depth, inside):
        word = self.r.choice(["return", "return", "throw"] + (["break", "continue"] * 2 if inside else []))
        if word == "return":
            return (word, self.expr(self.result, depth + 2, inside))
        if word == "throw":
            return (word, self.expr("string", depth + 2, inside))
        return (word, None)

    # --- En une expression ---

    def short(self, e):
        shape, parts, *leave = e
        text = shape.format(*[self.short(p) for p in parts])
        return f"({text} ?? {self.exit(leave[0], self.short)})" if leave else text

    def exit(self, leave, write):
        word, value = leave
        if word == "return":
            return f"return {write(value)}"
        return f'throw Rate {{ nom: {write(value)}, o: Objet("e") }}' if word == "throw" else word

    # --- Une étape après l'autre ---

    def long(self, e, lines, pad):
        shape, parts, *leave = e
        names = [self.long(p, lines, pad) for p in parts]
        self.n += 1
        name = f"x{self.n}"
        lines.append(f"{pad}let {name} = {shape.format(*names)};" if parts or leave else f"{pad}let {name} = {shape.format()};")
        if leave:
            word, value = leave[0]
            lines.append(f"{pad}if ({name} == null) {{")
            inner = self.long(value, lines, pad + "    ") if value else None
            lines.append(f"{pad}    {self.exit((word, value), lambda _: inner)};")
            lines.append(f"{pad}}}")
        return name

    def body(self, write, plan):
        lines = []
        for kind, where, e, fallback in plan:
            if where == "loop":
                lines += ["    for (let tour in 0..<2) {", "        let gardé = objet(tour + 1);"]
                write(e, lines, "        ", "dit(\"tour ${tour} \" + montre(%s));")
                lines += ["        dit(gardé.nom);", "    }"]
            elif where == "try":
                lines += ["    try {", "        let gardé = objet(5);"]
                write(e, lines, "        ", "dit(montre(%s));")
                lines += ["        dit(gardé.nom);", "    } catch (e: Rate) { dit(\"attrapé ${e.nom} ${e.o.nom}\"); }"]
            elif where == "finally":
                lines += ["    for (let tour in [1, 2]) {", "        let avant = grand(tour);", "        try {"]
                write(e, lines, "            ", "dit(montre(%s));")
                lines += ["        } finally { dit(\"enfin ${avant.a}\"); }", "    }"]
            elif where == "if":
                lines.append("    if (entier(2) > 3) {")
                write(e, lines, "        ", "let y = %s; dit(montre(y));")
                lines.append("    }")
            else:
                write(e, lines, "    ", "dit(montre(%s));")
        write(plan[-1][3], lines, "    ", "return %s;")
        return "\n".join(lines)

    def program(self):
        text = [START, "method(string) montre(s: string) { return s; }", 'method(string) montre(n: int) { return "${n}"; }',
                "method(string) montre(o: Objet) { return o.nom; }", 'method(string) montre(g: Grand) { return "${g.a} ${g.o.nom} ${g.n}"; }']
        calls = []

        def short(e, lines, pad, use):
            lines.append(pad + use % self.short(e))

        def long(e, lines, pad, use):
            name = self.long(e, lines, pad)
            lines.append(pad + use % name)

        for i in range(METHODS):
            self.result = self.r.choice(list(SHAPES))
            plan = []
            for _ in range(self.r.randint(1, 3)):
                where = self.r.choice(["plain", "loop", "try", "finally", "if"])
                kind = self.r.choice(list(SHAPES))
                plan.append((kind, where, self.expr(kind, 0, where in ("loop", "finally")), self.expr(self.result, 1, False)))
            for name, write in (("court", short), ("long", long)):
                text.append(f"method({self.result}) {name}{i}() {{\n{self.body(write, plan)}\n}}")
                calls.append((name, f'    dit("--{i}"); try {{ dit("=" + montre({name}{i}())); }} catch (e: Rate) {{ dit("lancée ${{e.nom}}"); }} dit("reste ${{Objet.vivants}}");'))
        for name in ("court", "long"):
            text.append(f"method tout_{name}() {{\n" + "\n".join(c for n, c in calls if n == name) + "\n}")
        text.append('method main(args: string[]) { if (args[0] == "court") { tout_court(); } else { tout_long(); } }')
        return "\n".join(text)


def check(seed, maker=Maker):
    with tempfile.TemporaryDirectory(prefix="gallop-sorties-") as folder:
        source, exe = Path(folder, "essai.gp"), Path(folder, "essai")
        source.write_text(maker(seed).program())
        built = subprocess.run([GALLOP, "build", "--leak-check", source, "-o", exe], capture_output=True, text=True, env=os.environ | {"NO_COLOR": "1"})
        if built.returncode:
            faults = [line for line in built.stderr.splitlines() if line.startswith(("erreur", "   -->", "   ^"))]
            first = next((i for i, line in enumerate(faults) if line.startswith("erreur")), 0)
            return seed, "ne se compile pas\n" + "\n".join(faults[first:first + 6] or [built.stderr[-600:]]), 0
        short, long = [subprocess.run([exe, name], capture_output=True, text=True, timeout=60) for name in ("court", "long")]
        for what, r in (("court", short), ("long", long)):
            if r.returncode or r.stderr:
                return seed, f"{what} : code {r.returncode} {r.stderr[:600]}", 0
        a, b = short.stdout.splitlines(), long.stdout.splitlines()
        if a != b:
            i = next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
            return seed, f"ligne {i + 1}\n  court : {a[max(0, i - 4):i + 2]}\n  long  : {b[max(0, i - 4):i + 2]}", 0
        left = [x for x in a if x.startswith("reste") and x != "reste 0"]
        return seed, f"objets jamais libérés : {left[:3]}" if left else None, len(a)


def run(what, maker=Maker):
    failures = lines = 0
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        for seed, problem, count in pool.map(lambda seed: check(seed, maker), range(SEED, SEED + COUNT)):
            lines += count
            if problem:
                failures += 1
                if failures < 4:
                    print(f"ÉCHEC graine {seed} : {problem}")
    print(f"{what} : {COUNT} programmes à partir de la graine {SEED}, {lines} lignes comparées, {failures} échec{'s' if failures > 1 else ''}")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    run("sorties")
