"""Ce que partagent les essais écrits en Python, pour marcher sous Linux, sous Linux avec Wine, et sur un vrai Windows.

  WINE=...            la commande qui remplace Wine
  TOUT_VERIFIER=1     un essai qui se passerait d'un outil absent échoue, plutôt que de le dire et de continuer ; GitHub se sert de ce réglage
"""
import ctypes
import os
import shlex
import shutil
import sys
from pathlib import Path
from urllib.parse import quote, unquote

ON_WINDOWS = os.name == "nt"
WINE = [] if ON_WINDOWS else shlex.split(os.environ.get("WINE", "wine"))
DISK = "" if ON_WINDOWS else "Z:"       # le disque de Linux, vu de Wine

if ON_WINDOWS:
    if not sys.flags.utf8_mode:
        sys.exit("sous Windows, ces essais se lancent avec le réglage PYTHONUTF8=1")
    write_text = Path.write_text
    Path.write_text = lambda self, text, encoding=None, errors=None, newline="\n": write_text(self, text, encoding, errors, newline)


def runs_windows():
    """Peut-on lancer ici un programme fait pour Windows ?"""
    return ON_WINDOWS or shutil.which(WINE[0]) is not None


def seen(path):
    """Le chemin de ce fichier, comme Gallop l'écrit sous Windows : « C:/jeux/a.gp »."""
    return DISK + Path(path).as_posix()


def skipped(why):
    """Une partie des essais n'a pas lieu, et voici pourquoi."""
    print(why, flush=True)
    if os.environ.get("TOUT_VERIFIER"):
        sys.exit("TOUT_VERIFIER : rien ne doit être sauté")


def memory(process):
    """La mémoire de ce programme, en Ko : celle qu'il a, et le plus qu'il ait eu."""
    if not ON_WINDOWS:
        lines = Path(f"/proc/{process.pid}/status").read_text().splitlines()
        found = {line.split(":")[0]: int(line.split()[1]) for line in lines if line.startswith(("VmRSS:", "VmHWM:"))}
        return found["VmRSS"], found["VmHWM"]
    sizes = (ctypes.c_size_t * 10)()        # PROCESS_MEMORY_COUNTERS : deux nombres de 32 bits, puis le plus haut et l'actuel
    sizes[0] = ctypes.sizeof(ctypes.c_size_t) * 9
    ask = ctypes.windll.kernel32.K32GetProcessMemoryInfo
    ask.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32]
    if not ask(int(process._handle), sizes, sizes[0]):
        raise ctypes.WinError()
    return sizes[2] // 1024, sizes[1] // 1024


def uri_of(path, for_windows=False):
    """L'adresse d'un fichier dans un éditeur : « file:///c%3A/jeux/a.gp » sous Windows, comme l'écrit VS Code."""
    path = Path(path).as_posix()
    if ON_WINDOWS:
        return f"file:///{path[0].lower()}%3A{quote(path[2:])}"
    return ("file:///z%3A" if for_windows else "file://") + quote(path)


def path_of(uri, for_windows=False):
    """L'inverse."""
    start = "file:///" if ON_WINDOWS else "file:///z%3A" if for_windows else "file://"
    assert uri.startswith(start), uri
    return Path(unquote(uri[len(start):]))
