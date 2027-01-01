#!/usr/bin/env python3
"""Met le compilateur à l'épreuve, à travers ses quatre commandes qui montrent son travail.

  gallop tokens   le lexer
  gallop tree     le parser
  gallop types    les imports, les déclarations et les corps
  gallop build    l'exécutable, pour les programmes corrects

Il reçoit tous les fichiers .gp du projet, puis des textes et des programmes tirés au hasard, souvent faux.
Il ne doit jamais s'arrêter brusquement, tourner sans fin ni oublier de libérer un objet ; il doit accepter
les programmes corrects par construction, et en faire un exécutable.

Quelques résultats ont été relus à la main et ne doivent pas changer : l'arbre de tests/arbre/X.gp est X.txt,
l'arbre typé de tests/types/X.gp aussi, et tests/commandes.txt montre ce que donne chaque ligne de commande.

Une faute dans l'exécutable, comme une référence relâchée trop tôt, ne se voit pas toujours en lançant les
programmes. Le compilateur est donc aussi comparé à sa version précédente, celle de bootstrap/ : tout ce qui
change sans qu'on l'ait voulu est une faute.

Usage : compiler.py GALLOP [--avant ANCIEN] [--strict] [--ecrire] [nombre de programmes] [graine]

  --avant    compare chaque résultat à celui d'un autre gallop ; compte ce qui a changé
  --strict   montre ces changements, et les traite comme des échecs
  --ecrire   réécrit tests/commandes.txt, à relire ensuite
"""
import itertools
import os
import platform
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

from cadres import a_plat

ROOT = Path(__file__).resolve().parent.parent
args = [a for a in sys.argv[1:] if a not in ("--ecrire", "--strict")]
signal.signal(signal.SIGINT, signal.default_int_handler)    # un shell rend Ctrl-C sans effet sur ce qu'il lance en arrière-plan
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
PATIENCE = 60       # secondes pour un fichier ; le plus long en prend 4, mais tous se lancent ensemble
resource.setrlimit(resource.RLIMIT_AS, (1 << 30, 1 << 30))
WORKERS = min(8, os.cpu_count())       # chaque fil prend sa part de cette mémoire : 28 n'y tiennent pas

# Morceaux choisis pour tomber sur les cas limites : chaînes imbriquées, nombres, échappements...
PIECES = """method class let var weak if else import throw été _x x1 日本 a × ÷ ’ “ » € # @ ~ & | \\ ' " " " ${ ${ } } { { ( ) [ ]
== != <= >= => && || ++ -- += -= *= /= %= ^ &= |= ^= << <<= >> >>= >>> >>>= ?? ??= ?. , ; : . ? = < > + - * / % ! // /* */ /*/ 0 7 42 007 1_000 0x 0xFF 0b101 0b2 0xG
1.5 1. .5 .. ..< ... 1..2 1..<2 1...2 1.5..2 1e5 1e5-3 1e+ 1E-3 2.5e3 1e999 1e-999 5e-324 0.1 123456789.125 1_0.0_1 1e1_0 12abc 9223372036854775807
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
TOKEN = re.compile(r"""//[^\n]*|"(?:[^"\\\n$]|\\.)*"|'(?:[^'\\\n]|\\.)*'|\w+|\s+|\$\{|=>|<<=?|>>>?=?|[=!<>+*/%&|^-]=|&&|\|\||\+\+|--|\?\?=?|\?\.|\.\.<?|.""")
WORDS = """method constructor destructor class struct enum interface implements override match let var weak if else while for in return break continue true false null
this import private static int string void x f A Nord 1 -1 2.5 'a' "é" "${x}" ( ) { } [ ] , ; : . ? ! = == => < + - * && ++ += & | ^ ~ << >> >>> |= >>= .toHex(4) .countBits() .toInt(16) .toBytes() .toText() .intAt(0, .pushInt(1, readBytes( writeBytes .pushAll( .pushAll(1..3) .insertAll(0, .flatten() .setAll( ?? ??= ?. .. ..< by public is .last() .pushDouble(1.5, .doubleAt(0,
(int)=>bool x=>x (x:int)=>{} int[] int[string] A{x:1} for(;;) for(letxin""".split() + [
    "let x", "x is Rond(r)", " is null", " is 1..9 ", "if (x is A(a) && ", "for (let k, v in d)", "for (var x in d)", "for (x in d)", "for (let i in 1..3)", "random(1..6)", "random(", ".shuffle()", ".pick()", "date(2026, 12, 25)", ".toDate()", "date(", ".alignLeft(10)", ".alignRight(5, '0')", ".alignCenter(", ".replace(\"a\", \"b\")", ".replaceFirst('a', ", "max(1, 2)", "sqrt(", "PI", ".sum()", "0..<x by 2", "else => ", "if (x) 1 else 2", "private method", "private class", "static let", "private static var x: int", "static method", "class A extends B {", "abstract class", "abstract method f();", "protected method", "protected let", "super(1);", "super.f();", "super", "extends", "destructor() {}", "this.destructor();",
    "9223372036854775807", "9223372036854775808", "-9223372036854775808", "99999999999999999999"]


def damaged_program(rnd, files):
    """Pour le parser : un vrai programme dont quelques jetons ont changé."""
    tokens = TOKEN.findall(rnd.choice(files))
    if len(tokens) > 400:  # quelques déclarations suffisent
        start = rnd.randrange(len(tokens) - 300)
        tokens = tokens[start:start + 300]
        first = next((i for i, t in enumerate(tokens) if t in ("method", "class", "struct", "enum", "interface")), 0)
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
            t = self.pick(lambda: f"{self.type(d + 1)}[]", lambda: f"{self.type(d + 1)}[{self.type(d + 1)}]", lambda: f"{self.type(d + 1)}[{self.r.randint(1, 20)}]",
                          lambda: f"{self.type(d + 1)}[{self.name()}][{self.pick('3', self.name())}]",
                          lambda: f"(({self.many(lambda: self.type(d + 1))}) => {self.type(d + 1)})",
                          lambda: f"({self.type(d + 1)})")()
        return t + ("?" if self.r.random() < 0.2 and not t.rstrip(")").endswith("?") else "")

    OPS = "+ - * / % == != < <= > >= && || ?? & | ^ << >> >>>".split()

    def chain(self, d):  # a + b * c == d ... : les priorités
        return self.expr(d + 3) + "".join(f" {self.pick(*self.OPS)} {self.expr(d + 3)}" for _ in range(self.r.randint(2, 6)))

    def text(self, d):
        if self.r.random() < 0.3:
            margin = self.pick("", "  ", "\t")
            line = lambda: self.pick("", margin + self.pick("", "  ") + self.many(lambda: self.pick("é", 'a "b" ', "\\n", "$", "//", "${" + self.expr(d + 1) + "}"), 0, 3, ""))
            return '"""' + self.pick("", " ") + "\n" + "".join(line() + "\n" for _ in range(self.r.randrange(4))) + margin + '"""'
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
            lambda: f"{self.pick('!', '~')}{e()}", lambda: self.text(d), lambda: f"{self.name()}({self.many(e)})",
            lambda: f"{self.name()}?.{self.name()}{self.pick('', f'({self.many(e)})', '.a', '?.b')}",
            lambda: f"random({self.pick('', e())})", lambda: f"random({self.range(d + 1, self.pick('', '', ' by ' + e()))})",
            lambda: f"{self.name()}.{self.name()}", lambda: f"{self.name()}!.{self.name()}({self.many(e)})[{e()}]",
            lambda: f"{self.name()}({e()})({self.many(e)})", lambda: f"super.{self.name()}({self.many(e)})", lambda: f"[{self.many(e)}]", lambda: f"[{e()}; {e()}]", lambda: f"[{e()}: {e()}, {e()}: {e()}]",
            lambda: f"{self.name()} {{ {self.many(lambda: f'{self.name()}: {e()}')} }}", lambda: f"int({e()})",
            lambda: f"{self.pick(self.name(), 'with', f'({e()})', f'a.b({e()})')} with {{ {self.many(lambda: f'{self.name()}: {e()}')} }}",
            lambda: f"({e()} is {self.case()})", lambda: f"({e()} is {self.case()} {self.pick('&&', '||', '==')} {e()})",
            lambda: f"({self.name()} => {e()})", lambda: f"(({self.many(lambda: self.param(False), 2, 3)}) => {e()})",
            lambda: f"(() => {self.block(d + 2)})", lambda: f"(if ({self.cond(d + 1)}) {e()} else {e()})",
            lambda: f"(if ({self.cond(d + 1)}) {e()} else if ({self.cond(d + 1)}) x => {e()} else {e()})", lambda: f"match ({e()}) {{ {self.many(lambda: f'{self.pattern()} => {e()};', 1, 3, ' ')} }}",
        )()

    def range(self, d, step):  # « by » suit une suite, et a == 1..9 est une comparaison
        side = lambda: f"({self.expr(d)})" if step else self.expr(d)
        return side() + self.pick("..", " ..< ") + side() + step

    def cond(self, d):  # d'un « if » ou d'un « while » : ses tests peuvent nommer des valeurs
        if self.r.random() < 0.6:
            return self.expr(d)
        one = lambda: self.pick(f"let {self.name()} = ", "") + self.pick(f"({self.expr(d + 1)})", f"{self.name()}.a({self.expr(d + 1)})", f"{self.name()} {self.pick('<', '+', '==')} {self.name()}")
        return self.many(one, 1, 3, " && ")

    def case(self):  # après « is »
        simple = lambda: self.pick("1", "-2", "'a'", self.name(), f"{self.name()}.{self.name()}")
        bound = lambda: self.pick(simple(), f"({self.expr(5)})")
        return self.pick("null", "1", "-2.5", "'é'", '"a"', self.name(), f"{self.name()}.{self.name()}", f"{simple()}{self.pick('..', '..<')}{bound()}",
                         f"{self.name()}({self.many(self.name)})")

    def pattern(self):
        return self.pick("else", self.many(self.case, 1, 3), self.many(self.case, 1, 3), f"({self.expr(5)})..{self.pick('1', self.name())}")

    def block(self, d):
        return "{ " + self.many(lambda: self.stmt(d + 1), 0, 3, "\n") + " }"

    def simple(self, d):
        target = self.pick(self.name(), f"this.{self.name()}", f"{self.name()}[{self.expr(d + 3)}]")
        return self.pick(f"{target} {self.pick('=', '+=', '-=', '*=', '/=', '%=', '??=', '&=', '|=', '^=', '<<=', '>>=', '>>>=')} {self.expr(d + 2)}", f"{target}++", f"{target}--",
                         f"{self.pick('let', 'var', 'weak var')} {self.name()}{self.pick('', ': ' + self.type())} = {self.expr(d + 1)}",
                         f"{self.pick(self.name(), self.name(), 'super')}({self.many(lambda: self.expr(d + 2))})")

    def attempt(self, d):
        handlers = self.many(lambda: f"catch ({self.name()}{self.pick('', ': ' + self.type())}) {self.block(d)}", 0, 2, " ")
        return f"try {self.block(d)} {handlers}" + (f" finally {self.block(d)}" if not handlers or self.r.random() < 0.4 else "")

    def stmt(self, d=0):
        if d > 3 or self.r.random() < 0.5:
            return self.pick(self.simple(d), self.simple(d), f"return {self.expr(d + 1)}", "return", "break", "continue", f"throw {self.expr(d + 1)}") + ";"
        cond = self.expr(d + 2)
        return self.pick(
            lambda: f"if ({self.cond(d + 2)}) {self.block(d)}" + self.pick("", f" else {self.block(d)}", f" else if ({self.cond(d + 2)}) {self.block(d)}"),
            lambda: f"while ({self.cond(d + 2)}) {self.block(d)}", lambda: self.block(d), lambda: self.attempt(d),
            lambda: f"for ({self.pick('', self.simple(d))}; {self.pick('', cond)}; {self.pick('', self.simple(d))}) {self.block(d)}",
            lambda: f"for (let {self.name()}{self.pick('', ', v')} in {cond}) {self.block(d)}",
            lambda: f"for (let {self.pick(self.name(), 'by')} in {self.range(d + 2, self.pick('', ' by ' + self.expr(d + 2), ' by by'))}) {self.block(d)}",
            lambda: f"match ({cond}) {{ {self.many(lambda: f'{self.pattern()} => {self.stmt(d + 1)}', 0, 3, ' ')} }}",
        )()

    def method(self):
        return self.header()[:-1] + " " + self.block(0)

    def added(self):  # à un type existant
        host = self.pick(self.type().rstrip("?"), "T[]", "V[K]", "Type<T, int?>")
        result = "" if host[0] != "(" and self.r.random() < 0.5 else f"({self.type()})"
        return (f"method{result} {host}.{self.name()}{self.pick('', '', '<T>', '<K, V>')}"
                f"({self.many(lambda: self.param(True))}) {self.block(0)}")

    def header(self):  # dans une interface
        return f"method{self.pick('', f'({self.type()})')} {self.name()}({self.many(lambda: self.param(True))});"

    def hidden(self):
        return self.pick("", "public ", "private ")

    def member(self, is_abstract=False):
        if is_abstract and self.r.random() < 0.3:
            return self.pick("", "protected ") + "abstract " + self.header()
        return self.pick("", "public ", "private ", "protected ") + self.pick(self.pick("", "", "override ") + self.method(), self.static(), f"constructor({self.many(lambda: self.param(True))}) {self.block(1)}",
                         f"{self.pick('let', 'var', 'weak var')} {self.name()}: {self.type()}{self.pick('', ' = ' + self.expr(2))};")

    def static(self):
        value = f" = {self.expr(2)};"
        return "static " + self.pick(self.method(), f"let {self.name()}{self.pick('', ': ' + self.type())}{value}",
                                     f"{self.pick('var', 'weak var')} {self.name()}: {self.type()}{value}", f"var {self.name()}: {self.name()}?;")

    def kind(self, is_abstract):
        member = lambda: self.member(is_abstract)
        return (f"{'abstract ' * is_abstract}class {self.name()}{self.pick('', ' extends ' + self.name())}{self.pick('', ' implements ' + self.many(self.name, 1, 3))} "
                f"{{ {self.many(member, 0, 4, ' ')}{self.pick('', '', f' destructor() {self.block(1)} {self.many(member, 0, 2, " ")}')} }}")

    def program(self):
        field = lambda: f"{self.name()}: {self.type()}"
        case = lambda: self.name() + self.pick("", f"({self.many(field, 1, 3)})")
        decl = lambda: self.pick("", "public ", "private ") + self.pick(
            self.method, self.method, self.added, lambda: f"let {self.name()}{self.pick('', ': ' + self.type())} = {self.expr(2)};", lambda: self.kind(self.pick(True, False, False)),
            lambda: f"interface {self.name()} {{ {self.many(lambda: self.pick(self.header(), self.header(), self.hidden() + self.method()), 0, 3, ' ')} }}",
            lambda: f"{self.pick('struct', 'struct', 'exception')} {self.name()} {{ {self.many(lambda: self.hidden() + self.pick(field() + ';', field() + ';', self.method(), self.static()), 0, 3, ' ')} }}",
            lambda: f"enum {self.name()} {{ {self.many(case, 1, 4)}{self.pick('', '', ',')} {self.many(lambda: self.hidden() + self.pick(self.method(), self.static()), 0, 2, ' ')} }}")()
        foreign = lambda: self.pick("", "public ", "private ") + self.pick(
            lambda: self.header(), lambda: f"let {self.name()}: {self.type()};", lambda: f"class {self.name()};",
            lambda: f"struct {self.name()} {{ {self.many(lambda: field() + self.pick('', ' = ' + self.expr(2)) + ';', 0, 3, ' ')} }}")()
        extern = lambda: f"extern {self.pick('"a.h"', '"sous/été.h"')}{self.pick('', ' link "z"', ' link "z", "a+b"', ' link "a" link "b"')} {{ {self.many(foreign, 0, 4, ' ')} }}"
        test = lambda: f"test {self.pick('"un"', '"été ÷ \\"x\\""', '"\\u{1F40E} \\$"')} {self.block(0)}"
        imports = self.many(lambda: f"import {self.pick('a', 'match', 'a.b.été')};", 0, 2, "\n")
        return imports + "\n" + self.many(lambda: self.pick(decl, decl, decl, decl, decl, test, extern)(), 1, 3, "\n") + "\n"


BUILTINS = ["printf", "println", "eprintln", "readLine", "readFile", "writeFile", "readBytes", "fileSize", "deleteFile", "createTempFolder", "getEnv", "runProgram"]
MAINS = ["method(string) main(a: int) {}", "method main(a: string[], b: string[]) {}", "method(Absent) main() {}", "method main(a: Absent) {}"]


class Declarations:
    """Pour les déclarations : plusieurs fichiers qui s'importent, aux noms souvent en conflit."""

    TYPES = ["A", "B", "C", "D"]
    CONSTANTS = ["K", "L", "M"]
    FILES = ["main", "un", "deux", "sous.trois", "sous.un"]

    def __init__(self, rnd):
        self.r = rnd
        self.rare = rnd.choice([0, 0.02, 0.15])  # part de fautes : sans elles, on compare aussi les programmes corrects
        self.used = []

    def bad(self):
        return self.r.random() < self.rare

    def pick(self, *choices):
        return self.r.choice(choices)

    def fresh(self, names, taken):  # un nom, d'habitude pas encore pris
        free = [n for n in names if n not in taken]
        name = self.r.choice(names if self.bad() or not free else free)
        taken.append(name)
        return name

    def type(self, d=0):
        if self.bad():
            return self.r.choice(["void", "Absent", "void?", "int[double]", "int[A]", "main", "void[]", "(void) => int", "int[20000]", "int[A]", "Absent[2]", "int[9][9999]", "K", "int[K]", "int[M][L]", "int[K?]"])
        x = self.r.random()
        if d > 2 or x < 0.6:
            t = self.r.choice(["int", "string", "double", "bool", "char", "float", *self.types, *self.types, *self.types] or ["int"])
        elif x < 0.7:
            t = f"{self.type(d + 1)}[]"
        elif x < 0.75:
            t = f"{self.type(d + 1)}" + "".join(f"[{self.r.choice([str(self.r.randint(1, 3)), *self.constants])}]" for _ in range(self.r.choice([1, 1, 2])))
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
        n = lambda: self.r.choice(["A", "B", "C", "D", "f", "g", "h", "a", "x", "Un", "K", "L"])
        return " ".join(self.r.choice([f"let v{i} = {n()};", f"{n()}();", f"{n()}(1);", f"let v{i} = {n()} {{ }};", f"let v{i} = {n()}.Un;", f"let v{i}: {n()}? = null;",
                                       f"{n()}.f();", f"{n()}.a();", f"{n()} = 1;", f"{n()}.K;", f"let v{i} = {n()}.K;", f"{n()}.s = 1;", f"let v{i}: int[{n()}.K] = [0; {n()}.K];", f"match (1) {{ {n()}.K => {{}} else => {{}} }}", f"this.{n()}();", f"let v{i} = this.{n()};", f"let v{i} = {n()}.Deux(1);"])
                        for i in range(self.r.randrange(4)))

    def constant(self, name):  # d'habitude, calculée avec celles qui la précèdent : pas de cycle
        known = [c for c in self.constants if self.bad() or c < name]
        known += [f"{t}.{c}" for t in self.types for c in self.CONSTANTS if (t, c) in self.fixed and (self.bad() or c < name)]
        value = self.r.choice([str(self.r.randint(1, 3)), *[f"{c} + 1" for c in known], *[f"{c} * {c}" for c in known]])
        if self.bad():
            value = self.r.choice(["0", "1.5", "K / 0", "f(1)", "f", "A", "A { }", "C.Un", "[1]", "null", "Absent", name, "println", "20000"])
        private = self.r.choice(["", "public ", "private "]) if self.r.random() < 0.3 else ""
        return f"{private}let {name}{self.r.choice(['', '', ': int'])} = {value};"

    def statics(self, name, methods):  # les membres « static » de ce type : leurs noms servent aussi ailleurs
        made = [self.constant(c).replace("let", "static let", 1) for c in self.CONSTANTS if (name, c) in self.fixed]
        if self.r.random() < 0.3 or self.bad():
            value = self.r.choice(["1", "2 * 3", "f(1)", "s", "null", "K"]) if self.bad() else self.r.choice(["1", "2 * 3"])
            made.append(f"{self.r.choice(['', 'public ', 'private '])}static var {'f' if self.bad() else 's'}: int = {value};")
        if self.r.random() < 0.2:
            made.append(f"static var t: {self.type()}? = null;".replace("??", "?"))
        if self.r.random() < 0.3 or self.bad():
            made.append(self.r.choice(["", "public ", "private "]) + "static " + self.method(["u", "u", *(["f", "a", "K", "A"] * self.bad())], methods, []))
        return [m for m in made if m.strip() not in ("static", "private static", "public static")]

    def declaration(self, name, kind):
        private = self.r.choice(["", "public ", "private "]) if self.r.random() < 0.3 else ""
        if kind == "enum":
            cases = []
            for _ in range(self.r.randrange(0 if self.bad() else 1, 4)):
                fields = []
                data = ", ".join(f"{self.fresh(['x', 'y', 'z'], fields)}: {self.type()}" for _ in range(self.r.randint(1, 2)))
                plain = name in self.enums or self.r.random() < 0.5
                cases.append((self.fresh(["Un", "Deux", "Trois", "Quatre"], self.used), "" if plain else f"({data})"))
            self.used = []
            methods = self.statics(name, []) + self.methods("Un")
            return f"{private}enum {name} {{ {', '.join(a + b for a, b in cases)}{self.r.choice(['', ',']) if cases else ''} {' '.join(methods)} }}"
        if kind == "interface":
            return f"{private}interface {name} {{ {' '.join(m + (f' {{{self.body()}{self.end(m[6] == "(")}}}' if m in self.given else ';') for m in self.wanted[name])}{self.pick('', ' private method cache() {}')}{' let x: int;' * self.bad()}{' override method f() {}' * self.bad()}{' private method f();' * self.bad()} }}"
        fields, body, clause = [], [], ""
        parent = self.parents.get(name) if kind == "class" else None  # une classe parente n'est pas toujours visible
        parent = self.r.choice(self.TYPES + ["Absent", "int", "f"]) if self.bad() else parent if parent in self.types else None
        above = {i for p in self.line(parent) for i in self.asked[p]}
        named = [i for i in self.types if i in self.wanted and i != name and (i in self.asked[name] - above or self.bad())] if kind == "class" or self.bad() else []
        if self.bad():
            named.append(self.r.choice(self.TYPES + ["Absent", "K", "f"]))
        if named:
            clause = " implements " + ", ".join(named)
        if parent:
            clause = f" extends {parent}{clause}"
            if parent in self.unfinished and not self.bad():
                body.append(f"override method z{parent.lower()}() {{{self.body()}}}")
        if named:
            for m in [m for i in named for m in self.wanted.get(i, [])]:  # ce que demandent ces interfaces, sauf faute
                given = m in self.given
                if given and self.r.random() < 0.5 or self.bad():
                    continue
                m = m.replace("int", "string", 1) if self.bad() else m
                body.append(f"{'private ' * self.bad()}{'override ' * (given != self.bad())}{m} {{{self.end(m[6] == '(')}}}")
        for _ in range(self.r.randrange(4)):
            field = self.fresh(["a", "b", "c", "d", "e"], fields) if not self.bad() else self.r.choice(["A", "C", "f"])
            if parent and not self.bad():  # d'autres noms que ceux de sa classe parente, et une valeur si elle reçoit son constructeur
                body.append(f"{self.r.choice(['', 'protected ', 'private ', 'public '])}var {name.lower()}{field}: {self.type().rstrip('?')}?;")
            elif self.r.random() < 0.15:  # sans valeur, il faut un constructeur, ou un type qui accepte null
                body.append(f"private {'' if kind in ('struct', 'exception') else 'var '}{field}: {self.r.choice(['int = 1', 'string?', *[self.type()] * self.bad()])};")
            elif kind in ("struct", "exception"):
                body.append(f"{field}: {self.type()};")
            elif self.r.random() < 0.2 and self.classes:
                word = "weak let" if self.bad() else "weak var"
                body.append(f"{word} {field}: {self.type() if self.bad() else self.r.choice(self.classes) + '?'};")
            else:
                body.append(f"{self.r.choice(['let', 'var'])} {field}: {self.type()};")
        body += self.methods("a", name.lower() if parent and not self.bad() else "") + self.statics(name, [])
        if name in self.unfinished or self.bad():
            body.append(f"abstract method z{name.lower()}();")
        if kind == "class":
            shown = ["", "protected "] if name in self.parents.values() and not self.bad() else ["", "public ", "private "]
            for _ in range(self.r.randrange(2 + self.bad())):
                body.append(f"{self.r.choice(shown)}constructor({', '.join(f'{n}: {self.type()}' for n in ['x', 'y'][:self.r.randrange(3)])}) {{{self.end(True)}}}")
        if kind == "class" and self.r.random() < 0.3 or self.bad():
            for _ in range(1 + self.bad()):
                body.insert(self.r.randrange(len(body) + 1), f"{'private ' * self.bad()}destructor() {{{self.body()}}}")
        return f"{private}{'abstract ' * (name in self.unfinished != self.bad())}{kind} {name}{clause} {{ {' '.join(body)} }}"

    def line(self, name):  # une classe, puis celles dont elle hérite
        while name:
            yield name
            name = self.parents.get(name)

    def methods(self, member, end=""):  # `member` : un nom déjà pris dans ce type
        taken = []
        made = [self.method(["f" + end, "g" + end, "h" + end, *([member, "A", "println"] if self.bad() else [])], taken, []) for _ in range(self.r.randrange(3))]
        return [m and self.r.choice(["", "public ", "private "]) + m for m in made]

    def files(self):
        names = ["main"] + [f for f in self.FILES[1:] if self.r.random() < 0.6]
        owner, kinds = {}, {}  # d'habitude, un nom de type n'est déclaré que dans un fichier
        for name in self.TYPES:
            owner[name] = [n for n in names if self.bad()] or [self.r.choice(names)]
            kinds[name] = self.r.choice(["class", "class", "class", "struct", "exception", "enum", "enum", "interface", "interface"])
        # Des types que l'on peut écrire dans tous les fichiers, et des noms propres à chaque interface.
        simple = lambda name: self.r.choice(["int", "string", "double?", "int[]", "(int) => bool", name, name + "?"])
        self.wanted = {t: [f"method{self.r.choice(['', f'({simple(t)})'])} {t.lower()}{i}({', '.join(f'{n}: {simple(t)}' for n in ['x', 'y'][:self.r.randrange(3)])})" for i in range(self.r.randrange(4))]
                       for t in self.TYPES if kinds[t] == "interface"}
        self.given = {m for t in self.wanted.values() for m in t if self.r.random() < 0.5}  # celles qui ont un corps
        classes = [t for t in self.TYPES if kinds[t] == "class"]
        self.parents = {t: classes[self.r.randrange(i)] for i, t in enumerate(classes) if i and self.r.random() < 0.4}
        self.unfinished = {t for t in self.parents.values() if self.r.random() < 0.3}  # les classes « abstract »
        self.asked = {t: {i for i in self.wanted if self.r.random() < 0.6} for t in [*self.TYPES, "Absent", "int", "f"]}
        for name in self.CONSTANTS:
            owner[name] = [n for n in names if self.bad()] or [self.r.choice(names)]
        # Les constantes que déclarent les types.
        self.fixed = {(t, c) for t in self.TYPES for c in self.CONSTANTS if kinds[t] != "interface" and self.r.random() < 0.25}
        result = {}
        for file in names:
            imports = [n for n in names if n != file and self.r.random() < 0.6]
            if self.bad():
                imports.append(self.r.choice([file, "absent", "un", "trois", "main.gp", "un.gp", *names]))
            self.types = [t for t in self.TYPES if file in owner[t] or any(i in owner[t] for i in imports)]
            if self.bad():
                self.types = self.TYPES
            self.constants = [c for c in self.CONSTANTS if file in owner[c] or any(i in owner[c] for i in imports)]
            self.enums = [t for t in self.types if kinds[t] == "enum" and t in "CD"]
            self.classes = [t for t in self.types if kinds[t] in ("class", "interface")]
            parts = [self.declaration(t, kinds[t]) for t in self.TYPES if file in owner[t]]
            parts += [self.constant(c) for c in self.CONSTANTS if file in owner[c]]
            if self.bad():
                parts.append(self.declaration(self.r.choice(self.TYPES), "struct"))
            taken = []
            for _ in range(self.r.randrange(4)):
                private = self.r.choice(["", "public ", "private "]) if self.r.random() < 0.3 else ""
                method = self.method(["f", "g", "h", *([self.r.choice(BUILTINS), "K", *self.TYPES] if self.bad() else [])], taken, [])
                parts.append(method and private + method)
                method = self.method(["f", "g", "u", "x", *(["a", "Un", "K", "toString"] if self.bad() else [])], taken, [])
                if method and self.r.random() < 0.5:  # ajoutée à un type, d'habitude visible d'ici
                    host = self.type() if self.bad() else self.r.choice([*self.types, "int", "string", "int[]", "T[]"])
                    parts.append(private + re.sub(r"^(method(?:\(.*?\))?) (\w+)\(", lambda m: f"{m[1]} {host}.{m[2]}{'<T>' * (host == 'T[]')}(", method))
            for _ in range(1 + self.bad() if self.r.random() < 0.6 else 0):
                parts.append(self.r.choice(["method main() {}", "method(int) main() {}", "method main(args: string[]) {}"]
                                           + MAINS * self.bad()))
            for _ in range(self.r.randrange(3)):
                parts.append(f'{"private " * self.bad()}test "{self.r.choice(["un", "deux", "trois"])}" {{ {"check(true);" * (not self.bad())} {"f(1);" * self.bad()} }}')
            self.r.shuffle(parts)
            result[file.replace(".", "/") + ".gp"] = "".join(f"import {i};\n" for i in imports) + "\n".join(parts) + "\n"
        return result


class Bodies:
    """Pour les corps de méthodes : des expressions du type voulu, sauf quelques fautes. Ces programmes effacent des
    fichiers et en lancent d'autres au hasard : ils sont traduits, mais ne doivent jamais être exécutés."""

    PRELUDE = """let TROIS = 3;
let NOMS: string[2] = ["a", "b"];
let CARRES: int[TROIS] = [0, 1, TROIS + 1];
let SUD = Dir.Sud;
let LETTRE = 'a';
let TITRE = "titre ${TROIS}";
let PI = 3.14;
let DEMI: float = 0.5;
let VRAI = TROIS > 2;
exception Vide { }
exception Panne { code: int; objet: Noeud? = null; method(string) toString() { return "panne ${code}"; } }
exception Refus<T> { valeur: T; }
enum Dir { Nord, Sud, Est
    method(Dir) suite() { return match (this) { Nord => Dir.Sud; Sud => Dir.Est; Est => Dir.Nord; }; }
    method(bool) est(d: Dir) { return this == d || suite() == d; }
}
enum Forme { Rond(r: double), Carre(c: int, nom: string), Vide,
    method(double) aire(n: int) { return match (this) { Rond(r) => r * n; Carre(c, _) => c; Vide => 0; }; }
    method(Forme) ou(autre: Forme) { match (this) { Vide => return autre; else => return this; } }
}
struct Point { x: int; y: double = 1; nom: string?; private vu: int = 0;
    private method marque() { vu++; }
    method(int) voit(p: Point) { marque(); return vu + p.vu; }
    method(double) norme(p: Point) { return x + p.y; }
    method(int) pousse(d: int) { x += d; nom = "poussé"; return x; }
    method(Point) pousse(p: Point) { let avant = this; pousse(p.x); return avant; }
}
struct Case { l: int; c: char = 'a'; nom: string = "case"; dir: Dir = SUD;
    method(bool) premiere() { return this == Case { l: 0 }; }
}
struct Lieu { hote: Etre; n: int = 1; }
interface Etre { method(int) poids(n: int); method(Etre?) autre(e: Etre?); method touche(); method(string) nomme();
    method(int) fois(n: int) { return poids(n) * trois(); }
    method(Etre) moi() { let f = () => this; return f(); }
    method(string) toString() { return "<${nomme()}>"; }
    method(Etre?) proche() { return match (this) { Noeud(n) => n.tuteur; Boite => null; else => autre(this); }; }
    private method(int) trois() { return 3; }
}
interface Vivant { method(bool) pair(); method(Vivant) copie(); }
class Noeud implements Etre, Vivant {
    method(int) poids(n: int) { return valeur * n; }
    method(Etre?) autre(e: Etre?) { return if (e != null) e else suivant; }
    method touche() { valeur++; }
    override method(int) fois(n: int) { return valeur - n; }
    method(string) nomme() { return nom; }
    method(Vivant) copie() { return Noeud { valeur: valeur * 2 }; }
    var ami: Etre?; var etres: Etre[] = []; weak var tuteur: Etre?;
    var valeur: int = 0; var suivant: Noeud?; let nom: string = "n"; weak var parent: Noeud?; var p: Point = Point { x: 1 };
    var action: (int) => int = x => x + 1; var liste: int[] = []; var fixe: int[3] = [0; 3]; var points: Point[2] = [Point { x: 1 }; 2]; let table: int[string] = ["a": 1]; var peut: int? = null;
    private var secret: int = 0; private let cache: (int) => int = x => x;
    private method(int) garde(a: int) { secret = a; return cache(a); }
    private method(int) somme(a: bool) { return 0; }
    method(int) montre(n: Noeud) { return garde(1) + n.secret + n.garde(2) + [n].map(x => x.secret)[0]; }
    method(int) somme(a: int) { return a + valeur; }
    method(string) somme(a: string) { return a + nom; }
    method(bool) pair() { return valeur % 2 == 0; }
    method rien() {}
    method(Noeud?) voisin() { return suivant; }
}
class Boite implements Etre {
    let n: int; constructor(n: int) { this.n = n; } constructor(a: string, b: double) { n = 1; }
    method(int) poids(n: int) { return this.n; } method touche() {} method(string) nomme() { return "boîte"; }
    method(Etre?) autre(e: Etre?) { return this; }
    override method(string) toString() { return "boîte ${n}"; }
    destructor() { println(n); }
}
class Pierre { destructor() {} }
abstract class Souche {
    let age: int; protected var note: string = "souche"; private var vues: int = 0; var voisine: Souche?; protected static var total: int = 0;
    constructor(age: int) { this.age = age; } constructor(age: int, s: string) { this.age = age; note = s; }
    abstract method(int) taille(n: int); abstract method(Souche) jeune();
    method(string) dit(s: string) { vues++; return note + s + "${taille(vues)}"; }
    protected method(int) garde(x: int) { total += x; return total; }
    method(int) compare(s: Souche) { return s.garde(age) - s.vues; }
    method(string) toString() { return "souche ${age}"; }
    destructor() { println(note); }
}
class Rameau extends Souche implements Vivant {
    let point: Point = Point { x: 2 }; private var feuilles: Rameau[] = [];
    override method(int) taille(n: int) { return garde(n) + feuilles.length; }
    override method(Souche) jeune() { return Rameau(age - 1); }
    method(bool) pair() { return age % 2 == 0; } method(Vivant) copie() { return Feuille(this); }
    method pousse(r: Rameau) { feuilles.push(r); }
}
class Feuille extends Rameau {
    let mere: Rameau; let calcul: (int) => int;
    constructor(mere: Rameau) { this.mere = mere; super(mere.age, "feuille"); calcul = x => x * 2; let f = () => taille(1); println(f()); }
    override method(int) taille(n: int) { return super.taille(n) + mere.taille(n) + point.x; }
    override method(string) dit(s: string) { return super.dit(s) + note; }
    destructor() { total--; }
}
class Commun {
    static let QUATRE = 4; static let MOTS: string[2] = ["a", "b"]; let nom: string = "commun";
    static var n: int = QUATRE * 2; static var d: double = 2; static var s: string = "s${QUATRE}"; static var b: bool = true; static var c: char = 'c';
    static var noeud: Noeud? = null; static weak var faible: Etre?; static var etre: Etre? = null; static var point: Point? = null;
    static var forme: Forme = Forme.Vide; static var dir: Dir = SUD; static var liste: int[] = [1, 2]; static var table: int[string] = ["a": 1];
    static var fixe: int[3] = [0; 3]; static var mots: string[2][2] = [["a"; 2]; 2]; static var etres: Etre[] = []; static var peut: int? = 3;
    static var action: ((int) => int)? = null; private static var cache: int = 0;
    static method(int) compte(x: int) { cache += x; n++; return cache; }
    static method(string) compte(x: string) { return s + x + MOTS[0]; }
    static method(Noeud) cree() { let f = () => cache; return Noeud { valeur: f() }; }
    private static method vide() { etres = []; noeud = null; }
    method(int) objet(x: int) { vide(); return compte(x) + cache; }
}
method(int) pese(e: Etre) { return e.poids(2); }
method(string) pese(n: Noeud) { return n.nom; }
method(int) compte(e: Etre?) { return if (e == null) 0 else e.poids(1); }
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
method(int) int.deuxFois() { return this * 2; }
method(string) string.repete(n: int) { return if (n <= 0) "" else this + repete(n - 1); }
method(int) string.repete(c: char) { return filter(x => x == c).length; }
method(int) DateTime.saison() { return month / 4 + addDays(1).day; }
method(T?) T[].dernier<T>() { return if (length > 0) this[length - 1] else null; }
method(int) int[].dernier(n: int) { return dernier() ?? n; }
method(int) int[string].total() { var t = 0; for (let k, v in this) { t += v + k.length; } return t; }
method(Point) Point.glisse(d: int) { return this with { x: x + d, nom: null }; }
method Point.monte(d: double) { y += d; this.x++; }
method(int) Noeud.profondeur() { return if (let s = suivant) s.profondeur() + 1 else valeur; }
method(Noeud) Noeud.jumeau(n: int) { return this with { valeur: n, etres: [this] }; }
method(string) Etre.presente(n: int) { return "${nomme()} ${poids(n)}"; }
method(string) Noeud.presente(n: int) { return nom.repete(n); }
method(Dir) Dir.oppose() { return suite().suite(); }
method(int) Souche.ecart(s: Souche) { return age - s.age + taille(1); }
method(double) Forme.demie() { return aire(1) / 2; }
method(double) q(a: double) { return a; }
method(double) tente(h: (int) => double) { return h(1); }
method(double) tente(h: (double) => double) { return h(1); }
method(int) tente(h: (int) => int) { return h(1); }
method lance(h: () => void) { h(); }
method(int) lance(h: () => int) { return h(); }
method(double) applique(h: (int) => double, x: int) { return h(x); }
method(int) applique(h: (string) => int, x: string) { return h(x); }
method rien() {}
extern "corps.c" link "m" {
    class Objet;
    struct Coin { x: int; y: double = 1; }
    struct Zone { coin: Coin; nom: string?; objet: Objet?; notes: int[2] = [1, 2]; ok: bool = true; lettre: char = 'a'; mots: string[2] = ["a", "b"]; f: float = 1; }
    let CINQ: int; let OBJET: Objet; let MOT: string; let AUCUN: Objet?; let ZONE: Zone; private let LETTRES: string?;
    method(int) c_total(t: int[], n: int); method(double) c_norme(z: Zone?); method(Zone) c_change(z: Zone, o: Objet); method(Zone?) c_adresse(n: int);
    method c_zones(t: Zone[], n: int); method(int) c_rappelle(f: (int) => int, x: int); method c_appelle(f: ((string, Objet, Zone) => void)?); method(bool) c_teste(f: (double, Zone?) => bool);
    method(Objet?) c_objet(s: string?); method(string?) c_texte(o: Objet?, s: string); method(char) c_lettre(c: char, f: float);
}
"""
    # Le fichier corps.c, à côté du programme.
    FOREIGN = """#include <math.h>
typedef struct Objet Objet;
typedef struct { short x; double y; } Coin;
typedef struct { Coin coin; const char *nom; Objet *objet; int notes[2]; bool ok; char lettre; const char *mots[2]; float f; int cache; } Zone;
struct Objet { int n; };
static Objet objet;
enum { CINQ = 5 };
#define OBJET &objet
#define MOT "mot"
#define AUCUN ((Objet *)0)
static const Zone ZONE;
static const char LETTRES[4] = "abc";
long c_total(const int64_t *t, int n) { return n; } float c_norme(const Zone *z) { return 0; } Zone c_change(Zone z, const Objet *o) { return z; } const Zone *c_adresse(int n) { return &ZONE; }
void c_zones(Zone *t, size_t n) { } int c_rappelle(int64_t (*f)(int64_t), int x) { return x; } void c_appelle(void (*f)(const char *, Objet *, Zone)) { } int c_teste(bool (*f)(double, Zone *)) { return 0; }
Objet *c_objet(const char *s) { return OBJET; } const char *c_texte(Objet *o, char *s) { return s; } int c_lettre(int c, float f) { return c; }
"""
    TYPES = """int int int double float string string char bool bool bool? int? string? double? float? Noeud Noeud Noeud? Point Point? Forme Forme? Dir Dir?
Boite int[] int[] string[] double[] Noeud[] int?[] int[string] string[int] double[Dir] Etre Etre Etre? Vivant Etre[] Etre[string] Case Case string[Case] int[][] int[3] int[3] int[3]? Point[2] string[2] string[2][2] Souche Souche Souche? Rameau Feuille Souche[] Objet Objet? Zone Zone? Zone[] int[Noeud] int[Noeud] string[Etre] Lieu int[Lieu]""".split() + ["(int) => int", "(int) => bool", "() => void"]

    CONSTANTS = {"int": "TROIS", "string[2]": "NOMS", "int[3]": "CARRES", "Dir": "SUD", "char": "LETTRE", "string": "TITRE", "double": "PI", "float": "DEMI", "bool": "VRAI"}
    STATICS = {"int": ["n"], "double": ["d"], "string": ["s"], "bool": ["b"], "char": ["c"], "Noeud?": ["noeud"], "Etre?": ["etre", "faible"], "Point?": ["point"], "Forme": ["forme"], "Dir": ["dir"],
               "int[]": ["liste"], "int[string]": ["table"], "int[3]": ["fixe"], "string[2][2]": ["mots"], "Etre[]": ["etres"], "int?": ["peut"]}
    FIXED = {"int[3]": ("int", 3), "Point[2]": ("Point", 2), "string[2]": ("string", 2), "string[2][2]": ("string[2]", 2)}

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
        if t in self.CONSTANTS and self.r.random() < 0.15:
            return self.CONSTANTS[t]
        if t.endswith("[]"):
            return "[]"
        if t in self.FIXED:
            element, size = self.FIXED[t]
            return f"[{self.literal(element)}; {size}]"
        if t in ("Etre", "Vivant"):
            return "Noeud { }"
        return {"int": self.pick("1", "1", "2", "42", "-3", "0") if self.bad() else self.pick("1", "2", "42", "-3"), "double": self.pick("1.5", "2", "0.1", "1e300"), "float": self.pick("1", "2.5"),
                "string": self.pick('"a"', '"é"', '""'), "char": "'a'", "bool": self.pick("true", "false"), "Noeud": "Noeud { }", "Souche": "Rameau(1)", "Rameau": self.pick("Rameau(2)", "Feuille(Rameau(1))"), "Feuille": "Feuille(Rameau(3))",
                "Objet": "OBJET", "Zone": self.pick("ZONE", "Zone { coin: Coin { x: 1 } }"), "Point": "Point { x: 1 }", "Forme": self.pick("Forme.Vide", "Forme.Rond(1)", 'Forme.Carre(1, "a")'),
                "Case": "Case { l: 1 }", "string[Case]": "[]", "Dir": self.pick("Dir.Nord", "Dir.Sud"), "Boite": self.pick("Boite(1)", 'Boite("a", 2)'), "int[string]": "[]", "Etre[string]": "[]", "string[int]": "[]",
                "int[Noeud]": "[]", "string[Etre]": "[]", "int[Lieu]": "[]", "Lieu": self.pick("Lieu { hote: Noeud { } }", "Lieu { hote: Boite(1), n: 2 }"),
                "double[Dir]": "[]", "(int) => int": self.pick("carre", "x => x", "f"), "(int) => bool": self.pick("estPair", "x => x > 1"),
                "() => void": self.pick("rien", "() => {}")}[t]

    def sure(self, t, d=0):  # comme expr, mais dont le type se devine sans contexte
        known = [v[0] for v in self.scope if v[1] == t]
        if self.bad():
            return self.expr(t, d)
        field = {"Etre[]": "etres", "int[]": "liste", "int[string]": "table", "(int) => int": "action", "int[3]": "fixe", "Point[2]": "points"}.get(t)
        if field and self.r.random() < 0.3:
            return f"{self.sure('Noeud', d + 1)}.{field}"
        if known and self.r.random() < 0.7:
            return self.r.choice(known)
        if t in self.CONSTANTS and self.r.random() < 0.1:
            return self.CONSTANTS[t]
        if t in ("int", "string", "bool", "char", "double", "Noeud", "Point", "Case", "Forme", "Dir", "Boite", "Rameau", "Feuille") and self.r.random() < 0.8:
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

    def draw(self, e, t):  # random(1..6) ; rarement une suite vide, qui est une erreur si on le sait d'avance
        low, high = ("'A'", "'~'") if t == "char" else ("-99", "99")
        bounds = [self.pick(low, low, e(t)), self.pick(high, high, e(t))]
        return f"random({self.pick('..', '..<').join(bounds[::-1] if self.bad() else bounds)}{self.pick('', '', ' by 2', ' by ' + e('int') if self.bad() else ' by 5')})"

    def point(self):  # une struct que l'on peut modifier, sauf faute
        known = [v[0] for v in self.scope if v[1] == "Point" and (v[2] or self.bad())]
        if known and self.r.random() < 0.7:
            return self.r.choice(known)
        return "Noeud { }.p" if self.r.random() < 0.5 else f"{self.place('Point[2]')}[{self.at(2)}]"

    def place(self, t):  # un tableau de taille fixe que l'on peut modifier, sauf faute
        known = [v[0] for v in self.scope if v[1] == t and (v[2] or self.bad())]
        field = {"int[3]": self.pick("Noeud { }.fixe", "Commun.fixe"), "Point[2]": "Noeud { }.points"}[t]
        return self.r.choice(known) if known and self.r.random() < 0.7 else field

    def at(self, size):  # un indice correct, sauf faute ; ou inconnu du compilateur
        return self.pick(str(self.r.randrange(size + self.bad())), f"f({self.expr('int', 4)})", f"TROIS - {3 - self.r.randrange(size) + self.bad()}")

    def expr(self, t, d=0):
        if self.bad():
            t = self.pick(*self.TYPES)
        if self.bad():
            return self.pick("this", "null", "[]", "rien()", "inconnu", "Nord", "Dir", "Noeud", "f", "g", "println", "[null]", "x => x", "[1, null]",
                             "Etre { }", "Etre", "Souche(1)", "Rameau { }", "Rameau(1).note", "Feuille(Rameau(1)).garde(1)", "Rameau.total", "super.taille(1)", "super", "Rameau(1).vues", "[Rameau(1), Feuille(Rameau(1))]", "Pierre { }", "[Pierre { }, Boite(1)]", "[Noeud { }, Boite(1)]", "(if (true) Noeud { } else Boite(1)).poids(1)", "Boite(1).copie()", "Boite(1).trois()", "Boite(1).moi().trois()", "Boite(1).moi", "donne(Etre)",
                             "Dir.Ouest", "Forme.Rond", "1 / 0", "Point { }", "Boite { n: 1 }", "Boite(true)", "(if (true) null else [])", "main()",
                             "[1: 2, 1: 3]", "writeFile", "inconnue(1)", "Dir(1)", "Point(1)", "Point { x: 1, x: 2, z: 3 }", "Forme { }", "1e300")
        e = lambda t: self.expr(t, d + 1)
        o = lambda t: self.sure(t, d + 1)
        base = t.rstrip("?") if t.endswith("?") and "=>" not in t else t
        known = [v[0] for v in self.scope if v[1] == t] + [self.pick("", "this.") + n for n, k, _ in self.own if k == t]
        if self.r.random() < 0.2:
            known += ["Commun." + n for n in self.STATICS.get(t, [])]
            known += {"int": ["Commun.QUATRE", "Commun.compte(2)"], "string": ['Commun.compte("x")', "Commun.MOTS[1]"], "Noeud": ["Commun.cree()"], "(int) => int": ["Commun.compte"]}.get(t, [])
        maybe = [v[0] for v in self.scope if v[1] == t + "?"] if "=>" not in t else []
        if known and self.r.random() < 0.45:
            return self.r.choice(known)
        if maybe and self.r.random() < 0.2:
            return self.r.choice(maybe) + ("" if self.bad() else "!")
        if d > 4 or self.r.random() < 0.2:
            return self.literal(t)
        some = lambda *c: self.pick(*c)()
        if "=>" not in t and t in self.TYPES and self.r.random() < 0.08:  # valeur ?? autre
            left = o(t if t.endswith("?") or self.bad() else t + "?") if t.endswith("?") or t + "?" in self.TYPES else None
            if left:
                right = e(t)
                return f"({left} ?? {right if right != 'null' or self.bad() else o(t)})"
        if t.rstrip("?") in ("int", "string", "Point", "Noeud", "double") and self.r.random() < 0.06:  # objet?.nom
            read = {"int": ["Noeud?|valeur", "Noeud?|somme(1)", "Point?|x", "string?|length", "Etre?|poids({int})", "Noeud?|peut", "Noeud?|liste?.pop()"],
                    "string": ["Noeud?|nom", "Etre?|nomme()", "string?|trim()", "Point?|nom", "Noeud?|p?.nom"], "Point": ["Noeud?|p"],
                    "Noeud": ["Noeud?|suivant", "Noeud?|voisin()", "Noeud?|parent"], "double": ["Point?|y", "Forme?|aire({int})", "string?|toDouble()"]}
            base, name = self.pick(*read[t.rstrip("?")]).split("|")
            text = f"{o(base[:-1] if self.bad() else base)}?.{name.replace('{int}', e('int'))}"
            return f"({text})" if t.endswith("?") or self.bad() else f"({text} ?? {e(t)})"
        if self.r.random() < 0.12:
            return some(lambda: f"(if ({e('bool')}) {e(t)} else {e(t)})", lambda: self.inside(lambda: f"(if ({self.tests()}) {e(t)}") + f" else {e(t)})",lambda: f"({self.match(t, d + 1)})", lambda: f"({e(t)})")
        if base != t:
            fields = {"Etre": ["suivant", "parent", "ami", "tuteur", "proche()"], "Noeud": ["suivant", "parent", "voisin()"], "int": ["peut"], "string": ["p.nom"]}.get(base, [])
            if base == "Souche":
                return some(lambda: e("Souche"), lambda: e("Rameau"), lambda: f"{o('Souche')}.voisine", lambda: f"{o('Souche[]')}.find({self.function(['Souche'], 'bool', d)})")
            return some(lambda: e(base), lambda: e(base), *[lambda n=n: f"{o('Noeud')}.{n}" for n in fields],
                        *{"Etre": [lambda: f"{o('Etre[string]')}[{e('string')}]", lambda: f"{o('Etre')}.autre({e(self.pick('Etre?', 'Noeud?', 'Boite'))})", lambda: e("Noeud?"),
                                   lambda: f"{o('Etre[]')}.find({self.function(['Etre'], 'bool', d)})"],
                          "int": [lambda: f"{o('int[string]')}[{e('string')}]", lambda: f"{o('int[Noeud]')}[{e('Noeud')}]", lambda: f"{o('int[Lieu]')}[{e('Lieu')}]", lambda: f"{self.pick(o('int[]'), o('int[3]'))}.{self.pick('min', 'max')}()", lambda: f"cherche({e('string')})", lambda: f"{o('string')}.toInt({self.pick('', '16', e('int'))})", lambda: f"fileSize({e('string')})",
                                  lambda: f"{o('int[]')}.find({self.function(['int'], 'bool', d)})", lambda: f"{o('string')}.indexOf({e('char')})",
                                  lambda: f"runProgram({e('string')}, {e('string[]')})"],
                          "string": [lambda: f"{o('string[int]')}[{e('int')}]", lambda: f"{o('string[Etre]')}[{e(self.pick('Etre', 'Noeud', 'Boite'))}]", lambda: "readLine()", lambda: f"readFile({e('string')})", lambda: f"{self.pick(o('int[]'), o('int[3]'))}.toText()",
                                     lambda: f"getEnv({e('string')})", lambda: "createTempFolder()"],
                          "double": [lambda: f"{o('double[Dir]')}[{e('Dir')}]", lambda: f"{o('string')}.toDouble()"]}.get(base, []))
        if t.endswith("[]"):
            inner = t[:-2]
            return some(lambda: "[" + ", ".join(e(inner) for _ in range(self.r.randint(1, 3))) + "]", lambda: f"{o(t)}.copy()",
                        *[lambda: f"{o(t)} + {o(t)}"] * 2, lambda: f"({o(t)} + {self.pick(e(inner), '[' + e(inner) + ']', e(self.pick('int[]', 'Noeud[]', 'double[]')))})",
                        lambda: f"{o(t)}.slice({e('int')})", lambda: f"{o('int[3]')}.{self.pick('copy()', 'slice(1)')}" if t == "int[]" else "[]", lambda: f"{o(t)}.filter({self.function([inner], 'bool', d)})",
                        *[lambda: f"{o('string')}.toBytes()", lambda: f"[{o('int[]')}, {o('int[]')}].flatten()", lambda: f"(readBytes({self.pick(e('string'), f'{e("string")}, {e("int")}, {e("int")}')}) ?? {e('int[]')})"] * (t == "int[]"),
                        lambda: f"{o('int[]')}.map({self.function(['int'], inner, d)})" if t != "int[]" else f"{o('int[string]')}.values()")
        if t in self.FIXED:
            inner, size = self.FIXED[t]
            size += self.bad()
            return some(lambda: "[" + ", ".join(e(inner) for _ in range(size)) + "]", lambda: f"[{e(inner)}; {'TROIS' if size == 3 else 'TROIS - 1'}]",
                        lambda: f"[{e(inner)}; {size}]", lambda: f"{o('int[3]')}.map({self.function(['int'], 'int', d)})" if t == "int[3]" else o(t),
                        lambda: f"{o('string[2][2]')}[{self.at(2)}]" if t == "string[2]" else o(t))
        if "=>" in t:
            params, result = {"(int) => int": (["int"], "int"), "(int) => bool": (["int"], "bool"), "() => void": ([], "void")}[t]
            if t == "(int) => int" and self.own and self.r.random() < 0.3:
                return self.pick("this.plus", "plus")
            if t == "(int) => int" and self.r.random() < 0.2:
                return f"{o(self.pick('Etre', 'Boite', 'Noeud'))}.fois"
            return self.function(params, result, d) if self.r.random() < 0.8 else self.literal(t)
        if self.r.random() < 0.05 and t in ("int", "string", "bool", "char", "double"):
            alone = self.pick("carre", "f", "x => x", "x => x + TROIS", "Commun.compte", "x => { return Commun.compte(x) + CINQ; }", self.function(["int"], "int", d) if self.bad() else "f")
            return some(*{"int": [lambda: "CINQ", lambda: f"c_total({o('int[]')}, {e('int')})", lambda: f"c_rappelle({alone}, {e('int')})", lambda: f"{o('Zone')}.{self.pick('coin.x', 'notes[1]')}"],
                          "string": [lambda: "MOT", lambda: f"(c_texte({e('Objet?')}, {e('string')}) ?? LETTRES ?? {e('string')})", lambda: f"{o('Zone')}.mots[0]"],
                          "bool": [lambda: f"({o('Objet')} == {o('Objet?')})", lambda: f"({o('Objet?')} != null)", lambda: f"({o('Zone')} == {e('Zone')})", lambda: "c_teste((x, z) => x > 1 && z != null)", lambda: f"{o('Zone')}.ok"],
                          "char": [lambda: f"c_lettre({e('char')}, {e('float')})"], "double": [lambda: f"c_norme({e(self.pick('Zone', 'Zone?'))})"]}[t])
        if t in ("int", "double", "float"):
            return some(*[lambda: f"({e(t)} {self.pick(*'+-*/')} {e(t)})"] * 3, lambda: f"-({e(t)})", *{
                "int": [lambda: f"{o(self.pick('Souche', 'Rameau', 'Feuille'))}.{self.pick('taille', 'age + abs', 'mere.taille' if self.bad() else 'taille')}({e('int')})", lambda: f"{o(self.pick('Souche', 'Rameau'))}.compare({e(self.pick('Souche', 'Rameau', 'Feuille'))})",
                        lambda: f"{o(self.pick('Etre', 'Boite'))}.poids({e('int')})", lambda: f"pese({o(self.pick('Etre', 'Boite'))})", lambda: f"compte({e(self.pick('Etre?', 'Noeud?', 'Noeud', 'Boite'))})",
                        lambda: f"{o(self.pick('Etre', 'Boite', 'Noeud'))}.fois({e('int')})",
                        lambda: f"{self.point()}.pousse({e('int')})", lambda: f"({e('int')} % {e('int')})", *[lambda: f"({e('int')} {self.pick('&', '|', '^', '<<', '>>', '>>>')} {e('int')})"] * 2, lambda: f"~({e('int')})", lambda: f"{o('int')}.countBits()", lambda: f"({o('int')}.lowestBit() ?? {e('int')})", lambda: f"f({e('int')})", lambda: f"int({e('double')})", lambda: f"{o('string')}.length",
                        lambda: f"{o('int[]')}[{e('int')}]", lambda: f"{self.pick(o('int[]'), o('int[3]'))}.{self.pick('intAt', 'littleIntAt')}({e('int')}, {self.pick('1', '4', '8', e('int'))})", lambda: f"{o('int[]')}.pop()", lambda: f"{self.pick(o('int[]'), o('int[3]'), 'Noeud { }.fixe')}.{self.pick('pick', 'last')}()", lambda: f"{o('int[Noeud]')}.get({e('Noeud')}, {e('int')})", lambda: f"{o('Lieu')}.n", lambda: f"{self.pick(o('int[]'), o('int[3]'), 'Noeud { }.fixe')}.sum()", lambda: f"abs({e('int')})", lambda: f"date(2026, 3, {self.pick('1', '31')}).{self.pick('daysUntil', 'secondsUntil')}(now().addMonths({e('int')}))",
                        lambda: f"{self.pick('min', 'max')}({e('int')}, {e('int')})", lambda: f"pow({e('int')}, {self.pick('0', '3', '10')})", lambda: f"{self.pick('round', 'floor', 'ceil')}({e(self.pick('double', 'float'))})", lambda: self.draw(e, "int"), lambda: f"{o('Noeud')}.valeur", lambda: f"{o('Point')}.x", lambda: f"now().{self.pick('year', 'month', 'day', 'hour', 'minute', 'second', 'weekday')}",
                        lambda: f"{o('Noeud')}.somme({e('int')})", lambda: f"{o('Noeud')}.montre({e('Noeud')})", lambda: f"{self.point()}.voit({e('Point')})", lambda: f"g({e('int')}, {self.pick('1.5', 'f(0.5)', e('double'))})", lambda: f"{o('Noeud')}.action({e('int')})",
                        lambda: f"{o('int[string]')}.get({e('string')}, {e('int')})", lambda: f"{o('int?')}!", lambda: f"int({e('char')})",
                        lambda: f"{o('(int) => int')}({e('int')})" if known else "1", lambda: f"applique({self.function(['string'], 'int', d)}, {e('string')})",
                        lambda: f"{o('int[]')}.length", lambda: f"carre({e('int')})", lambda: f"{o('int[3]')}[{self.at(3)}]",
                        lambda: f"{o('int')}.deuxFois()", lambda: f"{o('string')}.repete({e('char')})", lambda: "now().saison()", lambda: f"{o('int[]')}.dernier({e('int')})", lambda: f"{o('int[string]')}.total()",
                        lambda: f"{o('Noeud')}.profondeur()", lambda: f"{o(self.pick('Souche', 'Rameau'))}.ecart({e('Souche')})",
                        lambda: f"{o('Point[2]')}[{self.at(2)}].x", lambda: f"{o(self.pick('int[3]', 'string[2][2]'))}.length", lambda: f"{o('Boite')}.n"],
                "double": [lambda: f"{self.pick(o('int[]'), o('int[3]'))}.{self.pick('doubleAt', 'littleDoubleAt')}({e('int')}, {self.pick('4', '8', e('int'))})", lambda: "random()", lambda: "clock()", lambda: "PI", lambda: f"{self.pick('sqrt', 'exp', 'log', 'log10', 'sin', 'cos', 'tan', 'asin', 'acos', 'atan')}({e(self.pick('double', 'float', 'int'))})",
                           lambda: f"{self.pick('min', 'max', 'pow', 'atan2')}({e('double')}, {e(self.pick('double', 'float', 'int'))})", lambda: f"abs({e('double')})", lambda: f"{o('double[]')}.sum()", lambda: f"{o('Point[2]')}.map(p => p.y).sum()", lambda: f"{o('Forme')}.aire({e('int')})", lambda: f"{o('Point')}.norme({e('Point')})", lambda: f"f({e('double')})", lambda: f"h({e(self.pick('int', 'float', 'double'))})",
                           lambda: f"tente({self.pick('q', 'f', 'h', 'carre', 'x => x', '(x: int) => x', '(x: int) => q(x)', 'x => 1.5')})", lambda: e("int"), lambda: e("float"), lambda: f"double({e('int')})", lambda: f"{o('Point')}.y",
                           lambda: f"{o('Forme')}.demie()", lambda: f"applique({self.function(['int'], 'double', d)}, {e('int')})", lambda: f"({e('int')} * {e('double')})"],
                "float": [lambda: f"float({e('double')})", lambda: f"{self.pick('min', 'max')}({e('float')}, {e('int')})", lambda: f"abs({e('float')})", lambda: "PI", lambda: "(1.5 * 2.5)", lambda: "-(0.5)", lambda: e("int")]}[t])
        if t == "string":
            shown = self.pick("Point", "Forme", "Case", "Dir", "Noeud", "Etre", "Boite", "int[]", "string[]", "Noeud[]", "int?[]", "Etre[]", "int[][]", "int[string]", "string[Case]", "Etre[string]", "int[Noeud]", "string[Etre]", "int[Lieu]",
                              "int[3]", "string[2][2]", "Point[2]", *self.TYPES * self.bad())
            return some(*[lambda: f'"${{{o(shown)}}}{self.pick("", "é", "${1}")}"', lambda: f"string({o(shown)})"],
                        lambda: f"{o('Etre')}.nomme()", lambda: f"{o(self.pick('Souche', 'Rameau', 'Feuille'))}.dit({e('string')})", lambda: f"string({o(self.pick('Souche', 'Feuille', 'Souche[]'))})", lambda: f"pese({o('Noeud')})", lambda: f"{o('string[2][2]')}[{self.at(2)}][{self.at(2)}]", lambda: f"{o('string[2]')}.join({o('string')})",
                        lambda: f'"a${{{o(self.pick("int", "double", "string", "bool", "Dir", "char"))}}}"', lambda: f"({e('string')} + {e('string')})",
                        lambda: f"({e('string')} + {e('char')})", lambda: f"string({o(self.pick('int', 'bool', 'double'))})", lambda: f"{o('string')}.trim()", lambda: f'"""\n  a ${{{o("string")}}}\n   ${{{e("int")}}}\n\n  """',
                        lambda: f"{o('string')}.{self.pick('replace', 'replaceFirst')}({e(self.pick('string', 'char'))}, {e(self.pick('string', 'char'))})",
                        lambda: f"{o(self.pick('string', 'int', 'double', 'char', 'bool'))}.{self.pick('alignLeft', 'alignRight', 'alignCenter')}({e('int')}{self.pick('', '', ', ' + e('char'))})",
                        lambda: f"({e('int?')}?.alignRight({e('int')}) ?? {e('string')})",
                        lambda: f"{o('string')}.substring({o('int')}, {e('int')})", lambda: f"f({e('string')}, {e('int')})", lambda: f"{o('Noeud')}.nom",
                        lambda: f"{o('int')}.{self.pick('toHex', 'toBinary')}({self.pick('', '4', '-1')})", lambda: f"{o('string[]')}.join({o(self.pick('string', 'char'))})", lambda: f"{o('Noeud')}.somme({e('string')})", lambda: f"{o('string[Case]')}.get({e('Case')}, {e('string')})",
                        lambda: f"{o('Case')}.nom", lambda: f"{o('string')}.repete({e('int')})", lambda: f"{o('string')}.filter({self.function(['char'], 'bool', d)})",
                        lambda: f"{o(self.pick('Etre', 'Noeud', 'Boite'))}.presente({e('int')})")
        if t == "bool":
            k = self.pick("int", "double", "char")
            n = self.pick("int?", "Etre?", "Noeud?", "string?", "Point?", "Forme?")
            q = self.pick("int", "string", "bool", "Dir", "Noeud", "Noeud?")
            c = self.pick("Point", "Point", "Forme", "Forme", "Case", "int[3]", "string[2]", "string[2][2]", "Point[2]", *self.TYPES * self.bad())
            m = self.pick("Etre", "Etre?", "Noeud", "Noeud?", "Boite", "Vivant")
            z = lambda: self.pick("Souche", "Souche?", "Rameau")
            return some(lambda: f"({o(z())} {self.pick('==', '!=')} {o(z())})", lambda: f"{o('Souche[]')}.contains({e(z().rstrip('?'))})", lambda: f"{o('Rameau')}.pair()",
                        lambda: f"({o('Etre')} {self.pick('==', '!=')} {o(m)})", lambda: f"({o(m)} == {o('Etre?')})", lambda: f"{o('Vivant')}.pair()", lambda: f"{o('Etre[]')}.contains({e('Etre')})",
                        *[lambda: f"({self.case(False, d)})"] * 2, lambda: self.inside(lambda: f"({self.case(True, d)} && {self.expr('bool', d + 2)})"),
                        lambda: f"{o('int[Noeud]')}.{self.pick('contains', 'remove')}({e('Noeud')})", lambda: f"({o('int[Noeud]')} == {o('int[Noeud]')})", lambda: f"{o('int[Lieu]')}.remove({e('Lieu')})", lambda: f"makeExecutable({e('string')})",
                        *[lambda: f"({e('bool')} {self.pick('&&', '||', '&', '|', '^')} {e('bool')})"] * 3, lambda: f"!{e('bool')}",
                        lambda: f"({o(k)} {self.pick('<', '<=', '>', '>=', '==')} {o(k)})", *[lambda: f"({o(n)} {self.pick('==', '!=')} null)"] * 2,
                        lambda: f"({o(q)} {self.pick('==', '!=')} {o(q)})", *[lambda: f"({o(c)} {self.pick('==', '!=')} {self.pick(o, e, self.literal)(c)})"] * 2,
                        lambda: f"{o('string[Case]')}.{self.pick('contains', 'remove')}({e('Case')})", lambda: f"{o('Point[2]')}.contains({e('Point')})", lambda: f"{o('Case')}.premiere()",
                        lambda: f"estPair({e('int')})", lambda: f"{o('Noeud')}.pair()", lambda: f"{o('Dir')}.est({e('Dir')})",
                        lambda: f"{o('int[]')}.{self.pick('any', 'all')}({self.pick('estPair', self.function(['int'], 'bool', d))})",
                        lambda: f"{o('string')}.{self.pick('any', 'all')}({self.function(['char'], 'bool', d)})", lambda: f"({o('string')}.find({self.function(['char'], 'bool', d)}) == null)",
                        lambda: f"{o('string')}.contains({o(self.pick('string', 'char'))})", lambda: f"{o(self.pick('int[]', 'int[3]'))}.contains({e('int')})",
                        lambda: f"{o('int[string]')}.{self.pick('contains', 'remove')}({e('string')})")
        if t == "char":
            return some(lambda: f"{o('string')}[{e('int')}]", lambda: f"char({e('int')})", lambda: self.draw(e, "char"))
        if t == "Point":
            return some(lambda: f"Point {{ x: {e('int')}, y: {e('double')} }}", lambda: f"Point {{ nom: {e('string?')}, x: {e('int')} }}", lambda: f"{o('Noeud')}.p",
                        lambda: f"{self.point()}.pousse({e('Point')})", lambda: f"{o('Point')}.glisse({e('int')})",
                        lambda: f"({o('Point')} with {{ {self.pick('x: ' + e('int'), 'y: ' + e('double'), f'nom: {e(chr(115) + "tring?")}, x: {e(chr(105) + "nt")}', '', *['vu: 1', 'x: 1, x: 2', 'z: 1'] * self.bad())} }})")
        if t == "Case":
            return some(lambda: f"Case {{ l: {e('int')}, nom: {e('string')} }}", lambda: f"Case {{ l: {e('int')}, c: {e('char')}, dir: {e('Dir')} }}",
                        lambda: f"({o('Case')} with {{ dir: {e('Dir')}, nom: {e('string')} }})")
        if t == "Dir":
            return f"{o('Dir')}.{self.pick('suite', 'oppose')}()"
        if t == "Objet":
            return some(lambda: "OBJET", lambda: f"{o('Objet?')}!", lambda: f"c_objet({e('string?')})!", lambda: f"({o('Zone')}.objet ?? {e('Objet')})")
        if t == "Zone":
            return some(lambda: "ZONE", lambda: f"c_change({e('Zone')}, {e('Objet')})", lambda: f"c_adresse({e('int')})!", lambda: f"{o('Zone[]')}[{e('int')}]", lambda: f"({o('Zone')} with {{ nom: {e('string?')}, objet: {e('Objet?')}, coin: Coin {{ x: {e('int')} }} }})",
                        lambda: f"Zone {{ coin: Coin {{ x: {e('int')} }}, nom: {e('string?')}, objet: {e('Objet?')}, ok: {e('bool')} }}")
        if t == "Noeud":
            return some(lambda: f"Noeud {{ valeur: {e('int')}, suivant: {e('Noeud?')} }}", lambda: f"Noeud {{ action: {e('(int) => int')} }}",
                        lambda: f"{o('Noeud')}.jumeau({e('int')})", lambda: f"({o('Noeud')} with {{ {self.pick('suivant', 'parent')}: {e('Noeud?')}, action: {e('(int) => int')} }})",
                        *[lambda: f"({o(self.pick('Boite', 'Etre', 'Rameau', 'int[]', 'Forme'))} with {{ }})"] * self.bad(),
                        lambda: f"{o('Noeud?')}!", lambda: f"{o('Noeud[]')}[0]", lambda: f"{o('Noeud[]')}.{self.pick('pick', 'last')}()", lambda: f"{o('int[Noeud]')}.keys().last()")
        if t == "Forme":
            return some(lambda: f"Forme.Rond({e('double')})", lambda: f"Forme.Carre({e('int')}, {e('string')})", lambda: f"{o('Forme')}.ou({e('Forme')})")
        if t == "Vivant":
            return some(lambda: e("Noeud"), lambda: e("Rameau"), lambda: f"{o('Vivant')}.copie()")
        if t in ("Souche", "Rameau", "Feuille"):
            return some(*{"Souche": [lambda: e("Rameau"), lambda: e("Feuille"), lambda: f"{o('Souche')}.jeune()", lambda: f"{o('Souche?')}!", lambda: f"{o('Souche[]')}[{e('int')}]"],
                          "Rameau": [lambda: f"Rameau({e('int')})", lambda: f"Rameau({e('int')}, {e('string')})", lambda: e("Feuille"), lambda: f"{o('Feuille')}.mere"],
                          "Feuille": [lambda: f"Feuille({e('Rameau')})", lambda: "Feuille(Rameau(4))"]}[t])
        if t == "Etre":
            return some(lambda: e("Noeud"), lambda: e("Boite"), lambda: f"{o(self.pick('Etre', 'Boite'))}.moi()", lambda: f"{o('Etre?')}!", lambda: f"{o('Etre[]')}[{e('int')}]", lambda: f"{o('Etre[]')}.last()", lambda: f"{o('Lieu')}.hote", lambda: f"{o('string[Etre]')}.keys().last()")
        if t == "Boite":
            return some(lambda: f"Boite({e('int')})", lambda: f"Boite({e('string')}, {e('double')})")
        if t == "Lieu":
            return some(lambda: f"Lieu {{ hote: {e(self.pick('Etre', 'Noeud', 'Boite'))}, n: {e('int')} }}", lambda: f"({o('Lieu')} with {{ hote: {e('Etre')} }})", lambda: f"{o('int[Lieu]')}.keys().last()")
        if t in ("int[string]", "string[int]", "double[Dir]", "Etre[string]", "string[Case]", "int[Noeud]", "string[Etre]", "int[Lieu]"):
            value, key = t[:-1].split("[")
            return some(lambda: "[" + ", ".join(f"{e(key)}: {e(value)}" for _ in range(self.r.randint(1, 2))) + "]", lambda: f"{o(t)}.copy()")
        return self.literal(t)

    def tests(self):  # let v1 = ... && v1 > 2 : les noms restent connus jusqu'à la fin du bloc de l'appelant
        def named():
            t = self.pick("int?", "string?", "Noeud?", "Etre?", "Point?", "Forme?", "Dir?", "Souche?")
            value = self.expr(t if self.bad() else self.pick(*self.TYPES), 2) if self.bad() else self.sure(t, 2)
            return f"let {self.new(t[:-1])} = {value}"
        first = lambda: self.pick(named, lambda: self.case(True, 2))()
        return " && ".join(first() if i == 0 or self.r.random() < 0.4 else self.expr("bool", 2) for i in range(self.r.randint(1, 3)))

    def case(self, opens, d):  # valeur is Rond(v1), dont les noms ne servent que si une suite les attend
        t = self.pick("Souche", "Souche?", "Rameau", "Etre", "Etre?", "Vivant", "Dir", "Forme", "Forme", "Forme?", "Dir?", "bool", "int", "string", "char", "int?", "bool?") if not self.bad() else self.pick(*self.TYPES)
        named = [v[0] for v in self.scope if v[1] == t]
        subject = self.r.choice(named) if named and self.r.random() < 0.6 else f"donne{self.TYPES.index(t)}()" if t == "Rameau" else self.sure(t, d + 1)
        base = t.rstrip("?")
        case = self.pick(*{"Dir": ["Nord", "Sud", "Dir.Est", "SUD"], "Forme": ["Rond", "Rond", "Carre", "Carre", "Vide"], "bool": ["true", "false", "VRAI"], "int": ["1", "-3", "TROIS", "-5..<1", "1..TROIS"], "string": ['"a"', '"b"'],
                           "char": ["'a'", "LETTRE", "'0'..'9'"], "Etre": ["Noeud", "Boite", "Vivant"], "Vivant": ["Etre", "Noeud", "Souche", "Feuille"], "Souche": ["Rameau", "Feuille", "Vivant"], "Rameau": ["Feuille"]}.get(base, ["1"]),
                         *["null"] * t.endswith("?"))
        if self.bad():
            case = self.pick("Ouest", "2..1", "null", "Rond(a, b)", "Nord(a)", "(Rond, Vide)", "NOMS", "Pierre", "Etre", "Point", "1.5", "else", "Noeud(_)", "Rond(a)")
        if opens and self.r.random() < 0.7:
            case += f"({self.new('double')})" if case == "Rond" else f"({self.new('int')}, {self.pick('_', self.new('string'))})" if case == "Carre" else f"({self.new(case)})" if base in ("Etre", "Vivant", "Souche", "Rameau") and case != "null" else ""
        elif case in ("Rond", "Carre") and self.r.random() < 0.3:
            case += {"Rond": "(_)", "Carre": "(_, _)"}[case]
        return f"{subject} is {case}"

    def match(self, result, d):  # result : type de la valeur produite, ou None pour une instruction
        t = self.pick("Souche", "Souche?", "Rameau", "Etre", "Etre?", "Vivant", "Dir", "Forme", "Forme?", "Dir?", "bool", "int", "string", "char", "int?", "bool?") if not self.bad() else self.pick(*self.TYPES)
        named = [v[0] for v in self.scope if v[1] == t]
        subject = self.r.choice(named) if named and self.r.random() < 0.6 else f"donne{self.TYPES.index(t)}()" if t == "Rameau" else self.sure(t, d + 1)
        base = t.rstrip("?")
        cases = {"Dir": ["Nord", "Sud", "Dir.Est"], "Forme": ["Rond", "Carre", "Vide"], "bool": ["true", "false"], "int": ["1", "2, 3"], "string": ['"a"', '"b"'],
                 "char": ["'a'", "'b', 'c'"], "Etre": self.pick(["Noeud", "Boite"], ["Boite", "Vivant"], ["Noeud", "Vivant"]), "Vivant": self.pick(["Etre"], ["Noeud"], ["Souche"], ["Feuille"], ["Rameau"]),
                 "Souche": self.pick(["Rameau"], ["Feuille"], ["Vivant"]), "Rameau": ["Feuille"]}.get(base, ["1"]) + ["null"] * t.endswith("?")
        if self.r.random() < 0.3:  # une constante remplace le motif qu'elle vaut
            swap = {"int": ("2, 3", self.pick("2, TROIS", "2, CINQ")), "Dir": ("Sud", "SUD"), "char": ("'a'", "LETTRE"), "bool": ("true", "VRAI")}.get(base)
            cases = [swap[1] if swap and c == swap[0] else c for c in cases]
        if base in ("int", "char") and self.r.random() < 0.5:
            cases = {"int": ["-5..<1", "1..TROIS", "4..9, 11"], "char": ["LETTRE..'f'", "'g'..<'k', 'z'", "'0'..'9'"]}[base] + ["null"] * t.endswith("?")
        cases = [c for c in cases if not self.bad()] + [self.pick(*cases, "Ouest", "1..2", "2..1", "'a'..'b'", "1..<1", "TROIS..'a'", "3..9", "1.5", "null", "Rond(a, b)", "Nord(a)", "Rond(a), Vide", "TROIS", "TROIS(a)", "NOMS", "SUD", "Pierre", "Etre", "Noeud", "Noeud(a, b)", "Boite()", "Noeud(a), Boite", "Point")] * self.bad()
        self.r.shuffle(cases)
        full = base in ("Dir", "Forme", "bool")
        keep = cases if full and self.r.random() < 0.6 else cases[:self.r.randint(0, len(cases))]
        arms = []
        for case in keep:
            def arm():
                head = case
                if case == "Rond" and self.r.random() < 0.6:
                    head = f"Rond({self.new('double')})"
                elif case in ("Noeud", "Boite", "Vivant", "Etre", "Souche", "Rameau", "Feuille") and self.r.random() < 0.6:
                    head = f"{case}({self.new(case)})"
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
            typed = self.r.random() < 0.5 or value in ("null", "[]", "f") or "=>" in value or "[3]" in t or "[2]" in t
            shown = t if not self.bad() else self.pick(*self.TYPES)
            if t in ("Noeud?", "Etre?") and self.r.random() < 0.6 or self.bad():
                return f"weak {'var' if not self.bad() else 'let'} {self.new(t, True)}: {shown} = {value};"
            if not t.endswith("?") and t + "?" in self.TYPES and self.r.random() < 0.3:
                value, typed = f"{e(t + '?')} ?? {self.exit()}", typed or self.bad()  # null fait sortir d'ici
            return f"{'var' if is_var else 'let'} {self.new(t, is_var)}{f': {shown}' if typed else ''} = {value};"
        if x < 0.5:
            vars = [v for v in self.scope if v[2] or self.bad()] + [(n, t, True) for n, t, v in self.own if v or self.bad()]
            if self.r.random() < 0.15:
                vars += [("Commun." + n, t, True) for t, names in self.STATICS.items() for n in names]
            if vars:
                name, t, _ = self.r.choice(vars)
                if t in ("int", "double", "float") and self.r.random() < 0.6:
                    return self.pick(f"{name} {self.pick(*'+-*/')}= {e(t)};", f"{name}++;", f"{name}--;")
                if t == "string" and self.r.random() < 0.6:
                    return f"{name} += {e(self.pick('string', 'char'))};"
                if t.endswith("?") and "=>" not in t and self.r.random() < 0.4 or self.bad():
                    return f"{name} ??= {e(t if self.bad() else t.rstrip('?'))};"
                return f"{name} = {e(t)};"
        if x < 0.6:
            return self.pick(lambda: f"{o('Noeud')}.suivant ??= {e('Noeud')};", lambda: f"{o('Noeud')}.ami ??= {e(self.pick('Etre', 'Noeud', 'Boite'))};",
                             lambda: f"{o('Etre[string]')}[{e('string')}] ??= {e('Etre')};", lambda: f"{o('int[string]')}[{e('string')}] ??= {e('int')};",
                             lambda: f"{o('string[Case]')}[{e('Case')}] {self.pick('=', '??=')} {e('string')};",
                             lambda: f"{o('int?[]')}[{e('int')}] ??= {e('int')};",
                             lambda: f"{o('Noeud')}.valeur {self.pick('=', '+=')} {e('int')};", lambda: f"{o('Noeud')}.suivant = {e('Noeud?')};",
                             lambda: f"{o('Noeud')}.{self.pick('ami', 'tuteur')} = {e(self.pick('Etre?', 'Noeud?', 'Boite'))};", lambda: f"{o('Etre[string]')}[{e('string')}] = {e('Etre')};",
                             lambda: f"{o('int[Noeud]')}[{e('Noeud')}] {self.pick('=', '??=')} {e('int')};", lambda: f"{o('string[Etre]')}[{e(self.pick('Etre', 'Noeud', 'Boite'))}] = {e('string')};", lambda: f"{o('int[Lieu]')}[{e('Lieu')}] = {e('int')};",
                             lambda: f"{o('Noeud')}.p.x = {e('int')};", lambda: f"{o('int[]')}[{e('int')}] = {e('int')};",
                             lambda: f"{o('int[string]')}[{e('string')}] = {e('int')};", lambda: f"{o('Noeud')}.action = {e('(int) => int')};",
                             lambda: f"{self.place('int[3]')}[{self.at(3)}] {self.pick('=', '+=')} {e('int')};",
                             lambda: f"{self.point()}.x = {e('int')};", lambda: f"{self.point()}.monte({e('double')});",
                             *[lambda: self.pick("[1][0]++;", "[1][0] ??= 1;", "Noeud { }.voisin()?.valeur = 1;", "Noeud { }.voisin()?.p.pousse(1);", "Noeud { }.voisin()?.p?.pousse(1);", "Noeud { }.voisin()?.fixe?.sort();", "Noeud { }.fixe[3] = 1;", "Noeud { }.fixe[-1]++;", "Noeud { }.fixe.length = 2;", '"a"[0] = \'b\';', "[1].length = 2;", "Point { x: 1 }.x = 2;", 'Noeud { }.nom = "";', "f(1) = 2;",
                                                 '["a": 1]["a"] += 1;', "1 = 2;", "Noeud { }.voisin()!.p.x = 1;", "Noeud { }.suivant.valeur = 1;", "Noeud { }.secret = 1;", "TROIS = 1;", "Commun.QUATRE = 1;", "Commun.MOTS[0] = \"c\";", "Commun.MOTS.sort();", "Commun.cache = 1;", "Commun.nom = \"\";", "Commun.absent = 1;", "Commun = 1;", "Commun.compte = 1;", "NOMS[0] = \"c\";", "NOMS.sort();", "TROIS();", "Point { x: 1 }.vu++;")] * (3 * self.bad()))()
        if x < 0.75:
            k = self.pick("int", "string", "double", "bool", "char", "Dir", "Point", "Forme", "Etre", "int[]", "string[Case]", "Noeud[]", "string[2][2]")
            return self.pick(lambda: f"{o(self.pick('Etre?', 'Noeud?'))}?.touche();", lambda: f"{o('Noeud?')}?.liste?.push({e('int')});", lambda: f"println({o(k)});", lambda: f"{o('int[]')}.push({e('int')});", lambda: f"{o(self.pick('int[]', 'double[]', 'Etre[]', 'string[]'))}.{self.pick('pushAll(', 'insertAll(' + e('int') + ', ')}{e(self.pick('int[]', 'Noeud[]', 'string[]', 'double[]', 'int[3]'))});",
                             lambda: f"{o('int[]')}.pushAll({e('int')}{self.pick('..', '..<')}{e('int')}{self.pick('', ' by 2')});", lambda: f"{o('int[string]')}.setAll({e(self.pick('int[string]', 'int[string]', 'string[int]'))});", lambda: f"{o('int[]')} += {e('int[]')};", lambda: f"{o('int[]')}.{self.pick('pushInt', 'pushLittleInt')}({e('int')}, {self.pick('2', '8', e('int'))});", lambda: f"{o('int[]')}.{self.pick('pushDouble', 'pushLittleDouble')}({e(self.pick('double', 'int', 'float'))}, {self.pick('4', '8', e('int'))});", lambda: "rien();", lambda: f"{o('Noeud')}.rien();",
                             lambda: f"{o(self.pick('Etre', 'Noeud'))}.touche();", lambda: f"{o('Etre[]')}.push({e(self.pick('Etre', 'Noeud', 'Boite'))});",
                             lambda: f"lance({self.pick('() => 1', '() => f(1)', 'rien', '() => rien()', '() => {}', '() => { return 1; }', '() => [1].pop()')});",
                             lambda: f"{o('() => void')}();" if any(v[1] == "() => void" for v in self.scope) else "println();",
                             lambda: f"{o(self.pick('int[]', 'string[]'))}.{self.pick('sort()', 'reverse()', 'shuffle()')};",
                             lambda: f"{o(self.pick('Noeud[]', 'Etre[]'))}.shuffle();", lambda: f"seedRandom({e('int')});", lambda: f"sleep({e(self.pick('double', 'int'))});",
                             lambda: self.pick("println(now());", "let quand: DateTime = now();", "let jour: DateTime? = null; println(jour == null);", "println([now()].contains(now()));", "println(now() == DateTime { year: 1 });"),
                             lambda: f"println({self.pick('now()', 'date(2026, 1, 31)', 'date(2024, 2, 29, 20, 30)')}.add{self.pick('Days', 'Months', 'Years', 'Hours', 'Minutes', 'Seconds')}({e('int')}));",
                             lambda: f"if (now() {self.pick('<', '<=', '>', '>=')} date({self.pick('2026', '1', '0', e('int'))}, {self.pick('2', '12', '13')}, {self.pick('1', '28', '29', e('int'))})) {{ println({e('string')}.toDate() == null); }}",
                             lambda: f"let jours = [now(), date(2026, 1, {self.pick('1', '32')})]; jours.{self.pick('sort()', 'sortBy(x => x)', 'sortBy(x => x.day)')};", lambda: self.pick("now().addDays(1);", "let date = 3; println(date);", "date(2026, 1);"),
                             lambda: f"{o('Noeud[]')}.sortBy({self.function(['Noeud'], self.pick('int', 'string', 'double'), 1)});",
                             lambda: f"{self.place('int[3]')}.{self.pick('sort()', 'reverse()', 'shuffle()', f'sortBy({self.function(["int"], "string", 2)})')};",
                             lambda: f"{o('int[]')}.insert({e('int')}, {e('int')});", lambda: f"writeFile({e('string')}, {e('string')});", lambda: f"{self.pick('writeBytes', 'appendBytes')}({e('string')}, {e('int[]')});",
                             lambda: f"eprintln({o(k)});", lambda: f"runProgram({e('string')}, {e('string[]')});", lambda: f"deleteFile({e('string')});",
                             *[lambda: self.pick("1;", "f;", "Noeud { }.voisin()?.nom;", "let absent = Noeud { }.voisin()?.touche;", "let absent = Noeud { }.voisin()?.touche();", "println(Noeud { }.voisin()?.nom);", "println(Noeud { }?.nom);", "println(1 + donne10() ?? 1);", "println(Commun?.n);", "Commun.vide();", "Commun.objet(1);", "Commun.absent();", "Commun { }.compte(1);", "Commun { }.n++;", "Commun.compte();", "Commun.compte(true);", "let commun = Commun.compte;", "println(Commun.faible!.nomme());", "println(Commun.noeud.valeur);", "Commun.n();", "println(Commun);", "println(Etre.poids);", "Commun.action(1);", "Noeud { }.garde(1);", "Noeud { }.cache(1);", "Noeud { }.etres[0].valeur = 1;", "Noeud { }.etres.push(Pierre { });", "Noeud { }.etres = [Noeud { }].copy();", "println(Noeud { }.etres[0]);", "let deux = [Noeud { }, Boite(1)];", "println(Noeud { }.secret);", "println(Noeud { secret: 1 }.valeur);", "println(Noeud { }.somme(true));", "let garde = Noeud { }.garde;", "Noeud { }.fixe.push(1);", "Noeud { }.fixe.pop();", "[0; 2];", "println([0; -1].length);", "println([1; true].length);", "println(1, 2);", "printf();", "[1].remove(1);", "[1].map(1);", '"a".grand();', '["a": 1].push(2);',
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
            if result == "aucun" and not self.bad():
                return "rien();"
            return "return;" if result in ("void", "aucun") or self.bad() else f"return {e(result)};"
        if x < 0.973:
            known = [v[0] for v in self.scope if v[1].endswith("?")]
            return f"{self.r.choice(known) if known and self.r.random() < 0.6 else o(self.pick('int?', 'string?', 'Noeud?', 'Etre?'))} ?? {self.exit()};"
        if x < 0.98:
            return f"throw {self.pick('Vide { }', f'Panne {{ code: {e(chr(105) + chr(110) + chr(116))} }}', f'Refus {{ valeur: {e(chr(105) + chr(110) + chr(116))} }}', *['1', 'Point { x: 1 }'] * self.bad())};"
        if x < 0.99:
            return self.attempt(d)
        return self.match(None, d + 1)

    def attempt(self, d):
        """Un « try » : le nom d'une erreur n'existe que dans son « catch »."""
        def handler(t):
            def make():
                self.next += 1
                name = f"e{self.next}"
                use = self.pick("", f'println("${{{name}}}");', f"throw {name};", *[f"println({name}.code);"] * (t == "Panne" or self.bad()))
                return f"catch ({name}{': ' + t if t else ''}) {{ {self.block(d + 1)} {use} }}"
            return self.inside(make)
        kinds = self.r.sample(["Panne", "Vide", "Point" if self.bad() else "Refus<int>"], self.r.randrange(3)) + [""] * (self.r.random() < 0.5)
        text = f"try {{ {self.block(d + 1)} }} " + " ".join(handler(t) for t in kinds)
        if not kinds or self.r.random() < 0.4:
            result, loops = self.result, self.loops
            self.result, self.loops = "aucun", 0  # on ne sort pas d'un « finally »
            text += f" finally {{ {self.block(d + 1)} }}"
            self.result, self.loops = result, loops
        return text

    def exit(self):
        """Ce qui suit « ?? » pour s'en aller."""
        ways = [self.leave().rstrip(";"), f"throw Panne {{ code: {self.expr('int', 2)} }}"] + ["break", "continue"] * (self.loops > 0 or self.bad())
        return self.pick(*ways)

    def leave(self):
        return "return;" if self.result == "void" else "throw Vide { };" if self.result == "aucun" else f"return {self.expr(self.result, 2)};"

    def choice(self, d):
        nullable = [v for v in self.scope if v[1].endswith("?")]
        if self.r.random() < 0.25:  # les noms du test n'existent que dans le premier bloc
            text = self.inside(lambda: f"if ({self.tests()}) {{ {self.block(d + 1)} }}")
        elif nullable and self.r.random() < 0.6:  # le test qui rend T? utilisable comme T
            name, t, is_var = self.r.choice(nullable)
            def then():
                self.scope.append((name, t[:-1], is_var and self.bad()))
                return self.block(d + 1)
            if self.r.random() < 0.3:
                text = f"if ({name} == null{f' || {self.expr(chr(98) + "ool", 2)}' if self.r.random() < 0.3 else ''}) {{ {self.block(d + 1)} {self.leave()} }}"
                self.scope.append((name, t[:-1], False))
                return text
            text = f"if ({name} != null{' && ' + self.expr('bool', 2) if self.r.random() < 0.4 else ''}) {{ {self.inside(then)} }}"
        else:
            text = f"if ({self.expr('bool', 1)}) {{ {self.block(d + 1)} }}"
        return text + (f" else {{ {self.block(d + 1)} }}" if self.r.random() < 0.4 else "")

    def loop(self, d):
        kind = self.r.randrange(7)
        if kind > 4:
            t = self.pick("int", "int", "char")
            bounds = [self.expr(t if not self.bad() else self.pick(*self.TYPES), 2) for _ in range(2)]
            step = self.pick("", "", f" by {self.expr('int' if not self.bad() else 'double', 2)}", " by -1")
            step = " by 2" if step == " by 0" and not self.bad() else step
            return f"for (let {self.new(t)} in {self.pick('..', '..<').join(bounds)}{step}) {{ {self.block(d + 1)} }}"
        if kind == 0:
            return f"while ({self.expr('bool', 1)}) {{ {self.block(d + 1)} }}"
        if kind == 1:
            return f"while (true) {{ {self.block(d + 1)} {self.pick('break;', 'return;' if self.result == 'void' else 'break;', '')} }}"
        if kind == 2:
            start, name = self.expr("int", 2), self.new("int", True)
            return f"for (var {name} = {start}; {name} < {self.expr('int', 2)}; {self.pick(f'{name}++', f'{name} += 2', f'{name} = {self.expr("int", 2)}' if not self.bad() else 'let pas = 1')}) {{ {self.block(d + 1)} }}"
        t = self.pick("Etre[]", "int[]", "string", "string[]", "Noeud[]", "int?[]", "int[string]", "int[3]", "string[2][2]", "string[Case]", "int[Noeud]")
        if self.r.random() < 0.15:
            return f"while ({self.tests()}) {{ {self.block(d + 1)} break; }}"
        source = self.sure(t, 1)
        element = {"int[Noeud]": "int", "string": "char", "string[Case]": "string", "int[string]": "int", "int[3]": "int", "string[2][2]": "string[2]"}.get(t, t[:-2])
        key = {"int[Noeud]": "Noeud", "int[string]": "string", "string[Case]": "Case"}.get(t, "int")
        if self.r.random() < 0.4:
            name = self.new(key)
            second = f", {self.new(element)}"
        else:
            name, second = self.new(key if t in ("int[string]", "string[Case]", "int[Noeud]") else element), ""
        return f"for (let {name}{second} in {source}) {{ {self.block(d + 1)} }}"

    def method(self, name):
        result = self.pick("void", "void", *self.TYPES)
        def make():
            params = ", ".join(f"{self.new(t)}: {t}" for t in self.r.choices(self.TYPES, k=self.r.randrange(4)))
            self.result = result
            return f"method{f'({result})' if result != 'void' else ''} {name}({params}) {{ {self.block(0, result)} }}"
        return self.inside(make)

    def test(self, name):
        def make():
            self.result = "void"
            checks = [f"check({self.expr('bool', 1)});" for _ in range(self.r.randrange(4))]
            return f'test "{name}" {{ {" ".join(self.stmt() + " " + c for c in checks)} {self.block(0)} }}'
        return self.inside(make)

    def type(self):  # une classe dont le constructeur doit remplir tous les champs
        fields = [(f"c{i}", self.pick(*self.TYPES), self.r.random() < 0.5) for i in range(self.r.randint(1, 4))]
        body = []
        for name, t, is_var in fields:
            default = f" = {self.expr(t, 2)}" if self.r.random() < 0.25 else ""
            body.append(f"{self.pick('', 'public ', 'private ')}{'var' if is_var else 'let'} {name}: {t}{default};")
            if default and not is_var or self.bad():
                fields = [f for f in fields if f[0] != name]
        haut = self.r.random() < 0.5  # une classe parente
        after = self.r.randint(0, len(fields)) if haut else -1  # super(...) avant ce champ
        def make():
            text = f"constructor({', '.join(f'{self.new(t)}: {t}' for t in self.r.choices(self.TYPES, k=2))}) {{ "
            self.result = "void"
            for i, (name, t, _) in enumerate(fields):
                if i == after and not self.bad():
                    text += f"super({self.expr('int', 1)}{self.pick('', ', ' + self.expr('string', 1))}); "
                if self.r.random() < 0.2:
                    text += self.stmt(1) + " "
                if self.r.random() < 0.15:
                    text += f"if ({self.expr('bool', 2)}) {{ {name} = {self.expr(t, 1)}; }} else {{ this.{name} = {self.expr(t, 1)}; }} "
                elif not self.bad():
                    text += f"{self.pick('', 'this.')}{name} = {self.expr(t, 1)}; "
                self.own = fields[:i + 1] if not self.bad() else fields
                self.own = [(n, k, v) for n, k, v in self.own if v or self.bad()] + [(n, k, False) for n, k, v in self.own if not v]
            if after == len(fields):
                text += f"super({self.expr('int', 1)}); "
            return text + self.block(1) + " }"
        body.append(self.inside(make))
        body.append("method(int) plus(x: int) { return x; }")
        aide = self.r.random() < 0.5  # des corps donnés par une interface
        if aide:
            self.own = []  # une interface n'a pas de champs
            given = [self.method(f"i{i}") for i in range(self.r.randint(1, 2))]
            given += [f"private {self.method('i2')}", "method(int) moins(x: int) { return plus(-x); }"]
            if self.r.random() < 0.3:
                body.append(f"{'override ' * (not self.bad())}method(int) moins(x: int) {{ return x; }}")
            self.own = fields
        self.own = fields
        if haut:
            self.own = fields + [("age", "int", False), ("note", "string", True), ("voisine", "Souche?", True)]
            body += [f"override method(int) taille(n: int) {{ return {self.expr('int', 1)} + garde(n){' + super.taille(n)' * self.bad()}; }}", "override method(Souche) jeune() { return this; }"]
            if self.r.random() < 0.5:
                body.append(f"override method(string) dit(s: string) {{ return super.dit({self.expr('string', 1)}); }}")
        body += [self.method(f"m{i}") for i in range(self.r.randrange(3))]
        if self.r.random() < 0.5:
            def make():
                self.result = "void"
                return f"destructor() {{ {self.block(0)} }}"
            body.append(self.inside(make))
        self.own = []
        text = f"class Essai{' extends Souche' * haut}{' implements Aide' * aide} {{ " + "\n    ".join(body) + " }"
        return "interface Aide { method(int) plus(x: int);\n    " + "\n    ".join(given) + " }\n" + text if aide else text

    def program(self):
        parts = [self.method(f"essai{i}") for i in range(self.r.randint(1, 3))] + [self.type()] * (self.r.random() < 0.5)
        parts += [self.test(f"essai {i}") for i in range(self.r.randrange(3))]
        return self.PRELUDE + "\n".join(parts) + "\nmethod main() {}\n"


class Flows:
    """Pour le suivi des null et des champs d'un constructeur : peu de variables, beaucoup de chemins."""

    PRELUDE = """class Sort {
    var n: int;
    method(bool) flip() { if (n <= 0) { return false; } n = n * 7 % 1009 - 1; return n % 3 == 0; }
    method(int?) maybe() { return if (flip()) n else null; }
}
class Lien { weak var haut: Lien?; }
exception Vide { }
method use(x: int) {}
method(bool) uses(x: int) { return x > 0; }
"""

    def __init__(self, rnd):
        self.r = rnd
        self.vars = ["a", "b", "c", "p"]
        self.fields = []
        self.loops = 0
        self.last = 0  # « finally » autour
        self.lambdas = 0

    def pick(self, *choices):
        return self.r.choice(choices)

    def exit(self):
        return "throw Vide { };" if self.last else "return;"

    def cond(self, d=0):
        x, v = self.r.random(), self.pick(*self.vars)
        if d == 0 and x < 0.15:  # cache d'habitude une variable
            return f"let {self.pick('k', *self.vars)} = {self.pick('s.maybe()', *self.vars)} && {self.cond(1)}"
        if d > 2 or x < 0.55:
            return self.pick(f"{v} != null", f"{v} != null", f"{v} == null", f"null != {v}", f"null == {v}", f"{v} is null", f"{v} is {self.pick('3', '1..9')}", "s.flip()", "s.flip()", "true",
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
            return self.pick(f"use({self.pick(*self.fields)});", f"let g{d} = () => {self.pick(*self.fields)};", "fin();", self.exit())
        if x < 0.68:
            return f"if ({self.cond()}) {self.block(d + 1)}" + self.pick("", f" else {self.block(d + 1)}", f" else if ({self.cond()}) {self.block(d + 1)}")
        if x < 0.8:
            self.loops += 1
            text = self.pick(lambda: f"while ({self.cond()}) {{ s.n -= 1; if (s.n < 0) {{ {self.pick(self.exit(), self.exit(), 'break;')} }} {self.block(d + 1)} }}",
                             lambda: f"while (s.n > 0 && {self.cond()}) {{ s.n -= 1; {self.block(d + 1)} }}", lambda: f"for (let i in [1, 2]) {self.block(d + 1)}",
                             lambda: f"for (let i in 0..{self.pick('1', f'({v} ?? 1) % 2')}) {self.block(d + 1)}",
                             lambda: f"while (true) {{ if (!s.flip()) {{ break; }} {self.block(d + 1)} }}",
                             lambda: f"for (var i = 0; i < 3 && {self.cond()}; {self.pick('i++', f'use({v})', f'{self.pick(chr(97), chr(98))} = {self.value()}')}) "
                                     f"{{ s.n -= 1; if (s.n < 0) {{ break; }} {self.block(d + 1)} }}")()
            self.loops -= 1
            return text
        if x < 0.86:
            arms = [f"null => {self.block(d + 1)}", f"{self.pick('1, 2', '1..2')} => {self.block(d + 1)}"]
            self.r.shuffle(arms)
            return f"match ({v}) {{ {' '.join(arms[:self.r.randint(0, 2)])} else => {self.block(d + 1)} }}"
        if x < 0.89:
            loops = self.loops
            kinds = self.pick(["(e: Vide)"], ["(e)"], ["(e: Vide)", "(e)"], [])
            text = " ".join([f"try {self.block(d + 1)}"] + [f"catch {k} {self.block(d + 1)}" for k in kinds])
            if not kinds or self.r.random() < 0.4:  # on ne sort pas d'un « finally »
                self.loops, self.last = 0, self.last + 1
                text += f" finally {self.block(d + 1)}"
                self.loops, self.last = loops, self.last - 1
            return text
        if x < 0.92:
            loops, self.loops, self.lambdas = self.loops, 0, self.lambdas + 1
            text = self.pick(lambda: f"let f{d} = () => {self.block(d + 1)}; f{d}();",
                             lambda: f"[1, 2].filter(i => {self.pick(f'{v} != null && uses({v})', self.cond())});")()
            self.loops, self.lambdas = loops, self.lambdas - 1
            return text
        if x < 0.935:
            return self.pick("throw Vide { };", "if (s.flip()) { throw Vide { }; }")
        if x < 0.955 and d < 4:
            return self.pick(f"{{ let {v}: int? = {self.value()}; use({v}); {self.stmt(d + 1)} }}", f"{{ let k: int? = {v}; if (k != null) {{ use(k); }} }}")
        if self.loops:
            return self.pick("break;", "continue;")
        return self.exit() if self.r.random() < 0.5 else f"use({v});"

    def program(self):
        body = self.block(0)
        text = self.PRELUDE + f"method essai(s: Sort, p: int?) {{ var a = s.maybe(); var b: int? = null; let c = s.maybe(); {body} }}\n"
        self.fields = ["x", "y", "z"]
        return text + "class Objet { let x: int; var y: int; let z: int?; method fin() {}\n    constructor(s: Sort, p: int?) { var a = s.maybe(); " \
                      f"var b: int? = 1; let c = s.maybe(); {self.block(0)} {self.pick('', 'x = 1; y = 2; z = 3;')} }} }}\n" \
                      "method lien(l: Lien, m: Lien?) { if (l.haut != null) { l.haut.haut = m; } weak var w = m; if (w != null) { w.haut = l; } " \
                      f"weak var u: Lien? = l; {self.pick('match (u) { null => {} else => u.haut = l; }', 'if (u == null) { return; } u.haut = m;')} }}\n"


NAMES = re.compile(r'"(?:[^"\\\n$]|\\.)*"|(?<=\w)\.(?=[a-z])|//[^\n]*|\b[a-zA-Zéèêà_]\w*\b|<<=?|>>>?=?|[=!<>+*/%&|^-]=|&&|\|\||\?\?=?|\?\.|\.\.<?|[?!<>+*/%&|^~-]|\b\d+(?:\.\d+)?\b')
SWAPS = [["+", "-", "*", "/", "%", "==", "!=", "<", ">", "&&", "||", "??", "&", "|", "^", "<<", ">>", ">>>"], [".", "?."], ["..", "..<"], ["+=", "??=", "|=", "<<=", ">>="], ["-", "!", "~"], ["int", "double", "string", "bool", "char", "float", "void"], ["let", "var"],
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
    exes = [Path(tmp, f"exe{next(numbers)}{'.exe' if '--windows' in options else ''}") for _ in range(2)] if command == "build" else [None, None]
    try:
        r, *old = [subprocess.run([program, command, *options, path, *(["-o", exe] if exe else [])], capture_output=True, env=env, timeout=PATIENCE, cwd=ROOT)
                   for program, exe in zip([tested, before] if before else [tested], exes)]
    except subprocess.TimeoutExpired:
        return "ne se termine pas"
    made = [exe.read_bytes() if exe and exe.exists() else b"" for exe in exes]
    for exe in exes:
        if exe:
            exe.unlink(missing_ok=True)
    # Un bloc « extern » abîmé annonce ce qui n'existe pas en C.
    isForeign = path.name.startswith("altéré") and 'extern "' in path.read_text() or path.parent.name == "pont"
    if command == "build" and not made[0] and not isForeign and "ne dit pas par où commencer" not in a_plat(r.stderr.decode(errors="replace")):
        return f"pas d'exécutable\n{r.stderr.decode(errors='replace')[:1500]}"
    errors = r.stderr.decode(errors="replace")
    if r.returncode not in (0, 1) or re.search("^fuite mémoire : ", errors, re.M):
        return f"code {r.returncode}\n{errors[-2000:]}"
    if old and (problem := difference(*[(x.returncode, x.stdout + exe, x.stderr) for x, exe in ((*old, made[1]), (r, made[0]))])):
        changed.append((command, path, problem))
        if "--strict" in sys.argv:
            return problem
    if command == "types" and r.returncode == 0:
        accepted.append(path)
    if path.name.startswith("valide") and r.returncode:
        return f"programme correct refusé : {errors[:400]}"


def difference(old, new):
    for what, a, b in zip(("code", "affichage", "erreurs"), old, new):
        if what == "erreurs":       # le dossier provisoire change à chaque fois
            a, b = [re.sub(rb"gallop-\w{6}/", b"gallop-X/", r) for r in (a, b)]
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
    "pleins.gp": "method main() {" + "".join(f"\n    absent{n}();" for n in range(30)) + "\n}",
    "pareils.gp": "method main() {\n    absent();" + "\n    println(absent() + scroe);" * 12 + "\n    autre(autre());\n}",
    "tombe.gp": "method(int) f(n: int) { return f(n + 1) + n; }\nmethod main() { println(f(1)); }",
    # Sans fin, alors que le compilateur change certains de ces appels en boucles : la pile doit quand même finir par se remplir.
    "tombent.gp": """method(int) premier(n: int) { if (n == 0) { return 1; } return premier(0) + premier(n + 1); }
method(int) deux(n: int) { if (n == 0) { return 1; } return deux(n + 1) + deux(n + 2); }
method(int) dedans(n: int) { if (n == 0) { return 1; } return dedans(dedans(n + 1)); }
method main(args: string[]) { println(if (args[0] == "1") premier(1) else if (args[0] == "2") deux(1) else dedans(1)); }
""",
    "tue.gp": 'method(int) main(a: string[]) { runProgram("sh", ["-c", "kill -${a[0]} $PPID"]); return 0; }',
    "reseau.gp": 'method main() {\n    println("avant");\n    println(httpGet("http://localhost:1").status);\n}',
    "panique.gp": "method main() { let t: int[] = []; println(t[0]); }",
    "ferme.gp": "method main() {}",
    "null.gp": """struct Q { x: int?; method avance() { x ??= 1; } }
class R { let q: Q?; }
method essai(q: Q?, n: int?, t: string?, r: R?) {
    q?.avance();
    r?.q?.avance();
    let a: string = n ?? 3;
    let b = 1 + n ?? 2;
    let c = t?.length ?? "a";
    println(r?.q?.x);
    n ??= 2;
    r?.absent ?? 1;
    println(t?.trim().length);
}
method main() { essai(null, 1, null, null); }
""",
    "egal.gp": """struct Equipe { nom: string; scores: int[]; }
struct Tournoi { a: Equipe; }
struct Mesure { valeur: double; }
enum Arbre { Feuille, Branche(fils: Arbre[]) }
let VRAI = Arbre.Feuille != Arbre.Feuille;
method f(t: Tournoi, m: Mesure, n: Mesure?, c: int[3], d: int[Mesure]) {
    println(t == t);
    println([t].contains(t));
    println(m == n);
    println([1, 2] == c);
    println(c == [1, 'a', 2]);
    println([m: 1].length);
    println(m < m);
}
""",
    "affiche.gp": """class Chien { let nom: string; }
struct Niche { place: int; chien: Chien; }
struct Bouton { clic: () => int; }
class Faux { private method(string) toString() { return "${this}"; } }
struct Compte { n: int; method(string) toString() { n++; return "a"; } }
enum Forme { Vide, Boite(n: Niche) }
let VIDE = "${Forme.Vide}";
enum Dir { Nord method(string) toString() { return "n"; } }
let NORD = "vers ${Dir.Nord}";
method f(c: Chien, n: Niche, b: Bouton, p: Niche?, t: int[]) {
    println("a ${n} b");
    println([c]);
    let s = string(b);
    println(p);
    println(c.toString());
    println(t.toString());
}
""",
    "heure.gp": """import autre;
method essai(t: DateTime) {
    sleep("a");
    let n = now;
    t.year = 1;
    println(DateTime.padded(1, 2));
    println(t < 3);
    println(quand(t));
}
""",
    "autre.gp": """private struct DateTime { x: int; }
method(int) quand(t: DateTime) { println(now() == t); return t.x; }
""",
    "date.gp": """method main() { let t: DateTime? = now(); if (t != null) { println(t.hour); } }
""",
    "calcul.gp": """import mesures;
let R = sqrt(2.0);
method max(a: int, b: int) {}
method essai(n: int, t: int[]) {
    println(max("a", 2));
    println(min(t));
    println(round(n / 2));
    println(pow(n, -2));
    println(log(2.0));
    println(tan("a"));
    let racine = sqrt;
    println(Math.sqrt(2.0));
}
""",
    "mesures.gp": """method log(texte: string) {}
private method tan(texte: string) {}
""",
    "dates.gp": """method essai(a: DateTime, b: DateTime?, t: DateTime[]) {
    println(date(2026, 2, 30));
    println(date(2026));
    println(a - a);
    println(a + a);
    println(a + 1);
    println(a < b);
    a.addDays(3);
    t.sort();
    t.sortBy(x => x.addDays("a"));
    let f = date;
}
""",
    "cache.gp": """method DateTime() {}
method essai(t: DateTime) { println(now()); println(DAY); println(padded); }
""",
    "tri.gp": """method main() { let t = [date(2026, 12, 25, 20, 30), "2026-01-02".toDate()!]; t.sort(); t.sortBy(x => x); println(t[0] < t[1]); }
""",
    "aligner.gp": """struct P { x: int; }
class C { }
method essai(s: string, n: int, m: int?, p: P, c: C) {
    println(s.alignLeft());
    println(s.alignLeft(10, "."));
    println(s.alignLeft(m, 0));
    println(p.alignRight(4));
    println(s.padLeft(4));
    println(-5.alignRight(4));
    println(-s.trim());
    println(c.alignLeft(4));
    println(m.alignCenter(4));
    n.alignRight(4);
}
""",
    "remplacer.gp": """method essai(s: string, t: string?) {
    println(s.replace("a"));
    println(s.replaceFirst("a", 1));
    println(s.replaceAll("a", "b"));
    println(s.split().length);
    println(s.replace("a", t));
    s.replace("a", "b");
    println(s.replace('a', 'b').replaceFirst("a", ""));
}
""",
    "bloc.gp": """let A = \"\"\" Bonjour
    suite
    \"\"\";
let B = \"\"\"
    un \\
    deux
  trois
    \"\"\";
let C = \"\"\"
  moins
    \"\"\";
let D = \"\"\"
    un \"\"\";
let E = \"\"\"
\tun
    \"\"\";
method main() {
    println(\"\"\"
        ${A
        \"\"\");
    println(\"\"\"
        un ${"b"}
        );
}
""",
    "bloc_ouvert.gp": """method main() { println(\"\"\"
    ${1 + "a
    } fin
""",
    "essais.gp": """import a_tester;
test "a ${1} b" { }
test "déjà" { check(1 + 1 == 2); }
test "déjà" { check("un", 1 == 1); }
private test "caché" { check; }
class A {
    test "dedans" { }
}
method f() {
    check(1 == 1);
    test "dans f" { }
}
test sans { }
""",
    "lance.gp": """exception Panne { code: int; }
class Boite { let nom: string; destructor() { println("fin de ${nom}"); } }
method casser(b: Boite) { try { throw Panne { code: 3 }; } catch (e) { println("${b.nom} : ${e}"); throw e; } }
method(int) main(args: string[]) {
    let b = Boite { nom: "b" };
    if (args.length > 0) { casser(b); }
    return 4;
}
""",
    "attrape.gp": """exception Panne { code: int; }
struct Point { x: int; }
method main() {
    try { throw Point { x: 1 }; } catch (e: Point) { } catch (Panne) { } finally { return; }
    try { println(1); } catch (e) { e = null; println(e.code); } catch (e: Panne) { }
}
""",
    "versions.gp": """method(T) plusGrand<T>(a: T, b: T) { return if (a > b) a else b; }
method(T) plusPetit<T>(a: T, b: T) { return if (a < b) a else b; }
class Tas<T> {
    var t: T[] = [];
    method(T) bas() { return plusPetit(t[0], t[1]); }
    method(int) somme() { return t[0] + 1; }
}
method main() {
    println(plusGrand("a", "b"));
    println(Tas<bool> { t: [true] }.bas());
    println(Tas<string> { t: ["a"] }.somme());
    println(Tas<int> { t: [1, 2] }.bas());
}
""",
    "essais_types.gp": """import a_tester;
method f() { check(1 == 1); }
test "déjà" { check(1 + 1 == 2); }
test "déjà" { check("un", 1 == 1); return 3; }
test "un autre" { check(check); assertEqual(double(2), 2.0); }
""",
    "a_tester.gp": """method(int) double_(n: int) { return n * 2; }
test "double un nombre" { check(double_(4) == 8); }
test "se trompe" { let n: int? = double_(4); check(n != null); check(n < 8); }
method main(args: string[]) { println(double_(args.length)); }
""",
    "teste.gp": """import a_tester;
test "rien" { printf("affiché"); }
""",
    "bloc_fin.gp": """let A = \"\"\"""",
    "bloc_double.gp": """let A = \"\"\"
    un ${1 + \"\"\"
        deux ${2}
""",
    "bloc_types.gp": """let A = \"\"\"
    Un
      deux "trois"
    \"\"\";
method main() {
    let n: int = \"\"\"
        12
        \"\"\";
}
""",
    "bloc_arbre.gp": """let A = \"\"\"

    Un ${1}${2}
      deux
    ${3}
    \"\"\"; let B = \"\"\"
    \"\"\";
""",
    "colonnes.gp": """method main() { let n = 5; println("a".alignLeft(4) + n.alignRight(3, '0') + double(n).alignCenter(6)); }
""",
    "hasard.gp": """let DE = random(1..6);
method essai(n: int, t: int[], fixe: int[2]) {
    println(random(1, 6));
    println(random(6..1));
    println(random(0.5..2.5));
    let x: int = random();
    println(t.random() + random(n..n + 5 by 0));
    fixe.shuffle();
    let tire = random;
}
""",
    "suites.gp": """import sous.tailles;
let DIX = 10;
method essai(n: int, c: char, t: int[]) {
    for (let i in 10..1) {}
    for (let i in 1..DIX by -2) {}
    for (let i in UN..<UN) {}
    for (let i in n) {}
    for (let i in 0..n by DIX - 10) {}
    for (let i, x in t) { x = i; }
    match (n) { 1..5 => {} 4..DIX => {} 8..7 => {} n..20 => {} 'a'..<'c' => {} else => {} }
    match (c) { 'à'..'é' => {} 'é'..'z' => {} 'ç' => {} else => {} }
}
method main() {}
""",
    "static.gp": """import sous.tailles;
class Joueur {
    static let MAX = 4;
    static let A = Joueur.B;
    static let B = A + 1;
    private static var total: int = UN;
    static var total: int = 0;
    let nom: string = "a";
    static method f() {}
    method f(x: int) {}
    private static method cache() { match (1) { total => {} else => {} } }
}
class Balle {
    static let X = 1;
    private static let SECRET = 1;
    static method g() {}
    static method g() {}
}
method main() {
    println(Joueur.total);
    println(Joueur.nom);
    Balle.X = 2;
    Balle { }.g();
    println(X);
    println(SECRET);
    cache();
}""",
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
    "ronds.gp": """class Dossier { let enfants: Dossier[] = []; var parent: Dossier? = null; }
class Maillon { var suivant: Maillon? = null; var avant: Maillon? = null; let nom: string = "m"; }
class Bouton { var clic: () => void = () => {}; var fois: int = 0; }
struct Lien { vers: Ville; km: int; }
class Ville { let routes: Lien[] = []; let notes: int[Ville] = []; }
method main() {
    for (let i in 1..3) {
        let haut = Dossier { };
        let bas = Dossier { parent: haut };
        haut.enfants.push(bas);
    }
    let a = Maillon { };
    let b = Maillon { avant: a };
    a.suivant = b;
    let c = Maillon { };
    c.suivant = Maillon { suivant: c };
    let ok = Bouton { };
    ok.clic = () => { ok.fois++; };
    let nice = Ville { };
    let lyon = Ville { };
    nice.routes.push(Lien { vers: lyon, km: 470 });
    lyon.routes.push(Lien { vers: nice, km: 470 });
    let seule = Ville { };
    seule.notes[seule] = 3;
}""",
    "conseils.gp": """import sous.importe;
import sous.porte;
method(int) lire() { return 3; }
method main() {
    let jamais = lire();
    var affectee = 1;
    affectee = 2;
    var fixe = lire();
    let _ = lire();
    println(fixe);
}
test "à l'essai" { var x = 1; check(x == 1); }""",
    "conseils_faux.gp": 'method main() { let jamais = 1; println(absent); }',
    "vivant.gp": """import sous.porte;
method(int) main(a: string[]) {
    let sac: Porte[] = [];
    let p = Porte { nom: "avant", sac: sac };
    { let q = Porte { nom: "dedans", sac: sac }; }
    if (a[0] == "cycle") { p.voisine = p; }
    if (a[0] == "panique") { println(sac[3].nom); }
    if (a[0] == "survie") { let r = Porte { nom: "garde", sac: sac }; }
    return 4;
}""",
    "sous/porte.gp": """class Porte {
    let nom: string;
    let sac: Porte[];
    var voisine: Porte?;

    destructor() {
        println("fin de ${nom}");
        if (nom == "garde") { sac.push(this); }
    }
}""",
    "fige.gp": """import sous.pas;
method main() {
    let p = Pas { n: 1 };
    p.deux();
    let f = p.avance;
    Pion { pas: p }.pas.avance();
}""",
    "sous/pas.gp": """struct Pas {
    n: int;
    method avance() { n++; n = n * 2; }
    method deux() { avance(); avance(); }
}
class Pion { let pas: Pas; }""",
    "prive.gp": """import sous.coffre;
method main() {
    let c = Coffre { code: 1 };
    c.code = 2;
    c.essaie('a');
    let f: (bool) => bool = c.essaie;
}""",
    "sous/coffre.gp": """class Coffre {
    private let code: int;
    constructor(code: int) { this.code = code; }
    constructor(code: string) { this.code = code.length; }
    private constructor() { code = 0; }
    method(bool) essaie(n: int) { return n == code; }
    method(bool) essaie(s: string) { return s.length == code; }
    private method(bool) essaie(b: bool) { return b; }
}""",
    "constantes.gp": """import sous.reglages;
let A = B;
let NOMS: string[2] = ["a", "b"];
let NOMS = 1;
let Forme = 1;
let trace = 1;
let ICI = 1;
struct Forme { x: int; }
method trace() {}
method main() {
    TAILLE = 4;
    TOUCHES[0] = 'c';
    TOUCHES.sort();
    println("${ICI}");
}""",
    "sous/reglages.gp": """import constantes;
let B = A;
let TAILLE = 3;
let TOUCHES: char[2] = ['a', 'b'];
let ICI = 2;""",
    "interfaces.gp": """import sous.animal;
interface Loin { method f(x: int); method f(x: string); }
class Chien implements Animal, Loin {
    method(string) cri(fois: int) { return ""; }
    private method(int) age() { return 1; }
    method(int) poids() { return 1; }
    method f(x: int) {}
}
method main() {}""",
    "corps.gp": """import sous.corps;
class Chien implements Animal {
    method(string) salut() { return "Ouaf"; }
    override method(string) nom() { return "Rex"; }
    override method(string) salut(fois: int) { return "Ouaf"; }
    override method(string) cadre(t: string) { return t; }
    override method(string) sallut() { return "Ouaf"; }
}
class Canard implements Nageur, Oiseau {}
class Truite implements Nageur, Machine {}
class Poule implements Oiseau { let bouge: int = 1; }
method main() {}""",
    "sous/corps.gp": """interface Animal {
    method(string) nom();
    method(string) salut() { return cadre(nom()); }
    private method(string) cadre(t: string) { return t; }
}
interface Nageur { method(string) bouge() { return "nage"; } }
interface Oiseau { method(string) bouge() { return "vole"; } }
interface Machine { method bouge(); }""",
    "melanges.gp": """import sous.animal;
struct S {}
class Pierre implements S {}
class Rocher {}
class Chien implements Vide {}
class Chat implements Vide {}
class Loup implements Vide {}
interface Moi { method f() { this = this; } }
method main() {
    let a = [Pierre { }, Rocher { }];
    let b = [Chien { }, Rocher { }];
    let c = [Chien { }, Chien { }, Chat { }, Loup { }];
    let d = [[Chien { }, Chat { }]; 2];
    let e = [Chien { }: 1, Chat { }: 2];
    println(a.length);
}""",
    "sous/animal.gp": """interface Vide {}
interface Animal {
    method(string) cri();
    method(int) age();
    method(double) poids();
}""",
    "pont.gp": 'extern "sous/pont.c" link "m" { method(int) double_c(x: int); }\nextern "math.h" link "m" { method(double) cbrt(x: double); }\n'
               'method main() { println("${double_c(21)} ${cbrt(8)}"); }\ntest "pont" { check(double_c(2) == 4); }',
    "fenetres.gp": 'extern "SDL3.dll" { method(int32) SDL_Init(what: uint32); }\nmethod main() { println(SDL_Init(0)); }',
    "zip.gp": 'extern "libz.so.1" { method(string) zlibVersion(); }\nmethod main() { println(zlibVersion()); }',
    "deux.gp": 'extern "libz.so.1" or "zlib1.dll" {\n    method(string) zlibVersion();\n    method(string) zlibAutre();\n}\nmethod main() { println(zlibVersion()); }',
    "sous/pont.c": "static long double_c(long x) { return x * 2; }\n",
    "sous/pont2.gp": 'extern "pont.c" { method(int) double_c(x: int); }\nmethod main() { println("${double_c(4)}"); }',
    "sans_c.gp": 'extern "sous/pont.c" { method absente(); }\nmethod main() { absente(); }',
    "sans_lien.gp": 'extern "math.h" link "bibliotheque_absente" { method(double) cbrt(x: double); }\nmethod main() { println("${cbrt(8)}"); }',
    "appel.gp": 'method main() { println("${urlEncode("é")}"); connect("localhost", 1); }',
    "a_lui.gp": "import sous.reseau;\nmethod main() { connect(1); }",      # son propre « connect » : le réseau ne s'ajoute pas
    "sous/reseau.gp": "method connect(a: int) { println(a); }",
    "tailles.gp": "import sous.tailles;\nlet DEUX = UN + 1;\nmethod main() {}",
    "sous/tailles.gp": "\n\n    let UN = 1;",
    "dossier.gp/x": "",
    ".gp": "method main() {}",
    "bom.gp": "\ufeffmethod main() {}",
}
LINES = [
    [], ["--help"], ["-h"], ["help"], ["--version"], ["run", "--version"], ["--absent"], ["-"], [""], ["absent", "bon.gp"], ["run"], ["run", ""],
    ["build", "bon.gp", "-o"], ["-o"], ["run", "-o", "x", "bon.gp"], ["check", "-o", "x", "bon.gp"], ["check", "bon.gp", "lit.gp"], ["help", "bon.gp"],
    ["run", ".gp"], ["run", "sous/.gp"], ["run", "bon.txt"], ["run", "absent.gp"], ["run", "dossier.gp"], ["run", "ferme.gp"], ["run", "bon.gp/x.gp"],
    ["run", "bon.gp"], ["run", "./bon.gp"], ["run", "bon.gp", "--debug"], ["run", "bon.gp", "x"], ["--debug", "run", "bon.gp"], ["run", "bom.gp"],
    ["run", "mon jeu.gp"], ["run", "mon jeu.gp", "deux mots", "", "--help", "é"], ["run", "--leak-check", "mon jeu.gp", "-o", "x"], ["run", "--leak-check", "fuite.gp"], ["run", "--leak-check", "ronds.gp"],
    ["check", "conseils.gp"], ["build", "conseils.gp"], ["run", "conseils.gp"], ["test", "conseils.gp"], ["check", "conseils_faux.gp"],
    ["run", "lit.gp"], ["run", "sans.gp"], ["check", "sans.gp"], ["types", "sans.gp"], ["build", "sans.gp"], ["tree", "faux.gp"],
    ["run", "faux.gp"], ["types", "faux.gp"], ["build", "faux.gp"], ["run", "attention.gp"], ["check", "attention.gp"], ["check", "pleins.gp"], ["check", "pareils.gp"], ["check", "fige.gp"], ["check", "prive.gp"], ["check", "constantes.gp"], ["check", "static.gp"], ["check", "null.gp"], ["check", "suites.gp"], ["check", "egal.gp"], ["check", "affiche.gp"], ["check", "hasard.gp"], ["check", "calcul.gp"], ["check", "heure.gp"], ["types", "date.gp"], ["check", "dates.gp"], ["check", "aligner.gp"], ["check", "bloc.gp"], ["check", "bloc_ouvert.gp"], ["check", "bloc_fin.gp"], ["check", "bloc_double.gp"], ["check", "bloc_types.gp"], ["tokens", "bloc_arbre.gp"], ["tree", "bloc_arbre.gp"], ["check", "remplacer.gp"], ["check", "essais.gp"], ["check", "essais_types.gp"], ["check", "attrape.gp"], ["run", "lance.gp"], ["run", "--leak-check", "lance.gp", "x"], ["check", "versions.gp"], ["tree", "a_tester.gp"], ["types", "a_tester.gp"],
    ["test"], ["test", "a_tester.gp"], ["test", "teste.gp"], ["test", "a_tester.gp", "x"], ["test", "-o", "x", "a_tester.gp"], ["test", "bon.gp"], ["test", "essais.gp"], ["test", "absent.gp"],
    ["run", "a_tester.gp", "x"], ["run", "teste.gp"], ["test", "--debug", "teste.gp", "--leak-check"], ["types", "colonnes.gp"], ["check", "cache.gp"], ["types", "tri.gp"], ["check", "interfaces.gp"], ["check", "melanges.gp"], ["check", "corps.gp"], ["types", "tailles.gp"],
    ["run", "--debug", "tombe.gp"], ["run", "tombent.gp", "1"], ["run", "tombent.gp", "2"], ["run", "tombent.gp", "3"], ["run", "tue.gp", "9"], ["run", "tue.gp", "15"], ["run", "tue.gp", "6"], ["run", "tue.gp", "2"], ["run", "tue.gp", "13"],
    ["run", "panique.gp"], *[["run", "--leak-check", "vivant.gp", mode] for mode in ("rien", "cycle", "panique", "survie")],
    ["lsp", "bon.gp"], ["check", "--stdio", "bon.gp"], ["lsp", "--stdio", "--absent"],
    ["run", "pont.gp"], ["test", "pont.gp"], ["run", "--debug", "sous/pont2.gp"], ["check", "sans_c.gp"],
    (["build", "pont.gp"], {"GALLOP_CC": "echo", "GALLOP_CFLAGS": ""}), (["run", "pont.gp"], {"GALLOP_CC": "false"}), ["build", "sans_lien.gp"],
    ["run", "appel.gp"], ["types", "appel.gp"], (["run", "appel.gp"], {"GALLOP_CC": "false"}), (["build", "--debug", "pont.gp"], {"GALLOP_CC": "echo", "GALLOP_CFLAGS": "  -DA  -DB "}),
    (["run", "pont.gp"], {"GALLOP_CC": "absent"}), (["run", "pont.gp"], {"GALLOP_CC": "", "PATH": "/absent"}), (["run", "pont.gp"], {"TMPDIR": "/absent"}),
    ["build", "--arm64", "bon.gp"], ["build", "--arm64", "--windows", "bon.gp"], ["run", "--arm64", "bon.gp"], (["build", "--arm64", "pont.gp"], {"PATH": "/absent"}),
    (["build", "--arm64", "pont.gp"], {"GALLOP_CC": "gcc"}),
    ["check", "sous/importe.gp"], ["emit-c", "bon.gp"], ["run", "--native", "bon.gp"],
    ["build", "bon.gp"], ["build", "mon jeu.gp"], ["build", "bon.gp", "-o", "-x"], ["build", "bon.gp", "-o", "sous/y z"], ["build", "bon.gp", "-o", "absent/y"],
    ["build", "./-tiret.gp"], ["check", "-tiret.gp"], ["build", "bon.gp", "-o", ""], ["build", "--debug", "sous/../lit.gp"],
    (["run", "bon.gp"], {"PATH": "/absent"}), (["build", "bon.gp"], {"PATH": "/absent"}), (["check", "bon.gp"], {"PATH": "/absent"}), (["run", "bon.gp"], {"TMPDIR": "/absent"}),
    (["run", "bon.gp"], {"TMPDIR": "sous"}), (["check", "faux.gp"], {"NO_COLOR": ""}), (["test", "teste.gp"], {"PATH": "/absent"}),
    ["build", "--windows", "bon.gp"], ["build", "--windows", "bon.gp", "-o", "sous/jeu.exe"], ["build", "bon.gp", "--windows"], ["run", "--windows", "bon.gp"], ["test", "--windows", "a_tester.gp"],
    ["build", "--windows", "--debug", "bon.gp"], ["build", "--windows", "pont.gp"], ["build", "fenetres.gp"], ["check", "fenetres.gp"], ["build", "--windows", "zip.gp"], ["build", "--windows", "deux.gp"], ["build", "deux.gp"],
    ["build", "--windows", "faux.gp"],
    ["run", "reseau.gp"], ["build", "--debug", "bon.gp"], ["run", "--debug", "bon.gp"], ["run", "--debug", "panique.gp"],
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
                    env=env | {"TMPDIR": str(temp)} | variables)
        shown = [" ".join([*(f"{k}={shlex.quote(v)}" for k, v in variables.items()), "gallop", *map(shlex.quote, arguments)])]
        for mark, text in ("", r.stdout), ("! ", r.stderr):
            text = re.sub(r"gallop-\w{6}(?=[/=])", "gallop-X", text.decode().replace(str(folder), ""))  # ce nom change à chaque fois
            text = re.sub(r"installez GCC ou Clang\n|pour en installer un :\n\n    .*\n\n", "(ce qu'il faut taper sur ce système)\n", text)
            # Les messages du compilateur C dépendent de la machine.
            lines = [l for l in text.split("\n") if not re.match(r"\S*\b(ld|ld\.\w+|collect2|cc|gcc|clang)\b.*: |compilation terminated", l)]
            shown += [f"    {mark}{l}".rstrip() for l in lines[:-1]] + ([f"    {mark}{lines[-1]}⏎ absent"] if lines[-1] else [])
        shown += [f"    + {p.relative_to(folder)}{'' if os.access(p, os.X_OK) else ' (non exécutable)'}" for p in sorted(folder.rglob("*")) if p not in known]
        return "\n".join([*shown, f"    = {r.returncode}"])

    def interrupted():
        """Ctrl-C arrête le programme lancé ; gallop doit encore ranger derrière lui."""
        folder = Path(tmp, "interrompu")
        folder.mkdir()
        (folder / "x.gp").write_text('method main() { println("prêt"); let code = runProgram("sleep", ["30"])!; writeFile("${code}", ""); while (true) {} }')
        p = subprocess.Popen([tested, "run", "--debug", "x.gp"], cwd=folder, env=env | {"TMPDIR": str(folder)}, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, start_new_session=True)
        try:
            p.stdout.readline()  # « prêt » n'arrive qu'au lancement de sleep, qui vide l'affichage en attente
            for _ in range(200):
                if any(f.read_text().split()[1:5:3] == ["(sleep)", str(p.pid)] for f in Path("/proc").glob("[0-9]*/stat") if f.exists()):
                    break
                time.sleep(0.05)
            os.killpg(p.pid, signal.SIGINT)  # sleep s'arrête, puis le programme écrit ce fichier et tourne sans fin
            for _ in range(200):
                if (folder / "130").exists():
                    break
                time.sleep(0.05)
            os.killpg(p.pid, signal.SIGINT)
            out, err = p.communicate(timeout=20)
        except subprocess.TimeoutExpired:
            return False
        finally:
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        return (p.returncode, err, sorted(f.name for f in folder.iterdir())) == (130, b"", ["130", "x.gp"])

    def killed():
        """Tué net, gallop emporte le programme qu'il avait lancé, et les tests aussi."""
        return all(ends_together(command, start + ' { writeFile("ici", ""); while (true) { sleep(0.1); } }') for command, start in (("run", "method main()"), ("test", 'test "sans fin"')))

    def ends_together(command, text):
        folder = Path(tmp, "tué " + command)
        folder.mkdir()
        (folder / "x.gp").write_text(text)
        p = subprocess.Popen([tested, command, "x.gp"], cwd=folder, env=env | {"TMPDIR": str(folder)}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        alive = lambda: [f for f in Path("/proc").glob("[0-9]*/stat") if f.exists() and (w := f.read_text().rsplit(")", 1)[1].split()) and w[3] == str(p.pid) and w[0] != "Z"]
        try:
            for _ in range(200):
                if (folder / "ici").exists():
                    break
                time.sleep(0.05)
            seen = len(alive())
            p.kill()
            p.wait()
            for _ in range(100):
                if not alive():
                    break
                time.sleep(0.05)
            return seen == (2 if command == "run" else 3) and not alive()
        finally:
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass

    def on_terminal():
        """Sur un terminal, les messages sont en couleur, sauf si NO_COLOR existe."""
        folder = Path(tmp, "terminal")
        folder.mkdir()
        (folder / "bon.gp").write_text("")
        (folder / "x.gp").write_text("import bon;\nimport bon;\nmethod f() {}\nmethod f() {}\n")  # un conseil, une erreur et sa note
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
            counts.append([shown.count(b"\x1b[1m\x1b[%dm%s\x1b[0m" % title) for title in ((31, b"Erreur"), (33, b"Conseil"))] + [b"\x1b" in shown, "── La première est ici".encode() in shown])
        return counts == [[1, 1, True, True], [0, 0, False, True]]

    def tests_on_terminal():
        """Les ✓ et les ✗ de « gallop test » suivent la même règle."""
        folder = Path(tmp, "essais")
        folder.mkdir()
        (folder / "x.gp").write_text('test "a" { }\ntest "b" { check(false); }\n')
        colored = {k: v for k, v in env.items() if k != "NO_COLOR"}
        shown = []
        for variables in colored, colored | {"NO_COLOR": ""}:
            mine, terminal = pty.openpty()
            subprocess.run([tested, "test", "x.gp"], cwd=folder, stdout=terminal, timeout=30, env=variables)
            shown.append(os.read(mine, 4096).decode().split("\r\n")[:2] if select.select([mine], [], [], 0)[0] else [])
            os.close(terminal)
            os.close(mine)
        r = execute([tested, "test", "--debug", "x.gp"], cwd=folder, stdout=subprocess.PIPE, env=colored)  # dans un fichier
        shown.append(r.stdout.decode().split("\n")[:2])
        return shown == [["\x1b[32m✓\x1b[0m a", "\x1b[31m✗\x1b[0m b"], ["✓ a", "✗ b"], ["✓ a", "✗ b"]]

    def other_compilers():
        """Sans « cc », gallop essaie gcc puis clang ; et il dit quand la bibliothèque C n'est pas installée."""
        folder = Path(tmp, "compilateurs")
        folder.mkdir()
        (folder / "x.gp").write_text('extern "stdlib.h" { method(int) abs(x: int); }\nmethod main() { println("lancé ${abs(-2)}"); }')
        real = shutil.which(env.get("GALLOP_CC", "cc"))
        scripts = {
            "clang": f'PATH={shlex.quote(os.environ["PATH"])} exec {shlex.quote(real)} "$@"',
            "gcc": """case "$*" in *-E*) while read line; do case "$line" in *include*) exit 1;; esac; done;; *) exit 1;; esac""",
        }
        shown = []
        for name, script in scripts.items():        # gcc passe avant clang : il est là au second tour
            (folder / name).write_text(f"#!{shutil.which('sh')}\n{script}\n")
            (folder / name).chmod(0o755)
            if not (folder / "sh").exists():
                (folder / "sh").symlink_to(shutil.which("sh"))
            r = execute([tested, "run", "--debug", "x.gp"], cwd=folder, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                        env={k: v for k, v in env.items() if k != "GALLOP_CC"} | {"PATH": str(folder)})
            shown.append((r.returncode, r.stdout.decode(), "Il manque à « gcc » les fichiers de la bibliothèque C, comme stdio.h." in a_plat(r.stderr.decode())))
        return shown == [(0, "lancé 2\n", False), (1, "", True)]

    def in_order():
        """Affichage et erreurs mêlés sur le même écran gardent l'ordre du programme."""
        path = Path(tmp, "ordre.gp")
        path.write_text('method main() { printf(1); eprintf(2); printf(3); eprintln(4); printf(5); eprintln(); runProgram("echo", ["6"]); printf(7); }')
        r = execute([tested, "run", "--debug", path], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env)
        return r.stdout == b"1234\n5\n6\n7"

    def before_pause():
        """Ce que le programme affiche avant une pause se voit pendant la pause."""
        folder = Path(tmp, "pause")
        folder.mkdir()
        (folder / "x.gp").write_text('method main() { printf("a"); sleep(1e300); }')
        execute([tested, "build", "x.gp", "-o", "x"], cwd=folder, env=env)
        with subprocess.Popen([folder / "x"], stdout=subprocess.PIPE) as p:
            seen = select.select([p.stdout], [], [], 20)[0] and os.read(p.stdout.fileno(), 9)
            try:
                is_waiting = p.wait(0.3) is None
            except subprocess.TimeoutExpired:
                is_waiting = True
            p.kill()
        return seen == b"a" and is_waiting

    with ThreadPoolExecutor(WORKERS) as pool:
        results = list(pool.map(run, range(len(LINES)), LINES))
        others = [(test.__doc__, pool.submit(test)) for test in (interrupted, killed, on_terminal, tests_on_terminal, other_compilers, in_order, before_pause)]
    problems = [f"ce n'est plus vrai : {what}" for what, result in others if not result.result()]
    reviewed = ROOT / "tests/commandes.txt"
    on_arm = platform.machine() == "aarch64"        # « --arm64 » y donne un programme pour l'ordinateur où l'on est
    if "--ecrire" in sys.argv:
        reviewed.write_text("\n\n".join(results) + "\n")
    expected = re.split(r"\n\n(?=\S)", reviewed.read_text()[:-1]) if reviewed.exists() else []
    if on_arm:
        results, expected = ([r for r in some if "--arm64" not in r.split("\n")[0]] for some in (results, expected))
    for now, old in itertools.zip_longest(results, expected, fillvalue="(rien)"):
        if now != old:
            problems.append(f"tests/commandes.txt dit :\n{old}\nmaintenant :\n{now}")
    for problem in problems[:10]:
        print("ÉCHEC " + problem.replace("\n", "\n    ")[:3000])
    return len(problems)


COMMANDS = {"tokens": "lexer", "tree": "parser", "types": "types", "build": "exécutables"}
numbers = itertools.count()
accepted = []  # les programmes que « gallop types » trouve corrects
changed = []   # avec --avant, les résultats différents

with tempfile.TemporaryDirectory() as tmp:
    tested = f"{tmp}/gallop"  # le compilateur, qui signale ce qu'il oublie de libérer
    if subprocess.run([gallop, "build", "--leak-check", ROOT / "compiler/gallop.gp", "-o", tested], env=env).returncode:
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
    Path(tmp, "corps.c").write_text(Bodies.FOREIGN)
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
    with ThreadPoolExecutor(WORKERS) as pool:
        results = list(pool.map(check, jobs))
        # Ceux de tests/windows se servent des bibliothèques de Windows.
        translated = [("build", path, *(["--windows"] if path.parent.name == "windows" else option)) for path, option in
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
