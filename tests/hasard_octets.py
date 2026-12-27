#!/usr/bin/env python3
"""Des tableaux d'octets rangés serrés ou non.

Le compilateur range sur un octet par nombre les int[] dont il sait qu'ils ne contiennent que des octets : voir compiler/bytes.gp. Chaque programme
tire au hasard d'où viennent ses tableaux, par où ils passent (variables, champs, méthodes, fonctions, listes, tâches...) et ce qu'on y range. Il doit
afficher la même chose avec et sans --debug, où ce rangement n'existe pas, et une fois construit par une autre version ; et ne rien
laisser en mémoire.

Usage : hasard_octets.py COMPILATEUR [--avant ANCIEN] [nombre de programmes] [graine]
"""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

env = dict(os.environ, NO_COLOR="1")

# Ce dont un programme peut se servir. Chacun n'en prend que quelques-uns : sinon, tous les tableaux deviendraient ordinaires.
PARTS = {
    "boite": "class Boite { var t: int[]; let u: int[] = [1, 2]; var v: int[]? = null; method(int[]) donne() { return t; } method met(x: int[]) { t = x; } }",
    "faite": "class Faite { let t: int[]; var place: int = 0; constructor(t: int[], n: int) { this.t = t; place = n; } "
             "method(int) suivant() { place++; return if (place <= t.length) t[place - 1] else -1; } }",
    "paire": "struct Paire { t: int[]; n: int; method(int) taille() { return t.length + n; } }",
    "famille": "class Mere { var t: int[]; method(int[]) lit() { return t; } method(int) compte(x: int[]) { return x.length; } }\n"
               "class Fille extends Mere { override method(int[]) lit() { return [1000] + t; } override method(int) compte(x: int[]) { x.push(500); return -x.length; } }",
    "contrat": "interface Source { method(int[]) lit(); }\nclass Fixe implements Source { let t: int[]; method(int[]) lit() { return t; } }\n"
               "class Grande implements Source { method(int[]) lit() { return [70000]; } }",
    "cas": "enum Forme { Plein(t: int[]), Vide }",
    "pile": "class Pile<T> { let tout: T[] = []; method pose(x: T) { tout.push(x); } method(T) reprend() { return tout.pop(); } }",
    "memes": "method(T) meme<T>(x: T) { return x; }",
    "identite": "method(int[]) identite(x: int[]) { return x; }",
    "total": "method(int) total(x: int[]) { var n = 0; for (let i, o in x) { n = n * 3 + o + i; } return n; }",
    "ajoute": "method ajoute(x: int[], n: int) { x.push(n); }",
    "ajouteOctet": "method ajouteOctet(x: int[], n: int) { x.push(n & 0xFF); }",
    "choisit": "method(int[]) choisit(x: int[], y: int[]?) { return y ?? x; }",
    "lit": "method(int[]) lit(d: string) { let x = readBytes(d + \"/a.bin\", 3, 20) ?? return [9, 9]; return x; }",
    "commun": "class Commun { static var t: int[] = [5]; }",
    "tache": "", "canal": "", "json": "struct Dit { t: int[]; }", "fonction": "", "listes": "", "dico": "", "optionnel": "",
}


class Program:
    def __init__(self, rnd):
        self.rnd = rnd
        self.parts = rnd.sample(list(PARTS), rnd.randrange(0, 6))
        self.lists = []         # (nom, peut changer)
        self.count = 0
        self.lines = []

    def new(self, prefix="t"):
        self.count += 1
        return f"{prefix}{self.count}"

    def any(self):
        return self.rnd.choice(self.lists)[0]

    # Un nombre à ranger dans un tableau.
    def number(self):
        rnd, a = self.rnd, self.any()
        kinds = [str(rnd.randrange(256)), str(rnd.randrange(256)), f"k & 255", f"k * 7 & 0x7F", "OCTET", f"(if ({a}.length > 1) {a}[1] else 0)",
                 f"(if ({a}.length > 0) {a}.last() else 255)"]
        if rnd.random() < 0.12:
            kinds = ["256", "-1", "k * 1000", f"{a}.length", f"{a}.sum()", "GRAND", "k", "(k & 0xFFF)", "9000000000"]
        return rnd.choice(kinds)

    # D'où vient un nouveau tableau.
    def source(self):
        rnd = self.rnd
        kinds = ["readBytes(d + \"/a.bin\")!", "readBytes(d + \"/a.bin\")!", f"readBytes(d + \"/a.bin\", {rnd.randrange(300)}, {rnd.randrange(60)}) ?? []",
                 "readBytes(d + \"/absent\") ?? []", "\"été 🐎 !\".toBytes()", "[]", "[1, 200, 255]", "[7; 5]", "[k & 255, 3]"]
        if self.lists:
            a, b = self.any(), self.any()
            kinds += [a, a, f"{a}.slice(0, min(3, {a}.length))", f"{a}.copy()", f"{a}.filter(x => x > {rnd.randrange(200)})", f"{a} + {b}", f"if (k > 3) {a} else {b}"]
            if rnd.random() < 0.15:
                kinds = ["[256, 1]", f"{a}.map(x => x * 2)", "[k]", "[\"b\", \"a\"].map(s => s.length)", f"{a} + [1000]"]
        return rnd.choice(kinds)

    def step(self):
        rnd = self.rnd
        a, b, n = self.any(), self.any(), self.number()
        changing = [x for x, isVar in self.lists if isVar]
        kinds = [
            f"{a}.push({n});", f"{a}.push({n});", f"{a}.insert(0, {n});", f"if ({a}.length > 2) {{ {a}[2] = {n}; }}",
            f"{a}.pushAll({b}.copy());", f"{a}.pushAll([0; 3]);", f"{a}.insertAll(0, [{n}, 7]);", f"{a}.insertAll({a}.length / 2, {b}.copy());", f"if ({a}.length > 0) {{ println({a}.pop()); }}",
            f"if ({a}.length > 1) {{ println({a}.removeAt(1)); }}", f"{a}.reverse();", f"{a}.pushInt({rnd.randrange(-9, 60000)}, 4);",
            f"{a}.pushLittleInt({rnd.randrange(1 << 30)}, {rnd.randrange(4, 9)});", f"{a}.pushDouble(k + 0.5, {rnd.choice([4, 8])});",
            f"{a}.pushLittleDouble(-k / 3, 8);",
            f"if ({a}.all(x => x >= 0 && x < 256) && {a}.length > 8) {{ println(\"${{{a}.intAt(1, {rnd.randrange(1, 9)})}} ${{{a}.littleIntAt(0, {rnd.randrange(1, 9)})}} ${{{a}.littleDoubleAt(0, 8)}}\"); }}",
            f"if ({a}.all(x => x >= 0 && x < 256)) {{ println({a}.toText() ?? \"pas un texte\"); }}",
            f"if ({a}.all(x => x >= 0 && x < 256)) {{ println(\"${{writeBytes(d + \"/b.bin\", {a})}} ${{appendBytes(d + \"/b.bin\", {b}.map(x => x & 1))}} ${{readBytes(d + \"/b.bin\") ?? []}}\"); }}",
            f"println(\"${{{a}.sum()}} ${{{a}.min() ?? -1}} ${{{a}.max() ?? -1}} ${{{a}.contains({n})}} ${{{a}.indexOf(200) ?? -1}} ${{{a}.any(x => x > 254)}} ${{{a}.find(x => x > 9) ?? -1}}\");",
            f"for (let x in {a}) {{ if (x == 200) {{ println(\"deux cents\"); }} }}",
            f"for (let i, x in {a}) {{ if (i < 3) {{ println(\"${{i}} ${{x}}\"); }} }}",
            f"println({a} == {b});", f"println({a});", f"println(\"${{{a}}} ${{{b}.length}}\");",
            f"for (let x in {a}.slice(0, min(4, {a}.length))) {{ {b}.push(x); }}",
            f"for (let i in 0..<min(4, {a}.length)) {{ let x = {a}[i]; {b}.push(x); }}",
        ]
        if rnd.random() < 0.1:
            kinds = [f"{a}.sort();", f"if ({a}.length > 0) {{ {a}[0] += 1; }}", f"{a}.sortBy(x => -x);", f"{a}.shuffle();",
                     f"println([{a}, {b}].flatten().length);"]
        if changing:
            c = rnd.choice(changing)
            kinds += [f"{c} = {self.source()};"] * 4
        for p in self.parts:
            x = self.new("o")
            kinds += {
                "boite": [f"let {x} = Boite {{ t: {a} }}; {x}.met({b}); {x}.v = {a}; {x}.t.push({n}); println(\"${{{x}.donne()}} ${{{x}.u}} ${{{x}.v ?? {b}}}\");",
                          f"let {x} = Boite {{ t: {a}, u: {b} }}; {x}.donne().push({n}); println({x}.t == {b});"],
                "faite": [f"let {x} = Faite({a}, 1); println(\"${{{x}.suivant()}} ${{{x}.suivant()}} ${{{x}.t.length}}\");"],
                "paire": [f"let {x} = Paire {{ t: {a}, n: k }}; println(\"${{{x}}} ${{{x} == Paire {{ t: {b}, n: k }}}} ${{{x}.taille()}} ${{({x} with {{ t: {b} }}).t}}\");"],
                "famille": [f"let {x}: Mere = if (k > 2) Fille {{ t: {a} }} else Mere {{ t: {a} }}; println(\"${{{x}.compte({b})}} ${{{x}.lit()}}\");"],
                "contrat": [f"let {x}: Source = if (k > 2) Fixe {{ t: {a} }} else Grande {{ }}; println({x}.lit());"],
                "cas": [f"let {x} = if (k > 2) Forme.Plein({a}) else Forme.Vide; if ({x} is Plein(y)) {{ y.push({n}); println(y); }}"],
                "pile": [f"let {x} = Pile<int[]> {{ }}; {x}.pose({a}); {x}.reprend().push({n}); println({a}.length);"],
                "memes": [f"println(meme({a}).length);", f"println(meme({n}));"],
                "identite": [f"identite({a}).push({n});", f"println(identite({a}) == {a});"],
                "total": [f"println(total({a}));"],
                "ajoute": [f"ajoute({a}, {n});"],
                "ajouteOctet": [f"ajouteOctet({a}, {rnd.randrange(1000)});"],
                "choisit": [f"println(choisit({a}, {rnd.choice(['null', b])}));"],
                "lit": [f"println(lit(d)); println(lit(d + \"/rien\"));"],
                "commun": [f"Commun.t = {a}; Commun.t.push({n}); println(Commun.t);"],
                "tache": [f"println(start(() => {{ {a}.push({n}); return {a}; }}).wait()); println({a}.length);", f"println([1, 2].parallelMap(i => {a}.sum() * i));"],
                "canal": [f"let {x} = Channel<int[]>(); {x}.send({a}); {a}.push({n}); println({x}.receive() ?? []);"],
                "json": [f"println(toJson(Dit {{ t: {a} }}));", f"println(fromJson<Dit>(\"{{\\\"t\\\": [1, 999]}}\").t);"],
                "fonction": [f"let {x} = (y: int[]) => y.length + {a}.length; println({x}({b}));", f"let {x} = () => {a}; {x}().push({n});",
                             f"let {x} = () => {{ {a}.push({n}); }}; {x}();"],
                "listes": [f"let {x} = [{a}, {b}]; {x}[0].push({n}); println({x});", f"for (let y in [{a}, {b}]) {{ y.push(1); }}"],
                "dico": [f"let {x} = [\"a\": {a}]; {x}[\"b\"] = {b}; for (let c, y in {x}) {{ println(\"${{c}} ${{y}}\"); }}"],
                "optionnel": [f"var {x}: int[]? = null; if (k > 2) {{ {x} = {a}; }} println(\"${{{x} == null}} ${{({x} ?? {b}).length}} ${{{x}?.length ?? -1}}\"); if (let z = {x}) {{ z.push({n}); }}"],
            }[p]
        return rnd.choice(kinds)

    def text(self):
        rnd = self.rnd
        for i in range(rnd.randrange(1, 5)):
            name, isVar = self.new(), rnd.random() < 0.4
            value = self.source()
            self.lines.append(f"{'var' if isVar else 'let'} {name}: int[] = {value};")
            self.lists.append((name, isVar))
        for _ in range(rnd.randrange(4, 14)):
            line = self.step()
            self.lines.append(f"if (k % 2 == 0) {{ {line} }}" if rnd.random() < 0.1 else line)
        self.lines += [f"println({name});" for name, _ in self.lists]
        body = "\n".join("        " + l for l in self.lines)
        return ("let OCTET = 0xC3; let GRAND = 300;\n" + "\n".join(PARTS[p] for p in self.parts) + "\nmethod essai(d: string, k: int) {\n" + body
                + "\n}\nmethod main(args: string[]) { seedRandom(1); for (let k in 1..5) { essai(args[0], k); } }\n")


def run(command, folder):
    got = subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=60, env=dict(env, TMPDIR=folder))
    return got.returncode, got.stdout, got.stderr


def check(job):
    compiler, before, seed = job
    program = Program(random.Random(seed)).text()
    with tempfile.TemporaryDirectory() as folder:
        Path(folder, "a.bin").write_bytes(bytes(random.Random(seed + 1).randrange(256) for _ in range(40)))
        path = Path(folder, "p.gp")
        path.write_text(program)
        ways = [[compiler, "run", str(path), folder], [compiler, "run", "--debug", str(path), folder], [compiler, "run", "--leak-check", str(path), folder]]
        if before:
            ways.append([before, "run", str(path), folder])
        results = [run(w, folder) for w in ways]
    code, out, err = results[0]
    if "erreur:" in err and code == 1:
        return seed, "refusé", err.split("\n")[0] + "\n" + "\n".join(err.split("\n")[1:3])
    for w, r in zip(ways[1:], results[1:]):
        if r != results[0]:
            return seed, "différent", f"{' '.join(w[:3])}\n{first_difference(results[0], r)}"
    return seed, "arrêté" if code else "bon", err[:200]


def first_difference(a, b):
    if a[1] != b[1]:
        for x, y in zip(a[1].split("\n"), b[1].split("\n")):
            if x != y:
                return f"  {x[:300]}\n  {y[:300]}"
    return f"  {a[0]} {a[2][:300]}\n  {b[0]} {b[2][:300]}"


def main():
    args = sys.argv[1:]
    before = None
    if "--avant" in args:
        i = args.index("--avant")
        before = os.path.abspath(args[i + 1])
        del args[i:i + 2]
    compiler = os.path.abspath(args[0])
    count = int(args[1]) if len(args) > 1 else 100
    seed = int(args[2]) if len(args) > 2 else random.randrange(1 << 30)
    counts = {}
    with ThreadPoolExecutor(6) as pool:
        for seed_of, kind, detail in pool.map(check, [(compiler, before, seed + i) for i in range(count)]):
            counts[kind] = counts.get(kind, 0) + 1
            if kind in ("différent", "refusé") and counts[kind] <= 5:
                print(f"{kind} : graine {seed_of}\n{detail}")
    print(f"graine {seed} : " + ", ".join(f"{n} {k}" for k, n in sorted(counts.items())))
    return 0 if set(counts) <= {"bon", "arrêté"} else 1


if __name__ == "__main__":
    sys.exit(main())
