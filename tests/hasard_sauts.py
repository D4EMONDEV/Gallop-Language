#!/usr/bin/env python3
"""Des additions qui dépendent d'un test, dans des boucles tirées au hasard.

Le compilateur les écrit sans saut quand il le peut : voir addPlainly, dans compiler/m_optimize.gp. Chaque programme doit afficher la même chose avec et
sans --debug, où rien n'est amélioré.

Usage : hasard_sauts.py COMPILATEUR [nombre de programmes] [graine]
"""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

NAMES = ["a", "b", "c", "d"]


class Writer:
    def __init__(self, seed):
        self.random = random.Random(seed)

    def value(self):
        pick = self.random.choice
        return pick(["x", "x", "i", "y", str(self.random.randint(-9, 9)), pick(NAMES)])

    def condition(self, depth=0):
        pick, chance = self.random.choice, self.random.random()
        if depth < 2 and chance < 0.35:
            return f"({self.condition(depth + 1)} {pick(['&&', '||'])} {self.condition(depth + 1)})"
        if chance < 0.45:
            return f"x % {pick([2, 3, 4])} {pick(['==', '!='])} 0"
        if depth < 2 and chance < 0.5:
            return f"!({self.condition(depth + 1)})"
        return f"{self.value()} {pick(['<', '>', '<=', '>=', '==', '!='])} {self.value()}"

    def addition(self):
        pick, chance, name = self.random.choice, self.random.random(), self.random.choice(NAMES)
        if chance < 0.35:
            return f"{name}{pick(['++', '--'])};"
        if chance < 0.7:
            return f"{name} {pick(['+=', '-='])} {pick(['1', '2', '4', '8', '3', 'x', 'i', 'y'])};"
        return f"y = {self.value()};" if chance < 0.8 else f"{name} = {name} + {self.value()};"

    def block(self, depth=0):
        body = " ".join(self.addition() for _ in range(self.random.choice([1, 1, 1, 2, 3])))
        if depth < 2 and self.random.random() < 0.2:
            body += " " + self.block(depth + 1)
        other = f" else {{ {self.addition()} }}" if self.random.random() < 0.25 else ""
        return f"if ({self.condition()}) {{ {body} }}{other}"

    def program(self):
        lines = ["method main() {", "    let t = (1..200).map(_ => random(-9..9));"]
        for _ in range(12):
            blocks = " ".join(self.block() for _ in range(self.random.randint(1, 4)))
            end = self.random.choice(["", "if (a > 100000) { break; }", "a = a & 0xFFFF;"])
            lines += ["    { var a = 0; var b = 1; var c = 2; var d = 3; var y = 0;",
                      f"      for (let i, x in t) {{ {blocks} {end} }}",
                      '      println("${a} ${b} ${c} ${d} ${y}"); }']
        return "\n".join(lines).replace("{\n", "{\n    seedRandom(5);\n", 1) + "\n}\n"


def main():
    compiler = str(Path(sys.argv[1]).resolve())
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 100
    first = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    env = dict(os.environ, NO_COLOR="1")
    with tempfile.TemporaryDirectory(prefix="gallop-sauts-") as folder:
        def run(seed):
            text = Writer(seed).program()
            path = Path(folder, f"p{seed}.gp")
            path.write_text(text)
            fast, plain = (subprocess.run([compiler, "run", *more, str(path)], capture_output=True, text=True, env=env, timeout=60)
                           for more in ([], ["--debug"]))
            # Un nombre peut devenir trop grand, mais alors au même endroit ; 1 : le programme ne se compile pas.
            same = (fast.stdout, fast.returncode, fast.stderr) == (plain.stdout, plain.returncode, plain.stderr) and plain.returncode != 1
            return None if same else f"graine {seed} :\n{text}\n--- améliorée\n{fast.stdout}{fast.stderr}\n--- telle quelle\n{plain.stdout}{plain.stderr}"
        with ThreadPoolExecutor(4) as pool:
            wrong = [w for w in pool.map(run, range(first, first + count)) if w]
    for w in wrong[:3]:
        print(w)
    print(f"{count - len(wrong)}/{count} programmes au hasard donnent le même résultat")
    sys.exit(1 if wrong else 0)


main()
