#!/usr/bin/env python3
"""Compare ce que reçoivent et renvoient des fonctions tirées au hasard, écrites en C.

    tests/hasard_bibliotheques.py GALLOP [--debug | --windows] [nombre de programmes] [graine]

Chaque programme annonce des fonctions aux arguments les plus divers : nombres de toutes tailles, textes, struct données par valeur ou par
adresse, tableaux, fonctions rappelées par le C. La bibliothèque est écrite en C ; elle note ce qu'elle a reçu. Ce script sait
d'avance ce que le programme doit afficher. Une fois sur trois, elle est compilée ici et nommée par le bloc « extern » ; une autre, il nomme le
fichier .c lui-même, que gallop compile ; la dernière, une méthode du programme trouve l'adresse de chaque fonction.

Avec --windows, la bibliothèque est une DLL, faite par mingw, et le programme est lancé par Wine, ou par un vrai Windows.

    tests/hasard_bibliotheques.py --fabriquer DOSSIER [nombre de programmes] [graine]

n'y met que les programmes, leurs DLL et ce qu'ils doivent afficher, pour tests/commande_windows.py : un vrai Windows n'a pas de compilateur C.
"""
import os
import random
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

from cadres import a_plat
from systeme import ON_WINDOWS, WINE, runs_windows, skipped

WHOLES = {"int8": "int8_t", "int16": "int16_t", "int32": "int32_t", "int64": "int64_t", "uint8": "uint8_t", "uint16": "uint16_t", "uint32": "uint32_t"}
SCALARS = [*WHOLES, "bool", "float", "double"]
WORDS = ["", "a", "Zoé", "bonjour", "un texte un peu plus long", "€"]
FUNCTIONS = 14
CC = os.environ.get("CC", "cc")
WINDOWS_CC = os.environ.get("CC", "gcc" if ON_WINDOWS else "x86_64-w64-mingw32-gcc")
# Ce qu'une fonction rappelée doit rendre comme elle l'a trouvé : le C garde ici de quoi remplir tous ces registres.
KEEPER = ("double keeper(double (*f)(double, int64_t), double x, int64_t n) {\n"
          + "".join(f"double d{i} = x * {i + 1}.5; int64_t n{i} = n * {i + 3};\n" for i in range(12))
          + "double r = f(x, n);\nreturn r" + "".join(f" + d{i} * {i + 1} + (double)(n{i} ^ {i})" for i in range(12)) + ";\n}")
# Et celle de Gallop se sert de tous.
LETTERS = "abcdefghmopq"
GREEDY = ("method(double) greedy(x: double, n: int) {\n    " + " ".join(f"var {c} = x + {i}.0; var {c}{c} = n + {i};" for i, c in enumerate(LETTERS))
          + "\n    for (let i in 1..n) { " + " ".join(f"{c} += {d} * 0.5; {c}{c} ^= {d}{d} + i;" for c, d in zip(LETTERS, LETTERS[1:] + "a"))
          + " }\n    return if (" + " + ".join(LETTERS) + " > -1.0 && (" + " | ".join(c + c for c in LETTERS) + ") > -1) x + double(n) else 0.0;\n}")
KEPT = 0.25 + sum(0.25 * (i + 1.5) * (i + 1) + ((7 * (i + 3)) ^ i) for i in range(12)) + 7


class Struct:
    def __init__(self, name, fields):
        self.name, self.fields = name, fields       # (nom, type, longueur ou None)
        self.has_text = any(t == "string" or isinstance(t, Struct) and t.has_text for _, t, _ in fields)


class Program:
    def __init__(self, seed, is_file=False, is_windows=False):
        self.r, self.is_file, self.is_windows = random.Random(seed), is_file, is_windows
        self.structs, self.c, self.gallop, self.main, self.expected = [], [], [], [], []
        for i in range(self.r.randint(1, 5)):
            self.structs.append(self.new_struct(f"S{i}"))
        for i in range(FUNCTIONS):
            self.write_callback(i) if self.r.random() < 0.3 else self.write_function(i)
        for i in range(3):
            self.write_variable(i)
        if not is_file:
            self.c.append(KEEPER)
            self.gallop.append("    method(double) keeper(f: (double, int64) => double, x: double, n: int);")
            self.main.append("    println(keeper((x, n) => greedy(x, n), 0.25, 7));")
            self.expected.append(repr(KEPT))

    def scalar(self, text=True):
        # Surtout des nombres à virgule et des entiers de 32 bits : ce sont eux qui se partagent les registres.
        return self.r.choice(SCALARS + ["double", "float", "int32"] + (["string"] if text else []))

    def new_struct(self, name):
        fields = []
        for i in range(self.r.randint(1, 5)):
            kind = self.r.choice(self.structs) if self.structs and self.r.random() < 0.2 else self.scalar()
            size = self.r.randint(1, 4) if kind != "string" and self.r.random() < 0.25 else None
            fields.append((f"f{i}", kind, size))
        return Struct(name, fields)

    # --- Valeurs ---

    def value(self, t):
        r = self.r
        if isinstance(t, Struct):
            return [[self.value(k) for _ in range(n)] if n else self.value(k) for _, k, n in t.fields]
        if t in WHOLES:
            bits = int(t.lstrip("uint"))
            low, high = (0, 2**bits - 1) if t[0] == "u" else (-(2 ** (bits - 1)), 2 ** (bits - 1) - 1)
            return r.choice([low + (bits == 64), high, 0, 1, r.randint(max(low, -100), min(high, 100)), r.randint(low // 2, high)])
        if t == "bool":
            return r.random() < 0.5
        if t == "string":
            return r.choice(WORDS)
        return r.randint(-4000, 4000) / 4

    def in_c(self, t, v):
        if v is None:
            return "NULL"
        if isinstance(t, Struct):
            return f"({t.name})" + self.braces(t, v)
        if t in WHOLES:
            return f"({WHOLES[t]}){v}" + ("LL" if abs(v) > 2**31 - 1 else "")
        if t == "bool":
            return "true" if v else "false"
        if t == "string":
            return '"' + v + '"'
        return repr(v) + ("f" if t == "float" else "")

    def braces(self, t, v):
        parts = []
        for (_, k, n), x in zip(t.fields, v):
            one = lambda y: self.braces(k, y) if isinstance(k, Struct) else self.in_c(k, y)
            parts.append("{" + ", ".join(one(y) for y in x) + "}" if n else one(x))
        return "{" + ", ".join(parts) + "}"

    def in_gallop(self, t, v):
        if v is None:
            return "null"
        if isinstance(t, Struct):
            parts = []
            for (name, k, n), x in zip(t.fields, v):
                parts.append(f"{name}: " + ("[" + ", ".join(self.in_gallop(k, y) for y in x) + "]" if n else self.in_gallop(k, x)))
            return f"{t.name} {{ {', '.join(parts)} }}"
        if t == "bool":
            return "true" if v else "false"
        return '"' + v + '"' if t == "string" else repr(v)

    # Ce que note la bibliothèque : le code qui le fait, et le texte attendu.
    def note(self, t, place):
        if isinstance(t, Struct):
            lines = []
            for name, k, n in t.fields:
                for i in range(n or 1):
                    lines.append(self.note(k, f"{place}.{name}" + (f"[{i}]" if n else "")))
            return "".join(lines)
        if t == "string":
            return f'note("%s;", {place} ? {place} : "NULL");\n'
        return f'note("%.2f;", (double){place});\n' if t in ("float", "double") else f'note("%lld;", (long long){place});\n'

    def noted(self, t, v):
        if isinstance(t, Struct):
            return "".join("".join(self.noted(k, y) for y in x) if n else self.noted(k, x) for (_, k, n), x in zip(t.fields, v))
        if t == "string":
            return ("NULL" if v is None else v) + ";"
        return f"{v:.2f};" if t in ("float", "double") else f"{int(v)};"

    # Ce qu'affiche println(valeur).
    def shown(self, t, v, inside=False):
        if isinstance(t, Struct):
            parts = [f"{name}: " + ("[" + ", ".join(self.shown(k, y, True) for y in x) + "]" if n else self.shown(k, x, True))
                     for (name, k, n), x in zip(t.fields, v)]
            return f"{t.name} {{ {', '.join(parts)} }}"
        if t == "string" and inside:
            return '"' + v + '"'
        return ("true" if v else "false") if t == "bool" else str(v)

    @staticmethod
    def c_type(t):
        return t.name if isinstance(t, Struct) else {"string": "const char *", "bool": "bool", **WHOLES}.get(t, t)

    def name(self, t):
        return t.name if isinstance(t, Struct) else "int" if self.is_file and t in WHOLES else t

    def in_table(self, t):
        """Le compilateur C connaît la taille de tout le reste ; mais un tableau de int, et une fonction qui en reçoit, en ont une seule."""
        return "int64" if self.is_file and t in WHOLES else t

    def param(self, text=True):
        structs = [s for s in self.structs if text or not s.has_text]
        return self.r.choice(structs) if structs and self.r.random() < 0.3 else self.scalar(text)

    # --- Fonctions ---

    def write_function(self, i):
        r = self.r
        params, args, takes, notes, noted, after = [], [], [], [], "", []
        for k in range(r.choice([0, 1, 2, 3, 5, 8, 12, 18])):
            t, how, a = self.param(), r.random(), f"a{k}"
            if t not in ("string", "bool") and how < 0.45:
                t = self.in_table(t)
            if isinstance(t, Struct) and how < 0.25:                                    # par adresse, ou null
                v = self.value(t) if r.random() < 0.7 else None
                params.append(f"{a}: {t.name}?")
                takes.append(f"{t.name} *{a}")
                notes.append(f'if ({a}) {{ {self.note(t, "(*" + a + ")")} }} else note("rien;");\n')
                noted += "rien;" if v is None else self.noted(t, v)
                args.append(self.in_gallop(t, v))
            elif t not in ("string", "bool") and how < 0.45:                            # un tableau, que le C renverse
                items = [self.value(t) for _ in range(r.randint(0, 4))]
                params.append(f"{a}: {self.name(t)}[]")
                takes.append(f"{self.c_type(t)} *{a}, int64_t n{a}")
                params.append(f"n{a}: int")
                notes.append(f"for (int64_t i = 0; i < n{a}; i++) {{ {self.note(t, a + '[i]')} }}\n"
                             f"for (int64_t i = 0; i < n{a} / 2; i++) {{ {self.c_type(t)} x = {a}[i]; {a}[i] = {a}[n{a} - 1 - i]; {a}[n{a} - 1 - i] = x; }}\n")
                noted += "".join(self.noted(t, v) for v in items)
                kind = t.name if isinstance(t, Struct) else t if t in ("float", "double") else "int"
                self.main.append(f"    let t{i}_{k}: {kind}[] = [{', '.join(self.in_gallop(t, v) for v in items)}];")
                args += [f"t{i}_{k}", str(len(items))]
                after.append((f"t{i}_{k}", "[" + ", ".join(self.shown(t, v, True) for v in reversed(items)) + "]"))
            else:
                v = None if t == "string" and how > 0.9 else self.value(t)
                is_plain = t in WHOLES and r.random() < 0.3                             # un « int » suffit pour ce que l'on donne
                params.append(f"{a}: " + ("int" if is_plain else self.name(t)) + ("?" if t == "string" else ""))
                takes.append(f"{self.c_type(t)} {a}")
                notes.append(self.note(t, a))
                noted += self.noted(t, v)
                args.append(self.in_gallop(t, v))
        result = None if r.random() < 0.15 else self.param()
        v = None if result is None else self.value(result)
        back = "" if result is None else f"return {self.in_c(result, v)};\n"
        kind = self.c_type(result) if result else "void"
        if not self.is_file and (result == "bool" or result in WHOLES and result != "int64"):          # le reste du registre peut contenir n'importe quoi
            kind, low = "uint64_t", "0xFF" if result == "bool" else "0xFFFFFFFFu"
            back = f"return (uint64_t){self.in_c(result, v)} & {low} | 0x5A5A5A5A5A5A5A5A & ~(uint64_t){low};\n"
        self.c.append(f"{kind} f{i}({', '.join(takes) or 'void'}) {{\nstart();\n{''.join(notes)}{back}}}")
        self.gallop.append(f"    method{'(' + self.name(result) + ')' if result else ''} f{i}({', '.join(params)});")
        self.main.append(f"    println(f{i}({', '.join(args)}));" if result else f"    f{i}({', '.join(args)});")
        if result:
            self.expected.append(self.shown(result, v))
        self.main.append("    println(noted());")
        self.expected.append(noted)
        for name, text in after:
            self.main.append(f"    println({name});")
            self.expected.append(text)

    def write_callback(self, i):
        r = self.r
        params = [self.in_table(self.param()) for _ in range(r.choice([0, 1, 2, 4, 9, 14]))]
        values = [self.value(t) for t in params]
        result = None if r.random() < 0.15 else self.in_table(self.param(text=False))
        v = None if result is None else self.value(result)
        types = ", ".join(self.c_type(t) for t in params) or "void"
        given = [self.in_c(t, x) for t, x in zip(params, values)]
        call = f"f({', '.join(given)})"
        body = f"{call};\n" if result is None else f"{self.c_type(result)} x = {call};\nstart();\n{self.note(result, 'x')}"
        dirty = [k for k, t in enumerate(params) if t == "bool" or t in WHOLES and t != "int64"]
        if dirty and r.random() < 0.5:              # de même pour ce que reçoit la fonction de Gallop
            wide = [f"0x5A5A5A5A00000000 | (uint32_t){g}" if k in dirty else g for k, g in enumerate(given)]
            kinds = ", ".join("uint64_t" if k in dirty else self.c_type(t) for k, t in enumerate(params))
            body = body.replace(call, f"(({self.c_type(result) if result else 'void'} (*)({kinds}))f)({', '.join(wide)})")
        elif isinstance(result, Struct) and r.random() < 0.7:       # une grande struct : avec un x86-64, son adresse est donnée, et rendue
            first = f"{result.name} x; if (IS_BIG(sizeof x)) {{ if (((void *(*)({', '.join(['void *'] + ([types] if params else []))}))f)" \
                f"({', '.join(['&x'] + given)}) != &x) puts(\"adresse perdue\"); }} else x = {call};\n"
            body = f"{first}start();\n{self.note(result, 'x')}"
        self.c.append(f"void f{i}({self.c_type(result) if result else 'void'} (*f)({types})) {{\nstart();\n{body}}}")
        self.gallop.append(f"    method f{i}(f: ({', '.join(self.name(t) for t in params)}) => {self.name(result) if result else 'void'});")
        shows = "".join(f"println(a{k}); " for k in range(len(params)))
        back = f"return {self.in_gallop(result, v)}; " if result else ""
        self.main.append(f"    f{i}(({', '.join(f'a{k}' for k in range(len(params)))}) => {{ {shows}{back}}});\n    println(noted());")
        self.expected += [self.shown(t, x) for t, x in zip(params, values)] + [self.noted(result, v) if result else ""]

    def write_variable(self, i):
        t = self.param()
        v = self.value(t)
        self.c.append(f"{self.c_type(t)} v{i} = {self.braces(t, v) if isinstance(t, Struct) else self.in_c(t, v)};")
        self.gallop.append(f"    let v{i}: {self.name(t)};")
        self.main.append(f"    println(v{i});")
        self.expected.append(self.shown(t, v))

    # --- Fichiers ---

    def library(self):
        shapes = []
        for s in self.structs:
            fields = "".join(f"    {self.c_type(k)} {name}{f'[{n}]' if n else ''};\n" for name, k, n in s.fields)
            shapes.append(f"typedef struct {{\n{fields}}} {s.name};")
        return "\n".join(["#include <stdarg.h>\n#include <stdbool.h>\n#include <stdint.h>\n#include <stdio.h>\n#include <string.h>",
                          "#ifdef _WIN32\n#define IS_BIG(n) ((n) != 1 && (n) != 2 && (n) != 4 && (n) != 8)\n#elif defined __x86_64__\n#define IS_BIG(n) ((n) > 16)\n#else\n#define IS_BIG(n) 0\n#endif",
                          "static char text[65536];\nstatic size_t used;\nconst char *noted(void) { return text; }",
                          "static void start(void) { used = 0; text[0] = 0; }",
                          "static void note(const char *f, ...) { va_list l; va_start(l, f); used += (size_t)vsnprintf(text + used, sizeof text - used, f, l); va_end(l); }",
                          *shapes, *self.c]) + "\n"

    def source(self, name, folder):
        """`folder` : celui de la bibliothèque, si le programme cherche lui-même ses fonctions."""
        shapes = [f"    struct {s.name} {{ " + " ".join(f"{f}: {self.name(k)}{f'[{n}]' if n else ''};" for f, k, n in s.fields) + " }" for s in self.structs]
        start, before = f'extern "{name}" {{', []
        if self.is_windows:
            start = f'extern "libhasard.so.1" or "{name}" {{'
        if folder and self.is_windows:
            start = "extern find {"
            before = ['extern "kernel32.dll" { method(int64) LoadLibraryA(name: string); method(int64) GetProcAddress(library: int64, name: string); }',
                      f'class Found {{ static var library: int = 0; }}\nmethod(int) find(name: string) {{\n    if (Found.library == 0) {{ Found.library = LoadLibraryA("{name}"); }}',
                      "    return GetProcAddress(Found.library, name);\n}"]
        elif folder:
            start = "extern find {"
            before = ['extern "libc.so.6" { method(int64) dlopen(name: string, how: int32); method(int64) dlsym(library: int64, name: string); }',
                      "class Found { static var library: int = 0; static var names: string[] = []; }",
                      f'method(int) find(name: string) {{\n    if (Found.library == 0) {{ Found.library = dlopen("{folder}/{name}", 2); }}',
                      "    if (Found.names.contains(name)) { println(\"${name} : deux fois\"); }\n    Found.names.push(name);",
                      "    return dlsym(Found.library, name);\n}"]
        return "\n".join([*before, start, "    method(string) noted();", *shapes, *self.gallop, "}", *([] if self.is_file else [GREEDY]), "method main() {", *self.main, "}"]) + "\n"


def run(gallop, options, folder, seed):
    is_windows = "--windows" in options
    p = Program(seed, seed % 3 == 1 and not is_windows, is_windows)
    name = f"hasard{seed}.dll" if is_windows else f"{seed}.c" if p.is_file else f"libhasard{seed}.so.1"
    base = os.path.join(folder, str(seed))
    with open(base + ".c", "w") as f:
        f.write(p.library())
    with open(base + ".gp", "w") as f:
        f.write(p.source(name, folder if seed % 3 == 2 else ""))
    level = random.Random(seed).choice(["-O0", "-O2"])
    if not p.is_file:
        more = ["-static-libgcc", "-D__USE_MINGW_ANSI_STDIO=1"] if is_windows else ["-fPIC"]
        subprocess.run([WINDOWS_CC if is_windows else CC, "-shared", *more, "-w", level, base + ".c", "-o", os.path.join(folder, name)], check=True)
    env = {**os.environ, "LD_LIBRARY_PATH": folder}
    if is_windows:
        done = subprocess.run([gallop, "build", *options, base + ".gp", "-o", base + ".exe"], capture_output=True, text=True)
        if done.returncode == 0:
            # Dans un fichier : le service de Wine garderait un tube ouvert après le programme.
            with open(base + ".sortie", "w+b") as out, open(base + ".erreurs", "w+b") as err:
                code = subprocess.run([*WINE, base + ".exe"], stdout=out, stderr=err, env={k: v for k, v in os.environ.items() if k != "TMPDIR"}, timeout=60).returncode
                out.seek(0), err.seek(0)
                done = subprocess.CompletedProcess([], code, out.read().decode(errors="replace"), err.read().decode(errors="replace"))
    else:
        # Il arrive que GCC s'arrête lui-même sur un programme juste, puis l'accepte : une seconde chance, à lui seulement.
        for _ in range(2):
            done = subprocess.run([gallop, "run", *options, base + ".gp"], env=env, capture_output=True, text=True)
            if "internal compiler error" not in done.stderr:
                break
        else:
            print(f"graine {seed} : laissée, GCC s'arrête lui-même (« internal compiler error »)")
            return None
    wanted = "\n".join(p.expected) + "\n"
    if done.returncode == 0 and done.stdout == wanted and not done.stderr:
        return None
    got, want = done.stdout.split("\n"), wanted.split("\n")
    line = next((i for i, (a, b) in enumerate(zip(got, want)) if a != b), min(len(got), len(want)))
    return (f"graine {seed} : code {done.returncode}, ligne {line + 1}\n  attendu : {want[line] if line < len(want) else ''}\n"
            f"  obtenu  : {got[line] if line < len(got) else ''}\n{done.stderr}")


def prepare(folder, count, first):
    os.makedirs(folder, exist_ok=True)

    def one(seed):
        p = Program(seed, is_windows=True)
        name, base = f"hasard{seed}.dll", os.path.join(folder, str(seed))
        for end, text in (".c", p.library()), (".gp", p.source(name, "")), (".out", "\n".join(p.expected) + "\n"):
            with open(base + end, "w") as f:
                f.write(text)
        subprocess.run([WINDOWS_CC, "-shared", "-static-libgcc", "-D__USE_MINGW_ANSI_STDIO=1", "-w", "-s", "-O2" if seed % 2 else "-O0", base + ".c", "-o", os.path.join(folder, name)], check=True)
        os.remove(base + ".c")
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(one, range(first, first + count)))


# Un programme déjà fabriqué trouve une autre version de sa bibliothèque : un nom qui manque, puis une bibliothèque qui en demande une autre.
def check_changes(gallop, options, folder):
    here = os.path.join(folder, "autre")
    os.mkdir(here)
    library, source, exe = (os.path.join(here, n) for n in ("libautre.so.1", "autre.gp", "autre"))
    cc = [os.environ.get("CC", "cc"), "-shared", "-fPIC", "-w"]

    def make(text, name, *more):
        with open(os.path.join(here, "x.c"), "w") as f:
            f.write(text)
        subprocess.run([*cc, os.path.join(here, "x.c"), "-o", name, *more], check=True)
    make("int un(void) { return 1; } int deux(void) { return 2; }", library)
    with open(source, "w") as f:
        f.write('extern "libautre.so.1" {\n    method(int32) un();\n    method(int32) deux();\n}\nmethod main() { println(un() + deux()); }\n')
    env = {**os.environ, "LD_LIBRARY_PATH": here, "LC_ALL": "C"}
    subprocess.run([gallop, "build", *options, source, "-o", exe], env=env, check=True)
    faults = []

    def expect(code, out, err):
        done = subprocess.run([exe], env=env, capture_output=True, text=True)
        if done.returncode != code or done.stdout != out or err not in a_plat(done.stderr):
            faults.append(f"autre version : attendu {code} « {out}{err} », obtenu {done.returncode} « {done.stdout}{done.stderr} »")
    expect(0, "3\n", "")
    make("int un(void) { return 1; }", library)
    expect(101, "", f"Erreur, {source}:3 : La bibliothèque « libautre.so.1 » de cet ordinateur ne contient pas « deux ».\n")
    make("int trois(void) { return 3; }", os.path.join(here, "libtrois.so"))
    make("int trois(void); int un(void) { return trois(); } int deux(void) { return 2; }", library, f"-L{here}", "-ltrois")
    os.remove(os.path.join(here, "libtrois.so"))
    expect(101, "", f"Erreur, {source}:1 : Je n'arrive pas à charger la bibliothèque « libautre.so.1 ». Pourquoi : libtrois.so: cannot open")
    os.remove(library)
    expect(101, "", f"Erreur, {source}:1 : La bibliothèque « libautre.so.1 » n'est pas installée sur cet ordinateur.\n")
    return faults


def main():
    words = [a for a in sys.argv[1:] if not a.startswith("--")]
    options = [a for a in sys.argv[1:] if a.startswith("--")]
    if "--fabriquer" in options:
        return prepare(words[0], *map(int, words[1:3] if len(words) > 2 else (20, 1)))
    gallop = os.path.abspath(words[0])
    if "--windows" in options and not runs_windows():
        return skipped("bibliothèques : sauté, Wine n'est pas installé")
    count = int(words[1]) if len(words) > 1 else 40
    first = int(words[2]) if len(words) > 2 else random.randrange(10**6)
    with tempfile.TemporaryDirectory(prefix="gallop-so-") as folder, ThreadPoolExecutor(int(os.environ.get("N", "4"))) as pool:
        faults = [f for f in pool.map(lambda s: run(gallop, options, folder, s), range(first, first + count)) if f]
        if "--windows" not in options:
            faults += check_changes(gallop, options, folder)
        for f in faults[:3]:
            print(f)
        for seed in [f.split()[1] for f in faults if f.startswith("graine")][:1]:
            print(open(os.path.join(folder, seed + ".gp")).read())
    print(f"{count} programmes à partir de la graine {first} : {len(faults) or 'aucune'} différence{'s' if len(faults) > 1 else ''}")
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
