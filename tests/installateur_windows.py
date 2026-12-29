#!/usr/bin/env python3
"""L'installateur de « make windows-installer », lancé par Wine ou par un vrai Windows : il installe Gallop, puis rend Windows comme il l'a trouvé.

  python3 tests/installateur_windows.py dist/gallop-0.2.0-windows-x86_64-setup.exe [ici] [ailleurs] [options]

Il change les réglages de l'utilisateur de Windows. Sous Linux, il faut Wine, ou une commande qui le remplace, donnée par WINE, et un WINEPREFIX
jetable. Un vrai Windows doit l'être aussi, et ORDINATEUR_JETABLE=1 le dit ; « ailleurs », où quelqu'un répond au clavier, n'est vérifié qu'avec Wine.
"""
import os, re, select, shutil, subprocess, sys, tempfile, time, zipfile
from pathlib import Path

from systeme import ON_WINDOWS, WINE, refused, seen

if not ON_WINDOWS:
    import pty, tty

ROOT = Path(__file__).resolve().parent.parent
SETUP = Path(sys.argv[1]).resolve()
VERSION = SETUP.name.split("-")[1]      # gallop-0.2.0-windows-x86_64-setup.exe
APPLICATION = r"HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\Gallop"
FAKE_CODE = '@echo off\r\necho %* >> "%JOURNAL%"\r\necho bavardage\r\nif exist "%JOURNAL%.refus" exit /b 1\r\n'
count, problems = 0, []


def check(name, wanted, got):
    global count
    count += 1
    if wanted != got:
        problems.append(name)
        print(f"✗ {name}\n    attendu : {str(wanted)[-900:]!r}\n    obtenu  : {str(got)[-900:]!r}")


def text(said):
    """Gallop écrit en UTF-8 ; « reg », dans l'alphabet des vieux programmes de Windows."""
    try:
        return said.decode().replace("\r", "")
    except UnicodeDecodeError:
        return said.decode("cp850", errors="replace").replace("\r", "")


class Windows:
    def __init__(self, tools):
        self.journal = tools / "journal.txt"
        self.env = {k: v for k, v in os.environ.items() if k != "TMPDIR"} | {"JOURNAL": seen(self.journal).replace("/", "\\")}
        self.drive = Path("C:/") if ON_WINDOWS else Path(os.environ["WINEPREFIX"]) / "drive_c"
        self.home = Path(self.run("cmd", "/c", "echo %LOCALAPPDATA%")[1].strip().replace("\\", "/").replace("C:/", f"{self.drive.as_posix().rstrip('/')}/"))
        self.tools = seen(tools)

    def run(self, *command, path=""):
        env = self.env | ({"PATH": path.replace("/", "\\") + ";" + os.environ["PATH"]} if ON_WINDOWS else {"WINEPATH": path})
        with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
            code = subprocess.run([*WINE, *map(str, command)], env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=err, timeout=50, cwd=ROOT).returncode
            out.seek(0), err.seek(0)
            return code, text(out.read()), text(err.read())

    def setup(self, *args, **more):
        return self.run(SETUP, *args, **more)

    def talk(self, answer, *command, path=""):
        """De même, avec quelqu'un au clavier, qui répond à la question. Renvoie le code, et ce qui s'affiche."""
        child, screen = pty.fork()
        if child == 0:
            os.execvpe(WINE[0], [*WINE, *map(str, command)], self.env | {"WINEPATH": path, "TERM": "xterm"})
        tty.setraw(screen)                          # Entrée reste Entrée, même avant que Wine ne règle ce terminal
        said, answered, end = b"", 0, time.time() + 25
        while time.time() < end:
            if not select.select([screen], [], [], 0.5)[0]:
                continue
            try:
                part = os.read(screen, 65536)
            except OSError:                         # fini
                break
            said += part
            if answered == 0 and b"[O/n]" in said:
                os.write(screen, answer.encode() + b"\r")
                answered = 1
            if answered == 1 and "pour fermer".encode() in said:
                os.write(screen, b"\r")
                answered = 2
        else:
            os.kill(child, 9)
        code = os.waitstatus_to_exitcode(os.waitpid(child, 0)[1])
        os.close(screen)
        return code, re.sub(r"\x1b\[[0-9;?]*[a-zA-Z]|\x1b\][^\x07]*\x07|\r", "", said.decode(errors="replace"))

    def setting(self, key, name):
        """Le genre et la valeur d'un réglage, ou None."""
        code, out, _ = self.run("reg", "query", key, "/v", name)
        line = next((l for l in out.splitlines() if l.strip().lower().startswith(name.lower() + " ")), None)
        return line and tuple(line.split(None, 2)[1:])

    def state(self):
        """Tous les fichiers du disque et les réglages que l'installateur touche ; pas le dossier provisoire, que Windows vide lui-même."""
        # Un vrai disque en a trop : seuls comptent alors les endroits où Gallop pourrait écrire.
        places = [self.home / "Programs", Path(os.environ["APPDATA"]) / "Microsoft/Windows/Start Menu"] if ON_WINDOWS else [self.drive]
        files = sorted(p.relative_to(self.drive).as_posix() for place in places for p in place.rglob("*") if "/Temp/" not in str(p) and "/windows/" not in str(p))
        return files, self.setting(r"HKCU\Environment", "Path"), self.setting(APPLICATION, "DisplayName")


def here(w, tools):
    PATH = ("REG_EXPAND_SZ", r"%USERPROFILE%\bin;D:\Mes outils")
    w.run("reg", "add", r"HKCU\Environment", "/v", "Path", "/t", PATH[0], "/d", PATH[1], "/f")
    before = w.state()
    folder = w.home / "Programs/Gallop"
    ours = "C:" + str(folder.relative_to(w.drive).as_posix()).join(["/", ""]).replace("/", "\\")

    # Sans rien installer.
    check("--help", (0, True), (lambda r: (r[0], "--no-vscode" in r[1]))(w.setup("--help")))
    check("option inconnue", 1, w.setup("--truc")[0])
    check("chemin incomplet", 1, w.setup("--yes", "--prefix", "outils")[0])
    check("personne au clavier", (1, True), (lambda r: (r[0], "ajoutez --yes" in r[2]))(w.setup()))
    check("rien n'a changé", before, w.state())

    # Une première fois.
    code, out, err = w.setup("--yes", path=w.tools)
    check("installe", (0, ""), (code, err))
    check("ce qu'il dit", ["la commande gallop", "connu des terminaux", "l'extension de VS Code", "un premier programme"],
          [t for t in ["la commande gallop", "connu des terminaux", "l'extension de VS Code", "un premier programme"] if any("✓" in l and t in l for l in out.splitlines())])
    check("rien de VS Code ne s'affiche", False, "bavardage" in out)
    with zipfile.ZipFile(ROOT / f"dist/gallop-{VERSION}-windows-x86_64.zip") as z:
        wanted = {n.removeprefix("gallop/"): z.read(n) for n in z.namelist() if not n.endswith("/") and not n.endswith("LISEZMOI.txt")}
    files = lambda: {p.relative_to(folder).as_posix(): p.read_bytes() for p in folder.rglob("*") if p.is_file() and p.name not in ("installed.json", "uninstall.exe")}
    check("les fichiers", True, wanted == files())
    check("Path", (PATH[0], PATH[1] + ";" + ours), w.setting(r"HKCU\Environment", "Path"))
    check("la liste des applications", [("REG_SZ", "Gallop"), ("REG_SZ", VERSION), ("REG_SZ", f'"{ours}\\uninstall.exe"')],
          [w.setting(APPLICATION, n) for n in ("DisplayName", "DisplayVersion", "UninstallString")])
    check("sa taille", True, 5000 < int(w.setting(APPLICATION, "EstimatedSize")[1], 16) < 12000)
    check("l'extension", True, "--install-extension" in w.journal.read_text() and "gallop.vsix" in w.journal.read_text())
    check("gallop répond", (0, f"Gallop {VERSION}\n"), w.run("cmd", "/c", "gallop --version", path=ours)[:2])
    code, out, err = w.run(folder / "gallop.exe", "test", "build/installer/windows/place.gp")
    check("ses propres essais", "bien", "bien" if code == 0 and "✗" not in out and "✓" in out else (code, out, err))

    # À nouveau, pendant que gallop.exe sert à un éditeur ; un fichier de trop, et un autre écrit par l'utilisateur.
    (folder / "docs/mes notes.txt").write_text("à garder")
    editor = subprocess.Popen([*WINE, str(folder / "gallop.exe"), "lsp"], env=w.env, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(2)
    notes = folder / "installed.json"
    notes.write_text(notes.read_text().replace('"files": [', '"files": ["vieux/a.txt",', 1))
    (folder / "vieux").mkdir()
    (folder / "vieux/a.txt").write_text("a")
    code, out, err = w.setup("--yes", path=w.tools + ";" + ours)
    check("installe à nouveau", (0, "", True), (code, err, "un premier programme" in out))
    check("l'éditeur n'a pas été dérangé", None, editor.poll())
    check("Path n'a pas changé", (PATH[0], PATH[1] + ";" + ours), w.setting(r"HKCU\Environment", "Path"))
    check("ce qui était en trop est parti", (False, True), ((folder / "vieux").exists(), wanted | {"docs/mes notes.txt": "à garder".encode()} == files()))

    # Un autre gallop, trouvé avant celui-ci.
    shutil.copy(folder / "gallop.exe", tools / "gallop.exe")
    check("un autre gallop", True, "un autre gallop passe avant" in w.setup("--yes", "--no-vscode", path=w.tools)[1])

    # Le retirer, pendant qu'il sert encore.
    check("retirer, sans clavier", 1, w.run(folder / "uninstall.exe")[0])
    code, out, err = w.run(folder / "uninstall.exe", "--yes", path=w.tools)
    check("retire", (0, "", True, True), (code, err, "est retiré" in out, "Il y reste des fichiers" in out))
    check("l'extension aussi", True, "--uninstall-extension gallop.gallop" in w.journal.read_text())
    check("ce que l'utilisateur a écrit reste", ["docs", "docs/mes notes.txt"], sorted(p.relative_to(folder).as_posix() for p in folder.rglob("*")))
    editor.stdin.close()
    editor.wait(20)
    shutil.rmtree(folder)
    if ("AppData/Local/Programs") not in str(before[0]) and not ON_WINDOWS:
        folder.parent.rmdir()
    check("tout est comme avant", before, w.state())


# Dans un autre dossier, sans Path au départ, et avec quelqu'un au clavier.
def elsewhere(w, tools):
    w.run("reg", "delete", r"HKCU\Environment", "/v", "Path", "/f")
    empty = w.state()
    other = w.drive / "Été à la mer/le jeu"
    check("répondre non", (0, True), (lambda r: (r[0], "Rien n'a été installé" in r[1]))(w.talk("n", SETUP, r"--prefix=c:\Été à la mer\le jeu")))
    check("rien n'a changé après non", empty, w.state())
    (tools / "journal.txt.refus").write_text("")
    code, out = w.talk("", SETUP, r"--prefix=c:\Été à la mer\le jeu", path=w.tools)
    check("installe ailleurs", (0, True, True), (code, "a refusé l'extension" in out, "un premier programme" in out))
    check("un nouveau Path", ("REG_EXPAND_SZ", r"C:\Été à la mer\le jeu"), w.setting(r"HKCU\Environment", "Path"))
    check("retire d'ailleurs", 0, w.talk("o", other / "uninstall.exe")[0])
    check("tout est comme avant, ailleurs", empty, w.state())


def options(w, tools):
    w.run("reg", "delete", r"HKCU\Environment", "/v", "Path", "/f")
    # Un dossier qui contient autre chose.
    (w.drive / "photos").mkdir()
    (w.drive / "photos/plage.jpg").write_text("la mer")
    check("un dossier occupé", (1, True, ["plage.jpg"]), (lambda r: (r[0], "déjà autre chose" in r[2], [p.name for p in (w.drive / "photos").iterdir()]))(w.setup("--yes", r"--prefix=C:\photos")))
    check("sans Path ni VS Code", (0, None), (w.setup("--yes", "--no-path", "--no-vscode", r"--prefix=C:\neuf")[0], w.setting(r"HKCU\Environment", "Path")))
    check("et on le retire", 0, w.run(w.drive / "neuf/uninstall.exe", "--yes")[0])
    check("il ne reste rien", False, (w.drive / "neuf").exists())


def main():
    check("Windows accepte l'installateur", None, refused(SETUP))
    parts = {"ici": here, "ailleurs": elsewhere, "options": options}
    if ON_WINDOWS:
        if not os.environ.get("ORDINATEUR_JETABLE"):
            sys.exit("cet essai change les réglages de cet ordinateur : ORDINATEUR_JETABLE=1 si cela ne fait rien")
        del parts["ailleurs"]
    for name in sys.argv[2:] or parts:
        tools = Path(tempfile.mkdtemp())
        (tools / "code.cmd").write_text(FAKE_CODE)
        parts[name](Windows(tools), tools)
        shutil.rmtree(tools)
    print(f"installateur pour Windows : {count - len(problems)}/{count}")
    return 1 if problems else 0


sys.exit(main())
