#!/usr/bin/env python3
"""La commande gallop elle-même, sous Windows : gallop.exe, lancé par Wine, doit répondre comme ./gallop.

  python3 tests/commande_windows.py ./gallop build/windows/gallop.exe [partie...]

  lui-même    gallop.exe se construit lui-même : le résultat est le même, à l'octet près ; puis les tests du compilateur
  essais      gallop test, sur les programmes de tests/essais
  erreurs     gallop check, sur ceux de tests/erreurs : les mêmes messages, au signe près
  chemins     ce qui n'existe que sous Windows : les « \\ », les disques, « .exe », un programme qui s'arrête brusquement
  paquets     tests/paquets.py, avec le git de Linux
  éditeur     tests/editeur.py

Il faut Wine, ou une commande qui le remplace, donnée par WINE.
"""
import json, os, shlex, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WINE = shlex.split(os.environ.get("WINE", "wine"))
SKIPPED = "un programme pour Windows ne peut pas encore appeler une bibliothèque écrite en C"
problems = []


def check(name, wanted, got):
    if wanted != got:
        problems.append(name)
        print(f"✗ {name}\n    attendu : {str(wanted)[-700:]!r}\n    obtenu  : {str(got)[-700:]!r}")


class Lab:
    def __init__(self, gallop, exe, folder):
        self.gallop, self.exe, self.folder = gallop, exe, folder
        # Wine sait lancer un programme de Linux, mais pas l'attendre : ce git.exe s'en charge.
        subprocess.run([gallop, "build", "--windows", ROOT / "tests/commande_windows/git.gp", "-o", folder / "outils/git.exe"], check=True)
        self.env = {k: v for k, v in os.environ.items() if k != "TMPDIR"} | {"NO_COLOR": "1", "WINEPATH": f"Z:{folder}/outils",
                                                                              "VRAI_GIT": f"Z:{ROOT}/tests/commande_windows/git.sh"}      # Wine 10 s'arrête s'il trouve TMPDIR
        self.script = folder / "gallop"
        self.script.write_text(f"#!/bin/sh\nunset TMPDIR\nexec {shlex.join(WINE)} {shlex.quote(str(exe))} \"$@\"\n")
        self.script.chmod(0o755)

    def run(self, *command, where=None):
        """Dans des fichiers : le service de Wine, que lance le premier programme, garderait un tube ouvert après lui."""
        with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
            code = subprocess.run(command, cwd=where or self.folder, env=self.env, stdin=subprocess.DEVNULL, stdout=out, stderr=err, timeout=110).returncode
            out.seek(0), err.seek(0)
            return code, out.read().decode(errors="replace"), err.read().decode(errors="replace")

    def wine(self, *args, where=None):
        return self.run(self.script, *args, where=where)


def itself(lab):
    folder = lab.exe.parent         # avec « compiler », d'où il vient : voir le Makefile
    jobs = [lambda: lab.wine("build", "compiler/gallop.gp", "-o", f"Z:{lab.folder}/encore.exe", where=folder), lambda: lab.wine("test", "compiler/tests.gp", where=folder)]
    with ThreadPoolExecutor(2) as pool:
        built, tested = pool.map(lambda job: job(), jobs)
    check("se construit lui-même", (0, "", ""), built)
    check("se construit lui-même : le même", lab.exe.read_bytes(), (lab.folder / "encore.exe").read_bytes())
    check("tests du compilateur", (0, ""), (tested[0], "\n".join(l for l in tested[1].splitlines() if "✗" in l) + tested[2]))
    return 2


def compared(lab, kind, one):
    """Le nombre de programmes comparés, sauf ceux qui parlent à une bibliothèque du C."""
    with ThreadPoolExecutor(6) as pool:
        done = list(pool.map(one, sorted((ROOT / "tests" / kind).glob("*.gp"))))
    return sum(done)


def essais(lab):
    def one(path):
        name = f"essais/{path.name}"
        code, out, err = lab.wine("test", "--leak-check", name, where=ROOT / "tests")
        if SKIPPED in err:
            return False
        wanted = path.with_suffix(".out").read_text()
        if path.stem == "echecs":       # ses deux derniers échecs viennent de signaux, que Windows n'a pas
            wanted, out = wanted.split("  ✗ un arrêt brutal")[0], out.split("  ✓ un arrêt brutal")[0]
        file = path.with_suffix(".err")
        check(name, (wanted, file.read_text() if file.exists() else ""), (out, err))
        return True
    return compared(lab, "essais", one)


def errors(lab):
    def one(path):
        name = f"erreurs/{path.name}"
        here = lab.run(lab.gallop, "check", name, where=ROOT / "tests")
        there = lab.wine("check", name, where=ROOT / "tests")
        check(name, here, there)
        return True
    return compared(lab, "erreurs", one)


def paths(lab):
    folder = lab.folder / "Mes jeux"
    (folder / "outils").mkdir(parents=True)
    (folder / "outils/texte.gp").write_text('method(string) crie(t: string) { return t.toUpper(); }\ntest "crie" { check(crie("été") == "ÉTÉ"); }\n')
    (folder / "jeu.gp").write_text('import outils.texte;\nmethod(int) main(args: string[]) {\n    println("${crie("été 😀")} ${args}");\n    eprintln("à côté");\n'
                                   '    return args.length;\n}\n')
    (folder / "casse.gp").write_text("import Outils.texte;\nmethod main() { }\n")
    (folder / "pile.gp").write_text('method(int) f(n: int) { return f(n + 1) + 1; }\nmethod main() { println("avant"); println("${f(0)}"); }\n')
    (folder / "faute.gp").write_text("method main() { let t = [1]; println(\"${t[3]}\"); }\n")
    said = lambda *args: (len(args), f"ÉTÉ 😀 {json.dumps(args, ensure_ascii=False)}\n", "à côté\n")
    drive = f"Z:{folder}".replace("/", "\\")
    check("run : jeu.gp", said(), lab.wine("run", "jeu.gp", where=folder))
    check("run : un chemin de Windows", said("a b", 'c"d', "é\\"), lab.wine("run", "Mes jeux\\jeu.gp", "a b", 'c"d', "é\\"))
    check("run : un disque", said("x"), lab.wine("run", drive + "\\jeu.gp", "x"))
    check("run : sa lettre en minuscule", said(), lab.wine("run", drive.replace("Z:", "z:") + "\\jeu.gp"))
    check("test : un disque", (0, f"Z:{folder}/outils/texte.gp\n  ✓ crie\n1 test réussi\n", ""), lab.wine("test", drive + "\\jeu.gp"))
    check("check : les majuscules", (1, "", "erreur: fichier introuvable : « Outils/texte.gp » ; il s'appelle « outils/texte.gp », et les majuscules comptent\n"
                                     "  --> casse.gp:1:8\n 1 | import Outils.texte;\n   |        ^~~~~~~~~~~~\n1 erreur\n"), lab.wine("check", "casse.gp", where=folder))
    check("build", (0, "", ""), lab.wine("build", "jeu.gp", where=folder))
    check("build : lancé", said("1", "2"), lab.run(*WINE, "jeu.exe", "1", "2", where=folder))
    check("build -o sans .exe", (0, "", ""), lab.wine("build", "jeu.gp", "-o", "outils\\autre", where=folder))
    check("build -o sans .exe : lancé", said(), lab.run(*WINE, "outils\\autre.exe", where=folder))
    check("build -o : un dossier absent", (1, "", "gallop: impossible d'écrire « rien/jeu.exe » : le dossier « rien/ » n'existe pas\n"),
          lab.wine("build", "jeu.gp", "-o", "rien\\jeu.exe", where=folder))
    check("le même qu'ici", subprocess.run([lab.gallop, "build", "--windows", "jeu.gp", "-o", "ici.exe"], cwd=folder).returncode or (folder / "ici.exe").read_bytes(), (folder / "jeu.exe").read_bytes())
    code, out, err = lab.wine("run", "pile.gp", where=folder)
    check("run : récursion sans fin", (139, "", "programme interrompu : la pile est pleine (récursion infinie, ou tableaux de taille fixe trop grands ?)\n"), (code, out, err))
    check("run : une faute", (101, "", "erreur d'exécution à faute.gp:1 : indice 3 hors limites (longueur 1)\n"), lab.wine("run", "faute.gp", where=folder))
    check("aide", (0, [], ""), (lambda c, o, e: (c, [w for w in ("--windows", "--debug", "gdb", "GALLOP_CC") if w in o], e))(*lab.wine("--help")))
    check("debug", (1, "", "gallop: suivre un programme pas à pas n'existe pas encore sous Windows\n"), lab.wine("debug", "jeu.gp", where=folder))
    check("run : introuvable", (1, "", "gallop: fichier introuvable : « rien/a.gp »\n"), lab.wine("run", "rien\\a.gp", where=folder))
    left = [p for p in Path(os.environ.get("WINEPREFIX", Path.home() / ".wine")).glob("drive_c/users/*/AppData/Local/Temp/gallop*")]
    check("rien ne traîne", [], left)
    return 19


def other(name, *more):
    def part(lab):
        code, out, err = lab.run(sys.executable, str(ROOT / "tests" / name), str(lab.script), "--windows", *more)
        check(name, 0, code)
        if code != 0:
            print("    " + (out + err)[-2500:].replace("\n", "\n    "))
        return 1
    return part


PARTS = {"lui-même": itself, "essais": essais, "erreurs": errors, "chemins": paths, "paquets": other("paquets.py"), "éditeur": other("editeur.py", "24")}


def main():
    if len(sys.argv) < 3 or any(p not in PARTS for p in sys.argv[3:]):
        sys.exit(__doc__)
    if shutil.which(WINE[0]) is None:
        print("commande_windows : sautée, Wine n'est pas installé")
        return
    with tempfile.TemporaryDirectory(prefix="gallop-commande-", dir=os.environ.get("TMPDIR")) as name:
        folder = Path(name).resolve()
        (folder / "outils").mkdir()
        lab = Lab(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve(), folder)
        for part in sys.argv[3:] or PARTS:
            before = len(problems)
            amount = PARTS[part](lab)
            print(f"{part} : {amount if amount > 1 else 'bien' if len(problems) == before else 'des écarts'}" + (f", {len(problems) - before} écarts" if len(problems) > before else ""))
    sys.exit(1 if problems else 0)


main()
