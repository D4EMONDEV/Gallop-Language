#!/usr/bin/env python3
"""Inventer des programmes pour éprouver l'optimisation.

Des méthodes tirées au hasard se donnent des struct, des objets, des tableaux et des dictionnaires, parfois les mêmes à deux endroits,
les lisent et les changent dans des boucles, et s'appellent elles-mêmes. Un indice est quelquefois faux, et le programme s'arrête alors
au milieu. Dans tous les cas, il doit afficher la même chose, et s'arrêter au même endroit, avec et sans --debug, où rien n'est optimisé,
et une fois construit par la version de bootstrap/.

Usage : hasard_programmes.py COMPILATEUR [--avant ANCIEN] [nombre de programmes] [graine]
"""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from systeme import previous

env = dict(os.environ, NO_COLOR="1")

TYPES = """struct Q { x: int; y: int; }
struct P { a: int; b: int; t: int[4]; q: Q; }
class N {
    var v: int; var w: int; var p: P; let t: int[]; let d: int[int]; var suite: N?;
    method(int) lit(k: int) { return v * k + p.t[k & 3] + t.length; }
    method change(k: int) { v += k; p.b -= k; p.t[k & 3] = w; }
    method(string) toString() { return "N(${v} ${w} ${p} ${t} ${d})"; }
}
class Fixe { static var total: int = 0; }
method(P) neuf(k: int) { return P { a: k, b: k + 1, t: [k, 2, 3, k * 5], q: Q { x: 7, y: k } }; }
method(N) objet(k: int, suite: N?) { return N { v: k, w: k * 3, p: neuf(k), t: [k, 1, 4, 1, 5], d: [1: k, 2: 20], suite: suite }; }
"""
KINDS = ["int", "int", "int", "P", "P", "N", "N", "N?", "int[]", "int[]", "int[int]", "int[string]", "double", "Q"]
WORDS = ['"a"', '"bé"', '"zut"']


class Method:
    def __init__(self, rnd, number, all):
        self.rnd, self.number, self.all, self.count = rnd, number, all, 0
        self.isPure = rnd.random() < 0.35                  # elle ne change rien de ce qu'on lui donne
        self.isCalm = rnd.random() < 0.35                  # elle ne fait que lire et calculer : jamais d'arrêt, d'objet neuf ni d'affichage
        self.isAgain = rnd.random() < 0.45                 # elle s'appelle elle-même
        self.isShort = self.isAgain and rnd.random() < 0.5  # et ne fait presque rien d'autre
        self.isCalm = self.isCalm or self.isShort
        self.isPure = self.isPure or self.isCalm
        kinds = ["int", "P", "P", "N", "N?", "int[int]"] if self.isCalm else KINDS
        self.params = [(f"p{i}", rnd.choice(kinds)) for i in range(rnd.randrange(1, 6))]
        self.lines, self.left = [], rnd.randrange(3) if self.isShort else rnd.choice([3, 8, 15, 25])

    # --- Les valeurs ---

    def names(self, kind, mustChange=False):
        return [n for scope in self.scopes for n, k, canChange in scope if k == kind and (canChange or not mustChange)]

    def path(self, kind, mustChange=False):
        """Un chemin vers une valeur de ce type : une variable, un champ, un élément. Un objet reçu en paramètre peut toujours changer."""
        rnd, found = self.rnd, []
        objects = self.names("N")
        plains = self.names("P", mustChange)
        for n in objects + ([] if mustChange and self.isPure else []):
            if mustChange and self.isPure and not n.startswith("n"):
                continue
            plains.append(n + ".p")
            found += {"int": [n + ".v", n + ".w"] + ([] if self.isCalm else [f"{n}.t[{self.index(n + '.t')}]"]), "int[]": [n + ".t"], "int[int]": [n + ".d"],
                      "N?": [n + ".suite"], "P": [n + ".p"], "Q": [n + ".p.q"]}.get(kind, [])
        for p in plains:
            found += {"int": [p + ".a", p + ".b", p + ".q.x", f"{p}.t[{self.index(None)}]"], "Q": [p + ".q"]}.get(kind, [])
        if kind == "int":
            found += [q + rnd.choice([".x", ".y"]) for q in self.names("Q", mustChange)]
            found += [f"{t}[{self.index(t)}]" for t in self.names("int[]") if not self.isCalm and not mustChange or not self.isPure or t.startswith("t")]
            if not (mustChange and self.isPure):
                found.append("Fixe.total")
        found += self.names(kind, mustChange) * 2
        return rnd.choice(found) if found else None

    def index(self, name):
        rnd, r = self.rnd, self.rnd.random()
        if self.isCalm:
            return str(rnd.randrange(4))
        loops = self.names("i")
        if loops and r < 0.45:
            return rnd.choice(loops) + ("" if name or rnd.random() < 0.02 else " & 3")
        if r < 0.75 or name is None:
            return f"{self.simple()} & 3" if rnd.random() < 0.7 else str(rnd.randrange(4))
        return f"({self.simple()} & 0xFFFF) % {name}.length" if r < 0.995 else f"{self.simple()} & 7"

    def simple(self):
        names = self.names("int") + self.names("i")
        return self.rnd.choice(names) if names and self.rnd.random() < 0.85 else str(self.rnd.choice([0, 1, 2, 3, 5, 8, 100, 65535, 1 << 40, 1 << 40]))

    def whole(self, depth=2):
        rnd, r = self.rnd, self.rnd.random()
        if depth <= 0 or r < 0.2:
            return self.simple()
        if self.isCalm:
            r = r * 0.89
        if r < 0.5:
            return self.path("int") or self.simple()
        if r < 0.75:
            return f"({self.whole(depth - 1)} {rnd.choice(['+', '+', '-', '*', '^', '&', '|'])} {self.whole(depth - 1)})"
        if r < 0.79:
            return f"({self.whole(depth - 1)} {rnd.choice(['/', '%'])} {rnd.choice([2, 3, 7, 10, -5])})"
        if r < 0.82:
            return f"({self.whole(depth - 1)} {rnd.choice(['>>', '<<', '>>>'])} {rnd.randrange(1, 20)})"
        if r < 0.86:
            return f"(if ({self.test()}) {self.whole(depth - 1)} else {self.whole(depth - 1)})"
        if r < 0.89 and self.path("int[int]"):
            return f"{self.path('int[int]')}.get({self.whole(depth - 1)}, {self.simple()})"
        if r < 0.91 and self.names("int[string]"):
            return f"({rnd.choice(self.names('int[string]'))}[{rnd.choice(WORDS)}] ?? {self.simple()})"
        if r < 0.93 and self.path("N?"):
            return f"({self.path('N?')}?.v ?? {self.simple()})"
        if r < 0.95 and self.path("int[]"):
            return self.path("int[]") + rnd.choice([".length", ".sum()", f".filter(x => x > {self.simple()}).length"])
        if r < 0.96 and self.names("N"):
            return f"{rnd.choice(self.names('N'))}.lit({self.simple()})"
        return self.call() or self.simple()

    def real(self):
        rnd, r = self.rnd, self.rnd.random()
        names = self.names("double")
        if names and r < 0.6:
            return f"{rnd.choice(names)} {rnd.choice(['+', '*', '-'])} {rnd.choice(names + ['0.5', '1.25'])}"
        return f"double({self.simple()} & 1023) / {rnd.choice(['2', '3', '7'])}.0"

    def value(self, kind):
        rnd = self.rnd
        if kind == "int":
            return self.whole()
        if kind == "double":
            return self.real()
        known = self.path(kind)
        if known and rnd.random() < 0.75:
            if kind == "P" and rnd.random() < 0.3:
                return f"{known} with {{ {rnd.choice(['a', 'b'])}: {self.whole(1)} }}"
            return known
        if kind == "N?":
            names = self.names("N")
            return rnd.choice(names) if names and rnd.random() < 0.7 else "null"
        return {"P": f"neuf({self.simple()})", "Q": f"Q {{ x: {self.simple()}, y: {self.simple()} }}", "N": f"objet({self.simple()}, null)",
                "int[]": f"[{self.simple()}, 2, {self.simple()}, 4, 9]", "int[int]": f"[{rnd.randrange(3)}: {self.simple()}, 9: 1]",
                "int[string]": f'["a": {self.simple()}, "zut": 3]'}[kind]

    def others(self):
        return [m for m in self.all if m.number > self.number and (m.isPure or not self.isPure) and (m.isCalm or not self.isCalm)]

    def call(self):
        others = self.others()
        if not others or self.calls <= 0:
            return None
        self.calls -= 1
        other = self.rnd.choice(others)
        return self.callTo(other, [self.value(k) for _, k in other.params])

    def callTo(self, other, args):
        again = [f"{self.rnd.randrange(2, 7)}"] if other.isAgain else []
        return f"m{other.number}({', '.join(again + args)})"

    def test(self):
        rnd, r = self.rnd, self.rnd.random()
        if r < 0.1 and self.path("N?"):
            return f"{self.path('N?')} {rnd.choice(['==', '!='])} null"
        if r < 0.15 and self.names("double"):
            return f"{rnd.choice(self.names('double'))} < {self.real()}"
        both = f"{self.whole(1)} {rnd.choice(['<', '>', '==', '!=', '<=', '>='])} {self.whole(1)}"
        return both if r < 0.85 else f"{both} {rnd.choice(['&&', '||'])} {self.whole(0)} % 3 == {rnd.randrange(3)}"

    # --- Les instructions ---

    def add(self, line):
        self.lines.append("    " * (len(self.scopes) - 1) + line)

    def fresh(self, letter):
        self.count += 1
        return f"{letter}{self.count}"

    def declare(self, kind, value=None, isVar=None):
        letter = {"int": "k", "P": "s", "Q": "q", "N": "o", "N?": "m", "int[]": "u", "int[int]": "e", "int[string]": "g", "double": "r"}[kind]
        isNew = kind in ("N", "int[]") and self.rnd.random() < 0.4      # à elle seule : elle peut la changer, même si elle est « pure »
        if isNew:
            letter = {"N": "n", "int[]": "t"}[kind]
            value = f"objet({self.simple()}, null)" if kind == "N" else f"[{self.simple()}, 1, 2, {self.simple()}]"
        name, isVar = self.fresh(letter), kind not in ("int[]", "int[int]", "int[string]") and not isNew and (isVar or self.rnd.random() < 0.8)
        text = value or self.value(kind)
        self.add(f"{'var' if isVar else 'let'} {name}: {kind} = {text};")
        self.scopes[-1].append((name, kind, isVar))

    def block(self, extra=()):
        self.scopes.append(list(extra))
        for _ in range(self.rnd.randrange(1, 5)):
            self.step()
        self.scopes.pop()

    def loop(self):
        rnd, r, i = self.rnd, self.rnd.random(), self.fresh("i")
        if self.isCalm:
            r = rnd.choice([0.1, 0.85, 0.9])
        self.depth += 1
        lists, maps = self.path("int[]"), self.path("int[int]")
        if r < 0.45:
            self.add(f"for (let {i} in {rnd.choice(['0..<4', '0..3', '3..0 by -1', '1..3', '0..<4', f'0..<({self.simple()} & 3)'])}) {{")
            self.block([(i, "i", False)])
        elif r < 0.6 and lists:
            self.add(f"for (let {i} in 0..<{lists}.length) {{")
            self.block([(i, "i", False)])
        elif r < 0.72 and self.names("int[]"):
            x = self.fresh("x")
            self.add(f"for (let {i}, {x} in {rnd.choice(self.names('int[]'))}.slice(0, 4)) {{")
            self.block([(i, "i", False), (x, "int", False)])
        elif r < 0.8 and maps:
            x, y = self.fresh("x"), self.fresh("x")
            self.add(f"for (let {x}, {y} in {maps}.copy()) {{")
            self.block([(x, "int", False), (y, "int", False)])
        elif r < 0.88 and self.names("N"):
            c = self.fresh("c")
            self.add(f"var {c}: N? = {rnd.choice(self.names('N'))}; var {i} = 0;")
            self.add(f"while ({c} != null && {i} < 4) {{")
            self.scopes.append([(c + "!", "N", False)])
            self.add(f"{i}++;")
            for _ in range(rnd.randrange(1, 4)):
                self.step()
            self.add(f"{c} = {c}{'!' if True else ''}.suite;")
            self.scopes.pop()
        else:
            self.add(f"var {i} = {rnd.randrange(1, 5)};")
            self.add(f"while ({i} > 0{rnd.choice(['', ' && ' + self.test()])}) {{")
            self.scopes.append([])
            self.add(f"{i}--;")
            self.scopes.pop()
            self.block([(i, "i", False)])
        self.add("}")
        self.depth -= 1

    def callTwice(self):
        """Deux fois le même appel, avec presque toujours un petit changement entre les deux."""
        rnd, others = self.rnd, self.others()
        others = [m for m in others if m.isCalm] or others
        if not others or self.twice <= 0:
            return
        self.twice -= 1
        other, args, changes = rnd.choice(others), [], []
        for _, kind in other.params:
            if kind in ("P", "int", "Q") and rnd.random() < 0.8:
                self.declare(kind, isVar=True)
                name = self.scopes[-1][-1][0]
                args.append(name)
                changes += {"P": [name + ".a", name + ".b", name + ".q.y", f"{name}.t[{rnd.randrange(4)}]"], "int": [name], "Q": [name + ".x"]}[kind]
            else:
                args.append(self.value(kind))
                if kind == "N" and not self.isPure and args[-1] in self.names("N"):
                    changes += [args[-1] + ".v", args[-1] + ".p.b", args[-1] + ".p.t[2]"]
                elif kind == "int[int]" and not self.isPure and args[-1] in self.names(kind):
                    changes += [args[-1] + "[1]"]
        again = self.callTo(other, args)
        self.add(f"{self.sum} ^= {again};")
        if changes and rnd.random() < 0.9:
            to = rnd.choice(changes)
            line = f"{to} = {self.simple()};" if to.endswith("[1]") and "." not in to else f"{to} += {rnd.randrange(1, 9)};"
            self.add(line if rnd.random() < 0.6 else f"if ({self.test()}) {{ {line} }}")
        self.add(f"{self.sum} = {self.sum} * 7 + {again};")

    def step(self):
        rnd, r = self.rnd, self.rnd.random()
        self.left -= 1
        if self.left < 0:
            self.add(f"{self.sum} = {self.sum} * 31 + {self.whole(1)};")
            return
        if self.isCalm:
            r = rnd.choice([0.1, 0.2, 0.2, 0.4, 0.4, 0.47, 0.5, 0.52, 0.6, 0.6, 0.6, 0.6])
        if r < 0.16:
            self.declare("int" if self.isCalm else rnd.choice(KINDS))
        elif r < 0.34 and self.depth < 3:
            self.loop()
        elif r < 0.44:
            self.add(f"if ({self.test()}) {{")
            self.block()
            if rnd.random() < 0.4:
                self.add("} else {")
                self.block()
            self.add("}")
        elif r < 0.48 and self.names("N?"):
            n = self.fresh("l")
            self.add(f"if (let {n} = {rnd.choice(self.names('N?'))}) {{")
            self.block([(n, "N", False)])
            self.add("}")
        elif r < 0.50:
            self.add(f"if ({self.test()}) {{ return {self.sum} ^ {self.whole(1)}; }}")
        elif r < 0.53 and self.depth > 0:
            self.add(f"if ({self.test()}) {{ {rnd.choice(['break', 'continue'])}; }}")
        elif r < 0.76:
            to = self.path("int", True)
            if to:
                signs = ["+=", "-=", "^="] if to == self.sum and rnd.random() < 0.9 else ["=", "=", "+=", "-=", "^="]
                self.add(f"{to} {rnd.choice(signs)} {self.whole()};")
        elif r < 0.80:
            kind = rnd.choice(["P", "Q", "double", "N?", "N"])
            to = self.path(kind, True)
            if to and not (self.isPure and "." in to):
                self.add(f"{to} = {self.value(kind)};")
        elif r < 0.84 and self.path("int[int]") and not self.isPure:
            d, k = self.path("int[int]"), self.whole(1)
            self.add(rnd.choice([f"{d}[{k}] = {d}.get({k}, 0) + {self.simple()};", f"{d}[{k}] = {self.whole(1)};", f"{d}.remove({k});"]))
        elif r < 0.86 and self.names("int[string]") and not self.isPure:
            d, k = rnd.choice(self.names("int[string]")), rnd.choice(WORDS)
            self.add(f"{d}[{k}] = ({d}[{k}] ?? 1) * 3 + {self.simple()};")
        elif r < 0.89 and self.path("int[]") and not self.isPure:
            t = self.path("int[]")
            self.add(f"if ({t}.length < 40) {{ {t}.push({self.whole(1)}); }}")
        elif r < 0.91 and self.names("N") and not self.isPure:
            self.add(f"{rnd.choice(self.names('N'))}.change({self.simple()});")
        elif r < 0.92 and not self.isPure and self.depth < 2:
            self.add(f'println("m{self.number} ${{{self.whole(1)}}}");')
        else:
            self.callTwice()

    def write(self):
        self.sum, self.depth, self.calls, self.twice = "somme", 0, 2, 2
        self.scopes = [[], [(n, k, False) for n, k in self.params] + [("somme", "int", True)]]
        given = (["reste: int"] if self.isAgain else []) + [f"{n}: {k}" for n, k in self.params]
        self.lines = [f"method(int) m{self.number}({', '.join(given)}) {{", f"    var somme = {self.rnd.randrange(100)};"]
        if self.isAgain:
            self.lines.append(f"    if (reste <= 0) {{ return {self.whole(1)}; }}")
        while self.left > 0:
            self.step()
        for _ in range(2):          # ce que la méthode a changé compte dans son résultat
            self.add(f"{self.sum} = {self.sum} * 31 + {self.path('int')};")
        end = f"somme ^ {self.whole(1)}"
        if self.isAgain:
            again = f"m{self.number}({', '.join(['reste - 1'] + [n if self.isCalm and k != 'int' or self.rnd.random() < 0.6 else self.value(k) for n, k in self.params])})"
            if self.rnd.random() < 0.5:
                self.lines.append(f"    var fin = {again}; let avant = fin;")
                self.lines.append("    " + self.rnd.choice(["fin += 1 << 40;", "somme = 3;", "fin = 3;", "somme = fin + somme;", "somme += 1 << 40;", ""]))
                again = "fin"
            end = self.rnd.choice([again, f"{again} + {self.whole(1)}", f"somme + {again}", f"{again} * 3 - somme"]
                                  + [f"{again} + 7 + avant", "avant + somme", f"somme + 1 + {again}"] * (again == "fin"))
        self.lines += [f"    return {end};", "}"]
        return "\n".join(self.lines)


def invent(rnd):
    methods = []
    for i in range(rnd.randrange(2, 8)):
        methods.append(Method(rnd, i, methods))
    texts = [m.write() for m in methods]
    lines = ["method main() {", "    let a = objet(1, null); let b = objet(2, a); let t = b.t; let u = [9, 8, 7, 6]; let d = a.d; let g = [\"a\": 1];",
             "    a.suite = b; var p = neuf(4); let q = Q { x: 1, y: 2 };"]
    values = {"int": ["1", "-3", "12", "a.v"], "P": ["p", "a.p"], "Q": ["q", "p.q"], "N": ["a", "b"], "N?": ["a", "b", "null"], "int[]": ["t", "u", "a.t"],
              "int[int]": ["d", "b.d"], "int[string]": ["g"], "double": ["0.5", "3.0"]}
    for _ in range(rnd.choice([1, 2, 3])):
        for m in methods:
            given = ([str(rnd.randrange(1, 9))] if m.isAgain else []) + [rnd.choice(values[k]) for _, k in m.params]
            lines.append(f'    println("m{m.number} : ${{m{m.number}({", ".join(given)})}}");')
        for m in methods:           # les mêmes appels, pendant que p et q changent
            if m.isCalm:
                again = f"m{m.number}({', '.join((['5'] if m.isAgain else []) + [values[k][0] for _, k in m.params])})"
                lines.append(f'    println("${{{again}}} "); {rnd.choice(["p.a += 3;", "p.t[1] ^= 5;", "p.b--;", "a.v++;", "d[1] = 5;", "a.p.q.y += 2;"])} println("${{{again}}}");')
        lines.append("    p.a += 3; p.t[1] ^= 5;")
    lines += ['    println("${a} ${b} ${t} ${u} ${d} ${g} ${p} ${q} ${Fixe.total}");', "    a.suite = null;", "}"]
    return TYPES + "\n".join(texts + lines) + "\n"


# Une récursion additionne parfois dans un autre ordre : le programme s'arrête à la même ligne, sans pouvoir dire quels nombres dépassent.
def isSameStop(a, b):
    lines = [f[2].splitlines() for f in (a, b)]
    if a[:2] != b[:2] or len(lines[0]) != len(lines[1]):
        return False
    return all(x == y or "Ce calcul donne un nombre trop grand" in x and ("trop grand pour" in y or "trop petit pour" in y) for x, y in zip(*lines))


def run(number):
    source = invent(random.Random(seed * 100003 + number))
    folder = Path(work) / str(number)
    folder.mkdir()
    path = folder / "p.gp"
    path.write_text(source)
    found = []
    for name, tool, options in WAYS:
        built = subprocess.run([tool, "build", *options, str(path), "-o", str(folder / name)], capture_output=True, text=True, env=env)
        if built.returncode != 0 and any(word in built.stderr for word in ("trop grand pour un « int »", "trop petit pour un « int »")):
            for f in folder.iterdir():
                f.unlink()
            folder.rmdir()
            return number, "loin", None, path       # un calcul entre deux nombres connus : Gallop le voit avant de lancer
        if built.returncode != 0:
            return number, "compile", f"{name} : {built.stderr[:900]}", path
        try:
            done = subprocess.run([str(folder / name)], capture_output=True, text=True, timeout=3, stdin=subprocess.DEVNULL, env=env)
        except subprocess.TimeoutExpired:
            found.append(None)
            continue
        found.append((done.returncode, done.stdout, done.stderr))
    result, detail = "bon", 0
    if None in found:
        result = "faux" if found[0] is None and found[1] is not None else "long"       # --debug est plus lent
        detail = "l'une des versions ne finit pas"
    else:
        for (name, *_), other in zip(WAYS[1:], found[1:]):
            if other != found[0] and not isSameStop(found[0], other):
                a, b = [f[1].splitlines() + f[2].splitlines() + [f"code {f[0]}"] for f in (found[0], other)]
                first = next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
                return number, "faux", f"ligne {first + 1}\n  normal : {(a + ['(rien)'])[first][:300]}\n  {name} : {(b + ['(rien)'])[first][:300]}", path
        if found[0][0] != 0:
            result, detail = "arrêt", found[0][2][:200]
    if result != "faux":
        for f in folder.iterdir():
            f.unlink()
        folder.rmdir()
    return number, result, detail, path


args = sys.argv[1:]
old = previous()
if "--avant" in args:
    i = args.index("--avant")
    old = os.path.abspath(args[i + 1])
    del args[i:i + 2]
compiler = os.path.abspath(args[0])
WAYS = [("normal", compiler, []), ("debug", compiler, ["--debug"]), ("avant", str(old), [])]
count = int(args[1]) if len(args) > 1 else 200
seed = int(args[2]) if len(args) > 2 else 1
work = tempfile.mkdtemp(prefix="gallop_programmes_")
results = {"bon": 0, "faux": 0, "arrêt": 0, "long": 0, "loin": 0, "compile": 0}
shown = 0
with ThreadPoolExecutor(int(os.environ.get("N", 6))) as pool:
    for number, result, detail, path in pool.map(run, range(count)):
        results[result] += 1
        if result in ("faux", "compile") and shown < 6:
            shown += 1
            print(f"programme {number} ({result}) : {path}\n{detail}")
print(f"graine {seed} : {results['bon']} programmes identiques, {results['arrêt']} arrêtés au même endroit, {results['faux']} différents, "
      f"{results['long']} trop longs, {results['loin']} aux nombres trop grands, {results['compile']} refusés")
if not os.listdir(work):
    os.rmdir(work)
sys.exit(1 if results["faux"] or results["compile"] else 0)
