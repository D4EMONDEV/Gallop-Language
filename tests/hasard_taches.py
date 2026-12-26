#!/usr/bin/env python3
"""Donner des valeurs à d'autres tâches.

Chaque programme a des types tirés au hasard : struct, classes, enums, tableaux, dictionnaires, fonctions... et des objets que l'on
retrouve à plusieurs endroits, ou par une référence faible. Ces valeurs passent dans une tâche, un canal, parallelMap, un champ « static »
ou une exception, où la copie change. Le programme doit afficher la même chose avec
et sans --debug, où rien n'est optimisé, et une fois construit par la version de bootstrap/ ; et ne rien laisser en mémoire.

Usage : hasard_taches.py COMPILATEUR [--avant ANCIEN] [nombre de programmes] [graine]
"""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

env = dict(os.environ, NO_COLOR="1")


class Program:
    def __init__(self, rnd):
        self.rnd = rnd
        self.count = 0          # noms de variables
        self.structs, self.enums, self.senses = {}, {}, {}
        self.classes = [f"C{i}" for i in range(rnd.randrange(1, 4))]
        self.pool = []          # les objets du programme en cours : (nom, classe)
        for i in range(rnd.randrange(1, 4)):
            self.senses[f"D{i}"] = rnd.sample(["Nord", "Sud", "Haut", "Zut"], rnd.randrange(1, 5))
        for i in range(rnd.randrange(1, 4)):
            self.enums[f"E{i}"] = [[self.type(2) for _ in range(rnd.randrange(3))] for _ in range(rnd.randrange(1, 4))]
            if not any(self.enums[f"E{i}"]):
                self.enums[f"E{i}"].append(["string"])
        for i in range(rnd.randrange(1, 5)):
            self.structs[f"S{i}"] = [self.type(2) for _ in range(rnd.randrange(1, 5))]
        self.fields = {c: self.type(2) for c in self.classes}
        self.boxes = {c: f"B{c}" for c in self.classes}
        for c in self.classes:      # il faut pouvoir en créer un sans en avoir déjà d'autres
            if self.plain(c, frozenset()) is None:
                self.fields[c] = f"({self.fields[c]})?"
        self.weak = {c: rnd.choice(self.classes) for c in self.classes}

    def type(self, depth):
        rnd, kind = self.rnd, self.rnd.random()
        if depth == 0 or kind < 0.3:
            return rnd.choice(["int", "double", "bool", "char", "string", "string", "string"] + list(self.senses))
        if kind < 0.45:
            return rnd.choice(self.classes)
        if kind < 0.62 and (self.structs or self.enums):
            return rnd.choice(list(self.structs) + list(self.enums))
        inner = self.type(depth - 1)
        if kind < 0.72:
            return inner if inner.endswith("?") else inner + "?"
        if inner.endswith("?"):
            inner = f"({inner})"
        if kind < 0.84:
            return inner + "[]"
        if kind < 0.9 and not inner.endswith("]"):
            return f"{inner}[{rnd.randrange(1, 4)}]"
        keys = ["string", "int", "char"] + list(self.senses) + self.classes + [s for s, f in self.structs.items() if all(self.is_key(t) for t in f)]
        return f"{inner}[{rnd.choice(keys)}]"

    def is_key(self, type):
        return type in ("string", "int", "char", "bool") or type in self.senses or type in self.classes

    def value(self, type):
        rnd = self.rnd
        if type.startswith("(") and type.endswith(")"):
            return self.value(type[1:-1])
        if type.endswith("?"):
            return "null" if rnd.random() < 0.4 else self.value(type[:-1])
        if type.endswith("]"):
            at = type.rindex("[")
            inner, key = type[:at], type[at + 1:-1]
            if key == "":
                return "[" + ", ".join(self.value(inner) for _ in range(rnd.randrange(4))) + "]"
            if key.isdigit():
                return "[" + ", ".join(self.value(inner) for _ in range(int(key))) + "]"
            keys = {self.value(key) for _ in range(rnd.randrange(4))}
            return "[" + ", ".join(f"{k}: {self.value(inner)}" for k in sorted(keys)) + "]"
        if type == "int":
            return str(rnd.randrange(-9, 99))
        if type == "double":
            return f"{rnd.randrange(-9, 99)}.{rnd.randrange(10)}"
        if type == "bool":
            return rnd.choice(["true", "false"])
        if type == "char":
            return rnd.choice(["'a'", "'é'", "'€'"])
        if type == "string":
            return rnd.choice(['"fixe"', '""', '"é${graine}"', '"né ${graine * 7} fois".toUpper()', f'"{rnd.randrange(99)}"'])
        if type in self.senses:
            return f"{type}.{rnd.choice(self.senses[type])}"
        if type in self.enums:
            i = rnd.randrange(len(self.enums[type]))
            fields = self.enums[type][i]
            return f"{type}.K{i}" + (f"({', '.join(self.value(f) for f in fields)})" if fields else "")
        if type in self.structs:
            return f"{type} {{ " + ", ".join(f"f{i}: {self.value(f)}" for i, f in enumerate(self.structs[type])) + " }"
        known = [n for n, c in self.pool if c == type]
        if known and (rnd.random() < 0.8 or len(self.pool) > 12):
            return rnd.choice(known)
        return self.new_object(type)

    def new_object(self, type):
        """Une expression ; ce que contient l'objet ne parle que des objets qui existent déjà."""
        self.count += 1
        if self.count > 60:
            return f"nouveau{type}()"
        return f"{type} {{ n: {self.count}, b: {self.boxes[type]} {{ v: {self.value(self.fields[type])} }} }}"

    def text(self):
        rnd = self.rnd
        out = ["let graine = 6;"]
        for n, cases in self.senses.items():
            out.append(f"enum {n} {{ {', '.join(cases)} }}")
        for n, cases in self.enums.items():
            shown = [f"K{i}" + (f"({', '.join(f'x{j}: {t}' for j, t in enumerate(fields))})" if fields else "") for i, fields in enumerate(cases)]
            out.append(f"enum {n} {{ {', '.join(shown)} }}")
        for n, fields in self.structs.items():
            out.append(f"struct {n} {{ {' '.join(f'f{i}: {t};' for i, t in enumerate(fields))} }}")
        for c in self.classes:
            out.append(f"struct {self.boxes[c]} {{ v: {self.fields[c]}; }}")
            destructor = f"destructor() {{ if (n < 0) {{ println(\"fin de {c}\"); }} }}" if rnd.random() < 0.5 else ""
            out.append(f"class {c} {{ var n: int = 0; var b: {self.boxes[c]}; weak var w: {self.weak[c]}? = null; var g: (() => string)? = null; "
                       f"private var occupe: bool = false; {destructor} "
                       f"method(string) toString() {{ if (occupe) {{ return \"{c}#${{n}}...\"; }} occupe = true; let t = \"{c}#${{n}}(${{b}} ${{w?.n ?? -1}} ${{if (g == null) \"\" else g!()}})\"; "
                       "occupe = false; return t; } }")
        types = []
        while len(types) < 6:
            t = self.type(3)
            types.append(t[:-1] if t.endswith("?") else t)
            if types[-1].startswith("("):
                types.pop()
        statics = " ".join(f"static var s{i}: ({t})? = null; static method vide{i}() {{ s{i} = null; }}" for i, t in enumerate(types))
        out.append(f"class Fixes {{ {statics} static var nombre: int = 1; static var noms: string[] = []; }}")
        for i, t in enumerate(types):
            out.append(f"exception X{i} {{ v: {t}; }}")
            out.append(f"struct Y{i} {{ v: ({t})?; }}")
            out += self.trial(i, t)
        for c in self.classes:
            self.pool, self.count = [], 0
            out.append(f"method({c}) nouveau{c}() {{ {self.simple(c)} }}")
        out.append("method main() {")
        out += [f"    essai{i}();" for i in range(len(types))]
        out.append("    println(\"${Fixes.nombre} ${Fixes.noms}\");")
        out.append("}")
        return "\n".join(l for l in out if l) + "\n"

    def plain(self, type, inside):
        """Une valeur qui n'a besoin d'aucun objet déjà créé, ou null si c'est impossible."""
        fixed = {"int": "0", "double": "0.5", "bool": "true", "char": "'z'", "string": '"z"'}
        if type in fixed:
            return fixed[type]
        if type.startswith("(") and type.endswith(")"):
            return self.plain(type[1:-1], inside)
        if type.endswith("?"):
            return "null"
        if type.endswith("]"):
            size = type[type.rindex("[") + 1:-1]
            if not size.isdigit():
                return "[]"
            one = self.plain(type[:type.rindex("[")], inside)
            return one and "[" + ", ".join([one] * int(size)) + "]"
        if type in inside:
            return None
        inside = inside | {type}
        if type in self.senses:
            return f"{type}.{self.senses[type][0]}"
        if type in self.enums:
            for i, fields in enumerate(self.enums[type]):
                values = [self.plain(f, inside) for f in fields]
                if all(values):
                    return f"{type}.K{i}" + (f"({', '.join(values)})" if fields else "")
            return None
        if type in self.structs:
            values = [self.plain(f, inside) for f in self.structs[type]]
            return f"{type} {{ " + ", ".join(f"f{i}: {v}" for i, v in enumerate(values)) + " }" if all(values) else None
        value = self.plain(self.fields[type], inside)
        return value and f"{type} {{ n: 1000, b: {self.boxes[type]} {{ v: {value} }} }}"

    def simple(self, c):
        return f"return {self.plain(c, frozenset())};"

    def trial(self, i, t):
        rnd = self.rnd
        self.pool, self.count = [], 0
        out = [f"method essai{i}() {{", f"    println(\"--- {i}\");"]
        for k in range(rnd.randrange(2, 7)):
            c = rnd.choice(self.classes)
            out.append(f"    let p{k} = {self.new_object(c)};")
            self.pool.append((f"p{k}", c))
        out.append("    var compte = 0;")
        for n, c in self.pool:
            others = [m for m, d in self.pool if d == self.weak[c]]
            if others and rnd.random() < 0.6:
                out.append(f"    {n}.w = {rnd.choice(others)};")
            if rnd.random() < 0.4:
                other = rnd.choice(self.pool)[0]
                out.append(f"    {n}.g = () => {{ compte++; return \"g${{compte}}\"; }};" if rnd.random() < 0.6
                           else f"    {{ weak var autre: {dict(self.pool)[other]}? = {other}; {n}.g = () => \"${{autre?.n ?? -5}}\"; }}")
        first = self.pool[0][0]
        some = [n for n, _ in self.pool if rnd.random() < 0.6] or [first]
        change = " ".join(f"{n}.n += {100 * (k + 1)};" for k, n in enumerate(some))
        value = self.value(t)
        out.append(f"    let v: {t} = {value};")
        out.append("    println(v);")
        out.append(f"    let r = start(() => {{ {change} Fixes.noms.push(\"t\"); println(\"dedans ${{v}} ${{compte}}\"); return v; }}).wait();")
        out.append("    println(\"rendue ${r}\"); println(\"gardée ${v} ${compte}\");")
        out.append(f"    let canal = Channel<{t}>({rnd.choice(['', '', '9'])}); canal.send(v); canal.send(r); canal.send({self.value(t)}); {change} canal.send(v); canal.close();")
        out.append("    for (let m in canal) { println(\"reçue ${m}\"); }")
        out.append(f"    let tous: ({t})[] = [v, r, v, {self.value(t)}];")
        out.append("    println(tous.parallelMap(x => \"<${x}>\"));")
        out.append("    println(tous.parallelMap(x => x));")
        out.append(f"    Fixes.s{i} = v; Fixes.noms.push(\"e{i}\");")
        out.append(f"    let s = start(() => {{ {change} let texte = \"static ${{Y{i} {{ v: Fixes.s{i} }}}} ${{Fixes.noms}}\"; Fixes.vide{i}(); return texte; }}); println(s.wait()); println(s.wait());")
        out.append(f"    if (graine % 2 == 0) {{ Fixes.s{i} = null; }}" if rnd.random() < 0.7 else "")
        out.append(f"    let e = start(() => {{ {change} throw X{i} {{ v: v }}; }});")
        out.append(f"    for (let k in 1..2) {{ try {{ e.wait(); }} catch (x: X{i}) {{ println(\"attrapée ${{k}} ${{x.v}}\"); }} }}")
        out.append("    let une = start(() => v); let autre = une; let a = une.wait(); let b = autre.wait(); println(\"${a} ${b}\");")
        out.append("}")
        return out


def run(number):
    rnd = random.Random(seed * 1_000_003 + number)
    folder = Path(tempfile.mkdtemp(prefix=f"t{number}_", dir=work))
    source = folder / "p.gp"
    source.write_text(Program(rnd).text())
    found = []
    for name, program, extra in WAYS:
        done = subprocess.run([program, "build", "--leak-check", *extra, str(source), "-o", str(folder / name)], env=env, capture_output=True, text=True)
        if done.returncode != 0:
            return number, "compile", done.stderr[:1500], source
        try:
            done = subprocess.run([str(folder / name)], capture_output=True, text=True, timeout=30, stdin=subprocess.DEVNULL)
        except subprocess.TimeoutExpired:
            return number, "faux", f"la version {name} ne finit pas", source
        found.append((done.returncode, done.stdout, done.stderr))
    for (name, *_), other in zip(WAYS[1:], found[1:]):
        if other == found[0]:
            continue
        a, b = [f[1].splitlines() + f[2].splitlines() + [f"code {f[0]}"] for f in (found[0], other)]
        first = next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
        return number, "faux", f"ligne {first + 1}\n  normal : {(a + ['(rien)'])[first][:300]}\n  {name} : {(b + ['(rien)'])[first][:300]}", source
    if found[0][0] != 0:
        return number, "arrêt", found[0][2][:300], source
    for name in [w[0] for w in WAYS] + ["p.gp"]:
        (folder / name).unlink()
    folder.rmdir()
    return number, "bon", len(found[0][1]), source


args = sys.argv[1:]
old = Path(__file__).resolve().parent.parent / "bootstrap/gallop"
if "--avant" in args:
    i = args.index("--avant")
    old = os.path.abspath(args[i + 1])
    del args[i:i + 2]
compiler = os.path.abspath(args[0])
WAYS = [("normal", compiler, []), ("debug", compiler, ["--debug"]), ("avant", str(old), [])]
count = int(args[1]) if len(args) > 1 else 100
seed = int(args[2]) if len(args) > 2 else 1
work = tempfile.mkdtemp(prefix="gallop_taches_")
results = {"bon": 0, "faux": 0, "arrêt": 0, "compile": 0}
shown = letters = 0
with ThreadPoolExecutor(int(os.environ.get("N", 6))) as pool:
    for number, result, detail, source in pool.map(run, range(count)):
        results[result] += 1
        if result == "bon":
            letters += detail
        elif shown < 4 and result != "arrêt" or result == "faux" and shown < 8:
            shown += 1
            print(f"programme {number} ({result}) : {source}\n{detail}")
print(f"graine {seed} : {results['bon']} programmes identiques ({letters} lettres), {results['faux']} différents, "
      f"{results['arrêt']} arrêtés de la même façon, {results['compile']} refusés")
if not os.listdir(work):
    os.rmdir(work)
sys.exit(1 if results["faux"] or results["compile"] else 0)
