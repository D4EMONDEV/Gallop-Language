"""Ce que partagent les essais écrits en Python, pour marcher sous Linux, sous Linux avec Wine, et sur un vrai Windows.

  WINE=...            la commande qui remplace Wine
  TOUT_VERIFIER=1     un essai qui se passerait d'un outil absent échoue, plutôt que de le dire et de continuer ; GitHub se sert de ce réglage
"""
import ctypes
import os
import platform
import shlex
import shutil
import stat
import struct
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

# Ce qui n'existe que sous Linux, et dont ces programmes de tests/ok se servent.
LINUX = {
    "chemin_debut": "la racine", "corbeille": "sh", "dossier_provisoire": "sh", "dossiers": "ln", "dossiers_entiers": "sh", "executable": "sh",
    "heure": "date", "liens_droits_dates": "ln", "octets": "mkfifo", "systeme": "sh", "taches_copies": "/etc", "taches_hasard": "/proc", "taches_programmes": "sh",
}


def runs_windows():
    """Peut-on lancer ici un programme fait pour Windows ?"""
    return ON_WINDOWS or shutil.which(WINE[0]) is not None


def seen(path):
    """Le chemin de ce fichier, comme Gallop l'écrit sous Windows : « C:/jeux/a.gp »."""
    return DISK + Path(path).as_posix()


def previous():
    """Une version précédente de Gallop : celle de bootstrap/ ou, avec un processeur ARM64 où elle ne se lance pas, celle de l'ordinateur."""
    return shutil.which("gallop") if platform.machine() == "aarch64" else str(Path(__file__).resolve().parent.parent / "bootstrap/gallop")


def skipped(why):
    """Une partie des essais n'a pas lieu, et voici pourquoi."""
    print(why, flush=True)
    if os.environ.get("TOUT_VERIFIER"):
        sys.exit("TOUT_VERIFIER : rien ne doit être sauté")


def remove(folder):
    """Efface ce dossier, même s'il contient un dépôt git : sous Windows, ses fichiers sont protégés contre l'écriture."""
    def insist(ask, path, _):
        os.chmod(path, stat.S_IWRITE)
        ask(path)
    shutil.rmtree(folder, onexc=insist)


def refused(exe):
    """Ce que Windows reprocherait à l'en-tête de cet exécutable, ou None. Wine, moins exigeant, lancerait quand même le programme."""
    data = Path(exe).read_bytes()
    number = lambda at, size=4: int.from_bytes(data[at:at + size], "little")
    head = number(60)
    page, unit, whole, start = number(head + 56), number(head + 60), number(head + 80), number(head + 84)
    up = lambda n: (n + page - 1) // page * page
    wanted = up(start)
    for i in range(number(head + 6, 2)):
        part = head + 24 + number(head + 20, 2) + 40 * i
        name = data[part:part + 8].rstrip(b"\0").decode()
        memory, address, size, place = struct.unpack_from("<4I", data, part + 8)
        if address != wanted:
            return f"la partie {name} commence à {address:#x} au lieu de {wanted:#x}"
        if size % unit or place % unit:
            return f"la partie {name} n'est pas faite de blocs entiers"
        if size and place + size > len(data):
            return f"la partie {name} dépasse la fin du fichier de {place + size - len(data)} octets"
        wanted = up(address + (memory or size))
    return None if whole == wanted else f"il annonce {whole:#x} octets de mémoire au lieu de {wanted:#x}"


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
