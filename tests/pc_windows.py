#!/usr/bin/env python3
"""Tout ce que l'on peut vérifier de Gallop sur un vrai PC sous Windows, d'un seul coup : les essais automatiques, puis une fenêtre qui pose des
questions sur ce que seule une personne peut voir ou entendre. Le résultat est dans rapport.txt.

  essais.cmd                  tout ; c'est lui qui trouve Python, dans l'archive de « make windows-tests »
  essais.cmd automatiques     sans les questions
  essais.cmd questions [N]    seulement les questions, à partir de la Ne

  python tests/pc_windows.py [automatiques | questions [N]] [--rapport FICHIER]     la même chose, depuis le dépôt

Il ne change aucun réglage de Windows : ni l'installateur, ni ce qui demande une autorité de certification inventée ne sont essayés ici. GitHub le
fait sur un ordinateur jetable.
"""
import ctypes, os, platform, re, shutil, subprocess, sys, tempfile, threading, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from systeme import ON_WINDOWS, WINE

ROOT = Path(__file__).resolve().parent.parent
BUILT = ROOT / "build/windows"
GALLOP = str(BUILT / "gallop.exe")
MAKER = GALLOP if ON_WINDOWS else os.environ.get("GALLOP", str(ROOT / "gallop"))       # avec Wine, c'est celui de Linux qui fait les programmes
ANSWERS = str(BUILT / "reponses.json") if ON_WINDOWS else MAKER       # ce que répond la commande de Linux, ou elle-même
MOST = 900          # secondes, pour chacun

# Le nom, ce que l'on lance, et ce qu'il demande.
FIRST = [("les fenêtres", ["fenetre.py", MAKER, "--windows"], None)]       # seul : personne ne doit toucher à rien
SUITES = [
    ("les programmes", ["windows.py", MAKER], None),
    ("les récursions sans fin", ["recursions.py", MAKER, "--windows"], None),
    ("le pas à pas", ["debogueur.py", GALLOP, "--windows", "40"], None),
    ("la commande", ["commande_windows.py", ANSWERS, GALLOP, "lui-même", "essais", "erreurs", "chemins", "DLL", "arrêts"], None),
    ("l'éditeur", ["commande_windows.py", ANSWERS, GALLOP, "éditeur"], None),
    ("les paquets", ["commande_windows.py", ANSWERS, GALLOP, "paquets"], "git"),
    ("les bibliothèques en ligne", ["commande_windows.py", ANSWERS, GALLOP, "bibliothèques"], None),
    ("le réseau", ["reseau.py", MAKER, "--windows"], None),
]
speaking = threading.Lock()


def say(text=""):
    with speaking:
        print(text, flush=True)


def anonymous(text):
    """Le rapport sera montré à quelqu'un d'autre : sans le nom de l'utilisateur, qui est dans ses chemins."""
    home = str(Path.home())
    for known in {home, home.replace("\\", "/"), home.replace("\\", "\\\\")}:
        text = re.sub(re.escape(known), "~", text, flags=re.IGNORECASE)
    return re.sub(r"(?i)((?:[/\\]|%5c)users(?:[/\\]|%5c)+)[^/\\\s\"'%]+", r"\1~", text)


# --- L'ordinateur ---

def asked(*command):
    """Ce que répond cette commande de Windows, ou un texte vide."""
    try:
        done = subprocess.run(command, capture_output=True, timeout=20)
        return done.stdout.decode("utf-8", errors="replace") if done.returncode == 0 else ""
    except (OSError, subprocess.TimeoutExpired):
        return ""


def computer():
    lines = [f"système : {platform.platform()}", f"processeur : {platform.processor()}, {os.cpu_count()} fils"]
    lines.append(f"Python {platform.python_version()}, {asked('git', '--version').strip() or 'pas de git'}")
    if ON_WINDOWS:
        value = lambda key, name: (re.search(rf"{name}\s+REG_\w+\s+(.+)", asked("reg", "query", key, "/v", name)) or ["", "?"])[1].strip()
        kernel = ctypes.windll.kernel32
        lines.append(f"langue : {value('HKCU' + chr(92) + 'Control Panel' + chr(92) + 'International', 'LocaleName')}, "
                     f"alphabets {kernel.GetACP()} et {kernel.GetOEMCP()}, terminal {kernel.GetConsoleOutputCP()}")
        control = {"0x0": "éteint", "0x1": "allumé", "0x2": "en observation"}
        lines.append("contrôle intelligent des applications : "
                     + control.get(value(r"HKLM\SYSTEM\CurrentControlSet\Control\CI\Policy", "VerifiedAndReputablePolicyState"), "absent"))
        push = BUILT / "pousse.exe"
        if push.exists():
            lines.append(f"écran agrandi à {int(asked(str(push)).strip() or 96) * 100 // 96} %")
    return lines


# --- Les essais ---

def stop(process):
    """Avec tout ce qu'il a lancé."""
    if ON_WINDOWS:
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(process.pid)], capture_output=True)
    else:
        process.kill()


def attempt(suite):
    """Son nom, s'il a réussi (None : pas fait), une phrase, et tout ce qu'il a dit."""
    name, args, need = suite
    if need and not shutil.which(need):
        say(f"  – {name} : pas fait, il manque {need}")
        return name, None, f"pas fait, il manque {need}", ""
    env = os.environ | {"PYTHONUTF8": "1", "POUSSE_EXE": str(BUILT / "pousse.exe"), "NO_COLOR": "1"}
    start = time.monotonic()
    with tempfile.TemporaryFile() as out:
        process = subprocess.Popen([sys.executable, str(ROOT / "tests" / args[0]), *args[1:]], cwd=ROOT, env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=subprocess.STDOUT)
        try:
            code = process.wait(timeout=MOST)
        except subprocess.TimeoutExpired:
            stop(process)
            code = f"arrêté après {MOST} s"
        except KeyboardInterrupt:
            stop(process)
            raise
        out.seek(0)
        said = out.read().decode(errors="replace").replace("\r\n", "\n").strip()
    last = said.splitlines()[-1] if said else "il n'a rien dit"
    line = f"{last} ({time.monotonic() - start:.0f} s)" if code in (0, 1) else f"{last} (code {code}, {time.monotonic() - start:.0f} s)"
    say(f"  {'✓' if code == 0 else '✗'} {name} : {line}")
    return name, code == 0, line, said


def automatic(report):
    lines = computer()
    say("\n".join(lines) + "\n")
    report += lines + [""]
    if not Path(GALLOP).exists():
        sys.exit(f"Il manque {GALLOP} : « make windows-tests » le fabrique.")
    say("1. Les essais automatiques\n\nPendant une ou deux minutes, des fenêtres s'ouvrent et se ferment toutes seules : ne touchez ni à la souris, ni au clavier.\n")
    done = [attempt(s) for s in FIRST]
    say("\nVous pouvez vous servir de l'ordinateur. Les autres prennent quelques minutes.\n"
        "Si Windows demande si un programme peut accéder au réseau, « Annuler » suffit.\n")
    with ThreadPoolExecutor(max(1, min(3, (os.cpu_count() or 2) // 4)) if ON_WINDOWS else 1) as pool:       # Wine n'a qu'un dossier provisoire pour tous
        done += pool.map(attempt, SUITES)
    good = sum(d[1] is True for d in done)
    say(f"\n{good} sur {len(done)} vont bien.")
    report += [f"AUTOMATIQUES : {good} sur {len(done)}", ""] + [f"{'✓' if ok else '–' if ok is None else '✗'} {name} : {line}" for name, ok, line, _ in done]
    for name, ok, _, said in done:
        if ok is False:
            report += ["", f"--- {name} ---", said[-12_000:]]
    return all(d[1] is not False for d in done)


def questions(report, first):
    """La fenêtre, lancée là où est l'installateur : elle en parle, et y crée ses petits fichiers."""
    exe = BUILT / "a-la-main.exe"
    if not exe.exists():
        return say(f"Il manque {exe} : « make windows-tests » le fabrique.")
    say("\n2. Les questions\n\nUne fenêtre s'est ouverte : répondez-y, dans l'ordre que vous voulez.")
    place = ROOT.parent if (ROOT.parent / "LISEZMOI.txt").exists() else ROOT
    with tempfile.TemporaryDirectory() as folder:
        answers = Path(folder) / "reponses.txt"
        code = subprocess.run([*WINE, str(exe), str(answers), str(first)], cwd=place).returncode
        report += ["", answers.read_text(encoding="utf-8").rstrip() if answers.exists() else f"la fenêtre des questions s'est arrêtée : code {code}"]


def main():
    args = sys.argv[1:]
    place = ROOT.parent if (ROOT.parent / "LISEZMOI.txt").exists() else ROOT
    target = place / "rapport.txt"
    if "--rapport" in args:
        at = args.index("--rapport")
        target = Path(args[at + 1])
        del args[at:at + 2]
    if args and args[0] not in ("automatiques", "questions"):
        sys.exit(__doc__)
    report, good = [f"GALLOP SOUS WINDOWS, {time.strftime('%d/%m/%Y à %H:%M')}", ""], True
    try:
        if not args or args[0] == "automatiques":
            good = automatic(report)
        else:
            report += computer()
        if not args or args[0] == "questions":
            questions(report, args[1] if len(args) > 1 else 1)
    except KeyboardInterrupt:
        report += ["", "arrêté au clavier"]
        good = False
    target.write_text(anonymous("\n".join(report)) + "\n", encoding="utf-8")
    say(f"\nTout est écrit dans {target}")
    if good and args[:1] != ["automatiques"]:
        say("Montrez-le à qui s'occupe de Gallop.")
    sys.exit(0 if good else 1)


main()
