#!/usr/bin/env python3
"""L'ordre des déclarations ne compte pas : chaque programme de tests/ok, dont on mélange les méthodes et les types, doit donner la même réponse.

Le compilateur analyse un fichier de haut en bas, et retient au passage ce qu'il lui restera à faire. S'il en oublie une partie, seul
un certain ordre le montre. Les champs, les cas, les constantes et les tests restent à leur place : leur ordre, lui, a un sens.

Usage : ordre.py GALLOP [nombre de mélanges] [graine] [filtre]
Le premier mélange met tout à l'envers ; les suivants sont tirés au hasard.
"""
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
WORDS = r"(?:(?:private|protected|static|override|abstract|weak)\s+)*"
METHOD = re.compile(WORDS + r"(?:method|constructor|destructor)\b")
TYPE = re.compile(WORDS + r"(?:class|struct|enum|interface|exception)\b")


def skip(text, at):
    """La fin de ce qui commence ici : un texte, un caractère, un commentaire, ou une seule lettre."""
    if text.startswith("//", at):
        end = text.find("\n", at)
        return len(text) if end < 0 else end
    if text.startswith("/*", at):
        return text.index("*/", at) + 2
    if text[at] == "'":
        at += 1
        while text[at] != "'":
            at += 2 if text[at] == "\\" else 1
        return at + 1
    if text[at] == '"':
        mark = '"""' if text.startswith('"""', at) else '"'
        at += len(mark)
        while not text.startswith(mark, at):
            if text[at] == "\\":
                at += 2
            elif text.startswith("${", at):
                at = close(text, at + 1)
            else:
                at += 1
        return at + len(mark)
    return at + 1


def close(text, at):
    """Juste après l'accolade qui ferme celle-ci."""
    depth = 0
    while True:
        depth += {"{": 1, "}": -1}.get(text[at], 0)
        at = skip(text, at)
        if depth == 0:
            return at


def pieces(text, start, end, wanted):
    """Les déclarations de cette sorte, écrites entre ces deux places : (début, fin)."""
    found = []
    at = start
    isFresh = True      # une déclaration peut commencer ici
    while at < end:
        c = text[at]
        if c.isspace() or text.startswith("//", at) or text.startswith("/*", at):
            at = skip(text, at)
            continue
        m = wanted.match(text, at) if isFresh else None
        if m:
            last = m.end()
            while text[last] not in "{;":
                last = skip(text, last)
            last = close(text, last) if text[last] == "{" else last + 1
            found.append((at, last))
            at = last
            continue
        isFresh = c in ";}"
        if c == "{":
            at = close(text, at)
            isFresh = True
        else:
            at = skip(text, at)
    return found


def mixed(text, order):
    """Ce programme, dont chaque type a ses méthodes dans un autre ordre, comme le fichier ses méthodes et ses types."""
    def shuffled(start, end, wanted):
        places = pieces(text, start, end, wanted)
        parts = [inside(a, b) for a, b in places]
        out, at = [], start
        for (a, b), part in zip(places, order(parts)):
            out += [text[at:a], part]
            at = b
        return "".join(out) + text[at:end]

    def inside(a, b):
        if not TYPE.match(text, a) or "{" not in text[a:b]:
            return text[a:b]
        brace = text.index("{", a)
        return text[a:brace + 1] + shuffled(brace + 1, b - 1, METHOD) + text[b - 1:b]

    return shuffled(0, len(text), re.compile(f"{METHOD.pattern}|{TYPE.pattern}"))


def answer(gallop, folder, name):
    ok = folder / "ok"
    temp = tempfile.mkdtemp(dir=folder)
    words = (ok / f"{name}.args").read_text().splitlines() if (ok / f"{name}.args").exists() else []
    typed = ok / f"{name}.in"
    r = subprocess.run([gallop, "run", "--leak-check", str(ok / f"{name}.gp"), *[w.replace("$TMP", temp) for w in words]], cwd=folder,
                       stdin=open(typed) if typed.exists() else subprocess.DEVNULL, capture_output=True, timeout=100,
                       env={**os.environ, "NO_COLOR": "1", "LC_ALL": "C.UTF-8"})
    return r.returncode, r.stdout, r.stderr.decode(errors="replace")


def main():
    gallop = os.path.abspath(sys.argv[1])
    count, seed = int(sys.argv[2]) if len(sys.argv) > 2 else 3, int(sys.argv[3]) if len(sys.argv) > 3 else 1
    wanted = sys.argv[4] if len(sys.argv) > 4 else ""
    names = sorted(p.stem for p in (HERE / "ok").glob("*.gp") if wanted in p.stem)
    faults = moved = 0
    for turn in range(count):
        r = random.Random(seed * 1000 + turn)
        order = (lambda parts: parts[::-1]) if turn == 0 else (lambda parts: r.sample(parts, len(parts)))
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp) / "tests"
            shutil.copytree(HERE, folder, ignore=shutil.ignore_patterns("*.py", "__pycache__"))
            for path in sorted((folder / "ok").rglob("*.gp")):
                text = path.read_text()
                other = mixed(text, order)
                assert sorted(other) == sorted(text), path
                moved += other != text
                path.write_text(other)
            with ThreadPoolExecutor(os.cpu_count()) as pool:
                for name, (code, out, err) in zip(names, pool.map(lambda n: answer(gallop, folder, n), names)):
                    base = HERE / "ok" / name
                    expected = base.with_suffix(".out").read_bytes() if base.with_suffix(".out").exists() else b""
                    wished = int(base.with_suffix(".code").read_text()) if base.with_suffix(".code").exists() else 0
                    if code != wished or out != expected:
                        faults += 1
                        print(f"ÉCHEC {name}, mélange {turn} de la graine {seed} : code {code}\n{err[:600] or out[-300:].decode(errors='replace')}")
    print(f"ordre : {len(names)} programmes, {count} mélanges à partir de la graine {seed}, {moved} fichiers changés, {faults} échec{'s' if faults > 1 else ''}")
    sys.exit(1 if faults else 0)


if __name__ == "__main__":
    main()
