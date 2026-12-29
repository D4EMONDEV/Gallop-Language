#!/usr/bin/env python3
"""Des constantes aux lignes de longueurs différentes, au milieu d'instructions tirées au hasard.

Chaque programme existe en deux versions : l'une lit la constante T, l'autre appelle une méthode t() qui refait le tableau à chaque fois. Rien
de ce que l'on fait d'une ligne ne doit changer la constante : les deux affichent donc la même chose, et libèrent tous leurs tableaux.

Usage : hasard_constantes.py GALLOP [nombre de programmes] [graine]
"""
import concurrent.futures, os, random, re, resource, subprocess, sys, tempfile
from pathlib import Path

GALLOP = str(Path(sys.argv[1]).resolve())
COUNT = int(sys.argv[2]) if len(sys.argv) > 2 else 60
SEED = int(sys.argv[3]) if len(sys.argv) > 3 else random.randrange(1000000)
METHODS = 8
HELPERS = """
method(int) compte(t: int[]) { return t.length * 100 + t.sum(); }
method(int) compte(t: int[][]) { return t.length * 1000 + t.map(l => l.length).sum(); }
method abîme(t: int[]) { t.push(t.length); t[0] = 50; }
method abîme(t: int[][]) { t.push([8]); t[0].push(9); }
method(int[]) rend(t: int[]) { return t; }
method(int[][]) rend(t: int[][]) { return t; }
struct Boite { un: int[]; deux: int[][]; }
"""


class Maker:
    def __init__(self, seed):
        self.r = random.Random(seed)
        self.names = 0
        self.tables = {}

    def new(self):
        self.names += 1
        return f"v{self.names}"

    # Un tableau de cette profondeur, dont les lignes n'ont jamais toutes la même longueur.
    def table(self, depth):
        if depth == 1:
            return [self.r.randrange(10) for _ in range(self.r.randint(1, 4))]
        rows = [self.table(depth - 1) for _ in range(self.r.randint(2, 4))]
        if len({len(row) for row in rows}) == 1:
            rows[0] = rows[0] + [self.r.randrange(10) if depth == 2 else [1]]
        return rows

    # Une expression de cette profondeur : une ligne d'une constante, une variable, ou ce qu'en donne une méthode.
    def value(self, depth, scope, deep=0):
        ways = [lambda: self.row(depth)] * 4
        known = [n for n, d in scope if d == depth]
        if known:
            ways += [lambda: self.r.choice(known)] * 4
        if deep < 2:
            ways += [lambda: f"rend({self.value(depth, scope, deep + 1)})", lambda: f"(if ({self.number(scope, deep + 1)} % 2 == 0) {self.value(depth, scope, deep + 1)} else {self.value(depth, scope, deep + 1)})",
                     lambda: f"{self.value(depth, scope, deep + 1)}.copy()", lambda: f"({self.value(depth, scope, deep + 1)} + {self.value(depth, scope, deep + 1)})",
                     lambda: f"{self.value(depth, scope, deep + 1)}.slice(0, 1)", lambda: f"(() => {self.value(depth, scope, deep + 1)})()",
                     lambda: f"Boite {{ un: {self.value(1, scope, deep + 1)}, deux: {self.value(2, scope, deep + 1)} }}.{'un' if depth == 1 else 'deux'}"]
            if depth == 1:
                ways += [lambda: f"{self.value(2, scope, deep + 1)}.last()", lambda: f"{self.value(2, scope, deep + 1)}.flatten()", lambda: f"({self.value(1, scope, deep + 1)}).map(x => x + 1)",
                         lambda: f"{self.value(2, scope, deep + 1)}[0]"]
            else:
                ways += [lambda: f"{self.value(2, scope, deep + 1)}.map(l => rend(l))", lambda: f"{self.value(2, scope, deep + 1)}.filter(l => l.length > 1 || l[0] < 5)",
                         lambda: f"[{self.value(1, scope, deep + 1)}, {self.value(1, scope, deep + 1)}]"]
        return self.r.choice(ways)()

    def row(self, depth):
        name = self.r.choice([n for n, (d, _) in self.tables.items() if d > depth])
        at, text = self.tables[name][1], f"{name}@"
        for _ in range(self.tables[name][0] - depth):
            i = self.r.randrange(len(at))
            text += f"[{i}]" if self.r.random() < 0.5 else f"[id({i})]"
            at = at[i]
        return text

    def number(self, scope, deep=0):
        return self.r.choice([lambda: f"compte({self.value(self.r.choice([1, 2]), scope, deep)})", lambda: f"{self.value(1, scope, deep)}[0]", lambda: f"{self.value(self.r.choice([1, 2]), scope, deep)}.length",
                              lambda: f"{self.value(2, scope, deep)}.map(l => l.length + l[0]).sum()", lambda: f"{self.r.randrange(9)}"])()

    def block(self, scope, deep):
        scope, lines = list(scope), []
        for _ in range(self.r.randint(2, 6 - deep)):
            lines.append(self.stmt(scope, deep))
        return "\n".join(lines)

    def stmt(self, scope, deep):
        depth = self.r.choice([1, 2])
        own = [(n, d) for n, d in scope]
        what = self.r.random()
        if what < 0.35:
            name, value = self.new(), self.value(depth, scope)
            scope.append((name, depth))
            return f"{self.r.choice(['let', 'let', 'let', 'var'])} {name} = {value};"
        if what < 0.55 and own:
            name, d = self.r.choice(own)
            if d == 1:
                return self.r.choice([f"{name}.push({self.number(scope)});", f"{name}[0] = {self.number(scope)};", f"{name}.reverse();", f"{name}.sort();", f"{name}.pushAll({self.value(1, scope)});", f"abîme({name});"])
            return self.r.choice([f"{name}.push({self.value(1, scope)});", f"{name}[0] = {self.value(1, scope)};", f"{name}[0].push({self.number(scope)});", f"{name}[0][0] = {self.number(scope)};", f"abîme({name});",
                                  f"{name}.pushAll({self.value(2, scope)});"])
        if what < 0.7:
            return f'println("${{{self.value(depth, scope)}}} ${{{self.number(scope)}}}");'
        if what < 0.75:
            return f"println({self.value(depth, scope)} == {self.value(depth, scope)});"
        if what < 0.8:
            return f"abîme({self.value(depth, scope)});"
        if what < 0.93 and deep < 2:
            whole = [n for n, (d, _) in self.tables.items() if d == 3]
            name = self.new()
            # Le corps pourrait agrandir une variable sans fin : on en parcourt une copie.
            values, depth = self.r.choice([(self.value(2, scope) + ".copy()", 1), (self.row(2), 1), (self.r.choice(whole) + "@", 2)])
            bound = f"{self.new()}, {name}" if self.r.random() < 0.3 else name
            return f"for (let {bound} in {values}) {{\n{self.block(scope + [(name, depth)], deep + 1)}\n}}"
        if deep < 2:
            return f"if ({self.number(scope)} % 2 == 0) {{\n{self.block(scope, deep + 1)}\n}}"
        return f"println({self.number(scope)});"

    def program(self):
        for i in range(4):
            depth = self.r.choice([2, 3]) if i > 1 else 2 + i
            self.tables[f"T{i}"] = (depth, self.table(depth))
        text = [HELPERS, "method(int) id(n: int) { return n; }"]
        text += [f"method f{i}() {{\n{self.block([], 0)}\n}}" for i in range(METHODS)]
        shown = " ".join(f"${{{n}@}}" for n in self.tables)
        text.append("method main() {\n" + "\n".join(f"f{i}();" for i in range(METHODS)) + f'\nprintln("{shown}");\n}}')
        text = "\n".join(text)
        kind = lambda n: "int" + "[]" * (self.tables[n][0] - 1) + f"[{len(self.tables[n][1])}]"
        constant = "\n".join(f"let {n} = {t};" for n, (_, t) in self.tables.items()) + text.replace("@", "")
        made = "\n".join(f"method({kind(n)}) {n}() {{ return {t}; }}" for n, (_, t) in self.tables.items()) + text.replace("@", "()")
        return constant, made


def check(seed):
    with tempfile.TemporaryDirectory(prefix="gallop-constantes-") as folder:
        shown = []
        for name, text in zip(("constante", "méthode"), Maker(seed).program()):
            source, exe = Path(folder, f"{name}.gp"), Path(folder, name)
            source.write_text(text)
            built = subprocess.run([GALLOP, "build", "--leak-check", source, "-o", exe], capture_output=True, text=True, env=os.environ | {"NO_COLOR": "1"})
            if built.returncode:
                return seed, f"{name} : ne se compile pas\n{built.stderr[:900]}", 0
            try:
                ran = subprocess.run([exe], capture_output=True, text=True, timeout=5, preexec_fn=lambda: resource.setrlimit(resource.RLIMIT_AS, (1 << 29, 1 << 29)))
            except subprocess.TimeoutExpired:
                return seed, f"{name} : ne se termine pas", 0
            if ran.returncode not in (0, 101) or "fuite" in ran.stderr:
                return seed, f"{name} : code {ran.returncode} {ran.stderr[:300]}", 0
            # Un programme peut s'arrêter de lui-même, par exemple sur un tableau vide : l'autre doit alors le faire aussi, pour la même raison.
            shown.append(ran.stdout.splitlines() + [re.sub(r"(?m)^(╭─ \w+) ── .*$", r"\1", ran.stderr)])
        for i, (a, b) in enumerate(zip(*shown)):
            if a != b:
                return seed, f"ligne {i + 1}\n    constante : {a[:300]}\n    méthode   : {b[:300]}", 0
        return seed, None if len(shown[0]) == len(shown[1]) else "pas le même nombre de lignes", len(shown[0])


failures = lines = 0
with concurrent.futures.ThreadPoolExecutor(6) as pool:
    for seed, problem, count in pool.map(check, range(SEED, SEED + COUNT)):
        lines += count
        if problem:
            failures += 1
            if failures < 4:
                print(f"ÉCHEC graine {seed} : {problem}")
print(f"constantes : {COUNT} programmes à partir de la graine {SEED}, {lines} lignes comparées, {failures} échec{'s' if failures > 1 else ''}")
sys.exit(1 if failures else 0)
