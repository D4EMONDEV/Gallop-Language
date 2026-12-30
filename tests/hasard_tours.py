#!/usr/bin/env python3
"""De petites boucles dont on connaît d'avance tous les tours, tirées au hasard.

Le compilateur écrit leurs tours l'un après l'autre : voir compiler/m_turns.gp. Chaque programme doit donner la même chose avec et sans --debug, où rien
n'est amélioré : les mêmes nombres, et le même arrêt quand un indice sort du tableau ou qu'un nombre devient trop grand.

Usage : hasard_tours.py COMPILATEUR [nombre de programmes] [graine]
"""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path


class Writer:
    def __init__(self, seed):
        self.random = random.Random(seed)
        self.names = 0
        self.stops = False          # ce programme peut s'arrêter en route

    def number(self, inside, depth=0):
        """Un int ; `inside` : les compteurs des boucles autour, et les nombres que l'on connaît."""
        pick, chance = self.random.choice, self.random.random()
        if depth < 2 and chance < 0.45:
            return f"({self.number(inside, depth + 1)} {pick('+-*+-')} {self.number(inside, depth + 1)})"
        if depth < 2 and chance < 0.6:
            return f"({self.number(inside, depth + 1)} {pick('/%')} {pick([2, 3, 5, 7, 8, -3])})"
        if chance < 0.7:
            return pick([f"g[{self.cell(inside)}][{self.cell(inside)}]", f"t[{self.cell(inside, 'z')}]", f"fixe[{self.cell(inside, '4')}]", f"tab[{self.cell(inside, '3')}][{self.cell(inside, '3')}]"])
        return pick([*inside, *inside, *inside, "x", "y", "n", str(self.random.randint(-4, 9))])

    def cell(self, inside, size="n"):
        """Un indice : toujours bon, sauf dans un programme qui s'arrête."""
        pick, i = self.random.choice, self.random.choice([*inside, "x", "1"])
        if self.stops and self.random.random() < 0.1:
            return pick([i, i, f"{i} + 1", f"{i} - 1", f"x + {i}"])
        return pick([f"wrap({i} + {size}) & 1", f"(({i} + {self.random.randint(-2, 9)}) % {size} + {size}) % {size}", f"abs({i} % {size})"])

    def test(self, inside):
        pick = self.random.choice
        one = lambda: f"{self.number(inside, 1)} {pick(['==', '!=', '<', '>', '<=', '>='])} {self.number(inside, 1)}"
        return one() if self.random.random() < 0.7 else f"{one()} {pick(['&&', '||'])} {one()}"

    def step(self, inside, depth, loops):
        pick, chance = self.random.choice, self.random.random()
        if depth < 3 and chance < 0.3:
            return self.loop(inside, depth)
        if chance < 0.42:
            return [f"if ({self.test(inside)}) {{", *self.steps(inside, depth + 1, loops, 2), "}",
                    *(["else {", *self.steps(inside, depth + 1, loops, 2), "}"] if self.random.random() < 0.4 else [])]
        if chance < 0.5 and loops:
            return [f"if ({self.test(inside)}) {{ {pick(['break', 'continue'])}; }}"]
        if chance < 0.53:
            return [f"if ({self.test(inside)}) {{ return x; }}"]
        if chance < 0.62:
            return [f"g[{self.cell(inside)}][{self.cell(inside)}] = {self.small(inside)};"]
        if chance < 0.69:
            return [f"t[{self.cell(inside, 'z')}] {pick(['=', '+='])} {self.small(inside)};"]
        if chance < 0.74:
            return [f"tab[{self.cell(inside, '3')}][{self.cell(inside, '3')}] = {self.small(inside)};"]
        if chance < 0.8:
            return [f"r += {pick([*inside, 'x'])} * 0.5;", f"reels[{self.cell(inside, '3')}] += r;"]
        if chance < 0.84:
            return [f"p = p with {{ a: p.b + {pick(inside or ['1'])}, b: p.a }};"]
        if self.stops and chance < 0.87:
            return [f"y += 9223372036854775000 * ({self.number(inside, 2)} & 1);"]
        if chance < 0.93:
            return [f"if ({self.test(inside)}) {{ x++; }}"]
        return [f"{pick(['x', 'y'])} = ({pick(['x', 'y'])} * 31 + {self.small(inside)}) % 100003;"]

    def small(self, inside):
        return f"({self.number(inside)}) % 1000"

    def steps(self, inside, depth, loops, most=3):
        out = []
        for _ in range(self.random.randint(1, most)):
            out += self.step(inside, depth, loops)
        return out

    def loop(self, inside, depth):
        pick, kind = self.random.choice, self.random.random()
        name = f"i{self.names}"
        self.names += 1
        turns, first = self.random.choice([1, 2, 3, 3, 3, 4, 4, 5, 8, 9, 10, 0]), self.random.randint(-3, 3)
        before, start, end = [], [], []
        if self.random.random() < 0.25:         # ce qu'un tour laisse au suivant, et à lui seul
            before, start = [f"var a{name}: int? = null;"], [f"if (let a = a{name}) {{ x = (x * 3 + a) % 1000; }}"]
            end = [f"{f'if ({self.test(inside)}) ' + '{ ' if self.random.random() < 0.5 else '{ '}a{name} = {self.small([*inside, name])}; }}"]
        if self.stops and self.random.random() < 0.4:
            kind = 0.85
        body = lambda: [*start, *self.steps([*inside, name], depth + 1, True), *end]
        if kind < 0.35:
            return [*before, f"for (let {name} in {first}..<{first + turns}) {{", *body(), "}"]
        if kind < 0.6:
            return [*before, f"for (let {name} in {first}..{first + turns - 1}) {{", *body(), "}"]
        if kind < 0.7:
            return [*before, f"for (let {name} in {first + turns}..{first} by -1) {{", *body(), "}"]
        if kind < 0.8:
            return [*before, f"for (let {name} in fixe) {{", *body(), "}"]
        if kind < 0.9:          # le compteur sert encore après
            by = pick([1, 1, 2, 3])
            return [*before, f"var {name} = {first};", f"while ({name} < {first + turns * by}) {{", f"{name} += {by};", *body(), "}", f"x = (x + {name}) % 1000;"]
        by = pick([1, 2, -1])
        return [*before, f"for (var {name} = {first}; {name} {pick(['!=', '<' if by > 0 else '>'])} {first + turns * by}; {name} += {by}) {{", *body(), "}"]

    def program(self):
        out, calls = [], []
        for k in range(8):
            self.stops = k == 7
            out += [f"method(int) f{k}(g: int[][], t: int[], n: int, z: int, from: int) {{",
                    "    var x = from; var y = 1; var r = 0.5; var p = Deux { a: 1, b: 2 };",
                    "    var fixe: int[4] = [3, from & 7, 2, 1]; var tab: int[3][3] = [[1, 2, 3], [4, 5, 6], [7, 8, 9]]; var reels: double[3] = [0.5, 1.5, 2.5];",
                    *("    " + s for _ in range(self.random.randint(1, 2)) for s in self.loop([], 0)),
                    '    println("${y} ${r} ${p.a} ${p.b} ${fixe} ${tab} ${reels}");', "    return x;", "}"]
            calls += [f"        println(f{k}(g, t, {n}, {z}, {self.random.randint(-5, 5)})); println(\"${{g}} ${{t}}\");" for n, z in [(3, 5), (5, 4)]]
        return "\n".join(["struct Deux { a: int; b: int; }", *out, "method main() {", "    for (let tour in 1..3) {",
                          "        let g = (0..4).map(j => (0..4).map(i => j * 7 % 5 + i)); let t = [5, 4, 3, 2, 1];", *calls, "    }", "}", ""])


def main():
    compiler = str(Path(sys.argv[1]).resolve())
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 100
    first = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    env = dict(os.environ, NO_COLOR="1")
    with tempfile.TemporaryDirectory(prefix="gallop-tours-") as folder:
        def run(seed):
            text = Writer(seed).program()
            path = Path(folder, f"p{seed}.gp")
            path.write_text(text)
            exe = str(path.with_suffix(".exe"))
            results = []
            for more in ([], ["--debug"]):
                made = subprocess.run([compiler, "build", *more, str(path), "-o", exe], capture_output=True, text=True, env=env)
                if made.returncode != 0:
                    return ("refus", f"graine {seed} : ne se compile pas\n{text}\n{made.stderr}{made.stdout}")
                try:
                    r = subprocess.run([exe], capture_output=True, text=True, env=env, timeout=10)
                except subprocess.TimeoutExpired:
                    results.append("trop long")
                    continue
                results.append((r.stdout, r.returncode, r.stderr))
            fast, plain = results
            if fast == plain:
                return ("trop long" if plain == "trop long" else "arrêt" if plain[1] else "bon", "")
            return ("faux", f"graine {seed} :\n{text}\n--- améliorée\n{fast[0][-3000:]}{fast[2:]}\n--- telle quelle\n{plain[0][-3000:]}{plain[2:]}")
        with ThreadPoolExecutor(4) as pool:
            results = list(pool.map(run, range(first, first + count)))
    kinds = [k for k, _ in results]
    wrong = [w for k, w in results if k in ("faux", "refus")]
    for w in wrong[:int(os.environ.get("MONTRER", 2))]:
        print(w)
    print(f"{count - len(wrong)}/{count} programmes au hasard donnent le même résultat, dont {kinds.count('arrêt')} qui s'arrêtent en route et "
          f"{kinds.count('trop long')} sans fin")
    sys.exit(1 if wrong else 0)


main()
