#!/usr/bin/env python3
"""La commande gallop elle-même, sous Windows : gallop.exe, lancé par Wine ou par un vrai Windows, doit répondre comme ./gallop.

  python3 tests/commande_windows.py ./gallop build/windows/gallop.exe [partie...]
  python3 tests/commande_windows.py ./gallop --ecrire build/windows/reponses.json      ce que répond ./gallop, pour un ordinateur où il ne marche pas
  python tests/commande_windows.py build/windows/reponses.json build/windows/gallop.exe [partie...]      sous Windows

  lui-même    gallop.exe se construit lui-même : le résultat est le même, à l'octet près ; puis les tests du compilateur
  essais      gallop test, sur les programmes de tests/essais
  erreurs     gallop check, sur ceux de tests/erreurs : les mêmes messages, au signe près
  chemins     ce qui n'existe que sous Windows : les « \\ », les disques, « .exe », un programme qui s'arrête brusquement
  DLL         des programmes qui appellent des bibliothèques, tirés au hasard et préparés d'avance
  paquets     tests/paquets.py ; avec Wine, git est celui de Linux
  éditeur     tests/editeur.py
  bibliothèques   les paquets du registre, tels qu'ils sont en ligne ; seulement si on la demande, comme « make check-libraries »

Sous Linux, il faut Wine, ou une commande qui le remplace, donnée par WINE.
"""
import hashlib, json, os, re, shlex, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from cadres import a_plat
from systeme import ON_WINDOWS, WINE, runs_windows, seen, skipped

ROOT = Path(__file__).resolve().parent.parent
SKIPPED = ("est une bibliothèque de Linux, et ce programme est pour Windows", "Un programme pour Windows ne peut pas se servir d'un fichier C")
GAME = """import outils.texte;
method(int) main(args: string[]) {
    println("${crie("été 😀")} ${args}");
    eprintln("à côté");
    return args.length;
}
"""
TEXT = """method(string) crie(t: string) { return t.toUpper(); }
test "crie" { check(crie("été") == "ÉTÉ"); }
"""
LINUX = {"so_ailleurs", "so_syntaxe", "so_types"}       # ces fautes se trouvent dans les bibliothèques de Linux, que Wine montre
problems = []


def answers(gallop):
    """Ce que répond la commande de Linux, et l'empreinte du programme Windows qu'elle fait de GAME."""
    def one(path):
        r = subprocess.run([gallop, "check", f"erreurs/{path.name}"], cwd=ROOT / "tests", env=os.environ | {"NO_COLOR": "1"}, capture_output=True)
        return f"erreurs/{path.name}", [r.returncode, r.stdout.decode(), r.stderr.decode()]
    with ThreadPoolExecutor(6) as pool:
        found = dict(pool.map(one, sorted((ROOT / "tests/erreurs").glob("*.gp"))))
    with tempfile.TemporaryDirectory(prefix="gallop-reponses-") as folder:
        write_game(Path(folder))
        subprocess.run([gallop, "build", "--windows", "jeu.gp"], cwd=folder, check=True)
        return found | {"jeu.exe": print_of(Path(folder) / "jeu.exe")}


def write_game(folder):
    (folder / "outils").mkdir(parents=True)
    (folder / "outils/texte.gp").write_text(TEXT)
    (folder / "jeu.gp").write_text(GAME)


def print_of(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def check(name, wanted, got):
    if wanted != got:
        problems.append(name)
        print(f"✗ {name}\n    attendu : {str(wanted)[-700:]!r}\n    obtenu  : {str(got)[-700:]!r}")


class Lab:
    def __init__(self, wanted, gallop, exe, folder):
        self.wanted, self.exe, self.folder = wanted, exe, folder
        (folder / "provisoire").mkdir()
        if ON_WINDOWS:
            self.script = exe
            # De git, seulement ce que son installateur ajoute d'habitude. Le reste, comme « sh », tout le monde ne l'a pas.
            seen_by_all = [p for p in os.environ["PATH"].split(";") if "\\git\\" not in p.lower() or p.lower().rstrip("\\").endswith("\\cmd")]
            self.env = dict(os.environ) | {"PATH": ";".join(seen_by_all)} | {"NO_COLOR": "1", "TEMP": str(folder / "provisoire"), "TMP": str(folder / "provisoire")}
            return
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
            code = subprocess.run([*map(str, command)], cwd=where or self.folder, env=self.env, stdin=subprocess.DEVNULL, stdout=out, stderr=err, timeout=240).returncode
            out.seek(0), err.seek(0)
            return code, out.read().decode(errors="replace"), err.read().decode(errors="replace")

    def wine(self, *args, where=None):
        return self.run(self.script, *args, where=where)


def itself(lab):
    folder = lab.exe.parent         # avec « compiler », d'où il vient : voir le Makefile
    jobs = [lambda: lab.wine("build", "compiler/gallop.gp", "-o", seen(lab.folder / "encore.exe"), where=folder), lambda: lab.wine("test", "compiler/tests.gp", where=folder)]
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
        if any(s in a_plat(err) for s in SKIPPED):
            return False
        wanted = path.with_suffix(".out").read_text()
        if path.stem == "echecs":       # ses deux derniers échecs viennent de signaux, que Windows n'a pas
            wanted, out = wanted.split("  ✗ un arrêt brutal")[0], out.split("  ✓ un arrêt brutal")[0]
        file = path.with_suffix(".err")
        check(name, (wanted, file.read_text() if file.exists() else ""), (out, err))
        return True
    return compared(lab, "essais", one)


def dlls(lab):
    """Des programmes et leurs DLL, tirés au hasard et préparés par « make build/windows/dll ». Celle d'un programme est à côté de son fichier."""
    sources = sorted((lab.exe.parent / "dll").glob("*.gp"))
    if not sources:
        sys.exit("il manque les DLL d'essai : « make build/windows/dll »")

    def one(path):
        check(f"dll/{path.name}", (0, path.with_suffix(".out").read_text(), ""), lab.wine("run", seen(path)))
    with ThreadPoolExecutor(6) as pool:
        list(pool.map(one, sources))
    alone = lab.folder / "seule"
    alone.mkdir()
    shutil.copy(sources[0], alone)
    code, out, err = lab.wine("run", seen(alone / sources[0].name))
    check("sans sa DLL", (101, "", f"Je ne trouve pas « hasard{sources[0].stem}.dll ». Solution : mets ce fichier dans le même dossier que le programme."),
          (code, out, a_plat(err).split(" : ", 1)[-1].strip()))
    # Un moteur de jeu apporte la sienne : un jeu qui s'en sert n'a pas à la recopier.
    for name, needs in ("moteur", ""), ("jeu", '[packages]\nmoteur = { path = "../moteur" }\n'):
        (lab.folder / name).mkdir()
        (lab.folder / name / "gallop.toml").write_text(f'name = "{name}"\n{needs}')
    (lab.folder / "moteur/moteur.gp").write_text("")
    shutil.copy(sources[0].with_name(f"hasard{sources[0].stem}.dll"), lab.folder / "moteur")
    shutil.copy(sources[0], lab.folder / "jeu/main.gp")
    check("la DLL d'un paquet", (0, sources[0].with_suffix(".out").read_text(), ""), lab.wine("run", where=lab.folder / "jeu"))
    return len(sources)


HEART = """method bat(fichier: string) { for (let n in 1..60) { writeFile(fichier, "${n}"); sleep(0.05); } }
method main(args: string[]) {
    if (args.length == 0) { bat("seul"); return; }
    let _ = start(() => runProgram(args[0], []));       // un autre programme, qui n'a pas à finir avec celui-ci
    while (readFile("seul") == null) { sleep(0.02); }
    exit(0);
}
test "bat" { bat("essai"); }
"""


def endings(lab):
    """Comment finit le programme que lance gallop : arrêté par Windows, tué avec gallop, ou de lui-même."""
    stops(lab)
    place = lab.folder / "ensemble"
    place.mkdir()
    (place / "coeur.gp").write_text(HEART)
    check("fabrique le cœur", (0, "", ""), lab.wine("build", "coeur.gp", "-o", "coeur.exe", where=place))

    def beats(name):
        """Écrit-il encore ? Il le fait vingt fois par seconde, pendant trois secondes au moins."""
        before = (place / name).read_text()
        time.sleep(0.5)
        return before != (place / name).read_text()

    for command, name in ("run", "seul"), ("test", "essai"):
        p = subprocess.Popen([str(lab.script), command, "coeur.gp"], cwd=place, env=lab.env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        end = time.time() + 60
        while not (place / name).exists() and time.time() < end: time.sleep(0.02)
        p.kill()
        p.wait()
        time.sleep(0.3)
        check(f"tuer « gallop {command} » arrête tout", False, beats(name))
    (place / "seul").unlink()
    check("ce qu'ouvre un programme lui survit", ((0, "", ""), True), (lab.wine("run", "coeur.gp", seen(place / "coeur.exe"), where=place), beats("seul")))
    end = time.time() + 20
    while (place / "seul").read_text() != "60" and time.time() < end: time.sleep(0.1)       # il finit, et rend son dossier
    time.sleep(0.5)
    return 11


def stops(lab):
    """Une DLL peut arrêter le programme, ou Windows le tuer, sans qu'il ait pu dire pourquoi : « gallop run » le dit à sa place. Un code qu'il a choisi ne veut rien dire."""
    source = lab.folder / "arret.gp"
    source.write_text('extern "kernel32.dll" { method ExitProcess(code: uint32); }\nmethod main(args: string[]) { ExitProcess(args[0].toInt()!); }\n')

    def one(job):
        code, ending, why = job
        said = f"Erreur, gallop : Le programme s'est arrêté d'un coup : {why}" if why else ""
        got = lab.wine("run", seen(source), code)
        check(f"arrêt 0x{code:X}", (ending, "", said), (*got[:2], a_plat(got[2]).split(" Pourquoi : ")[0].strip()))
    with ThreadPoolExecutor(6) as pool:
        list(pool.map(one, [(0xC0000374, 134, "sa mémoire est abîmée."), (0xC0000005, 139, "il a touché à une mémoire interdite."), (0xC0000095, 136, "il a fait un calcul impossible."),
                            (0xC0000100, 134, "Windows l'a arrêté, avec le code 0xC0000100."), (0xC000013A, 130, ""), (0xFFFFFFFF, 255, ""), (139, 139, ""), (7, 7, "")]))


def errors(lab):
    def one(path):
        name = f"erreurs/{path.name}"
        if path.stem == "so_noms" or ON_WINDOWS and path.stem in LINUX:
            return False
        check(name, tuple(lab.wanted[name]), lab.wine("check", name, where=ROOT / "tests"))
        return True
    return compared(lab, "erreurs", one)


def flat(answer):
    """La même réponse, où chaque message tient sur une ligne."""
    return *answer[:2], a_plat(answer[2])


def paths(lab):
    folder = lab.folder / "Mes jeux"
    write_game(folder)
    (folder / "casse.gp").write_text("import Outils.texte;\nmethod main() { }\n")
    (folder / "pile.gp").write_text('method(int) f(n: int) { return f(n + 1) + 1; }\nmethod main() { println("avant"); println("${f(0)}"); }\n')
    (folder / "faute.gp").write_text("method main() { let t = [1]; println(\"${t[3]}\"); }\n")
    said = lambda *args: (len(args), f"ÉTÉ 😀 {json.dumps(args, ensure_ascii=False)}\n", "à côté\n")
    drive = seen(folder).replace("/", "\\")
    check("run : jeu.gp", said(), lab.wine("run", "jeu.gp", where=folder))
    check("run : un chemin de Windows", said("a b", 'c"d', "é\\"), lab.wine("run", "Mes jeux\\jeu.gp", "a b", 'c"d', "é\\"))
    check("run : un disque", said("x"), lab.wine("run", drive + "\\jeu.gp", "x"))
    check("run : sa lettre en minuscule", said(), lab.wine("run", drive[0].lower() + drive[1:] + "\\jeu.gp"))
    check("test : un disque", (0, f"{seen(folder)}/outils/texte.gp\n  ✓ crie\n1 test réussi\n", ""), lab.wine("test", drive + "\\jeu.gp"))
    check("check : les majuscules", (1, "", "Erreur, casse.gp:1:8 : Je ne trouve pas le fichier « Outils/texte.gp ». Pourquoi : il s'appelle « outils/texte.gp », et les majuscules comptent. Solution : écris « import outils.texte; ».\n\n1 erreur\n"), flat(lab.wine("check", "casse.gp", where=folder)))
    check("build", (0, "", ""), lab.wine("build", "jeu.gp", where=folder))
    check("build : lancé", said("1", "2"), lab.run(*WINE, folder / "jeu.exe", "1", "2", where=folder))
    check("build -o sans .exe", (0, "", ""), lab.wine("build", "jeu.gp", "-o", "outils\\autre", where=folder))
    check("build -o sans .exe : lancé", said(), lab.run(*WINE, folder / "outils/autre.exe", where=folder))
    check("build -o : un dossier absent", (1, "", "Erreur, gallop : Je n'arrive pas à écrire « rien/jeu.exe » : le dossier « rien/ » n'existe pas.\n"),
          flat(lab.wine("build", "jeu.gp", "-o", "rien\\jeu.exe", where=folder)))
    check("le même que fait Linux", lab.wanted["jeu.exe"], print_of(folder / "jeu.exe"))
    code, out, err = flat(lab.wine("run", "pile.gp", where=folder))
    check("run : récursion sans fin", (101, "avant\n", "Erreur, pile.gp:1:32 : « f » s'appelle elle-même trop de fois : il n'y a plus de place pour un appel de plus. Solution : prévois un cas où elle répond sans s'appeler, ou fais-en une boucle.\n"), (code, out, err))
    check("run : une faute", (101, "", "Erreur, faute.gp:1:41 : La place 3 n'existe pas : le tableau n'a qu'un élément, à la place 0.\n"), flat(lab.wine("run", "faute.gp", where=folder)))
    check("aide", (0, [], ""), (lambda c, o, e: (c, [w for w in ("--windows", "--debug", "gdb", "GALLOP_CC") if w in o], e))(*lab.wine("--help")))
    check("debug", (1, "", "Erreur, gallop : Je n'arrive pas à joindre l'éditeur : il devait attendre sur le port 1.\n"), flat(lab.wine("debug", "--editor", "1", "jeu.gp", where=folder)))
    check("run : introuvable", (1, "", "Erreur, gallop : Je ne trouve pas le fichier « rien/a.gp ».\n"), flat(lab.wine("run", "rien\\a.gp", where=folder)))
    prefix = Path(os.environ.get("WINEPREFIX", Path.home() / ".wine"))
    left = [*((lab.folder / "provisoire").iterdir() if ON_WINDOWS else prefix.glob("drive_c/users/*/AppData/Local/Temp/gallop*"))]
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


def from_outside(tests, package):
    """Les tests d'un paquet, écrits comme ceux d'un programme qui s'en sert."""
    return re.sub(r"^import (\w+);", lambda m: m[0] if m[1] == package else f"import {package}.{m[1]};", tests, flags=re.M)


def libraries(lab):
    """Ajoute chaque paquet du registre à un projet vide, et lance ses tests. Ceux qui appellent une bibliothèque du C ne servent que sous Linux."""
    code, out, err = lab.wine("search")
    check("search", (0, ""), (code, err))
    names = [line.split(" ")[0] for line in out.split("\n\n")[0].splitlines()]
    check("search : des paquets", True, len(names) > 1)
    lab.env |= {"SDL_VIDEO_DRIVER": "dummy", "SDL_AUDIO_DRIVER": "dummy"}

    def one(name):
        place = lab.folder / "bibliothèques" / name
        place.mkdir(parents=True)
        lab.wine("new", "essai", where=place)
        added = lab.wine("add", name, where=place / "essai")
        word = name.replace("-", "_")
        check(f"add {name}", (0, True, False), (added[0], added[1].startswith(f"{word} "), "sécurisé" in added[2]))
        if added[0] != 0:
            print(f"    {added[2]}")
            return False
        code, out, err = lab.wine("test", "--leak-check", where=place / "essai/packages" / word)
        if any(s in a_plat(err) for s in SKIPPED):
            return False
        # Le pilote de cet ordinateur est plus ancien que le paquet : un programme s'en sert quand même, tant qu'il n'appelle pas ce qui manque.
        if "n'existe pas dans" in a_plat(err):
            tests = (place / "essai/packages" / word / "tests.gp").read_text(encoding="utf-8")
            (place / "essai/essais.gp").write_text(from_outside(tests, word), encoding="utf-8")
            code, out, err = lab.wine("test", "essais.gp", "--leak-check", where=place / "essai")
        # Windows n'a pas SDL3.dll : elle vient avec un jeu. Sans elle, il reste à voir que le paquet se construit.
        if "Je ne trouve pas « SDL3.dll »." in a_plat(err):
            (place / "essai/vide.gp").write_text(f"import {word};\nmethod main() {{ println(1); }}\n", encoding="utf-8")
            code, out, err = lab.wine("run", "vide.gp", where=place / "essai")
        check(f"test {name}", (0, ""), (code, "" if code == 0 else (out + err)[-1500:]))
        return True
    with ThreadPoolExecutor(3) as pool:
        return sum(pool.map(one, names))


ONLINE = {"bibliothèques": libraries}
PARTS = {"lui-même": itself, "essais": essais, "erreurs": errors, "chemins": paths, "DLL": dlls, "arrêts": endings, "paquets": other("paquets.py"), "éditeur": other("editeur.py", "24")}


def main():
    if len(sys.argv) == 4 and sys.argv[2] == "--ecrire":
        Path(sys.argv[3]).write_text(json.dumps(answers(Path(sys.argv[1]).resolve()), ensure_ascii=False, indent=1))
        return
    if len(sys.argv) < 3 or any(p not in PARTS | ONLINE for p in sys.argv[3:]):
        sys.exit(__doc__)
    if not runs_windows():
        return skipped("commande_windows : sautée, Wine n'est pas installé")
    with tempfile.TemporaryDirectory(prefix="gallop-commande-", dir=os.environ.get("TMPDIR")) as name:
        folder = Path(name).resolve()
        (folder / "outils").mkdir()
        first = Path(sys.argv[1]).resolve()
        wanted = json.loads(first.read_text()) if first.suffix == ".json" else answers(first)
        lab = Lab(wanted, first, Path(sys.argv[2]).resolve(), folder)
        for part in sys.argv[3:] or PARTS:
            before = len(problems)
            amount = (PARTS | ONLINE)[part](lab)
            print(f"{part} : {amount if amount > 1 else 'bien' if len(problems) == before else 'des écarts'}" + (f", {len(problems) - before} écarts" if len(problems) > before else ""))
    sys.exit(1 if problems else 0)


main()
