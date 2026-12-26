#!/usr/bin/env python3
"""Lire et écrire du JSON, comparé au module « json » de Python.

Chaque programme a des types tirés au hasard : struct, classes, enums, tableaux, dictionnaires... Il lit des textes, bons ou
abîmés, et écrit ce qu'il y a trouvé. Python dit de son côté ce qu'il fallait y trouver ou, si le texte ne convient pas, où est
la première erreur. Chaque valeur lue passe aussi par toJson(valeur, 3) et par un Json, et doit rester la même.

Usage : hasard_json.py COMPILATEUR [--sanitize | --native] [nombre de programmes] [graine]
--native : en code machine, sans compilateur C.
"""
import json
import os
import random
import re
import struct
import subprocess
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor
from datetime import datetime, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

SANITIZE = "--sanitize" in sys.argv
NATIVE = ["--native"] if "--native" in sys.argv else []
WORKERS = 4 if SANITIZE else 8
ZONE = "Europe/Paris"
TEXTS = 60          # par type
MOST = 1 << 63

env = dict(os.environ, NO_COLOR="1", TZ=ZONE, GALLOP_CFLAGS="-O0")
if SANITIZE:
    env["GALLOP_CFLAGS"] = "-O0 -g -fsanitize=address,undefined -fno-sanitize-recover=all"


class Refused(Exception):
    """Une valeur qui ne convient pas, à cet endroit : joueurs[2].age."""


class Pairs(list):
    """Un objet, avec ses champs dans l'ordre du texte, même s'ils se répètent."""


class Number(str):
    """Un nombre à virgule ou à exposant, tel qu'il est écrit."""


def loads(text):
    def refuse(word):
        raise ValueError(word)
    return json.loads(text, object_pairs_hook=Pairs, parse_float=Number, parse_constant=refuse)


# Un chemin est vide pour la valeur entière ; sinon il commence par « . » ou « [ », et ce « . » ne se montre pas.
def inside(path, name):
    return f"{path}.{name}"


# --- Types ---------------------------------------------------------------------------------
# Chacun sait s'écrire en Gallop, tirer une valeur au hasard, et dire ce que donne une valeur lue par Python.

class Simple:
    def __init__(self, name):
        self.name = name

    def random(self, rnd):
        kind = self.name
        if kind == "int":
            return rnd.choice([rnd.randrange(-20, 20), rnd.randrange(-MOST, MOST), MOST - 1, -MOST, 0])
        if kind in ("double", "float"):
            return rnd.choice([rnd.randrange(-9, 9), round(rnd.uniform(-99, 99), 2), 1.5, 0.1, rnd.random() * 1e-9, 2.0 ** rnd.randrange(-60, 90)])
        if kind == "bool":
            return rnd.random() < 0.5
        if kind == "char":
            return rnd.choice("azé€🐎\"\\\n\t/ \x01")
        if kind == "string":
            return "".join(rnd.choice("abc déà€🐎\"\\\n\t\r\b\f/\x02\x7f'{}[]:,") for _ in range(rnd.randrange(8)))
        if kind == "DateTime":
            return datetime(rnd.randrange(1950, 2037), rnd.randrange(1, 13), rnd.randrange(1, 29), rnd.randrange(24), rnd.randrange(60), rnd.randrange(60)).isoformat()
        return self.any(rnd, 0)

    def any(self, rnd, depth):
        kinds = ["null", "bool", "int", "double", "string"] + (["list", "object"] if depth < 3 else [])
        kind = rnd.choice(kinds)
        if kind == "null":
            return None
        if kind == "list":
            return [self.any(rnd, depth + 1) for _ in range(rnd.randrange(4))]
        if kind == "object":
            return {Simple("string").random(rnd): self.any(rnd, depth + 1) for _ in range(rnd.randrange(4))}
        return Simple(kind).random(rnd)

    def read(self, value, path):
        kind = self.name
        if kind == "Json":
            return read_any(value, path)
        if kind == "bool" and isinstance(value, bool):
            return value
        is_int = isinstance(value, int) and not isinstance(value, bool)
        if kind == "int":
            if is_int and -MOST <= value < MOST:
                return value
            if isinstance(value, Number) and float(value).is_integer() and abs(float(value)) <= 1 << 53:
                return int(float(value))
        if kind in ("double", "float") and (is_int or isinstance(value, Number)):
            if abs(float(value) if len(str(value)) < 300 else float(str(value))) < (3.4e38 if kind == "float" else float("inf")):
                return Real(str(value), kind == "float")
        if isinstance(value, str) and not isinstance(value, Number):
            text = re.sub("[\ud800-\udfff]", "\ufffd", value)
            if kind == "string" or kind == "char" and len(text) == 1:
                return text
            if kind == "DateTime":
                found = read_date(text)
                if found:
                    return found
        raise Refused(path)


class Real(str):
    def __new__(cls, text, is_short):
        self = str.__new__(cls, text)
        self.is_short = is_short
        return self


def read_any(value, path):
    if isinstance(value, Pairs):
        return {re.sub("[\ud800-\udfff]", "\ufffd", k): v for k, v in [(k, read_any(v, inside(path, k))) for k, v in value]}
    if isinstance(value, list):
        return [read_any(v, f"{path}[{i}]") for i, v in enumerate(value)]
    if isinstance(value, Number) or isinstance(value, int) and not isinstance(value, bool) and not -MOST <= value < MOST:
        if float(str(value)) in (float("inf"), float("-inf")):
            raise Refused(path)
        return Real(str(value), False)
    return re.sub("[\ud800-\udfff]", "\ufffd", value) if isinstance(value, str) else value


def read_date(text):
    m = re.fullmatch(r"(\d{4})-(\d\d)-(\d\d)(?:[Tt ](\d\d):(\d\d)(?::(\d\d)(?:\.\d+)?)?([Zz]|[+-]\d\d(?::?\d\d)?)?)?", text, re.A)
    if not m:
        return None
    try:
        date = datetime(*(int(x or 0) for x in m.groups()[:6]))
        zone = m[7]
        if zone:
            hours, minutes = (0, 0) if zone in "Zz" else (int(zone[1:3]), int(zone[3:].lstrip(":") or 0))
            if hours > 23 or minutes > 59:
                return None
            shift = timedelta(hours=hours, minutes=minutes) * (-1 if zone[0] == "-" else 1)
            date = (date - shift).replace(tzinfo=timezone.utc).astimezone(ZoneInfo(ZONE)).replace(tzinfo=None)
        return date.isoformat()
    except (ValueError, OverflowError):
        return None


class Optional:
    def __init__(self, base):
        self.base = base
        self.name = f"({base.name})?" if "=>" in base.name else base.name + "?"

    def random(self, rnd):
        return None if rnd.random() < 0.4 else self.base.random(rnd)

    def read(self, value, path):
        return None if value is None else self.base.read(value, path)


class List:
    def __init__(self, element):
        self.element = element
        self.name = element.name + "[]"

    def random(self, rnd):
        return [self.element.random(rnd) for _ in range(rnd.randrange(4))]

    def read(self, value, path):
        if not isinstance(value, list) or isinstance(value, Pairs):
            raise Refused(path)
        return [self.element.read(v, f"{path}[{i}]") for i, v in enumerate(value)]


class Fixed:
    """Un T[3], dont l'élément n'est pas lui-même un tableau : les tailles s'écriraient dans un autre ordre."""

    def __init__(self, element, size):
        self.element, self.size = element, size
        self.name = f"{element.name}[{size}]"

    def random(self, rnd):
        return [self.element.random(rnd) for _ in range(self.size)]

    def read(self, value, path):
        if not isinstance(value, list) or isinstance(value, Pairs):
            raise Refused(path)
        found = [self.element.read(v, f"{path}[{i}]") for i, v in enumerate(value[:self.size])]
        if len(value) != self.size:
            raise Refused(path)
        return found


class Map:
    def __init__(self, key, value):
        self.key, self.value = key, value
        self.name = f"{value.name}[{key.name}]"

    def random(self, rnd):
        return {self.text(self.key.random(rnd)): self.value.random(rnd) for _ in range(rnd.randrange(4))}

    @staticmethod
    def text(key):
        return {True: "true", False: "false"}[key] if isinstance(key, bool) else str(key)

    def read(self, value, path):
        if not isinstance(value, Pairs):
            raise Refused(path)
        found = {}
        for k, v in value:
            key = self.read_key(k, path)
            found[key] = self.value.read(v, inside(path, re.sub("[\ud800-\udfff]", "\ufffd", k)))      # telle qu'elle est écrite : "036"
        return found

    def read_key(self, text, path):
        text = re.sub("[\ud800-\udfff]", "\ufffd", text)
        name = self.key.name
        good = name == "string" or name == "char" and len(text) == 1 or name == "bool" and text in ("true", "false") \
            or isinstance(self.key, Enum) and any(text == n for n, _ in self.key.cases)
        if name == "int" and re.fullmatch(r"-?\d+", text, re.A) and -MOST <= int(text) < MOST:
            return str(int(text))
        if not good:
            raise Refused(path)
        return text


class Field:
    def __init__(self, name, type, json_name, default, is_hidden):
        self.name, self.type, self.json_name, self.default, self.is_hidden = name, type, json_name, default, is_hidden

    def text(self, word):
        start = "private " if self.is_hidden else ""
        other = f" as {quoted(self.json_name)}" if self.json_name != self.name else ""
        return f"{start}{word}{self.name}: {self.type.name}{other}{' = ' + self.default[0] if self.default else ''};"


def random_fields(rnd, fields, path=""):
    found = {}
    for f in fields:
        optional = f.default or isinstance(f.type, Optional) or f.type.name == "Json"
        if not f.is_hidden and not (optional and rnd.random() < 0.3):
            found[f.json_name] = f.type.random(rnd)
    if rnd.random() < 0.1:
        found["autre"] = Simple("Json").random(rnd)
    items = list(found.items())
    if rnd.random() < 0.3:
        rnd.shuffle(items)
    return dict(items)


def read_fields(fields, value, path):
    if not isinstance(value, Pairs):
        raise Refused(path)
    known = {f.json_name: f for f in fields if not f.is_hidden}
    found = {}
    for k, v in value:
        k = re.sub("[\ud800-\udfff]", "\ufffd", k)
        if k in known:
            found[k] = known[k].type.read(v, inside(path, k))
    result = {}
    for f in known.values():
        if f.json_name in found:
            result[f.json_name] = found[f.json_name]
        elif f.default:
            result[f.json_name] = f.default[1]
        elif isinstance(f.type, Optional) or f.type.name == "Json":
            result[f.json_name] = None
        else:
            raise Refused(inside(path, f.json_name))
    return result


class Record:
    """Une struct, ou une classe qui hérite peut-être d'une autre."""

    def __init__(self, name, fields, parent=None, is_class=False):
        self.name, self.own, self.parent, self.is_class = name, fields, parent, is_class
        self.fields = (parent.fields if parent else []) + fields

    def text(self):
        above = f" extends {self.parent.name}" if self.parent else ""
        lines = [f.text("var " if self.is_class else "") for f in self.own]
        return f"{'class' if self.is_class else 'struct'} {self.name}{above} {{ {' '.join(lines)} }}"

    def random(self, rnd):
        return random_fields(rnd, self.fields)

    def read(self, value, path):
        return read_fields(self.fields, value, path)


class Enum:
    def __init__(self, name, cases):
        self.name, self.cases = name, cases

    def text(self):
        shown = [n + (f"({', '.join(f.text('')[:-1] for f in fields)})" if fields else "") for n, fields in self.cases]
        return f"enum {self.name} {{ {', '.join(shown)} }}"

    def random(self, rnd):
        name, fields = rnd.choice(self.cases)
        return {name: random_fields(rnd, fields)} if fields else name

    def read(self, value, path):
        if isinstance(value, str) and not isinstance(value, Number):
            if any(n == value and not fields for n, fields in self.cases):
                return value
        elif isinstance(value, Pairs) and value and any(fields for _, fields in self.cases):
            for n, fields in self.cases:
                if n == value[0][0] and fields:
                    found = read_fields(fields, value[0][1], inside(path, n))
                    if len(value) > 1:
                        raise Refused(None)     # « un seul cas » ne dit pas de chemin
                    return {n: found}
        raise Refused(path)


def quoted(text):
    escapes = {"\"": "\\\"", "\\": "\\\\", "$": "\\$", "\n": "\\n", "\t": "\\t"}
    return '"' + "".join(escapes.get(c, c) for c in text) + '"'


class Types:
    """Les types d'un programme, chacun pouvant contenir ceux qui le précèdent."""

    def __init__(self, rnd):
        self.rnd = rnd
        self.known = []
        for i in range(rnd.randrange(3, 8)):
            kind = rnd.choice(["struct", "class", "enum", "sens", "heir"])
            parents = [t for t in self.known if isinstance(t, Record) and t.is_class]
            if kind == "sens":
                self.known.append(Enum(f"E{i}", [(n, []) for n in rnd.sample(["Nord", "Sud", "Été", "Zut"], rnd.randrange(1, 5))]))
            elif kind == "enum":
                self.known.append(Enum(f"E{i}", [(f"C{j}", self.fields(rnd.randrange(3), f"d{j}", False)) for j in range(rnd.randrange(1, 5))]))
            else:
                parent = rnd.choice(parents) if kind == "heir" and parents else None
                self.known.append(Record(f"T{i}", self.fields(rnd.randrange(1, 6), f"f{i}", True), parent, kind != "struct"))

    def fields(self, count, start, is_full):
        rnd, fields = self.rnd, []
        for i in range(count):
            type, name = self.any(2), f"{start}_{i}"
            default = None
            if is_full and rnd.random() < 0.3 and isinstance(type, Simple):
                default = {"int": ("7", 7), "double": ("2.5", 2.5), "bool": ("true", True), "string": ("\"dé\"", "dé"), "char": ("'x'", "x")}.get(type.name)
            other = rnd.choice(["first-name ", "é\"\\", "a b", "$x", ""]) + str(i) if rnd.random() < 0.2 else None
            hidden = is_full and default is not None and i > 0 and rnd.random() < 0.3
            fields.append(Field(name, type, name if hidden or not other else other + start, default, hidden))
        return fields

    def any(self, depth):
        rnd = self.rnd
        kind = rnd.random()
        if depth == 0 or kind < 0.4:
            return Simple(rnd.choice(["int", "int", "double", "float", "bool", "char", "string", "string", "DateTime", "Json"]))
        if kind < 0.6 and self.known:
            return rnd.choice(self.known)
        inner = self.any(depth - 1)
        if kind < 0.7:
            return inner if isinstance(inner, Optional) else Optional(inner)
        if kind < 0.8:
            return List(inner)
        if kind < 0.87:
            return List(inner) if isinstance(inner, (List, Fixed, Map)) else Fixed(inner, rnd.randrange(1, 4))
        keys = [Simple(n) for n in ("string", "string", "int", "char", "bool")] + [t for t in self.known if isinstance(t, Enum) and not any(f for _, f in t.cases)]
        return Map(rnd.choice(keys), inner)


# --- Textes --------------------------------------------------------------------------------

def write(rnd, value):
    """Ce texte JSON, avec des espaces, des échappements et des nombres écrits de plusieurs façons."""
    space = lambda: rnd.choice(["", "", "", " ", "\n", "\t ", "\r\n"])
    if isinstance(value, dict):
        items = [(k, v) for k, v in value.items()]
        if items and rnd.random() < 0.04:
            items.insert(0, (items[-1][0], rnd.choice([items[-1][1], 3])))    # le même nom deux fois
        body = ",".join(f"{space()}{write(rnd, k)}{space()}:{space()}{write(rnd, v)}{space()}" for k, v in items)
        return "{" + (body or space()) + "}"
    if isinstance(value, list):
        return "[" + (",".join(space() + write(rnd, v) + space() for v in value) or space()) + "]"
    if isinstance(value, str):
        out = ""
        for c in value:
            if rnd.random() < 0.1:
                units = c.encode("utf-16-be")
                out += "".join(f"\\u{units[i]:02{rnd.choice('xX')}}{units[i + 1]:02x}" for i in range(0, len(units), 2))
            else:
                out += json.dumps(c, ensure_ascii=False)[1:-1] if c != "/" or rnd.random() < 0.7 else "\\/"
        return f'"{out}"'
    if isinstance(value, int) and not isinstance(value, bool) and rnd.random() < 0.05:
        return rnd.choice([f"{value}.0", f"{value}e0", f"{value}E+1"])
    return json.dumps(value)


def damage(rnd, text):
    """Le même texte, avec une ou deux erreurs."""
    for _ in range(rnd.randrange(1, 3)):
        i = rnd.randrange(len(text) + 1)
        kind = rnd.random()
        if kind < 0.4:
            text = text[:i] + text[i + rnd.randrange(1, 4):]
        elif kind < 0.8:
            pieces = ["{", "}", "[", "]", ",", ":", "\"", "null", "true", "0", "-", ".", "1e5", "\\", "\\u12", "\\ud83d", "\n", "\x03", "é", "'", "//", "[" * 1200]
            text = text[:i] + rnd.choice(pieces) + text[i:]
        else:
            j = rnd.randrange(len(text) + 1)
            text = text[:i] + text[min(i, j):max(i, j)] + text[i:]
    return text


def same(given, wanted):
    """Le texte écrit par Gallop est-il celui de cette valeur, sans une espace de trop ? Rend ce qui suit."""
    if isinstance(wanted, dict):
        assert given[0] == "{", given[:40]
        given = given[1:]
        for i, (k, v) in enumerate(wanted.items()):
            if i:
                assert given[0] == ",", given[:40]
                given = given[1:]
            given = same(given, k)
            assert given[0] == ":", given[:40]
            given = same(given[1:], v)
        assert given[0] == "}", given[:40]
        return given[1:]
    if isinstance(wanted, list):
        assert given[0] == "[", given[:40]
        given = given[1:]
        for i, v in enumerate(wanted):
            if i:
                assert given[0] == ",", given[:40]
                given = given[1:]
            given = same(given, v)
        assert given[0] == "]", given[:40]
        return given[1:]
    if isinstance(wanted, float):   # une valeur de départ
        wanted = Real(str(wanted), False)
    if isinstance(wanted, Real):
        m = re.match(r"-?\d+(\.\d+)?(e[+-]\d+)?", given)
        assert m, given[:40]
        if wanted.is_short:
            assert struct.pack("f", float(m[0])) == struct.pack("f", float(wanted)), (m[0], wanted)
        else:
            assert float(m[0]) == float(wanted), (m[0], wanted)
        return given[m.end():]
    text = json.dumps(wanted, ensure_ascii=False)
    assert given.startswith(text), (given[:60], text[:60])
    return given[len(text):]


PROGRAM = """
method(string) essai<T>(texte: string) {
    try {
        let v = fromJson<T>(texte);
        let court = toJson(v);
        if (toJson(fromJson<T>(toJson(v, 3))) != court) { return "autre valeur après toJson(v, 3)"; }
        // « -0 » dont on ne connaît pas le type est l'entier 0, comme en Python : son signe se perd.
        let relu = toJson(fromJson<T>(parseJson(court)));
        if (relu.replace("-0", "0") != court.replace("-0", "0")) { return "autre valeur après parseJson"; }
        if (!estStable(texte)) { return "autre Json"; }
        return court;
    } catch (e: JsonError) { return "JsonError : ${e.message}"; }
}

// Un Json écrit puis relu est le même. Il refuse un nombre immense, même dans un champ dont fromJson ne se sert pas.
method(bool) estStable(texte: string) {
    try {
        let doc = parseJson(texte);
        return parseJson(toJson(doc, 1)) == doc;
    } catch (e: JsonError) { return e.message.contains("moins grand"); }
}

method main(args: string[]) {
    let dossier = args[0];
    for (let i, numero in readLines("${dossier}/types")!) {
        let texte = readFile("${dossier}/${i}.json")!;
        let sortie = match (numero) {
CASES
            else => "?";
        };
        writeFile("${dossier}/${i}.out", sortie);
    }
}
"""


def check(gallop, seed):
    rnd = random.Random(seed)
    made = Types(rnd)
    roots = made.known + [made.any(3) for _ in range(4)]
    cases = "\n".join(f'            "{i}" => essai<{t.name}>(texte);' for i, t in enumerate(roots))
    program = "\n".join(t.text() for t in made.known) + PROGRAM.replace("CASES", cases)
    errors, texts = [], []
    with tempfile.TemporaryDirectory() as folder:
        folder = Path(folder)
        (folder / "essai.gp").write_text(program)
        for number, t in enumerate(roots):
            for _ in range(TEXTS):
                text = write(rnd, t.random(rnd) if rnd.random() < 0.85 else Simple("Json").random(rnd))
                if rnd.random() < 0.35:
                    text = damage(rnd, text)
                texts.append((number, text))
        for i, (_, text) in enumerate(texts):
            (folder / f"{i}.json").write_bytes(text.encode("utf-8", "replace"))
        (folder / "types").write_text("".join(f"{n}\n" for n, _ in texts))
        p = subprocess.run([gallop, "run", "--leak-check", *NATIVE, str(folder / "essai.gp"), str(folder)], env=env, capture_output=True, text=True, timeout=300)
        if p.returncode or p.stderr or p.stdout:
            return [f"graine {seed} : code {p.returncode}\n{p.stdout[:500]}{p.stderr[:1500]}\n{program[:3000]}"], 0, 0
        good = 0
        for i, (number, text) in enumerate(texts):
            given = (folder / f"{i}.out").read_bytes().decode()
            where = f"graine {seed}, {roots[number].name}, texte {text[:300]!r}\n   donne {given[:300]!r}\n"
            try:
                wanted = roots[number].read(loads(text), "")
            except Refused as e:
                path = e.args[0]
                place = "" if path is None else f"« {path.removeprefix('.')} »" if path else "la valeur"
                message = given.replace("\ufffd", "?")
                if not given.startswith("JsonError : ") or path is not None and "[" * 9 not in text and place.replace("\ufffd", "?") not in message \
                        and "la clé" not in message:
                    errors.append(where + f"   mais « {path} » devait être refusé")
                continue
            except (ValueError, RecursionError):
                if not given.startswith("JsonError : ") or len(given) < 20:
                    errors.append(where + "   mais ce n'est pas du JSON")
                continue
            try:
                rest = same(given, wanted)
                assert rest == "", rest[:40]
                good += 1
            except (AssertionError, IndexError) as e:
                errors.append(where + f"   au lieu de {str(wanted)[:300]}\n   {e}")
    return errors, len(texts), good


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    gallop = str(Path(args[0]).resolve())
    count = int(args[1]) if len(args) > 1 else 60 if SANITIZE else 150
    seed = int(args[2]) if len(args) > 2 else 1
    failed = total = right = 0
    with ProcessPoolExecutor(WORKERS) as pool:
        for errors, amount, good in pool.map(check, [gallop] * count, range(seed, seed + count)):
            total += amount
            right += good
            failed += len(errors)
            for e in errors[:3]:
                print(e)
    print(f"{total} textes lus dans {count} programmes, dont {right} corrects : {'aucune différence avec Python' if not failed else f'{failed} différences'}")
    sys.exit(1 if failed or right < total / 4 else 0)
