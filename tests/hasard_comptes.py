#!/usr/bin/env python3
"""Des boucles sur des objets, tirées au hasard, où ceux que l'on tient disparaissent parfois en route.

Le compilateur ne compte pas une référence quand rien ne peut faire disparaître l'objet : voir compiler/m_counts.gp. Ici, chaque objet annonce sa
disparition par son destructeur. Le programme doit afficher la même chose, dans le même ordre, avec et sans --debug, où tout est compté, et ne rien
oublier en mémoire.

Usage : hasard_comptes.py COMPILATEUR [nombre de programmes] [graine]
"""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

START = """
class Bete {
    let nom: int; var n: int; var suivant: Bete?; var amis: Bete[]; var mot: string;
    destructor() { println("- ${nom} ${n}"); }
    method plus(k: int) { n += k; }
    method lache() { suivant = null; amis.clear(); }
}
struct Paire { a: Bete; b: Bete?; n: int; }
class Pre { var betes: Bete[]; var tete: Bete?; var paires: Paire[]; var mots: string[]; var grille: int[][]; }
method(Bete) nee(nom: int) { return Bete { nom: nom, n: nom * 3, suivant: null, amis: [], mot: "m${nom}" }; }
method(Bete) memeQue(b: Bete) { return b; }
method vide(p: Pre) { p.betes.clear(); }
method change(p: Pre, i: int) { if (i < p.betes.length) { p.betes[i] = nee(100 + i); } }
"""


class Writer:
    def __init__(self, seed):
        self.random = random.Random(seed)
        self.names = []         # les variables qui contiennent un objet : (nom, peut être null, peut changer)
        self.depth = 0
        self.fresh = 0

    def new(self, start):
        self.fresh += 1
        return f"{start}{self.fresh}"

    def sure(self):
        """Un objet, pas null."""
        some = [n for n, isMaybe, _ in self.names if not isMaybe]
        return self.random.choice(some) if some else "nee(7)"

    def value(self):
        pick, chance = self.random.choice, self.random.random()
        if chance < 0.6:
            return self.sure()
        return pick([f"nee({self.random.randint(10, 99)})", f"memeQue({self.sure()})"])

    def plain(self):
        """Ce qui ne fait disparaître personne."""
        x = self.sure()
        changing = [n for n, _, isVar in self.names if isVar]
        if changing and self.random.random() < 0.5:         # une variable passe d'un objet à l'autre
            v = self.random.choice(changing)
            when = self.random.choice(["", "", f"if ({x}.n % 3 == 0) ", f"if (s % 2 == {self.random.randint(0, 1)}) "])
            return self.random.choice([f"{when}{{ {v} = {x}; }}", f"{when}{{ {v} = {x}; }}", f"{when}{{ {v} = {x}; s++; {v} = {self.sure()}; }}",
                                       f"{when}{{ let c = {v}; {v} = {x}; s += c.n; }}", f"{when}{{ {v} = {x}; break; }}" if self.depth else f"{v} = {x};"])
        return self.random.choice([f"if (s % 7 == {self.random.randint(0, 6)}) {{ break; }}" if self.depth else "s++;", f"{x}.n += i;", f"s += {x}.n;", f"s += {x}.mot.length;", f"{x}.plus(2);", f"s ^= {x}.nom * i;", f"s += {x}.amis.length;",
                                   f"if ({x}.n > {self.random.randint(0, 40)}) {{ s++; }}", f"p.grille[i % 3][1] += {x}.n;"])

    def risky(self):
        """Ce qui peut faire disparaître quelqu'un, ou tenir quelqu'un de plus."""
        x = self.sure()
        lines = ["vide(p);", "change(p, i);", "p.betes.clear();", f"if (p.betes.length > 0) {{ p.betes[i % p.betes.length] = {self.value()}; }}",
                 "if (p.betes.length > 1) { p.betes.removeAt(0); }", f"p.tete = {self.value()};", "p.tete = p.tete?.suivant;", f"{x}.suivant = null;",
                 f"{x}.lache();", f"p.betes.push({self.value()});", f"p.paires.push(Paire {{ a: {self.value()}, b: null, n: i }});", "p.paires.clear();",
                 f"{x}.mot += \"z\";", f"{x}.mot = p.mots[i % 3];", f"p.mots[i % 3] = {x}.mot;", "p.betes = [nee(55)];", f"println({x}.nom);", "if (s > 60) { break; }",
                 "if (s % 3 == 1) { continue; }", f"if ({x}.n > 90) {{ println(s); return; }}"]
        changing = [n for n, _, isVar in self.names if isVar]
        if changing:
            lines += [f"{self.random.choice(changing)} = {self.value()};"] * 5
        return self.random.choice(lines)

    def lines(self, risk):
        out = []
        for _ in range(self.random.randint(1, 3)):
            chance = self.random.random()
            if chance < 0.25:
                name = self.new("v")
                isVar = self.random.random() < 0.5
                start = self.value() if self.random.random() < risk * 2 else self.sure()
                out.append(f"{'var' if isVar else 'let'} {name} = {start};")
                self.names.append((name, False, isVar))
            elif chance < 0.45 and self.depth < 2:
                out += self.loop(risk)
            else:
                if self.random.random() >= risk:
                    out.append(self.plain())
                    continue
                out.append(self.risky())
                if "continue" not in out[-1] and "break" not in out[-1]:        # ceux que l'on tient sont-ils toujours là ?
                    out += [f'println("{n} ${{{n}.nom}}");' for n, _, _ in self.names if self.random.random() < 0.7]
        return out

    def loop(self, risk):
        pick = self.random.choice
        kind = self.random.randint(1, 8)
        known = list(self.names)
        self.depth += 1
        x = self.new("b")
        if kind == 1:
            head, tail = [f"for (let {x} in p.betes) {{"], ["}"]
        elif kind == 2:
            head, tail = [f"for (let i in 0..<p.betes.length) {{", "if (i >= p.betes.length) { break; }", f"let {x} = p.betes[i];"], ["}"]
        elif kind == 3:     # une chaîne
            head, tail = [f"var {x}q: Bete? = {pick(['p.tete', self.sure() + '.suivant', self.sure()])};", f"while ({x}q != null) {{", f"let {x} = {x}q;"], [f"{x}q = {x}.suivant;", "}"]
        elif kind == 4:
            head, tail = [f"for (let {x}p in p.paires) {{", f"let {x} = {x}p.a;", f"if (let {x}b = {x}p.b) {{ s += {x}b.n; }}"], ["}"]
        elif kind == 5:
            head, tail = [f"for (let {x} in {self.sure()}.amis) {{"], ["}"]
        elif kind == 6:
            head, tail = [f"for (let {x}m in p.mots) {{", f"s += {x}m.length;", f"let {x} = {self.sure()};"], ["}"]
        elif kind == 7:     # le plus grand, gardé d'un tour à l'autre
            head, tail = [f"var {x}g: Bete? = null;", f"for (let {x} in p.betes) {{", f"if ({x}g == null || {x}.n > {x}g.n) {{ {x}g = {x}; }}"], ["}", f"if ({x}g != null) {{ s += {x}g.n; }}"]
        else:
            head, tail = [f"for (let {x}l in p.grille) {{", f"for (let {x}n in {x}l) {{ s += {x}n; }}", f"let {x} = {self.sure()};"], ["}"]
        self.names.append((x, False, False))
        body = self.lines(risk)
        self.depth -= 1
        self.names = known
        if kind == 3 and any("continue" in l for l in body):        # ne tourne pas sans fin
            body = [l for l in body if "continue" not in l]
        return head + ["tours++; if (tours > 400) { break; }"] + body + tail

    def program(self):
        out, calls = [START], []
        for k in range(8):
            self.names = [("z", False, False)]
            risk = self.random.choice([0, 0, 0, 0.1, 0.3])
            body = []
            if self.random.random() < 0.5:
                body.append("var garde = z;")
                self.names.append(("garde", False, True))
            for _ in range(self.random.randint(1, 3)):
                body += self.loop(risk)
            out.append(f"method f{k}(p: Pre, z: Bete, i: int) {{ var s = 0; var tours = 0;\n    " + "\n    ".join(body) + '\n    println("= ${s} ${tours}");\n}')
            calls.append(f'    println("f{k}"); f{k}(pre({self.random.randint(0, 6)}, {self.random.randint(0, 7)}), entouree({200 + k}), {self.random.randint(0, 3)});')
        return "\n".join(out + [
            "method(Bete) entouree(nom: int) { let b = nee(nom); b.suivant = nee(nom + 100); b.amis.push(nee(nom + 200)); b.amis.push(nee(nom + 300)); return b; }",
            "// `ou` dit qui tient les bêtes en plus du tableau : la chaîne, les paires.",
            "method(Pre) pre(n: int, ou: int) {",
            "    let p = Pre { betes: (0..<n).map(k => nee(k)), tete: null, paires: [], mots: [\"a\", \"é${n}\", \"\"], grille: (0..2).map(k => [k, n, 1]) };",
            "    if (ou % 2 == 0) { for (let b in p.betes) { b.suivant = p.tete; p.tete = b; } }",
            "    for (let b in p.betes) { b.amis.push(nee(b.nom + 20)); }",
            "    if (ou % 4 > 1) { for (let k, b in p.betes) { p.paires.push(Paire { a: b, b: if (k % 2 == 0) b.suivant else null, n: k }); } }",
            "    if (n > 3) { p.betes.push(p.betes[1]); }",
            "    if (ou > 5) { p.betes.clear(); }",
            "    return p;", "}", "method main() {", *calls, "}", ""])


def main():
    compiler = str(Path(sys.argv[1]).resolve())
    count = int(sys.argv[2]) if len(sys.argv) > 2 else 100
    first = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    env = dict(os.environ, NO_COLOR="1")
    with tempfile.TemporaryDirectory(prefix="gallop-comptes-") as folder:
        def run(seed):
            text = Writer(seed).program()
            path = Path(folder, f"p{seed}.gp")
            path.write_text(text)
            fast, plain = (subprocess.run([compiler, "run", "--leak-check", *more, str(path)], capture_output=True, text=True, env=env, timeout=60)
                           for more in ([], ["--debug"]))
            if not plain.stdout:
                return f"graine {seed} : ne se lance pas\n{text}\n{plain.stderr}", 0
            told = lambda r: (r.stdout, r.returncode, "\n".join(l for l in r.stderr.split("\n") if "Conseil" not in l))
            return None if told(fast) == told(plain) else (f"graine {seed} :\n{text}\n--- améliorée ({fast.returncode})\n{fast.stdout[-2500:]}{fast.stderr[-1500:]}\n"
                                                           f"--- telle quelle ({plain.returncode})\n{plain.stdout[-2500:]}{plain.stderr[-1500:]}"), plain.stdout.count("\n- ")
        with ThreadPoolExecutor(4) as pool:
            results = list(pool.map(run, range(first, first + count)))
    wrong = [w for w, _ in results if w]
    for w in wrong[:int(os.environ.get("MONTRER", 2))]:
        print(w)
    print(f"{count - len(wrong)}/{count} programmes au hasard donnent le même résultat, où {sum(n for _, n in results)} objets disparaissent")
    sys.exit(1 if wrong else 0)


main()
