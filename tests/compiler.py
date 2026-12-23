#!/usr/bin/env python3
"""Met le compilateur à l'épreuve, à travers ses quatre commandes qui montrent son travail.

  gallop tokens   le lexer
  gallop tree     le parser
  gallop types    les imports, les déclarations et les corps
  gallop emit-c   le C produit, pour les programmes corrects

Il reçoit tous les fichiers .gp du projet, puis des textes et des programmes tirés au hasard, souvent faux.
Il ne doit jamais s'arrêter brusquement, tourner sans fin ni oublier de libérer un objet ; il doit accepter
les programmes corrects par construction, et produire du C valide.

Quelques résultats ont été relus à la main et ne doivent pas changer : l'arbre de tests/arbre/X.gp est X.txt,
l'arbre typé de tests/types/X.gp aussi, et tests/commandes.txt montre ce que donne chaque ligne de commande.

Une faute dans le C produit, comme une référence relâchée trop tôt, ne se voit pas toujours en lançant les
programmes. Le compilateur est donc aussi comparé à sa version précédente, celle de bootstrap/ : tout ce qui
change sans qu'on l'ait voulu est une faute.

Usage : compiler.py GALLOP [--avant ANCIEN] [--strict] [--ecrire] [--sanitize] [nombre de programmes] [graine]

  --avant    compare chaque résultat à celui d'un autre gallop ; compte ce qui a changé
  --strict   montre ces changements, et les traite comme des échecs
  --ecrire   réécrit tests/commandes.txt, à relire ensuite
"""
import itertools
import os
import pty
import random
import re
import resource
import select
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
args = [a for a in sys.argv[1:] if a not in ("--sanitize", "--ecrire", "--strict")]
before = None
if "--avant" in args:
    i = args.index("--avant")
    before = str(Path(args[i + 1]).resolve())
    del args[i:i + 2]
gallop = str(Path(args[0]).resolve())
count = int(args[1]) if len(args) > 1 else 2000
seed = int(args[2]) if len(args) > 2 else 1
env = dict(os.environ, NO_COLOR="1", LC_ALL="C.UTF-8")
# Une boucle sans fin dans le compilateur ne doit pas remplir la mémoire.
if "--sanitize" in sys.argv:
    env["GALLOP_CFLAGS"] = "-g -fsanitize=address,undefined -fno-sanitize-recover=all"
    # Un code de fin à part : 1, celui par défaut, est aussi celui d'un programme refusé.
    env["UBSAN_OPTIONS"] = "exitcode=99"
    env["ASAN_OPTIONS"] = "exitcode=99:hard_rss_limit_mb=800:quarantine_size_mb=32"
else:
    resource.setrlimit(resource.RLIMIT_AS, (1 << 30, 1 << 30))

# Morceaux choisis pour tomber sur les cas limites : chaînes imbriquées, nombres, échappements...
PIECES = """method class let var weak if else import throw été _x x1 日本 a × ÷ ’ “ » € # @ ~ & | \\ ' " " " ${ ${ } } { { ( ) [ ]
== != <= >= => && || ++ -- += -= *= /= %= , ; : . ? = < > + - * / % ! // /* */ /*/ 0 7 42 007 1_000 0x 0xFF 0b101 0b2 0xG
1.5 1. .5 1..2 1e5 1e5-3 1e+ 1E-3 2.5e3 1e999 1e-999 5e-324 0.1 123456789.125 1_0.0_1 1e1_0 12abc 9223372036854775807
9223372036854775808 18446744073709551615 18446744073709551616 0xFFFFFFFFFFFFFFFF 0x10000000000000000 0x1FFFFFFFFFFFFFFFFF
'a' 'é' '' 'ab' '\\n' '\\'' '\\u{1F40E}' '\\q' "" "é" "a${ x }b" "${"${1}"}" "\\u{41}" "\\u{D800}" "\\u{110000}" "\\u{" "\\u{}"
"\\u{00000041}" "\\$" "$" "$$" $ \\n \\t \\0 \\\\ \\u{E9} \\""".split() + [" ", " ", " ", "\n", "\n", "\t", "\r\n", "\r", "\0", "\x01", "\x7f",
          "\u00a0", "\u202f", "\ufeff", "\u2000", "\u1fff", "\u303f", "\u3040", "\ud7ff", "\ue000", "\u037e", "\u00bf", "\u00c0", "𝄞", "🐎",
          "0." + "1" * 600, "9" * 600, "\\é", "\\𝄞"]



def random_text(rnd, files):
    """Pour le lexer : surtout des morceaux sans aucun sens."""
    if rnd.random() < 0.3:  # un vrai programme, abîmé à quelques endroits
        text = rnd.choice(files)
        start = rnd.randrange(len(text))
        text = text[start:start + rnd.randrange(400)]
        for _ in range(rnd.randrange(4)):
            i = rnd.randrange(len(text) + 1)
            text = text[:i] + rnd.choice(PIECES) + text[i + rnd.randrange(4):]
        return text
    space = rnd.choice(["", " "])
    return space.join(rnd.choice(PIECES) for _ in range(rnd.randrange(30)))


# Un jeton, un commentaire ou une chaîne sans ${...}.
TOKEN = re.compile(r"""//[^\n]*|"(?:[^"\\\n$]|\\.)*"|'(?:[^'\\\n]|\\.)*'|\w+|\s+|\$\{|=>|[=!<>+*/%-]=|&&|\|\||\+\+|--|.""")
WORDS = """method constructor class struct enum match let var weak if else while for in return break continue true false null
this import private int string void x f A Nord 1 -1 2.5 'a' "é" "${x}" ( ) { } [ ] , ; : . ? ! = == => < + - * && ++ += public
(int)=>bool x=>x (x:int)=>{} int[] int[string] A{x:1} for(;;) for(letxin""".split() + [
    "let x", "for (let k, v in d)", "for (var x in d)", "for (x in d)", "else => ", "if (x) 1 else 2", "private method", "private class",
    "9223372036854775807", "9223372036854775808", "-9223372036854775808", "99999999999999999999"]


def damaged_program(rnd, files):
    """Pour le parser : un vrai programme dont quelques jetons ont changé."""
    tokens = TOKEN.findall(rnd.choice(files))
    if len(tokens) > 400:  # quelques déclarations suffisent
        start = rnd.randrange(len(tokens) - 300)
        tokens = tokens[start:start + 300]
        first = next((i for i, t in enumerate(tokens) if t in ("method", "class", "struct", "enum")), 0)
        tokens = tokens[first:]
    for _ in range(rnd.choice([1, 1, 2, 3, 6])):
        i, kind = rnd.randrange(len(tokens) + 1), rnd.randrange(5)
        if kind == 0:
            del tokens[i:i + rnd.randint(1, 3)]
        elif kind == 1:
            tokens.insert(i, f" {rnd.choice(WORDS)} ")
        elif kind == 2:
            tokens[i:i + 1] = [f" {rnd.choice(WORDS)} "]
        elif kind == 3 and tokens:
            j = rnd.randrange(len(tokens))
            tokens[i:i] = tokens[j:j + rnd.randint(1, 12)]
        elif rnd.random() < 0.3:
            del tokens[i:]
    return "".join(tokens)


class Valid:
    """Pour le parser : un programme correct, où toutes les formes se mélangent."""

    def __init__(self, rnd):
        self.r = rnd

    def pick(self, *choices):
        return self.r.choice(choices)

    def many(self, make, low=0, high=3, sep=", "):
        return sep.join(make() for _ in range(self.r.randint(low, high)))

    def name(self):
        return self.pick("a", "b", "été", "x1", "_y", "Type", "日本")

    def type(self, d=0):
        if d > 2 or self.r.random() < 0.5:
            t = self.pick("int", "string", "bool", "double", "char", "float", self.name())
        else:
            t = self.pick(lambda: f"{self.type(d + 1)}[]", lambda: f"{self.type(d + 1)}[{self.type(d + 1)}]",
                          lambda: f"(({self.many(lambda: self.type(d + 1))}) => {self.type(d + 1)})",
                          lambda: f"({self.type(d + 1)})")()
        return t + ("?" if self.r.random() < 0.2 and not t.rstrip(")").endswith("?") else "")

    OPS = "+ - * / % == != < <= > >= && ||".split()

    def chain(self, d):  # a + b * c == d ... : les priorités
        return self.expr(d + 3) + "".join(f" {self.pick(*self.OPS)} {self.expr(d + 3)}" for _ in range(self.r.randint(2, 6)))

    def text(self, d):
        return '"' + "".join(self.pick("é", "a b", "\\n", "\\$", "\\u{1F40E}", "$", "") if self.r.random() < 0.7 else
                             "${" + self.expr(d + 1) + "}" for _ in range(self.r.randrange(4))) + '"'

    def param(self, typed):
        return self.name() + (f": {self.type()}" if typed or self.r.random() < 0.5 else "")

    def expr(self, d=0):
        e = lambda: self.expr(d + 1)
        if d > 4 or self.r.random() < 0.3:
            return self.pick("1", "0xFF", "2.5", "1e-3", "'a'", "'\\n'", "true", "null", "this", '"x"', "-9223372036854775808",
                             "-1", self.name(), self.name())
        op = self.pick(*self.OPS)
        return self.pick(
            lambda: f"{e()} {op} {e()}", lambda: self.chain(d), lambda: self.chain(d), lambda: f"({e()})", lambda: f"- {e()}",
            lambda: f"!{e()}", lambda: self.text(d), lambda: f"{self.name()}({self.many(e)})",
            lambda: f"{self.name()}.{self.name()}", lambda: f"{self.name()}!.{self.name()}({self.many(e)})[{e()}]",
            lambda: f"{self.name()}({e()})({self.many(e)})", lambda: f"[{self.many(e)}]", lambda: f"[{e()}: {e()}, {e()}: {e()}]",
            lambda: f"{self.name()} {{ {self.many(lambda: f'{self.name()}: {e()}')} }}", lambda: f"int({e()})",
            lambda: f"({self.name()} => {e()})", lambda: f"(({self.many(lambda: self.param(False), 2, 3)}) => {e()})",
            lambda: f"(() => {self.block(d + 2)})", lambda: f"(if ({e()}) {e()} else {e()})",
            lambda: f"(if ({e()}) {e()} else if ({e()}) x => {e()} else {e()})", lambda: f"match ({e()}) {{ {self.many(lambda: f'{self.pattern()} => {e()};', 1, 3, ' ')} }}",
        )()

    def pattern(self):
        one = lambda: self.pick("null", "1", "-2.5", "'é'", '"a"', self.name(), f"{self.name()}.{self.name()}",
                                f"{self.name()}({self.many(self.name)})")
        return self.pick("else", self.many(one, 1, 3), self.many(one, 1, 3))

    def block(self, d):
        return "{ " + self.many(lambda: self.stmt(d + 1), 0, 3, "\n") + " }"

    def simple(self, d):
        target = self.pick(self.name(), f"this.{self.name()}", f"{self.name()}[{self.expr(d + 3)}]")
        return self.pick(f"{target} {self.pick('=', '+=', '-=', '*=', '/=', '%=')} {self.expr(d + 2)}", f"{target}++", f"{target}--",
                         f"{self.pick('let', 'var', 'weak var')} {self.name()}{self.pick('', ': ' + self.type())} = {self.expr(d + 1)}",
                         f"{self.name()}({self.many(lambda: self.expr(d + 2))})")

    def stmt(self, d=0):
        if d > 3 or self.r.random() < 0.5:
            return self.pick(self.simple(d), self.simple(d), f"return {self.expr(d + 1)}", "return", "break", "continue") + ";"
        cond = self.expr(d + 2)
        return self.pick(
            lambda: f"if ({cond}) {self.block(d)}" + self.pick("", f" else {self.block(d)}", f" else if ({cond}) {self.block(d)}"),
            lambda: f"while ({cond}) {self.block(d)}", lambda: self.block(d),
            lambda: f"for ({self.pick('', self.simple(d))}; {self.pick('', cond)}; {self.pick('', self.simple(d))}) {self.block(d)}",
            lambda: f"for (let {self.name()}{self.pick('', ', v')} in {cond}) {self.block(d)}",
            lambda: f"match ({cond}) {{ {self.many(lambda: f'{self.pattern()} => {self.stmt(d + 1)}', 0, 3, ' ')} }}",
        )()

    def method(self):
        return (f"method{self.pick('', f'({self.type()})')} {self.name()}({self.many(lambda: self.param(True))}) " + self.block(0))

    def member(self):
        return self.pick(self.method(), f"constructor({self.many(lambda: self.param(True))}) {self.block(1)}",
                         f"{self.pick('let', 'var', 'weak var')} {self.name()}: {self.type()}{self.pick('', ' = ' + self.expr(2))};")

    def program(self):
        field = lambda: f"{self.name()}: {self.type()}"
        case = lambda: self.name() + self.pick("", f"({self.many(field, 1, 3)})")
        decl = lambda: self.pick("", "", "private ") + self.pick(
            self.method, self.method, lambda: f"class {self.name()} {{ {self.many(self.member, 0, 4, ' ')} }}",
            lambda: f"struct {self.name()} {{ {self.many(lambda: field() + ';', 0, 3, ' ')} }}",
            lambda: f"enum {self.name()} {{ {self.many(case, 0, 4)} }}")()
        imports = self.many(lambda: f"import {self.pick('a', 'match', 'a.b.été')};", 0, 2, "\n")
        return imports + "\n" + self.many(decl, 1, 3, "\n") + "\n"


BUILTINS = ["printf", "println", "eprintln", "readLine", "readFile", "writeFile", "deleteFile", "createTempFolder", "getEnv", "runProgram"]
MAINS = ["method(string) main(a: int) {}", "method main(a: string[], b: string[]) {}", "method(Absent) main() {}", "method main(a: Absent) {}"]


class Declarations:
    """Pour les déclarations : plusieurs fichiers qui s'importent, aux noms souvent en conflit."""

    TYPES = ["A", "B", "C", "D"]
    FILES = ["main", "un", "deux", "sous.trois", "sous.un"]

    def __init__(self, rnd):
        self.r = rnd
        self.rare = rnd.choice([0, 0.02, 0.15])  # part de fautes : sans elles, on compare aussi les programmes corrects
        self.used = []

    def bad(self):
        return self.r.random() < self.rare

    def fresh(self, names, taken):  # un nom, d'habitude pas encore pris
        free = [n for n in names if n not in taken]
        name = self.r.choice(names if self.bad() or not free else free)
        taken.append(name)
        return name

    def type(self, d=0):
        if self.bad():
            return self.r.choice(["void", "Absent", "void?", "int[double]", "int[A]", "main", "void[]", "(void) => int"])
        x = self.r.random()
        if d > 2 or x < 0.6:
            t = self.r.choice(["int", "string", "double", "bool", "char", "float", *self.types, *self.types, *self.types] or ["int"])
        elif x < 0.75:
            t = f"{self.type(d + 1)}[]"
        elif x < 0.85:
            t = f"{self.type(d + 1)}[{self.r.choice(['int', 'string', 'char', 'bool', *self.enums])}]"
        else:
            params = ", ".join(self.type(d + 1) for _ in range(self.r.randrange(3)))
            t = f"(({params}) => {self.r.choice(['void', self.type(d + 1)])})"
        return t + ("?" if self.r.random() < 0.25 and not t.endswith("?") else "")

    def method(self, names, taken, types):
        params = [self.type() for _ in range(self.r.randrange(3))]
        name = self.r.choice(names)
        if (name, *params) in taken or name in types:
            if not self.bad():
                return ""
        taken.append((name, *params))
        used = []
        text = ", ".join(f"{self.fresh(['x', 'y', 'z'], used)}: {t}" for t in params)
        result = self.r.choice(["", "", f"({self.type()})", "(void)"])
        return f"method{result} {name}({text}) {{{self.body()}{self.end(result not in ('', '(void)'))}}}"

    def end(self, needed):  # évite d'avoir à renvoyer une valeur, ou à en donner une à chaque champ
        return " while (true) {}" if needed and not self.bad() else ""

    def body(self):  # des noms employés comme valeurs, types ou méthodes
        if self.r.random() < 0.5 and self.rare == 0:
            return ""
        n = lambda: self.r.choice(["A", "B", "C", "D", "f", "g", "h", "a", "x", "Un"])
        return " ".join(self.r.choice([f"let v{i} = {n()};", f"{n()}();", f"{n()}(1);", f"let v{i} = {n()} {{ }};", f"let v{i} = {n()}.Un;", f"let v{i}: {n()}? = null;",
                                       f"{n()}.f();", f"{n()}.a();", f"this.{n()}();", f"let v{i} = this.{n()};", f"let v{i} = {n()}.Deux(1);"])
                        for i in range(self.r.randrange(4)))

    def declaration(self, name, kind):
        private = "private " if self.r.random() < 0.15 else ""
        if kind == "enum":
            cases = []
            for _ in range(self.r.randrange(0 if self.bad() else 1, 4)):
                fields = []
                data = ", ".join(f"{self.fresh(['x', 'y', 'z'], fields)}: {self.type()}" for _ in range(self.r.randint(1, 2)))
                plain = name in self.enums or self.r.random() < 0.5
                cases.append((self.fresh(["Un", "Deux", "Trois", "Quatre"], self.used), "" if plain else f"({data})"))
            self.used = []
            return f"{private}enum {name} {{ {', '.join(a + b for a, b in cases)} }}"
        fields, body = [], []
        for _ in range(self.r.randrange(4)):
            field = self.fresh(["a", "b", "c", "d", "e"], fields) if not self.bad() else self.r.choice(["A", "C", "f"])
            if kind == "struct":
                body.append(f"{field}: {self.type()};")
            elif self.r.random() < 0.2 and self.classes:
                word = "weak let" if self.bad() else "weak var"
                body.append(f"{word} {field}: {self.type() if self.bad() else self.r.choice(self.classes) + '?'};")
            else:
                body.append(f"{self.r.choice(['let', 'var'])} {field}: {self.type()};")
        if kind == "class":
            taken = []
            for _ in range(self.r.randrange(3)):
                body.append(self.method(["f", "g", "h", *(["a", "A", "println"] if self.bad() else [])], taken, []))
            for _ in range(self.r.randrange(2 + self.bad())):
                body.append(f"constructor({', '.join(f'{n}: {self.type()}' for n in ['x', 'y'][:self.r.randrange(3)])}) {{{self.end(True)}}}")
        return f"{private}{kind} {name} {{ {' '.join(body)} }}"

    def files(self):
        names = ["main"] + [f for f in self.FILES[1:] if self.r.random() < 0.6]
        owner, kinds = {}, {}  # d'habitude, un nom de type n'est déclaré que dans un fichier
        for name in self.TYPES:
            owner[name] = [n for n in names if self.bad()] or [self.r.choice(names)]
            kinds[name] = self.r.choice(["class", "class", "struct", "enum", "enum"])
        result = {}
        for file in names:
            imports = [n for n in names if n != file and self.r.random() < 0.6]
            if self.bad():
                imports.append(self.r.choice([file, "absent", "un", "trois", "main.gp", "un.gp", *names]))
            self.types = [t for t in self.TYPES if file in owner[t] or any(i in owner[t] for i in imports)]
            if self.bad():
                self.types = self.TYPES
            self.enums = [t for t in self.types if kinds[t] == "enum" and t in "CD"]
            self.classes = [t for t in self.types if kinds[t] == "class"]
            parts = [self.declaration(t, kinds[t]) for t in self.TYPES if file in owner[t]]
            if self.bad():
                parts.append(self.declaration(self.r.choice(self.TYPES), "struct"))
            taken = []
            for _ in range(self.r.randrange(4)):
                private = "private " if self.r.random() < 0.15 else ""
                method = self.method(["f", "g", "h", *([self.r.choice(BUILTINS), *self.TYPES] if self.bad() else [])], taken, [])
                parts.append(method and private + method)
            for _ in range(1 + self.bad() if self.r.random() < 0.6 else 0):
                parts.append(self.r.choice(["method main() {}", "method(int) main() {}", "method main(args: string[]) {}"]
                                           + MAINS * self.bad()))
            self.r.shuffle(parts)
            result[file.replace(".", "/") + ".gp"] = "".join(f"import {i};\n" for i in imports) + "\n".join(parts) + "\n"
        return result


class Bodies:
    """Pour les corps de méthodes : des expressions du type voulu, sauf quelques fautes. Ces programmes effacent des
    fichiers et en lancent d'autres au hasard : ils sont traduits, mais ne doivent jamais être exécutés."""

    PRELUDE = """enum Dir { Nord, Sud, Est }
enum Forme { Rond(r: double), Carre(c: int, nom: string), Vide }
struct Point { x: int; y: double = 1; nom: string?; }
class Noeud {
    var valeur: int = 0; var suivant: Noeud?; let nom: string = "n"; weak var parent: Noeud?; var p: Point = Point { x: 1 };
    var action: (int) => int = x => x + 1; var liste: int[] = []; let table: int[string] = ["a": 1]; var peut: int? = null;
    method(int) somme(a: int) { return a + valeur; }
    method(string) somme(a: string) { return a + nom; }
    method(bool) pair() { return valeur % 2 == 0; }
    method rien() {}
    method(Noeud?) voisin() { return suivant; }
}
class Boite { let n: int; constructor(n: int) { this.n = n; } constructor(a: string, b: double) { n = 1; } }
method(int) f(a: int) { return a; }
method(double) f(a: double) { return a; }
method(string) f(a: string, b: int) { return a; }
method(int) g(a: int, b: double) { return 1; }
method(int) g(a: double, b: int) { return 2; }
method(int) carre(x: int) { return x * x; }
method(bool) estPair(x: int) { return x % 2 == 0; }
method(int?) cherche(a: string) { return null; }
method(int) h(a: float) { return 1; }
method(double) h(a: double) { return a; }
method(double) q(a: int) { return 1.5; }
method(double) q(a: double) { return a; }
method(double) tente(h: (int) => double) { return h(1); }
method(double) tente(h: (double) => double) { return h(1); }
method(int) tente(h: (int) => int) { return h(1); }
method lance(h: () => void) { h(); }
method(int) lance(h: () => int) { return h(); }
method(double) applique(h: (int) => double, x: int) { return h(x); }
method(int) applique(h: (string) => int, x: string) { return h(x); }
method rien() {}
"""
    TYPES = """int int int double float string string char bool bool bool? int? string? double? float? Noeud Noeud Noeud? Point Point? Forme Forme? Dir Dir?
Boite int[] int[] string[] double[] Noeud[] int?[] int[string] string[int] double[Dir] int[][]""".split() + ["(int) => int", "(int) => bool", "() => void"]

    # donne0() renvoie un int, donne4() un float...
    PRELUDE += "".join(f"method({t}) donne{i}() {{ while (true) {{}} }}\n" for i, t in enumerate(TYPES))

    def __init__(self, rnd):
        self.r = rnd
        self.rare = rnd.choice([0, 0, 0.01, 0.04])
        self.scope = []  # (nom, type, modifiable)
        self.own = []    # champs de la classe en cours
        self.loops = 0
        self.lambdas = 0
        self.next = 0

    def pick(self, *choices):
        return self.r.choice(choices)

    def bad(self):
        return self.r.random() < self.rare

    def new(self, type, is_var=False):
        self.next += 1
        name = self.pick(*[v[0] for v in self.scope] or ["v"]) if self.bad() else f"v{self.next}"
        self.scope.append((name, type, is_var))
        return name

    def inside(self, make):
        size = len(self.scope)
        text = make()
        del self.scope[size:]
        return text

    def literal(self, t):
        if t.endswith("?"):
            return "null"
        if t.endswith("[]"):
            return "[]"
        return {"int": self.pick("1", "1", "2", "42", "-3", "0") if self.bad() else self.pick("1", "2", "42", "-3"), "double": self.pick("1.5", "2", "0.1", "1e300"), "float": self.pick("1", "2.5"),
                "string": self.pick('"a"', '"é"', '""'), "char": "'a'", "bool": self.pick("true", "false"), "Noeud": "Noeud { }",
                "Point": "Point { x: 1 }", "Forme": self.pick("Forme.Vide", "Forme.Rond(1)", 'Forme.Carre(1, "a")'),
                "Dir": self.pick("Dir.Nord", "Dir.Sud"), "Boite": self.pick("Boite(1)", 'Boite("a", 2)'), "int[string]": "[]", "string[int]": "[]",
                "double[Dir]": "[]", "(int) => int": self.pick("carre", "x => x", "f"), "(int) => bool": self.pick("estPair", "x => x > 1"),
                "() => void": self.pick("rien", "() => {}")}[t]

    def sure(self, t, d=0):  # comme expr, mais dont le type se devine sans contexte
        known = [v[0] for v in self.scope if v[1] == t]
        if self.bad():
            return self.expr(t, d)
        field = {"int[]": "liste", "int[string]": "table", "(int) => int": "action"}.get(t)
        if field and self.r.random() < 0.3:
            return f"{self.sure('Noeud', d + 1)}.{field}"
        if known and self.r.random() < 0.7:
            return self.r.choice(known)
        if t in ("int", "string", "bool", "char", "double", "Noeud", "Point", "Forme", "Dir", "Boite") and self.r.random() < 0.8:
            return self.expr(t, d)
        return f"donne{self.TYPES.index(t)}()"

    def function(self, params, result, d):  # x => ..., pour des paramètres et un résultat donnés
        size, loops, self.loops = len(self.scope), self.loops, 0
        names = [self.new(p) for p in params]
        typed = self.r.random() < 0.4
        head = ", ".join(n + (f": {p}" if typed else "") for n, p in zip(names, params))
        head = head if len(names) == 1 and not typed else f"({head})"
        self.lambdas += 1
        if d < 3 and self.r.random() < 0.3 or result == "void":
            body = "{ " + self.block(d + 2, result) + " }"
        else:
            body = self.expr(result, d + 1)
        self.lambdas -= 1
        self.loops = loops
        del self.scope[size:]
        return f"{head} => {body}"

    def expr(self, t, d=0):
        if self.bad():
            t = self.pick(*self.TYPES)
        if self.bad():
            return self.pick("this", "null", "[]", "rien()", "inconnu", "Nord", "Dir", "Noeud", "f", "g", "println", "[null]", "x => x", "[1, null]",
                             "Dir.Ouest", "Forme.Rond", "1 / 0", "Point { }", "Boite { n: 1 }", "Boite(true)", "(if (true) null else [])", "main()",
                             "[1: 2, 1: 3]", "writeFile", "inconnue(1)", "Dir(1)", "Point(1)", "Point { x: 1, x: 2, z: 3 }", "Forme { }", "1e300")
        e = lambda t: self.expr(t, d + 1)
        o = lambda t: self.sure(t, d + 1)
        base = t.rstrip("?") if t.endswith("?") and "=>" not in t else t
        known = [v[0] for v in self.scope if v[1] == t] + [self.pick("", "this.") + n for n, k, _ in self.own if k == t]
        maybe = [v[0] for v in self.scope if v[1] == t + "?"] if "=>" not in t else []
        if known and self.r.random() < 0.45:
            return self.r.choice(known)
        if maybe and self.r.random() < 0.2:
            return self.r.choice(maybe) + ("" if self.bad() else "!")
        if d > 4 or self.r.random() < 0.2:
            return self.literal(t)
        some = lambda *c: self.pick(*c)()
        if self.r.random() < 0.12:
            return some(lambda: f"(if ({e('bool')}) {e(t)} else {e(t)})", lambda: f"({self.match(t, d + 1)})", lambda: f"({e(t)})")
        if base != t:
            fields = {"Noeud": ["suivant", "parent", "voisin()"], "int": ["peut"], "string": ["p.nom"]}.get(base, [])
            return some(lambda: e(base), lambda: e(base), *[lambda n=n: f"{o('Noeud')}.{n}" for n in fields],
                        *{"int": [lambda: f"{o('int[string]')}[{e('string')}]", lambda: f"cherche({e('string')})", lambda: f"{o('string')}.toInt()",
                                  lambda: f"{o('int[]')}.find({self.function(['int'], 'bool', d)})", lambda: f"{o('string')}.indexOf({e('char')})",
                                  lambda: f"runProgram({e('string')}, {e('string[]')})"],
                          "string": [lambda: f"{o('string[int]')}[{e('int')}]", lambda: "readLine()", lambda: f"readFile({e('string')})",
                                     lambda: f"getEnv({e('string')})", lambda: "createTempFolder()"],
                          "double": [lambda: f"{o('double[Dir]')}[{e('Dir')}]", lambda: f"{o('string')}.toDouble()"]}.get(base, []))
        if t.endswith("[]"):
            inner = t[:-2]
            return some(lambda: "[" + ", ".join(e(inner) for _ in range(self.r.randint(1, 3))) + "]", lambda: f"{o(t)}.copy()",
                        lambda: f"{o(t)}.slice({e('int')})", lambda: f"{o(t)}.filter({self.function([inner], 'bool', d)})",
                        lambda: f"{o('int[]')}.map({self.function(['int'], inner, d)})" if t != "int[]" else f"{o('int[string]')}.values()")
        if "=>" in t:
            params, result = {"(int) => int": (["int"], "int"), "(int) => bool": (["int"], "bool"), "() => void": ([], "void")}[t]
            if t == "(int) => int" and self.own and self.r.random() < 0.3:
                return self.pick("this.plus", "plus")
            return self.function(params, result, d) if self.r.random() < 0.8 else self.literal(t)
        if t in ("int", "double", "float"):
            return some(*[lambda: f"({e(t)} {self.pick(*'+-*/')} {e(t)})"] * 3, lambda: f"-({e(t)})", *{
                "int": [lambda: f"({e('int')} % {e('int')})", lambda: f"f({e('int')})", lambda: f"int({e('double')})", lambda: f"{o('string')}.length",
                        lambda: f"{o('int[]')}[{e('int')}]", lambda: f"{o('int[]')}.pop()", lambda: f"{o('Noeud')}.valeur", lambda: f"{o('Point')}.x",
                        lambda: f"{o('Noeud')}.somme({e('int')})", lambda: f"g({e('int')}, {self.pick('1.5', 'f(0.5)', e('double'))})", lambda: f"{o('Noeud')}.action({e('int')})",
                        lambda: f"{o('int[string]')}.get({e('string')}, {e('int')})", lambda: f"{o('int?')}!", lambda: f"int({e('char')})",
                        lambda: f"{o('(int) => int')}({e('int')})" if known else "1", lambda: f"applique({self.function(['string'], 'int', d)}, {e('string')})",
                        lambda: f"{o('int[]')}.length", lambda: f"carre({e('int')})", lambda: f"{o('Boite')}.n"],
                "double": [lambda: f"f({e('double')})", lambda: f"h({e(self.pick('int', 'float', 'double'))})",
                           lambda: f"tente({self.pick('q', 'f', 'h', 'carre', 'x => x', '(x: int) => x', '(x: int) => q(x)', 'x => 1.5')})", lambda: e("int"), lambda: e("float"), lambda: f"double({e('int')})", lambda: f"{o('Point')}.y",
                           lambda: f"applique({self.function(['int'], 'double', d)}, {e('int')})", lambda: f"({e('int')} * {e('double')})"],
                "float": [lambda: f"float({e('double')})", lambda: "(1.5 * 2.5)", lambda: "-(0.5)", lambda: e("int")]}[t])
        if t == "string":
            return some(lambda: f'"a${{{o(self.pick("int", "double", "string", "bool", "Dir", "char"))}}}"', lambda: f"({e('string')} + {e('string')})",
                        lambda: f"({e('string')} + {e('char')})", lambda: f"string({o(self.pick('int', 'bool', 'double'))})", lambda: f"{o('string')}.trim()",
                        lambda: f"{o('string')}.substring({o('int')}, {e('int')})", lambda: f"f({e('string')}, {e('int')})", lambda: f"{o('Noeud')}.nom",
                        lambda: f"{o('string[]')}.join({o(self.pick('string', 'char'))})", lambda: f"{o('Noeud')}.somme({e('string')})")
        if t == "bool":
            k = self.pick("int", "double", "char")
            n = self.pick("int?", "Noeud?", "string?", "Point?", "Forme?")
            q = self.pick("int", "string", "bool", "Dir", "Noeud", "Noeud?")
            return some(*[lambda: f"({e('bool')} {self.pick('&&', '||')} {e('bool')})"] * 2, lambda: f"!{e('bool')}",
                        lambda: f"({o(k)} {self.pick('<', '<=', '>', '>=', '==')} {o(k)})", *[lambda: f"({o(n)} {self.pick('==', '!=')} null)"] * 2,
                        lambda: f"({o(q)} {self.pick('==', '!=')} {o(q)})", lambda: f"estPair({e('int')})", lambda: f"{o('Noeud')}.pair()",
                        lambda: f"{o('int[]')}.{self.pick('any', 'all')}({self.pick('estPair', self.function(['int'], 'bool', d))})",
                        lambda: f"{o('string')}.contains({o(self.pick('string', 'char'))})", lambda: f"{o('int[]')}.contains({e('int')})",
                        lambda: f"{o('int[string]')}.{self.pick('contains', 'remove')}({e('string')})")
        if t == "char":
            return some(lambda: f"{o('string')}[{e('int')}]", lambda: f"char({e('int')})")
        if t == "Point":
            return some(lambda: f"Point {{ x: {e('int')}, y: {e('double')} }}", lambda: f"Point {{ nom: {e('string?')}, x: {e('int')} }}", lambda: f"{o('Noeud')}.p")
        if t == "Noeud":
            return some(lambda: f"Noeud {{ valeur: {e('int')}, suivant: {e('Noeud?')} }}", lambda: f"Noeud {{ action: {e('(int) => int')} }}",
                        lambda: f"{o('Noeud?')}!", lambda: f"{o('Noeud[]')}[0]")
        if t == "Forme":
            return some(lambda: f"Forme.Rond({e('double')})", lambda: f"Forme.Carre({e('int')}, {e('string')})")
        if t == "Boite":
            return some(lambda: f"Boite({e('int')})", lambda: f"Boite({e('string')}, {e('double')})")
        if t in ("int[string]", "string[int]", "double[Dir]"):
            value, key = t[:-1].split("[")
            return some(lambda: "[" + ", ".join(f"{e(key)}: {e(value)}" for _ in range(self.r.randint(1, 2))) + "]", lambda: f"{o(t)}.copy()")
        return self.literal(t)

    def match(self, result, d):  # result : type de la valeur produite, ou None pour une instruction
        t = self.pick("Dir", "Forme", "Forme?", "Dir?", "bool", "int", "string", "char", "int?", "bool?") if not self.bad() else self.pick(*self.TYPES)
        named = [v[0] for v in self.scope if v[1] == t]
        subject = self.r.choice(named) if named and self.r.random() < 0.6 else self.sure(t, d + 1)
        base = t.rstrip("?")
        cases = {"Dir": ["Nord", "Sud", "Dir.Est"], "Forme": ["Rond", "Carre", "Vide"], "bool": ["true", "false"], "int": ["1", "2, 3"], "string": ['"a"', '"b"'],
                 "char": ["'a'", "'b', 'c'"]}.get(base, ["1"]) + ["null"] * t.endswith("?")
        cases = [c for c in cases if not self.bad()] + [self.pick(*cases, "Ouest", "1.5", "null", "Rond(a, b)", "Nord(a)", "Rond(a), Vide")] * self.bad()
        self.r.shuffle(cases)
        full = base in ("Dir", "Forme", "bool")
        keep = cases if full and self.r.random() < 0.6 else cases[:self.r.randint(0, len(cases))]
        arms = []
        for case in keep:
            def arm():
                head = case
                if case == "Rond" and self.r.random() < 0.6:
                    head = f"Rond({self.new('double')})"
                elif case == "Carre" and self.r.random() < 0.6:
                    head = f"Carre({self.new('int')}, {self.pick('_', self.new('string'))})"
                return f"{head} => " + (self.expr(result, d + 1) + ";" if result else self.pick(lambda: self.stmt(d + 1, True), lambda: "{ " + self.block(d + 1) + " }")())
            arms.append(self.inside(arm))
        if (len(keep) < len(cases) or not full) != self.bad():
            arms.append("else => " + (self.expr(result, d + 1) + ";" if result else "{ " + self.block(d + 1) + " }"))
        return f"match ({subject}) {{ {' '.join(arms)} }}"

    def block(self, d, result=None):
        def make():
            text = " ".join(self.stmt(d) for _ in range(self.r.randint(0 if d else 2, 4)))
            if result and result != "void" and not self.bad():
                text += f" return {self.expr(result, 2)};"
            return text
        old, self.result = getattr(self, "result", "void"), result or getattr(self, "result", "void")
        text = self.inside(make)
        self.result = old
        return text

    def stmt(self, d=0, alone=False):
        x = self.r.random()
        e, o = lambda t: self.expr(t, d + 1), lambda t: self.sure(t, d + 1)
        if d > 4:
            return "rien();"
        if x < 0.3 and not alone:
            t, is_var = self.pick(*self.TYPES), self.r.random() < 0.5
            value = e(t)
            typed = self.r.random() < 0.5 or value in ("null", "[]", "f") or "=>" in value
            shown = t if not self.bad() else self.pick(*self.TYPES)
            if t == "Noeud?" and self.r.random() < 0.6 or self.bad():
                return f"weak {'var' if not self.bad() else 'let'} {self.new(t, True)}: {shown} = {value};"
            return f"{'var' if is_var else 'let'} {self.new(t, is_var)}{f': {shown}' if typed else ''} = {value};"
        if x < 0.5:
            vars = [v for v in self.scope if v[2] or self.bad()] + [(n, t, True) for n, t, v in self.own if v or self.bad()]
            if vars:
                name, t, _ = self.r.choice(vars)
                if t in ("int", "double", "float") and self.r.random() < 0.6:
                    return self.pick(f"{name} {self.pick(*'+-*/')}= {e(t)};", f"{name}++;", f"{name}--;")
                if t == "string" and self.r.random() < 0.6:
                    return f"{name} += {e(self.pick('string', 'char'))};"
                return f"{name} = {e(t)};"
        if x < 0.6:
            return self.pick(lambda: f"{o('Noeud')}.valeur {self.pick('=', '+=')} {e('int')};", lambda: f"{o('Noeud')}.suivant = {e('Noeud?')};",
                             lambda: f"{o('Noeud')}.p.x = {e('int')};", lambda: f"{o('int[]')}[{e('int')}] = {e('int')};",
                             lambda: f"{o('int[string]')}[{e('string')}] = {e('int')};", lambda: f"{o('Noeud')}.action = {e('(int) => int')};",
                             *[lambda: self.pick("[1][0]++;", '"a"[0] = \'b\';', "[1].length = 2;", "Point { x: 1 }.x = 2;", 'Noeud { }.nom = "";', "f(1) = 2;",
                                                 '["a": 1]["a"] += 1;', "1 = 2;", "Noeud { }.voisin()!.p.x = 1;", "Noeud { }.suivant.valeur = 1;")] * (3 * self.bad()))()
        if x < 0.75:
            k = self.pick("int", "string", "double", "bool", "char", "Dir")
            return self.pick(lambda: f"println({o(k)});", lambda: f"{o('int[]')}.push({e('int')});", lambda: "rien();", lambda: f"{o('Noeud')}.rien();",
                             lambda: f"lance({self.pick('() => 1', '() => f(1)', 'rien', '() => rien()', '() => {}', '() => { return 1; }', '() => [1].pop()')});",
                             lambda: f"{o('() => void')}();" if any(v[1] == "() => void" for v in self.scope) else "println();",
                             lambda: f"{o(self.pick('int[]', 'string[]'))}.{self.pick('sort()', 'reverse()')};",
                             lambda: f"{o('Noeud[]')}.sortBy({self.function(['Noeud'], self.pick('int', 'string', 'double'), 1)});",
                             lambda: f"{o('int[]')}.insert({e('int')}, {e('int')});", lambda: f"writeFile({e('string')}, {e('string')});",
                             lambda: f"eprintln({o(k)});", lambda: f"runProgram({e('string')}, {e('string[]')});", lambda: f"deleteFile({e('string')});",
                             *[lambda: self.pick("1;", "f;", "println(1, 2);", "printf();", "[1].remove(1);", "[1].map(1);", '"a".grand();', '["a": 1].push(2);',
                                                 "[1].insert(1);", '[1].join(",");', "[Point { x: 1 }].sort();", "[Point { x: 1 }].contains(1);", "[1].filter(rien);",
                                                 "[1].map((a, b) => a);", "[1].any((x: string) => true);", '"a".trim(1);', '["a": 1].get("a");',
                                                 "readLine(1, 2);", "readFile();", "eprintf();", "createTempFolder(1);", 'runProgram("a");',
                                                 'runProgram("a", "b");', "deleteFolder;", "createTempFolder;", "runProgram;", "(1)();", "[1].map(x => null);", "[1].sortBy(x => [x]);")] * (4 * self.bad()))()
        if x < 0.85:
            return self.choice(d)
        if x < 0.93:
            self.loops += 1
            text = self.inside(lambda: self.loop(d))
            self.loops -= 1
            return text
        if x < 0.96 and self.loops or self.bad():
            return self.pick("break;", "continue;")
        if x < 0.97:
            result = self.result
            return "return;" if result == "void" or self.bad() else f"return {e(result)};"
        return self.match(None, d + 1)

    def choice(self, d):
        nullable = [v for v in self.scope if v[1].endswith("?")]
        if nullable and self.r.random() < 0.6:  # le test qui rend T? utilisable comme T
            name, t, is_var = self.r.choice(nullable)
            def then():
                self.scope.append((name, t[:-1], is_var and self.bad()))
                return self.block(d + 1)
            if self.r.random() < 0.3:
                text = f"if ({name} == null{f' || {self.expr(chr(98) + "ool", 2)}' if self.r.random() < 0.3 else ''}) {{ {self.block(d + 1)} {'return;' if self.result == 'void' else f'return {self.expr(self.result, 2)};'} }}"
                self.scope.append((name, t[:-1], False))
                return text
            text = f"if ({name} != null{' && ' + self.expr('bool', 2) if self.r.random() < 0.4 else ''}) {{ {self.inside(then)} }}"
        else:
            text = f"if ({self.expr('bool', 1)}) {{ {self.block(d + 1)} }}"
        return text + (f" else {{ {self.block(d + 1)} }}" if self.r.random() < 0.4 else "")

    def loop(self, d):
        kind = self.r.randrange(5)
        if kind == 0:
            return f"while ({self.expr('bool', 1)}) {{ {self.block(d + 1)} }}"
        if kind == 1:
            return f"while (true) {{ {self.block(d + 1)} {self.pick('break;', 'return;' if self.result == 'void' else 'break;', '')} }}"
        if kind == 2:
            start, name = self.expr("int", 2), self.new("int", True)
            return f"for (var {name} = {start}; {name} < {self.expr('int', 2)}; {self.pick(f'{name}++', f'{name} += 2', f'{name} = {self.expr("int", 2)}' if not self.bad() else 'let pas = 1')}) {{ {self.block(d + 1)} }}"
        t = self.pick("int[]", "string", "string[]", "Noeud[]", "int?[]", "int[string]")
        source = self.sure(t, 1)
        name = self.new({"string": "char", "int[string]": "string"}.get(t, t[:-2]))
        second = f", {self.new('int')}" if t == "int[string]" and self.r.random() < 0.6 or self.bad() else ""
        return f"for (let {name}{second} in {source}) {{ {self.block(d + 1)} }}"

    def method(self, name):
        result = self.pick("void", "void", *self.TYPES)
        def make():
            params = ", ".join(f"{self.new(t)}: {t}" for t in self.r.choices(self.TYPES, k=self.r.randrange(4)))
            self.result = result
            return f"method{f'({result})' if result != 'void' else ''} {name}({params}) {{ {self.block(0, result)} }}"
        return self.inside(make)

    def type(self):  # une classe dont le constructeur doit remplir tous les champs
        fields = [(f"c{i}", self.pick(*self.TYPES), self.r.random() < 0.5) for i in range(self.r.randint(1, 4))]
        body = []
        for name, t, is_var in fields:
            default = f" = {self.expr(t, 2)}" if self.r.random() < 0.25 else ""
            body.append(f"{'var' if is_var else 'let'} {name}: {t}{default};")
            if default and not is_var or self.bad():
                fields = [f for f in fields if f[0] != name]
        def make():
            text = f"constructor({', '.join(f'{self.new(t)}: {t}' for t in self.r.choices(self.TYPES, k=2))}) {{ "
            self.result = "void"
            for i, (name, t, _) in enumerate(fields):
                if self.r.random() < 0.2:
                    text += self.stmt(1) + " "
                if self.r.random() < 0.15:
                    text += f"if ({self.expr('bool', 2)}) {{ {name} = {self.expr(t, 1)}; }} else {{ this.{name} = {self.expr(t, 1)}; }} "
                elif not self.bad():
                    text += f"{self.pick('', 'this.')}{name} = {self.expr(t, 1)}; "
                self.own = fields[:i + 1] if not self.bad() else fields
                self.own = [(n, k, v) for n, k, v in self.own if v or self.bad()] + [(n, k, False) for n, k, v in self.own if not v]
            return text + self.block(1) + " }"
        body.append(self.inside(make))
        body.append("method(int) plus(x: int) { return x; }")
        self.own = fields
        body += [self.method(f"m{i}") for i in range(self.r.randrange(3))]
        self.own = []
        return "class Essai { " + "\n    ".join(body) + " }"

    def program(self):
        parts = [self.method(f"essai{i}") for i in range(self.r.randint(1, 3))] + [self.type()] * (self.r.random() < 0.5)
        return self.PRELUDE + "\n".join(parts) + "\nmethod main() {}\n"


class Flows:
    """Pour le suivi des null et des champs d'un constructeur : peu de variables, beaucoup de chemins."""

    PRELUDE = """class Sort {
    var n: int;
    method(bool) flip() { if (n <= 0) { return false; } n = n * 7 % 1009 - 1; return n % 3 == 0; }
    method(int?) maybe() { return if (flip()) n else null; }
}
class Lien { weak var haut: Lien?; }
method use(x: int) {}
method(bool) uses(x: int) { return x > 0; }
"""

    def __init__(self, rnd):
        self.r = rnd
        self.vars = ["a", "b", "c", "p"]
        self.fields = []
        self.loops = 0
        self.lambdas = 0

    def pick(self, *choices):
        return self.r.choice(choices)

    def cond(self, d=0):
        x, v = self.r.random(), self.pick(*self.vars)
        if d > 2 or x < 0.55:
            return self.pick(f"{v} != null", f"{v} != null", f"{v} == null", f"null != {v}", f"null == {v}", "s.flip()", "s.flip()", "true",
                             f"uses({v})")
        if x < 0.65:
            return f"!({self.cond(d + 1)})"
        return f"({self.cond(d + 1)} {self.pick('&&', '||')} {self.cond(d + 1)})"

    def value(self):
        return self.pick("null", "1", "s.maybe()", *self.vars, f"if ({self.cond(1)}) {self.pick(*self.vars, 'null')} else {self.pick(*self.vars, '2')}",
                         f"match (s.flip()) {{ true => {self.pick(*self.vars)}; false => 3; }}")

    def block(self, d):
        vars = list(self.vars)
        text = " ".join(self.stmt(d) for _ in range(self.r.randint(0 if d > 1 else 1, 4 if d else 7)))
        self.vars = vars
        return "{ " + text + " }"

    def stmt(self, d):
        x, v = self.r.random(), self.pick(*self.vars)
        if x < 0.3 or d > 4:
            return f"use({v});"
        if x < 0.45:
            return f"{self.pick('a', 'b')} = {self.value()};"
        if x < 0.5 and self.fields:
            return f"{self.pick('', 'this.')}{self.pick(*self.fields)} = {self.pick('1', 's.n', *self.fields)};"
        if x < 0.55 and self.fields:
            return self.pick(f"use({self.pick(*self.fields)});", f"let g{d} = () => {self.pick(*self.fields)};", "fin();", "return;")
        if x < 0.68:
            return f"if ({self.cond()}) {self.block(d + 1)}" + self.pick("", f" else {self.block(d + 1)}", f" else if ({self.cond()}) {self.block(d + 1)}")
        if x < 0.8:
            self.loops += 1
            text = self.pick(lambda: f"while ({self.cond()}) {{ s.n -= 1; if (s.n < 0) {{ {self.pick('return;', 'return;', 'break;')} }} {self.block(d + 1)} }}",
                             lambda: f"while (s.n > 0 && {self.cond()}) {{ s.n -= 1; {self.block(d + 1)} }}", lambda: f"for (let i in [1, 2]) {self.block(d + 1)}",
                             lambda: f"while (true) {{ if (!s.flip()) {{ break; }} {self.block(d + 1)} }}",
                             lambda: f"for (var i = 0; i < 3 && {self.cond()}; {self.pick('i++', f'use({v})', f'{self.pick(chr(97), chr(98))} = {self.value()}')}) "
                                     f"{{ s.n -= 1; if (s.n < 0) {{ break; }} {self.block(d + 1)} }}")()
            self.loops -= 1
            return text
        if x < 0.86:
            arms = [f"null => {self.block(d + 1)}", f"1, 2 => {self.block(d + 1)}"]
            self.r.shuffle(arms)
            return f"match ({v}) {{ {' '.join(arms[:self.r.randint(0, 2)])} else => {self.block(d + 1)} }}"
        if x < 0.9:
            loops, self.loops, self.lambdas = self.loops, 0, self.lambdas + 1
            text = self.pick(lambda: f"let f{d} = () => {self.block(d + 1)}; f{d}();",
                             lambda: f"[1, 2].filter(i => {self.pick(f'{v} != null && uses({v})', self.cond())});")()
            self.loops, self.lambdas = loops, self.lambdas - 1
            return text
        if x < 0.94 and d < 4:
            return self.pick(f"{{ let {v}: int? = {self.value()}; use({v}); {self.stmt(d + 1)} }}", f"{{ let k: int? = {v}; if (k != null) {{ use(k); }} }}")
        if self.loops:
            return self.pick("break;", "continue;")
        return "return;" if self.r.random() < 0.5 else f"use({v});"

    def program(self):
        body = self.block(0)
        text = self.PRELUDE + f"method essai(s: Sort, p: int?) {{ var a = s.maybe(); var b: int? = null; let c = s.maybe(); {body} }}\n"
        self.fields = ["x", "y", "z"]
        return text + "class Objet { let x: int; var y: int; let z: int?; method fin() {}\n    constructor(s: Sort, p: int?) { var a = s.maybe(); " \
                      f"var b: int? = 1; let c = s.maybe(); {self.block(0)} {self.pick('', 'x = 1; y = 2; z = 3;')} }} }}\n" \
                      "method lien(l: Lien, m: Lien?) { if (l.haut != null) { l.haut.haut = m; } weak var w = m; if (w != null) { w.haut = l; } " \
                      f"weak var u: Lien? = l; {self.pick('match (u) { null => {} else => u.haut = l; }', 'if (u == null) { return; } u.haut = m;')} }}\n"


NAMES = re.compile(r'"(?:[^"\\\n$]|\\.)*"|//[^\n]*|\b[a-zA-Zéèêà_]\w*\b|[=!<>+*/%-]=|&&|\|\||[?!<>+*/%-]|\b\d+(?:\.\d+)?\b')
SWAPS = [["+", "-", "*", "/", "%", "==", "!=", "<", ">", "&&", "||"], ["int", "double", "string", "bool", "char", "float", "void"], ["let", "var"],
         ["null", "true", "false", "this", "1", "2.5", '"a"'], ["break", "continue", "return"]]


def altered_program(rnd, text):
    """Pour les types : un vrai programme où quelques noms, types, opérateurs ou valeurs ont changé de place."""
    words = list(NAMES.finditer(text))
    changes = {}
    for word in rnd.sample(words, min(len(words), rnd.choice([1, 1, 2, 3, 6]))):
        old = word[0]
        group = next((g for g in SWAPS if old in g), None)
        if old in ("?", "!") or rnd.random() < 0.08:
            new = ""
        elif group and rnd.random() < 0.7:
            new = rnd.choice(group)
        else:
            new = rnd.choice(words)[0]
        changes[word.start()] = (word.end(), new)
    result, at = [], 0
    for start in sorted(changes):
        result += [text[at:start], changes[start][1]]
        at = changes[start][0]
    return "".join(result) + text[at:]


def limits():
    """Programmes au bord de l'imbrication maximale, puis longs mais peu imbriqués."""
    nested = [("return ", "(", "1", ")", ";"), ("return ", "!", "x", "", ";"), ("return ", "[", "1", "]", ";"),
              ("return ", "x => ", "1", "", ";"), ("return ", "f(", "1", ")", ";"), ("return ", "a + (", "1", ")", ";"),
              ("return ", '"${', "x", '}"', ";"), ("return ", "match (x) { else => ", "1", "; }", ";"),
              ("return ", "if (x) 1 else ", "2", "", ";"), ("return ", "if (x) ", "2", " else 1", ";"),
              ("", "{", "", "}", ""), ("", "if (x) {", "", "}", ""), ("", "if (x) {} else ", "{}", "", ""),
              ("", "match (x) { 1 => ", "f();", " }", ""), ("let x: ", "(", "int", ")", ";"),
              ("let x: ", "int[", "int", "]", ";"), ("let x: ", "() => (", "int", ")", ";"), ("let x: int", "[]", "", "", ";")]
    for before, opening, middle, closing, after in nested:
        for n in (130, 131, 132, 133, 134, 197, 198, 199, 200, 201, 396, 397, 398, 399, 400, 401, 402, 900):
            yield f"method f() {{ {before}{opening * n}{middle}{closing * n}{after} }}\nmethod g() {{ return 1 }}\n"
        yield f"method f() {{\n" + f"{before}{opening}{middle}{closing}{after}\n" * 450 + "}\n"


def execute(arguments, **options):
    """Comme subprocess.run, mais arrête aussi les programmes que gallop a lancés, s'il faut l'interrompre."""
    given = options.pop("input", None)
    p = subprocess.Popen(arguments, stdin=subprocess.PIPE if given is not None else subprocess.DEVNULL, start_new_session=True, **options)
    try:
        out, err = p.communicate(given, timeout=30)
    finally:
        try:
            os.killpg(p.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    return subprocess.CompletedProcess(arguments, p.returncode, out, err)


def check(job):
    """None si tout va bien, sinon ce qui ne va pas."""
    command, path, *options = job
    try:
        r, *old = [subprocess.run([program, command, *options, path], capture_output=True, env=env, timeout=20, cwd=ROOT)
                   for program in ([tested, before] if before else [tested])]
        if command == "emit-c" and r.returncode == 0:
            c = subprocess.run([env.get("GALLOP_CC", "cc"), "-std=gnu17", "-w", "-fsyntax-only", "-x", "c", "-"], input=r.stdout,
                               capture_output=True, env=env, timeout=60)
            if c.returncode:
                return f"C invalide\n{c.stderr.decode(errors='replace')[:1500]}"
    except subprocess.TimeoutExpired:
        return "ne se termine pas"
    errors = r.stderr.decode(errors="replace")
    if r.returncode not in (0, 1) or re.search("^fuite mémoire : ", errors, re.M):
        return f"code {r.returncode}\n{errors[-2000:]}"
    # Le runtime, recopié en tête du C, a le droit de changer.
    if old and (problem := difference(*[(x.returncode, x.stdout.split(b"// ===== Programme =====")[-1], x.stderr) for x in (*old, r)])):
        changed.append((command, path, problem))
        if "--strict" in sys.argv:
            return problem
    if command == "types" and r.returncode == 0:
        accepted.append(path)
    if path.name.startswith("valide") and r.returncode:
        return f"programme correct refusé : {errors[:400]}"


def difference(old, new):
    for what, a, b in zip(("code", "affichage", "erreurs"), old, new):
        if a != b:
            a, b = [r.split(b"\n") if isinstance(r, bytes) else [r] for r in (a, b)]
            i = next((i for i, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
            return f"{what}\navant      : {a[i:i + 2]!r}\nmaintenant : {b[i:i + 2]!r}"


# Les fichiers à la disposition des lignes de commande, puis ces lignes, avec parfois des variables d'environnement.
FILES = {
    "bon.gp": 'method main() { println("bon"); }',
    "mon jeu.gp": 'method(int) main(args: string[]) { println("${args.length} ${args.join("|")}"); eprintln("fin"); return 3; }',
    "-tiret.gp": 'method main() { println("tiret"); }',
    "lit.gp": 'method main() { let l = readLine(); println(if (l != null) l + "!" else "rien"); }',
    "sans.gp": "method f() {}",
    "faux.gp": "method main() { let x: int = 1.5; }",
    "attention.gp": "import bon;\nimport bon;\nmethod main() {}",
    "pleins.gp": "method main() {" + "\n    absent();" * 30 + "\n}",
    "tombe.gp": "method(int) f(n: int) { return f(n + 1) + n; }\nmethod main() { println(f(1)); }",
    "tue.gp": 'method(int) main(a: string[]) { runProgram("sh", ["-c", "kill -${a[0]} $PPID"]); return 0; }',
    "panique.gp": "method main() { let t: int[] = []; println(t[0]); }",
    "ferme.gp": "method main() {}",
    "sous/importe.gp": "import bon;\nmethod main() {}",
    "fuite.gp": """class Noeud { var suivant: Noeud?; }
enum Arbre { Vide, Branche(fils: Arbre[], noms: int[string]) }
class Bouton { var clic: () => void = () => {}; }
method main() {
    let n = Noeud { };
    n.suivant = n;
    let fils: Arbre[] = [];
    fils.push(Arbre.Branche(fils, ["${fils.length}": 1]));
    let b = Bouton { };
    var compte = 0;
    b.clic = () => { compte += 1; b.clic(); };
}""",
    "dossier.gp/x": "",
    ".gp": "method main() {}",
    "bom.gp": "\ufeffmethod main() {}",
}
LINES = [
    [], ["--help"], ["-h"], ["help"], ["--version"], ["run", "--version"], ["--absent"], ["-"], [""], ["absent", "bon.gp"], ["run"], ["run", ""],
    ["build", "bon.gp", "-o"], ["-o"], ["run", "-o", "x", "bon.gp"], ["check", "-o", "x", "bon.gp"], ["check", "bon.gp", "lit.gp"], ["help", "bon.gp"],
    ["run", ".gp"], ["run", "sous/.gp"], ["run", "bon.txt"], ["run", "absent.gp"], ["run", "dossier.gp"], ["run", "ferme.gp"], ["run", "bon.gp/x.gp"],
    ["run", "bon.gp"], ["run", "./bon.gp"], ["run", "bon.gp", "--debug"], ["run", "bon.gp", "x"], ["--debug", "run", "bon.gp"], ["run", "bom.gp"],
    ["run", "mon jeu.gp"], ["run", "mon jeu.gp", "deux mots", "", "--help", "é"], ["run", "--leak-check", "mon jeu.gp", "-o", "x"], ["run", "--leak-check", "fuite.gp"],
    ["run", "lit.gp"], ["run", "sans.gp"], ["check", "sans.gp"], ["types", "sans.gp"], ["emit-c", "sans.gp"], ["build", "sans.gp"], ["tree", "faux.gp"],
    ["run", "faux.gp"], ["types", "faux.gp"], ["build", "faux.gp"], ["run", "attention.gp"], ["check", "attention.gp"], ["check", "pleins.gp"],
    ["run", "--debug", "tombe.gp"], ["run", "tue.gp", "9"], ["run", "tue.gp", "15"], ["run", "tue.gp", "6"], ["run", "tue.gp", "2"], ["run", "tue.gp", "13"],
    ["run", "panique.gp"], ["check", "sous/importe.gp"], ["--leak-check", "emit-c", "--debug", "bon.gp"],
    ["build", "bon.gp"], ["build", "mon jeu.gp"], ["build", "bon.gp", "-o", "-x"], ["build", "bon.gp", "-o", "sous/y z"], ["build", "bon.gp", "-o", "absent/y"],
    ["build", "./-tiret.gp"], ["check", "-tiret.gp"], ["build", "bon.gp", "-o", ""], ["build", "--debug", "sous/../lit.gp"],
    (["run", "bon.gp"], {"GALLOP_CC": "absent"}), (["run", "bon.gp"], {"GALLOP_CC": ""}), (["run", "bon.gp"], {"GALLOP_CC": "false"}),
    (["run", "bon.gp"], {"GALLOP_CC": "echo", "GALLOP_CFLAGS": ""}), (["build", "bon.gp"], {"GALLOP_CC": "echo", "GALLOP_CFLAGS": "  -DA  -DB "}),
    (["build", "--debug", "bon.gp"], {"GALLOP_CC": "echo", "GALLOP_CFLAGS": ""}), (["run", "bon.gp"], {"TMPDIR": "/absent"}), (["run", "bon.gp"], {"TMPDIR": "sous"}), (["check", "faux.gp"], {"NO_COLOR": ""}),
]


def command_lines():
    """Ce que donne chaque ligne de commande, comme le montre tests/commandes.txt ; puis quelques situations à part."""
    def run(number, line):
        arguments, variables = line if isinstance(line, tuple) else (line, {})
        folder = Path(tmp, f"ligne{number}")
        for name, text in FILES.items():
            (folder / name).parent.mkdir(parents=True, exist_ok=True)
            (folder / name).write_text(text)
        (folder / "ferme.gp").chmod(0)
        temp = folder / "provisoire"
        temp.mkdir()
        known = {p for p in folder.rglob("*")}
        r = execute([tested, *arguments], cwd=folder, input=b"une ligne\n", stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                    env=env | {"TMPDIR": str(temp), "ASAN_OPTIONS": "handle_segv=0:handle_abort=0:detect_leaks=0:exitcode=99"} | variables)
        shown = [" ".join([*(f"{k}={shlex.quote(v)}" for k, v in variables.items()), "gallop", *map(shlex.quote, arguments)])]
        for mark, text in ("", r.stdout), ("! ", r.stderr):
            text = re.sub(r"^// Généré par.*===== Programme =====\n", "(le runtime)\n", text.decode(), flags=re.S)
            text = re.sub(r"gallop-\w{6}/", "gallop-X/", text.replace(str(folder), ""))  # ce nom change à chaque fois
            # Les messages du compilateur C dépendent de la machine.
            lines = [l for l in text.split("\n") if not re.match(r"\S*\b(ld|ld\.\w+|collect2|cc|gcc|clang)\b.*: |compilation terminated", l)]
            shown += [f"    {mark}{l}".rstrip() for l in lines[:-1]] + ([f"    {mark}{lines[-1]}⏎ absent"] if lines[-1] else [])
        shown += [f"    + {p.relative_to(folder)}{'' if os.access(p, os.X_OK) else ' (non exécutable)'}" for p in sorted(folder.rglob("*")) if p not in known]
        return "\n".join([*shown, f"    = {r.returncode}"])

    def interrupted():
        """Ctrl-C arrête le programme lancé ; gallop doit encore ranger derrière lui."""
        folder = Path(tmp, "interrompu")
        folder.mkdir()
        (folder / "x.gp").write_text('method main() { println("prêt"); println(runProgram("sleep", ["30"])!); while (true) {} }')
        p = subprocess.Popen([tested, "run", "--debug", "x.gp"], cwd=folder, env=env | {"TMPDIR": str(folder)}, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, start_new_session=True)
        try:
            p.stdout.readline()  # « prêt » n'arrive qu'au lancement de sleep, qui vide l'affichage en attente
            time.sleep(0.2)
            os.killpg(p.pid, signal.SIGINT)  # sleep s'arrête, puis le programme affiche 130 et tourne sans fin
            time.sleep(0.2)
            os.killpg(p.pid, signal.SIGINT)
            out, err = p.communicate(timeout=20)
        except subprocess.TimeoutExpired:
            return False
        finally:
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        return (p.returncode, err, [f.name for f in folder.iterdir()]) == (130, b"", ["x.gp"])

    def on_terminal():
        """Sur un terminal, les messages sont en couleur, sauf si NO_COLOR existe."""
        folder = Path(tmp, "terminal")
        folder.mkdir()
        (folder / "bon.gp").write_text("")
        (folder / "x.gp").write_text("import bon;\nimport bon;\nmethod f() {}\nmethod f() {}\n")  # attention, erreur et note
        colored = {k: v for k, v in env.items() if k != "NO_COLOR"}
        counts = []
        for variables in colored, colored | {"NO_COLOR": ""}:
            mine, terminal = pty.openpty()
            subprocess.run([tested, "check", "x.gp"], cwd=folder, stderr=terminal, timeout=30, env=variables)
            shown = b""
            while select.select([mine], [], [], 0)[0]:
                shown += os.read(mine, 4096)
            os.close(terminal)
            os.close(mine)
            counts.append([shown.count(b"\x1b[%dm" % c) for c in (31, 33, 36)] + ["première définition ici".encode() in shown])
        return counts == [[2, 2, 2, True], [0, 0, 0, True]]

    def in_order():
        """Affichage et erreurs mêlés sur le même écran gardent l'ordre du programme."""
        path = Path(tmp, "ordre.gp")
        path.write_text('method main() { printf(1); eprintf(2); printf(3); eprintln(4); printf(5); eprintln(); runProgram("echo", ["6"]); printf(7); }')
        r = execute([tested, "run", "--debug", path], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env)
        return r.stdout == b"1234\n5\n6\n7"

    with ThreadPoolExecutor(os.cpu_count()) as pool:
        results = list(pool.map(run, range(len(LINES)), LINES))
        others = [(test.__doc__, pool.submit(test)) for test in (interrupted, on_terminal, in_order)]
    problems = [f"ce n'est plus vrai : {what}" for what, result in others if not result.result()]
    reviewed = ROOT / "tests/commandes.txt"
    if "--ecrire" in sys.argv:
        reviewed.write_text("\n\n".join(results) + "\n")
    expected = re.split(r"\n\n(?=\S)", reviewed.read_text()[:-1]) if reviewed.exists() else []
    for now, old in itertools.zip_longest(results, expected, fillvalue="(rien)"):
        if now != old:
            problems.append(f"tests/commandes.txt dit :\n{old}\nmaintenant :\n{now}")
    for problem in problems[:10]:
        print("ÉCHEC " + problem.replace("\n", "\n    ")[:3000])
    return len(problems)


COMMANDS = {"tokens": "lexer", "tree": "parser", "types": "types", "emit-c": "génération de C"}
accepted = []  # les programmes que « gallop types » trouve corrects
changed = []   # avec --avant, les résultats différents

with tempfile.TemporaryDirectory() as tmp:
    fast = {"GALLOP_CFLAGS": env.get("GALLOP_CFLAGS", "-O1")}
    tested = f"{tmp}/gallop"  # le compilateur, qui signale ce qu'il oublie de libérer
    if subprocess.run([gallop, "build", "--leak-check", ROOT / "compiler/gallop.gp", "-o", tested], env=env | fast).returncode:
        sys.exit("le compilateur ne se compile pas")
    paths = [p for d in ("compiler", "examples", "tests") for p in sorted((ROOT / d).rglob("*.gp")) if p.is_file()]
    files = [p.read_text(errors="replace") for p in paths]
    jobs = [(command, p) for command in ("tokens", "tree", "types") for p in paths]
    for i in range(count):
        rnd = random.Random(seed + i)
        command, name, make = [("tokens", "texte", lambda: random_text(rnd, files)), ("tree", "abîmé", lambda: damaged_program(rnd, files)),
                               ("tree", "abîmé", lambda: damaged_program(rnd, files)), ("tree", "valide", lambda: Valid(rnd).program())][i % 4]
        path = Path(tmp, f"{name}{seed + i}.gp")
        path.write_bytes(make().encode())
        jobs.append((command, path))
    for i in range(count // 4):
        folder = Path(tmp, f"fichiers{seed + i}")
        (folder / "sous").mkdir(parents=True)
        for name, text in Declarations(random.Random(seed + i)).files().items():
            (folder / name).write_text(text)
        jobs.append(("types", folder / "main.gp"))
    for folder in ("compiler", "examples", "tests"):  # copiés, car un programme modifié a besoin des fichiers qu'il importe
        shutil.copytree(ROOT / folder, Path(tmp, "projet", folder))
    originals = [Path(tmp, "projet", p.relative_to(ROOT)) for p in paths]
    for i in range(count):
        rnd = random.Random(seed + i)
        if i % 5 < 3:
            path = Path(tmp, f"corps{seed + i}.gp")
            path.write_text((Bodies if i % 5 else Flows)(rnd).program())
        else:
            original = rnd.choice(originals)
            path = original.with_name(f"altéré{seed + i}.gp")
            path.write_text(altered_program(rnd, original.read_text(errors="replace")))
        jobs.append(("types", path))
    for i, text in enumerate(limits()):
        path = Path(tmp, f"limite{i}.gp")
        path.write_text(text)
        jobs.append(("tree", path))
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        results = list(pool.map(check, jobs))
        translated = [("emit-c", path, *option) for path, option in
                      zip(sorted(accepted), itertools.cycle([[], ["--debug"], ["--leak-check"]]))]
        results += pool.map(check, translated)
        jobs += translated
    failed = [(j, r) for j, r in zip(jobs, results) if r]
    for (command, path, *_), problem in failed[:10]:
        print(f"ÉCHEC {command} {path.name}")
        if tmp in str(path):
            for file in sorted(path.parent.rglob("*.gp")) if path.name == "main.gp" else [path]:
                print(f"    {file.name} : {file.read_bytes()[:1500]!r}")
        print("    " + problem.replace("\n", "\n    "))
    wrong_lines = command_lines()
    for command, folder in ("tree", "arbre"), ("types", "types"):
        for tree in sorted((ROOT / "tests" / folder).glob("*.txt")):
            r = subprocess.run([tested, command, tree.with_suffix(".gp").relative_to(ROOT)], capture_output=True, env=env, cwd=ROOT)
            if r.stdout != tree.read_bytes():
                print(f"ÉCHEC l'arbre n'est plus celui de {tree.relative_to(ROOT)}")
                failed.append(((command, tree), ""))
for command, what in COMMANDS.items():
    total = sum(j[0] == command for j in jobs)
    print(f"{what} : {total - sum(j[0] == command for j, _ in failed)}/{total} programmes"
          + (f", dont {len(accepted)} corrects" if command == "types" else ""))
print(f"lignes de commande : {len(LINES) + 3 - wrong_lines}/{len(LINES) + 3}")
if changed and "--strict" not in sys.argv:
    print(f"{len(changed)} résultats ont changé depuis la version de bootstrap/ ; « make compare » les montre")
elif before and not changed:
    print("aucun résultat n'a changé depuis la version précédente")
sys.exit(bool(failed or wrong_lines))
