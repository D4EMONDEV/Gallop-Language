#!/usr/bin/env python3
"""De petites boucles sur des tableaux, tirées au hasard.

Le compilateur fait avancer deux éléments à la fois celles qu'il peut : voir compiler/m_pairs.gp. Chaque programme doit donner la même chose avec et sans
--debug, où rien n'est amélioré : les mêmes nombres, au dernier chiffre près, et le même arrêt quand un indice sort du tableau.

Usage : hasard_paires.py COMPILATEUR [nombre de programmes] [graine]
"""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REALS = ["a", "b", "c"]
WHOLES = ["p", "q", "r"]


class Writer:
    def __init__(self, seed):
        self.random = random.Random(seed)
        self.reach = 0          # le plus loin que l'on lise après i, et avant lui
        self.back = 0

    def index(self):
        far = self.random.choice([0] * 12 + [1, 2, 3, -1, -2, 5])
        self.reach, self.back = max(self.reach, far), max(self.back, -far)
        return "i" if far == 0 else f"i {'+' if far > 0 else '-'} {abs(far)}"

    def real(self, depth=0):
        pick, chance = self.random.choice, self.random.random()
        if depth < 3 and chance < 0.5:
            return f"({self.real(depth + 1)} {pick('+-*/+-*')} {self.real(depth + 1)})"
        if depth < 3 and chance < 0.6:
            return pick(["sqrt({})", "abs({})", "-({})"]).format(self.real(depth + 1))
        if chance < 0.9:
            return f"{pick(REALS)}[{self.index()}]"
        return pick(["k", "0.5", "1.5", "2.0", "double(i)", "double(i + 3)", "m[1][i]", "m[z][2]"])

    def whole(self, depth=0):
        pick, chance = self.random.choice, self.random.random()
        if depth < 3 and chance < 0.5:
            return f"({self.whole(depth + 1)} {pick(['+', '-', '&', '|', '^', '+', '-'])} {self.whole(depth + 1)})"
        if depth < 3 and chance < 0.7:
            return pick(["({} << 3)", "({} >>> 5)", "({} * 8)", "({} * 10)", "(~{})", "(-({}))", "({} >> 2)", "({} * 7)"]).format(self.whole(depth + 1))
        if chance < 0.9:
            return f"{pick(WHOLES)}[{self.index()}]"
        return pick(["n", "7", "-1", "100", "i", "i", "(i - 2)", "z"])

    def line(self):
        pick, chance = self.random.choice, self.random.random()
        if chance < 0.45:
            return f"{pick(REALS + ['m[z]'])}[{self.index()}] {pick(['=', '=', '=', '+=', '-=', '*='])} {self.real()};"
        if chance < 0.8:
            return f"{pick(WHOLES)}[{self.index()}] {pick(['=', '=', '=', '+=', '-=', '^='])} {self.whole()};"
        if chance < 0.93:
            return f"total {pick(['+=', '-=', '+=', '^=', '|=', '&='])} {self.whole()};"
        return f"sum += {self.real()};"

    def heavy(self):
        """Tant de constantes que les registres manquent."""
        pick = self.random.choice
        isReal = self.random.random() < 0.6
        text = f"{pick('abc')}[i]" if isReal else f"{pick('pqr')}[i]"
        for n in self.random.sample(range(1, 200), self.random.randint(9, 18)):
            text = (f"({text} {pick('+-*')} {n}.25)" if isReal else f"({text} {pick('+-^')} {n * 1001})") if self.random.random() < 0.8 else (
                f"({text} + {pick('abc')}[i] * {n}.75)" if isReal else f"({text} ^ ({pick('pqr')}[i] + {n * 77}))")
        return f"{pick('abc') if isReal else pick('pqr')}[i] = {text};"

    def loop(self, k, stops):
        self.reach = self.back = 0
        lines = [self.line() for _ in range(self.random.choice([1, 1, 1, 2, 2, 3]))]
        if self.random.random() < 0.15:
            lines[0] = self.heavy()
        if self.random.random() < 0.2:
            lines.insert(0, f"let v = {self.real()};")
            lines.append(f"{self.random.choice(REALS)}[i] = v;")
        if self.random.random() < 0.2:      # une valeur gardée d'un tour à l'autre
            kept, use = self.random.choice([(f"avant = {self.whole()};", "{}[i] = avant;"), ("avant = {}[i];", "{}[i] = avant + i;"),
                                            (f"avantVrai = {self.real()};", None)])
            use = use.format(self.random.choice(WHOLES)) if use else f"{self.random.choice(REALS)}[i] = avantVrai * 0.5;"
            both = [use, kept.format(self.random.choice(WHOLES)) if "{}" in kept else kept]
            if self.random.random() < 0.2:
                both.reverse()
            at = self.random.randint(0, len(lines))
            lines[at:at] = both
        end = self.random.choice(["n", "a.length", "z + n", str(self.random.randint(0, 40))])
        limit = f"{end}" if stops else f"min({end}, a.length - {self.reach})"
        if self.random.random() < 0.3:      # une fin connue d'avance
            limit = str(max(self.size - self.reach, 0) if not stops else self.size + self.random.randint(-1, 2))
        start = self.random.choice([str(self.back), str(self.back), str(self.back + 1), f"z + {self.back}"])
        if stops and self.random.random() < 0.6:        # `a[i - 1]` dès le premier tour
            start = self.random.choice(["0", "0", "0", "0 - z", "-1"])
        far = limit if stops else "end"
        head, foot, form = [], [], self.random.random()
        if form < 0.4:
            head = [f"    for (let i in {start}..<{far}) {{"]
        elif form < 0.7:
            head = [f"    for (let i in {start}..{far} - 1) {{"]
        elif form < 0.8:
            head = [f"    let dernier = {far} - 1;", f"    for (let i in {start}..dernier) {{"]
        else:
            head = [f"    var i = {start};", f"    while (i < {far}) {{" if form < 0.9 else f"    while (i <= {far}{'' if stops and self.random.random() < 0.6 else ' - 1'}) {{"]
            lines.append("i++;")
            foot = ["    println(i);"]
        return [f"method l{k}(a: double[], b: double[], c: double[], p: int[], q: int[], r: int[], m: double[][], k: double, n: int, z: int) {{",
                "    var total = 5; var sum = 0.25; var avant = 3; var avantVrai = 1.5;",
                *([] if stops else [f"    let end = {limit};"]),
                *head, "        " + " ".join(lines), "    }", *foot,
                '    println("${total} ${sum}' + (" ${avant} ${avantVrai}" if self.random.random() < 0.4 else "") + '");', "}"]

    def program(self):
        pick = self.random.choice
        out, calls = [], []
        size = self.size = pick([0, 1, 3, 4, 5, 7, 8, 9, 16, 17, 33, 100])
        for k in range(10):
            stops = k == 9 and self.random.random() < 0.7
            out += self.loop(k, stops)
            # Parfois deux fois le même tableau.
            reals = [pick(REALS) for _ in range(3)] if self.random.random() < 0.3 else REALS
            wholes = [pick(WHOLES) for _ in range(3)] if self.random.random() < 0.3 else WHOLES
            if stops:       # et l'un d'eux plus court
                reals = [f"{x}.slice(0, max({x}.length - {self.random.randint(0, 5)}, 0))" if self.random.random() < 0.3 else x for x in reals]
            n = pick([size, size, size, size // 2, size + 2 if stops else size])
            calls.append(f"    l{k}({', '.join(reals + wholes)}, m, {pick(['1.25', '-0.3', '3.0'])}, {n}, {pick([0, 0, 1])});")
            calls.append("    show(a, b, c, p, q, r, m);")
        return "\n".join(out + [
            "method show(a: double[], b: double[], c: double[], p: int[], q: int[], r: int[], m: double[][]) {",
            '    println("${a} ${b} ${c}"); println("${p} ${q} ${r} ${m}");',
            "    for (let t in [a, b, c, m[0], m[1]]) { for (let i, x in t) { if (!(abs(x) < 1000000.0)) { t[i] = double(i) * 0.7 - 3.0; } } }",
            "}",
            "method main() {", f"    seedRandom({self.random.randint(1, 1000)});",
            *(f"    let {x} = (0..<{size}).map(_ => random() * 20.0 - 5.0);" for x in REALS),
            *(f"    let {x} = (0..<{size}).map(_ => random(-1000..1000));" for x in WHOLES),
            f"    let m = (0..1).map(_ => (0..<{max(size, 3)}).map(_ => random() * 9.0));", *calls, "}", ""])


def main():
    compiler = str(Path(sys.argv[1]).resolve())
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 100
    first = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    env = dict(os.environ, NO_COLOR="1")
    with tempfile.TemporaryDirectory(prefix="gallop-paires-") as folder:
        def run(seed):
            text = Writer(seed).program()
            path = Path(folder, f"p{seed}.gp")
            path.write_text(text)
            fast, plain = (subprocess.run([compiler, "run", *more, str(path)], capture_output=True, text=True, env=env, timeout=60)
                           for more in ([], ["--debug"]))
            if "── " in plain.stderr and f"p{seed}.gp" in plain.stderr and not plain.stdout:
                return f"graine {seed} : ne se compile pas\n{text}\n{plain.stderr}", 0
            same = (fast.stdout, fast.returncode, fast.stderr) == (plain.stdout, plain.returncode, plain.stderr)
            return None if same else (f"graine {seed} :\n{text}\n--- améliorée\n{fast.stdout[-3000:]}{fast.stderr}\n--- telle quelle\n"
                                      f"{plain.stdout[-3000:]}{plain.stderr}"), plain.returncode != 0
        with ThreadPoolExecutor(4) as pool:
            results = list(pool.map(run, range(first, first + count)))
    wrong = [w for w, _ in results if w]
    for w in wrong[:int(os.environ.get("MONTRER", 2))]:
        print(w)
    print(f"{count - len(wrong)}/{count} programmes au hasard donnent le même résultat, dont {sum(s for _, s in results)} qui s'arrêtent en route")
    sys.exit(1 if wrong else 0)


main()
