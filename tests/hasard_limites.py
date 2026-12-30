#!/usr/bin/env python3
"""Des calculs tirés au hasard, tout près de ce que contient un int.

Python, dont les nombres n'ont pas de limite, fait les mêmes. Chaque méthode doit donner le nombre exact, ou s'arrêter en montrant le premier calcul qui
va trop loin ; entre les parenthèses de wrap, elle repart de l'autre bout. Chaque programme est construit deux fois, avec et sans --debug.

Certaines méthodes parcourent des tableaux plus longs, presque toujours de petits nombres : le compilateur les fait alors deux par deux, tant qu'aucun
nombre n'est trop grand (voir compiler/m_pairs.gp).

Une méthode qui s'appelle elle-même peut additionner dans un autre ordre (voir compiler/m_recursion.gp) : son résultat est alors exact s'il tient dans un
int, même si l'ordre écrit allait trop loin en route.

Usage : hasard_limites.py COMPILATEUR [nombre de programmes] [graine]
"""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

LEAST, MOST = -(1 << 63), (1 << 63) - 1
NUMBERS = [0, 1, -1, 2, 3, 5, 7, 10, -3, 100, 1 << 31, -(1 << 31), 3037000499, 3037000500, -3037000500, 1 << 61, 1 << 62, -(1 << 62), MOST, LEAST, MOST - 1, LEAST + 1,
           MOST // 2, MOST // 3, LEAST // 3, 6148914691236517205]
METHODS, INPUTS = 12, 14


class Far(Exception):
    pass


def around(n):
    return (n + (1 << 63)) % (1 << 64) - (1 << 63)


EXACT = "exact"         # à la place de vrai ou faux : sans aucune limite


def fit(n, isWrapped, what):
    if LEAST <= n <= MOST or isWrapped == EXACT:
        return n
    if isWrapped:
        return around(n)
    raise Far(f"{what} est trop {'grand' if n > 0 else 'petit'} pour un « int ».")


def divided(a, b):
    n = abs(a) // abs(b)
    return n if (a < 0) == (b < 0) else -n


# Chaque valeur est un texte de Gallop, et ce qu'elle vaut : une fonction qui reçoit les variables, et si wrap l'entoure.
class Writer:
    def __init__(self, seed):
        self.random = random.Random(seed)

    def number(self):
        n = self.random.choice(NUMBERS) if self.random.random() < 0.4 else self.random.randint(-20, 20)
        return (f"({n})" if n < 0 else str(n)), n

    def name(self):
        n = self.random.choice(self.names)
        return n, lambda v, w: v[n]

    def value(self, depth=0):
        pick, chance = self.random.choice, self.random.random()
        if depth >= 3 or chance < 0.25:
            return self.name()
        at, a = self.value(depth + 1)
        if chance < 0.7:
            op = pick("++-*")
            if self.random.random() < 0.45:
                bt, n = self.number()
                b = lambda v, w: n
            else:
                bt, b = self.value(depth + 1)

            def work(v, w):
                x, y = a(v, w), b(v, w)
                return fit(x + y if op == "+" else x - y if op == "-" else x * y, w, f"{x} {op} {y}")
            return f"({at} {op} {bt})", work
        if chance < 0.74:
            return f"wrap({at} * 3 + 1)", lambda v, w: around(a(v, True) * 3 + 1)
        if chance < 0.78:
            return f"(-({at}))", lambda v, w: (lambda x: fit(-x, w, f"-({x})"))(a(v, w))
        if chance < 0.81:
            return f"abs({at})", lambda v, w: (lambda x: fit(abs(x), w, f"-({x})"))(a(v, w))
        if chance < 0.84:
            n = pick([0, 1, 2, 3, 5, 20, 39, 40, 62, 63, 64])
            return f"pow({at}, {n})", lambda v, w: (lambda x: fit(x ** n, w, f"pow({x}, {n})"))(a(v, w))
        if chance < 0.9:
            if self.random.random() < 0.5:
                n = pick([2, 3, 7, 8, -5, 10])
                bt, b = (f"({n})" if n < 0 else str(n)), lambda v, w: n
            else:
                name = pick(self.names)
                bt, b = f"({name} | 1)", lambda v, w: v[name] | 1
            if self.random.random() < 0.5:
                return f"({at} / {bt})", lambda v, w: (lambda x, y: fit(divided(x, y), w, f"{x} / {y}"))(a(v, w), b(v, w))
            return f"({at} % {bt})", lambda v, w: (lambda x, y: x - y * divided(x, y))(a(v, w), b(v, w))
        n = self.random.randint(1, 63)
        return pick([(f"({at} >> {n})", lambda v, w: a(v, w) >> n), (f"({at} >>> {n})", lambda v, w: around(a(v, w) % (1 << 64) >> n)),
                     (f"({at} << {n})", lambda v, w: around(a(v, w) << n)), (f"(~{at})", lambda v, w: ~a(v, w)), (f"({at} & {n})", lambda v, w: a(v, w) & n)])

    def condition(self):
        op = self.random.choice(["<", "<=", ">", ">="])
        at, a = self.name()
        bt, b = self.name() if self.random.random() < 0.5 else (lambda t, n: (t, lambda v, w: n))(*self.number())
        test = {"<": lambda x, y: x < y, "<=": lambda x, y: x <= y, ">": lambda x, y: x > y, ">=": lambda x, y: x >= y}[op]
        return f"{at} {op} {bt}", lambda v: test(a(v, False), b(v, False))

    # Une ligne qui change une variable, parfois sous condition.
    def change(self, indent):
        pick, chance, name = self.random.choice, self.random.random(), self.random.choice(["s", "u"])
        if chance < 0.25:
            op, text = pick([("+", f"{name}++;"), ("-", f"{name}--;")])
            b = lambda v, w: 1
        else:
            op = pick("+++--*")
            if self.random.random() < 0.3:
                n = pick([1, 2, 4, 8, 3, MOST, LEAST, 1 << 62])
                bt, b = str(n), lambda v, w: n
            else:
                bt, b = self.value(1)
            text = f"{name} {op}= {bt};"

        def work(v):
            y = b(v, False)
            x = v[name]
            v[name] = fit(x + y if op == "+" else x - y if op == "-" else x * y, False, f"{x} {op} {y}")
        if self.random.random() < 0.5:
            return indent + text, work
        test, isSo = self.condition()
        return f"{indent}if ({test}) {{ {text} }}", lambda v: work(v) if isSo(v) else None

    # Un petit calcul sur l'élément i, comme ceux d'une boucle qui parcourt des tableaux.
    def item(self, depth=0):
        pick, chance = self.random.choice, self.random.random()
        if depth >= 3 or chance < 0.35:
            return pick([("t[i]", lambda v, w: v["t"][v["i"]])] * 3 + [("w[i]", lambda v, w: v["w"][v["i"]]), ("z[i]", lambda v, w: v["z"][v["i"]]), ("w[i - 2]", lambda v, w: v["w"][v["i"] - 2]),
                         ("t[i - 1]", lambda v, w: v["t"][v["i"] - 1]), ("i", lambda v, w: v["i"]), ("a", lambda v, w: v["a"]), ("b", lambda v, w: v["b"])])
        at, a = self.item(depth + 1)
        if chance < 0.75:
            op = pick("++-*")
            if op == "*" or self.random.random() < 0.3:
                n = pick([1, 2, 3, 8, 10, 100, 1 << 20])
                bt, b = str(n), lambda v, w: n
            else:
                bt, b = self.item(depth + 1)

            def work(v, w):
                x, y = a(v, w), b(v, w)
                return fit(x + y if op == "+" else x - y if op == "-" else x * y, w, f"{x} {op} {y}")
            return f"({at} {op} {bt})", work
        if chance < 0.8:
            return f"wrap({at} * 3 + 1)", lambda v, w: around(a(v, True) * 3 + 1)
        if chance < 0.84:
            return f"(-({at}))", lambda v, w: (lambda x: fit(-x, w, f"-({x})"))(a(v, w))
        n = self.random.randint(1, 63)
        bt, b = self.item(depth + 1)
        return pick([(f"({at} >>> {n})", lambda v, w: around(a(v, w) % (1 << 64) >> n)), (f"({at} << {n % 20})", lambda v, w: around(a(v, w) << n % 20)),
                     (f"(~{at})", lambda v, w: ~a(v, w)), (f"({at} & {n})", lambda v, w: a(v, w) & n), (f"({at} ^ {bt})", lambda v, w: a(v, w) ^ b(v, w)),
                     (f"({at} | {bt})", lambda v, w: a(v, w) | b(v, w))])

    def walk(self, k):
        lines, works = [], []
        if self.random.random() < 0.3:          # une case écrite, puis relue au même tour, parfois sous un autre nom
            name, other, n = self.random.choice("wz"), self.random.choice("wz"), self.random.choice("ab")

            times = self.random.choice([1, 3])

            def fill(v, name=name, n=n, times=times):
                v[name][v["i"]] = around(v[n] * times + 1)

            def reread(v, other=other):
                x, y = v[other][v["i"]], v["t"][v["i"]]
                v[other][v["i"]] = fit(x + y, False, f"{x} + {y}") & 1023
            lines += [f"{name}[i] = wrap({n} * {times} + 1);", f"{other}[i] = ({other}[i] + t[i]) & 1023;"]
            works += [fill, reread]
        for _ in range(self.random.choice([1, 1, 2, 3])):
            at, a = self.item()
            if self.random.random() < 0.5:
                name, op = self.random.choice(["w", "w", "z"]), self.random.choice(["", "", "+"])

                def write(v, a=a, name=name, op=op):
                    x = a(v, False)
                    old = v[name][v["i"]]
                    v[name][v["i"]] = fit(old + x, False, f"{old} + {x}") if op else x
                lines.append(f"{name}[i] {op}= {at};")
                works.append(write)
            else:
                name, op = self.random.choice(["s", "u"]), self.random.choice("++-^")

                def total(v, a=a, name=name, op=op):
                    x, old = a(v, False), v[name]
                    v[name] = old ^ x if op == "^" else fit(old + x if op == "+" else old - x, False, f"{old} {op} {x}")
                lines.append(f"{name} {op}= {at};")
                works.append(total)
        text = "\n".join([f"method(int) f{k}(a: int, b: int, c: int, t: int[]) {{", "    let w = t.copy(); let z = if (a > c) w else t.copy(); var s = c; var u = 0;",
                          f"    for (let i in 2..<t.length) {{ {' '.join(lines)} }}", "    var h = wrap(s * 31 + u);",
                          "    for (let i, x in w) { h = wrap((h * 31 + x) * 31 + z[i]); }", "    return h;", "}"])

        def work(v):
            v = dict(v, w=list(v["t"]), s=v["c"], u=0)
            v["z"] = v["w"] if v["a"] > v["c"] else list(v["t"])        # parfois deux noms pour le même tableau
            for v["i"] in range(2, len(v["t"])):
                for one in works:
                    one(v)
            h = around(v["s"] * 31 + v["u"])
            for x, y in zip(v["w"], v["z"]):
                h = around((h * 31 + x) * 31 + y)
            return h
        return text, work

    # Un test qui dit déjà jusqu'où va un nombre, puis un calcul sur ce nombre : le compilateur en retire parfois la vérification.
    def guarded(self, k):
        pick, lines, works = self.random.choice, [f"method(int) f{k}(a: int, b: int, c: int, t: int[]) {{"], []
        for _ in range(4):
            name, op, sign = pick("abc"), pick(["<", "<=", ">", ">="]), pick("+-")
            near, far = pick([*NUMBERS, -9, 9]), pick([*NUMBERS, 1, 1, 2])
            form = pick(["", "", "&", ">>>"])
            n = pick([1, 7, 255, 1 << 40, MOST]) if form == "&" else pick([1, 2, 40])
            other = pick([None, None, pick("abc")])
            text = f"({name} {form} {n})" if form else name
            lines.append(f"    if ({name} {op} {other or f'({near})'}) {{ return {text} {sign} ({far}); }}")

            def work(v, name=name, op=op, sign=sign, near=near, far=far, form=form, n=n, other=other):
                x, y = v[name], v[other] if other else near
                if not {"<": x < y, "<=": x <= y, ">": x > y, ">=": x >= y}[op]:
                    return None
                x = x & n if form == "&" else around(x % (1 << 64) >> n) if form else x
                return fit(x + far if sign == "+" else x - far, False, f"{x} {sign} {far}")
            works.append(work)
        return "\n".join([*lines, "    return 0;", "}"]), lambda v: next((n for n in (w(v) for w in works) if n is not None), 0)

    # Ce que l'on donne à une méthode.
    def inputs(self):
        pick, chance = self.random.choice, self.random.random
        if chance() < 0.5:
            one = lambda: pick(NUMBERS) if chance() < 0.6 else self.random.randint(-9, 9)
            return {"a": one(), "b": one(), "c": one(), "t": [one() for _ in range(pick([0, 1, 4, 9]))]}
        most = pick([10, 1000, 1 << 30, 1 << 36, 1 << 52])
        t = [self.random.randint(-most, most) for _ in range(pick([15, 18, 19, 21, 24, 40, 60]))]
        if chance() < 0.5:
            t[self.random.randrange(len(t))] = pick([*NUMBERS, 1 << 30, 1 << 36, (1 << 36) - 1, -(1 << 36), -(1 << 36) - 1, 1 << 52, -(1 << 52), -(1 << 52) - 1])
        one = lambda: pick([*NUMBERS, 3074457345618258602, -3074457345618258603]) if chance() < 0.25 else self.random.randint(-most, most)
        return {"a": one(), "b": one(), "c": one(), "t": t}

    def method(self, k):
        if self.random.random() < 0.4:
            return self.walk(k)
        if self.random.random() < 0.2:
            return self.guarded(k)
        self.names = ["a", "b", "c"]
        st, s = self.value(1)
        ut, u = self.value(2)
        form = self.random.random()
        if form < 0.2:          # elle s'appelle elle-même
            at, a = self.value(1)
            text = (f"method(int) f{k}(a: int, b: int, c: int, t: int[]) {{ return g{k}(7, a, b, c); }}\n"
                    f"method(int) g{k}(n: int, a: int, b: int, c: int) {{\n    if (n <= 0) {{ return c; }}\n    return {at} + g{k}(n - 1, b, a, c);\n}}")

            def again(v):
                sides = [v, {"a": v["b"], "b": v["a"], "c": v["c"]}]
                total = v["c"] + 4 * a(sides[0], EXACT) + 3 * a(sides[1], EXACT)
                try:
                    now = v["c"]
                    for k in range(7):
                        x = a(sides[k % 2], False)
                        now = fit(now + x, False, "")
                    return now
                except Far:
                    raise Far([total] if LEAST <= total <= MOST else [])
            return text, again
        lines = [f"method(int) f{k}(a: int, b: int, c: int, t: int[]) {{", f"    var s = {st}; var u = {ut};"]
        self.names += ["s", "u"]
        before = [self.change("    ") for _ in range(self.random.randrange(3))]
        lines += [t for t, _ in before]
        self.names += ["x", "i"]
        inside = [self.change("        ") for _ in range(self.random.choice([0, 1, 1, 2, 3]))]
        self.names = self.names[:-2]
        if inside:
            lines += ["    for (let i, x in t) {"] + [t for t, _ in inside] + ["    }"]
        hasSum = self.random.random() < 0.2
        if hasSum:
            lines.append("    s ^= t.sum();")
        et, e = self.value(1)
        lines += [f"    return {et};", "}"]

        def work(v):
            v = dict(v)
            v["s"], v["u"] = s(v, False), u(v, False)
            for _, w in before:
                w(v)
            for v["i"], v["x"] in enumerate(v["t"]):
                for _, w in inside:
                    w(v)
            if hasSum:
                total = 0
                for x in v["t"]:
                    total = fit(total + x, False, f"{total} + {x}")
                v["s"] ^= total
            return e(v, False)
        return "\n".join(lines), work

    def program(self):
        made = [self.method(k) for k in range(METHODS)]
        lines = ["method(int) lit(t: string) { return t.toInt()!; }", *(t for t, _ in made), "method main(args: string[]) {",
                 "    let a = lit(args[1]); let b = lit(args[2]); let c = lit(args[3]); let t = args.slice(4, args.length).map(lit);", "    println(match (args[0]) {",
                 *(f'        "{k}" => f{k}(a, b, c, t);' for k in range(METHODS - 1)), f"        else => f{METHODS - 1}(a, b, c, t);", "    });", "}"]
        return "\n".join(lines) + "\n", [w for _, w in made]


def main():
    compiler = str(Path(sys.argv[1]).resolve())
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 40
    first = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    runner = os.environ.get("LANCEUR", "").split()         # par exemple qemu-aarch64, avec OPTIONS=--arm64
    options = os.environ.get("OPTIONS", "").split()
    env = dict(os.environ, NO_COLOR="1")
    with tempfile.TemporaryDirectory(prefix="gallop-limites-") as folder:
        def run(seed):
            writer = Writer(seed)
            text, methods = writer.program()
            path = Path(folder, f"p{seed}.gp")
            path.write_text(text)
            wrong, tries, stops = [], 0, 0
            for more in ([], ["--debug"]):
                exe = Path(folder, f"p{seed}{''.join(more)}")
                built = subprocess.run([compiler, "build", *options, *more, str(path), "-o", str(exe)], capture_output=True, text=True, env=env, timeout=60)
                if built.returncode:
                    return [f"graine {seed} : ne se compile pas\n{text}\n{built.stderr}"], 0, 0
                for k, work in enumerate(methods):
                    for _ in range(INPUTS):
                        v = writer.inputs()
                        try:
                            wanted = [str(work(v))]
                        except Far as far:
                            what = far.args[0]
                            wanted = [what] if isinstance(what, str) else [str(n) for n in what] + ["trop"]
                            stops += 1
                        args = [str(n) for n in [k, v["a"], v["b"], v["c"], *v["t"]]]
                        got = subprocess.run([*runner, str(exe), *args], capture_output=True, text=True, env=env, timeout=20)
                        told = got.stdout.strip() if got.returncode == 0 else " ".join(got.stderr.replace("│", " ").split())
                        tries += 1
                        if not (told in wanted if got.returncode == 0 else any("trop" in w and w in told for w in wanted)):
                            wrong.append(f"graine {seed} : {' '.join(more)} {' '.join(args)}\nattendu : {' ou '.join(wanted)}\nreçu    : {told}\n{text}")
            return wrong, tries, stops
        with ThreadPoolExecutor(4) as pool:
            results = list(pool.map(run, range(first, first + count)))
    wrong = [w for r, _, _ in results for w in r]
    for w in wrong[:int(os.environ.get("MONTRER", 2))]:
        print(w)
    print(f"limites : {count} programmes à partir de la graine {first}, {sum(n for _, n, _ in results)} appels, dont {sum(n for _, _, n in results)} trop loin, {len(wrong)} faux")
    sys.exit(1 if wrong else 0)


main()
