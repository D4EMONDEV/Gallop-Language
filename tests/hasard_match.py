#!/usr/bin/env python3
"""Des « match » dont les cas sont des blocs, au milieu d'expressions tirées au hasard.

Chaque méthode est écrite deux fois : avec « give », puis une étape après l'autre, sans aucun « match » en valeur. Les blocs changent des
variables que l'expression a déjà lues, s'en vont d'une boucle, d'un « try » ou de la méthode, et contiennent d'autres « match ». Les deux
doivent afficher la même chose, dans le même ordre, et libérer tous leurs objets.

Usage : hasard_match.py GALLOP [nombre de programmes] [graine]
"""
import random

from hasard_sorties import LEAF, SHAPES, START, run

METHODS = 10
VARS = {"string": "vs", "int": "vi", "Objet": "vo", "Grand": "vg"}
KINDS = list(SHAPES)
SURE = "\n".join(f"method({k}) sûr(x: {k}?) {{ return x!; }}" for k in KINDS)
PLACES = {"string": ["vs", "vs", "vg.a", "vb.s", "vb.g.a"], "int": ["vi", "vi", "vg.n", "vb.g.n", "vt.length"],
          "Objet": ["vo", "vo", "vg.o", "vb.o", "vt[0]", "vt[vt.length - 1]"], "Grand": ["vg", "vg", "vb.g"]}
SHOW = """
class Boite { var s: string; var o: Objet; var g: Grand; constructor(o: Objet) { s = "b" + o.nom; this.o = o; g = Grand { a: "bg" + o.nom, o: o, n: 7 }; } }
method(string) montre(s: string) { return s; }
method(string) montre(n: int) { return "${n}"; }
method(string) montre(o: Objet) { return o.nom; }
method(string) montre(g: Grand) { return "${g.a} ${g.o.nom} ${g.n}"; }
"""


def gives(block):
    return any(s[0] == "give" or s[0] in ("if", "for") and gives(s[2]) or s[0] == "try" and (gives(s[1]) or gives(s[2] or [])) for s in block)


class Maker:
    def __init__(self, seed):
        self.r = random.Random(seed)
        self.n = 0

    def new(self, letter):
        self.n += 1
        return f"{letter}{self.n}"

    # --- Le programme, sous forme d'arbre. `ways` : ce qui permet de s'en aller, là où l'on est ---

    def expr(self, kind, depth, ways):
        x = self.r.random()
        if depth < 4 and x < 0.3:
            count = self.r.randint(1, 2)
            arms = [self.arm(kind, depth, ways) for _ in range(count + 1)]
            if not any(how == "expr" or gives(arm) for how, arm in arms):       # refusé : ce « match » n'aurait jamais de valeur
                arms[-1] = ("expr", self.expr(kind, depth + 2, ways))
            return ("match", kind, self.expr("int", depth + 2, ways), arms)
        if x < 0.5:
            return ("leaf", self.r.choice(PLACES[kind]))
        if depth < 5 and x < 0.56:
            word = self.r.choice(sorted(ways - {"give"}) + ["throw"])
            return ("leave", f"{LEAF[kind]}Ou({self.r.randrange(1, 40)})", self.leave(word, None, depth + 2, ways))
        if x < 0.68 or depth > 3:
            return ("leaf", f"{LEAF[kind]}({self.r.randrange(1, 40)})")
        shape, parts = self.r.choice(SHAPES[kind])
        return ("shape", shape, [self.expr(k, depth + 1, ways) for k in parts.split()])

    def arm(self, kind, depth, ways):
        if self.r.random() < 0.33:
            return ("expr", self.expr(kind, depth + 2, ways))
        return ("block", self.block(kind, depth + 1, ways | {"give"}, True))

    def leave(self, word, kind, depth, ways):
        value = {"return": self.result, "throw": "string", "give": kind}.get(word)
        return (word, self.expr(value, depth + 1, ways) if value else None)

    def block(self, kind, depth, ways, must):
        """Des instructions ; `must` : elles finissent toujours par s'en aller."""
        out = [self.statement(kind, depth, ways) for _ in range(self.r.randint(0, 3))]
        if must:
            word = self.r.choice(["give"] * 6 + sorted(ways)) if "give" in ways else self.r.choice(sorted(ways) + ["throw"])
            if self.r.random() < 0.2 and depth < 5:
                out.append(("try", self.block(kind, depth + 1, ways, True), self.block(kind, depth + 1, ways, True) if self.r.random() < 0.6 else None,
                            self.block(None, depth + 2, set(), False)))
            else:
                out.append(self.leave(word, kind, depth, ways))
        return out

    def statement(self, kind, depth, ways):
        x = self.r.random()
        if x < 0.35 or depth > 4:
            k = self.r.choice(KINDS)
            how = self.r.choice(["=", "=", "+="]) if k in ("string", "int") else "="
            target = VARS[k]
            y = self.r.random()
            if y < 0.3:
                target = self.r.choice([p for p in PLACES[k] if "length" not in p])
            elif y < 0.45:      # l'objet, ou le tableau, dans lequel une autre partie de l'expression écrit peut-être
                return self.r.choice([("new", "vb", "Boite({})"), ("new", "vt", "[{}]"), ("new", "vt", "vt + [{}]")]) + (self.expr("Objet", depth + 1, ways),)
            elif y < 0.5:
                return ("push", self.expr("Objet", depth + 1, ways))
            return ("set", target, how, self.expr(k, depth + 1, ways))
        if x < 0.55:
            return ("say", self.r.choice(KINDS), self.expr(self.r.choice(KINDS), depth + 1, ways))
        if x < 0.7:
            return ("if", self.expr("int", depth + 2, ways), self.block(kind, depth + 1, ways, self.r.random() < 0.6))
        if x < 0.85:
            return ("for", self.r.randint(1, 3), self.block(kind, depth + 1, ways | {"break", "continue"}, self.r.random() < 0.3))
        last = self.block(None, depth + 2, set(), False) if self.r.random() < 0.6 else None
        caught = self.block(kind, depth + 1, ways, self.r.random() < 0.3) if last is None or self.r.random() < 0.5 else None
        return ("try", self.block(kind, depth + 1, ways, self.r.random() < 0.5), caught, last)

    # --- Avec « give » ---

    def short(self, e):
        what = e[0]
        if what == "leaf":
            return e[1]
        if what == "shape":
            return e[1].format(*[self.short(p) for p in e[2]])
        if what == "leave":
            word, value = e[2]
            return f"({e[1]} ?? {self.quit(word, value and self.short(value))})"
        _, _, chosen, arms = e
        cases = []
        for i, (how, arm) in enumerate(arms):
            name = str(i) if i < len(arms) - 1 else "else"
            cases.append(f"{name} => {self.short(arm)};" if how == "expr" else f"{name} => {{ {' '.join(self.shorts(arm))} }}")
        return f"match ({self.short(chosen)} % {len(arms)}) {{ {' '.join(cases)} }}"

    def quit(self, word, value):
        if word == "throw":
            return f'throw Rate {{ nom: {value}, o: Objet("e") }}'
        return f"{word} {value}" if value else word

    def shorts(self, block):
        out = []
        for s in block:
            what = s[0]
            if what == "set":
                out.append(f"{s[1]} {s[2]} {self.short(s[3])};")
            elif what == "new":
                out.append(f"{s[1]} = {s[2].format(self.short(s[3]))};")
            elif what == "push":
                out.append(f"vt.push({self.short(s[1])});")
            elif what == "say":
                out.append(f"dit(montre({self.short(s[2])}));")
            elif what == "if":
                out += [f"if ({self.short(s[1])} % 2 == 0) {{", *self.shorts(s[2]), "}"]
            elif what == "for":
                name = self.new("k")
                out += [f"for (let {name} in 0..<{s[1]}) {{", f'let g{name} = Objet("g${{{name}}}");', *self.shorts(s[2]), f"dit(g{name}.nom);", "}"]
            elif what == "try":
                out += self.guarded(s, self.shorts, self.shorts)
            else:
                out.append(self.quit(s[0], s[1] and self.short(s[1])) + ";")
        return out

    def guarded(self, s, write, last, around=[]):
        out = ["try {", 'let avant = Objet("avant");', *write(s[1]), "dit(avant.nom);", "}"]
        if s[2] is not None:
            left = [f"{a[1]} = 0;" for a in around if a][-1:]       # l'erreur d'un « finally » a annulé ce départ
            out += ["catch (e: Rate) {", 'dit("attrapé ${e.nom}");', *left, *write(s[2]), "}"]
        if s[3] is not None:
            out += ["finally {", 'dit("enfin");', *last(s[3]), "}"]
        return out

    # --- Une étape après l'autre. Un bloc devient une boucle d'un seul tour ; `around` : les boucles autour, dont celles-ci ---

    def long(self, e, out, around):
        what = e[0]
        if what == "match":
            _, kind, chosen, arms = e
            got, why = self.new("m"), self.new("s")
            picked = self.long(chosen, out, around)
            out += [f"var {got}: {kind}? = null;", f"var {why} = 0;"]
            for i, (how, arm) in enumerate(arms):
                last = i == len(arms) - 1
                out.append(("else " if i else "") + ("{" if last else f"if ({picked} % {len(arms)} == {i}) {{"))
                if how == "expr":
                    out.append(f"{got} = {self.long(arm, out, around)};")
                else:
                    out += ["while (true) {", *self.longs(arm, around + [(got, why)]), "break;", "}"]
                out.append("}")
            for code, word in ((2, "break"), (3, "continue")):
                if any(a is None for a in around):
                    out += [f"if ({why} == {code}) {{", *self.go(word, None, around), "}"]
            name = self.new("x")
            out.append(f"let {name} = sûr({got});")
            return name
        name = self.new("x")
        if what == "leaf":
            out.append(f"let {name} = {e[1]};")
        elif what == "shape":
            parts = [self.long(p, out, around) for p in e[2]]
            out.append(f"let {name} = {e[1].format(*parts)};")
        else:
            word, value = e[2]
            out += [f"let {name} = {e[1]};", f"if ({name} == null) {{"]
            given = value and self.long(value, out, around)
            out += [*self.go(word, given, around), "}"]
        return name

    def go(self, word, value, around):
        if word in ("return", "throw"):
            return [self.quit(word, value) + ";"]
        if word == "give":
            got, why = next(a for a in reversed(around) if a)
            return [f"{got} = {value};", f"{why} = 1;", "break;"]
        if around[-1] is None:
            return [word + ";"]
        return [f"{around[-1][1]} = {2 if word == 'break' else 3};", "break;"]

    def longs(self, block, around):
        out = []
        for s in block:
            what = s[0]
            if what == "set":
                target = s[1]
                if target[:2] in ("vb", "vt"):      # l'objet dans lequel on écrit est connu avant la valeur
                    name = self.new("d")
                    out.append(f"let {name} = {target[:2]};")
                    target = name + target[2:]
                out.append(f"{target} {s[2]} {self.long(s[3], out, around)};")
            elif what == "new":
                before = ""
                if s[2].startswith("vt"):
                    before = self.new("d")
                    out.append(f"let {before} = vt;")
                out.append(f"{s[1]} = {s[2].replace('vt', before).format(self.long(s[3], out, around))};")
            elif what == "push":
                name = self.new("d")
                out.append(f"let {name} = vt;")
                out.append(f"{name}.push({self.long(s[1], out, around)});")
            elif what == "say":
                out.append(f"dit(montre({self.long(s[2], out, around)}));")
            elif what == "if":
                out += [f"if ({self.long(s[1], out, around)} % 2 == 0) {{", *self.longs(s[2], around), "}"]
            elif what == "for":
                name = self.new("k")
                out += [f"for (let {name} in 0..<{s[1]}) {{", f'let g{name} = Objet("g${{{name}}}");', *self.longs(s[2], around + [None]), f"dit(g{name}.nom);", "}"]
                if any(around):
                    why = next(a for a in reversed(around) if a)[1]
                    out.append(f"if ({why} == 1) {{ break; }}")
            elif what == "try":
                out += self.guarded(s, lambda b: self.longs(b, around), lambda b: self.longs(b, []), around)
            else:
                value = s[1] and self.long(s[1], out, around)
                out += self.go(s[0], value, around)
        return out

    # --- Le tout ---

    def program(self):
        text = [START, SURE, SHOW]
        names = {"court": [], "long": []}
        for i in range(METHODS):
            self.result = self.r.choice(KINDS)
            plan = self.block(None, 1, {"return"}, False) + [("say", None, self.expr(self.r.choice(KINDS), 0, {"return"})) for _ in range(2)]
            last = self.expr(self.result, 0, {"return"})
            shown = 'dit("${vs} ${vi} ${vo.nom} ${montre(vg)} ${vb.s} ${vb.o.nom} ${montre(vb.g)} ${vt.map(o => o.nom)}");'
            start = ['var vs = "s" + texte(1);', "var vi = entier(2);", "var vo = objet(3);", "var vg = grand(4);", "var vb = Boite(vo);", "var vt = [vo, objet(5)];"]
            long = self.longs(plan, []) + [shown]
            long.append(f"return {self.long(last, long, [])};")
            for name, body in (("court", self.shorts(plan) + [shown, f"return {self.short(last)};"]), ("long", long)):
                text.append(f"method({self.result}) {name}{i}() {{\n    " + "\n    ".join(start + body) + "\n}")
                names[name].append(f'    dit("--{i}"); try {{ dit("=" + montre({name}{i}())); }} catch (e: Rate) {{ dit("lancée ${{e.nom}}"); }} dit("reste ${{Objet.vivants}}");')
        for name, calls in names.items():
            text.append(f"method tout_{name}() {{\n" + "\n".join(calls) + "\n}")
        text.append('method main(args: string[]) { if (args[0] == "court") { tout_court(); } else { tout_long(); } }')
        return "\n".join(text)


if __name__ == "__main__":
    run("match", Maker)
