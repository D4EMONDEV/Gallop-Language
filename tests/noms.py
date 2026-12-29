#!/usr/bin/env python3
"""La recherche des noms de runtime/engine/network/names.gp, face à deux faux serveurs de noms, bien élevés ou non.

usage : tests/noms.py ./gallop [nombre de réponses abîmées]

Tout se passe dans un réseau à part, que bwrap crée pour l'occasion : rien ne sort de cet ordinateur, ni n'y change quoi que ce soit.
"""
import os
import random
import re
import shutil
import socket
import socketserver
import struct
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

from systeme import skipped

ROOT = Path(__file__).resolve().parent.parent
A, CNAME, AAAA = 1, 5, 28
HOSTS = """127.0.0.1 localhost
127.0.0.2\tMaison  autre # commentaire nulle-part
::1 six
# 127.0.0.9 efface
127.0.0.3 double
::1 double
pas-une-adresse faux
"""
RESOLV = """# commentaire
nameserver 127.0.0.53:5300
nameserver 127.0.0.54:5300
search maison bureau.fr
options timeout:1 attempts:2 edns0
"""


def name_bytes(name):
    return b"".join(bytes([len(p)]) + p.encode() for p in name.split(".")) + b"\0"


def record(name, kind, data):
    return name + struct.pack(">HHIH", kind, 1, 60, len(data)) + data


def address(text):
    return record(b"\xc0\x0c", AAAA if ":" in text else A, socket.inet_pton(socket.AF_INET6 if ":" in text else socket.AF_INET, text))


# Les adresses de chaque nom.
KNOWN = {
    "simple.essai": ["127.0.0.1"], "deux.essai": ["127.0.0.1", "::1"], "six.essai": ["::1"], "court.maison": ["127.0.0.4"], "long.bureau.fr": ["127.0.0.5"],
    "point": ["127.0.0.6"], "plusieurs.essai": ["127.0.0.77", "127.0.0.1"], "vide.essai": [], "lent.essai": ["127.0.0.1"], "panne.essai": ["127.0.0.1"],
    "faux-numero.essai": ["127.0.0.1"], "autre-question.essai": ["127.0.0.1"], "majuscules.essai": ["127.0.0.1"], "sans-six.essai": ["127.0.0.1"],
    "tronque.essai": ["127.0.0.1"], "alias.essai": ["127.0.0.7"], "refus-deux.essai": [], "muet.essai": [], "octets.essai": ["127.0.0.1"], "abime.essai": ["127.0.0.1"],
    "x" * 63 + ".essai": ["127.0.0.8"], "nom_bizarre-1.essai": ["127.0.0.9"], "tronque-muet.essai": ["127.0.0.1"], "boucle.essai": [],
}
ANSWERS = {
    "localhost": "127.0.0.1", "maison": "127.0.0.2", "AUTRE": "127.0.0.2", "six": "::1", "double": "::1", "nulle-part": "adresse inconnue : nulle-part",
    "efface": "adresse inconnue : efface", "faux": "adresse inconnue : faux", "un.localhost": "::1",
    "simple.essai": "127.0.0.1", "SIMPLE.Essai": "127.0.0.1", "simple.essai.": "127.0.0.1", "deux.essai": "::1", "six.essai": "::1", "court": "127.0.0.4", "long": "127.0.0.5",
    "point": "127.0.0.6", "point.": "127.0.0.6", "plusieurs.essai": "127.0.0.1", "vide.essai": "adresse inconnue : vide.essai", "absent.essai": "adresse inconnue : absent.essai",
    "lent.essai": "127.0.0.1", "panne.essai": "127.0.0.1", "faux-numero.essai": "127.0.0.1", "autre-question.essai": "127.0.0.1", "majuscules.essai": "127.0.0.1",
    "sans-six.essai": "127.0.0.1", "tronque.essai": "127.0.0.1", "alias.essai": "127.0.0.7", "refus-deux.essai": "adresse introuvable, peut-être faute de réseau : refus-deux.essai",
    "muet.essai": "adresse introuvable, peut-être faute de réseau : muet.essai", "octets.essai": "127.0.0.1", "x" * 63 + ".essai": "127.0.0.8",
    "x" * 64 + ".essai": "adresse inconnue : " + "x" * 64 + ".essai", "a..essai": "adresse inconnue : a..essai", "": "adresse inconnue : ",
    "a b.essai": "adresse inconnue : a b.essai", "[::1]": "adresse inconnue : [::1]", "nom_bizarre-1.essai": "127.0.0.9",
    "tronque-muet.essai": "adresse introuvable, peut-être faute de réseau : tronque-muet.essai", "boucle.essai": "adresse introuvable, peut-être faute de réseau : boucle.essai",
    "127.0.0.1": "127.0.0.1", "::1": "::1", "::ffff:127.0.0.1": "127.0.0.1", "0:0:0:0:0:0:0:1": "::1", "::1%lo": "::1", "::1%absente": "adresse inconnue : ::1%absente",
}
# Au plus, en secondes : personne n'attend plus longtemps que ce qu'il faut.
SLOW = {"lent.essai": 1.5, "sans-six.essai": 1.5, "muet.essai": 4.8, "refus-deux.essai": 0.5, "tronque-muet.essai": 4.8, "boucle.essai": 0.5}


def answer(data, is_second, is_tcp):
    """Ce que répond un serveur à cette question : une suite de messages."""
    at, parts = 12, []
    while data[at]:
        parts.append(data[at + 1:at + 1 + data[at]].decode("latin-1"))
        at += data[at] + 1
    name, kind = ".".join(parts).lower(), struct.unpack(">H", data[at + 1:at + 3])[0]
    question = data[12:at + 5]

    def message(error=0, records=(), number=data[:2], asked=question, flags=0x8180):
        return number + struct.pack(">HHHHH", flags | error, 1, len(records), 0, 0) + asked + b"".join(records)

    if name not in KNOWN:
        return [message(3)]
    good = message(0, [address(a) for a in KNOWN[name] if (":" in a) == (kind == AAAA)])
    match name.split(".")[0]:
        case "lent" if not is_second:
            return []
        case "panne" if not is_second:
            return [message(2)]
        case "refus-deux":
            return [message(5)]
        case "muet":
            return []
        case "faux-numero":
            return [message(0, [address("127.0.0.66")], number=bytes([data[0] ^ 1, data[1]])), good]
        case "autre-question":
            return [message(0, [address("127.0.0.66")], asked=question.replace(b"autre", b"AUTRF")), b"", b"x", good]
        case "majuscules":
            return [good.replace(b"majuscules", b"MaJuScUlEs")]
        case "sans-six" if kind == AAAA:
            return []
        case "tronque" | "tronque-muet" if not is_tcp:
            return [message(0, flags=0x8380)]
        case "tronque-muet":
            return []
        case "tronque" if kind == A:
            return [message(0, [record(b"\xc0\x0c", 16, b"\xff" + b"z" * 255)] * 60 + [address("127.0.0.1")])]
        case "alias" if kind == A:
            first = record(b"\xc0\x0c", CNAME, name_bytes("ailleurs.loin"))
            return [message(0, [first, record(name_bytes("AILLEURS.loin"), CNAME, b"\x03bis\xc0\x0c"), record(b"\x03bis\xc0\x0c", A, bytes([127, 0, 0, 7]))])]
        case "boucle":      # un nom qui ne finit pas, des tailles qui dépassent
            return [message(0, [b"\x3f" * 40]), message(0, [record(b"\xc0\x0c", kind, b"")[:-2] + b"\xff\xff"])][:1]
        case "octets" if kind == A:
            return [message(0, [record(b"\xc0\x0c", A, b"\x7f\0\0"), record(b"\xc0\x0c", 99, b""), address("127.0.0.1")])]
        case "abime":
            r = random.Random(data[:2])
            broken = bytearray(good)
            for _ in range(r.randrange(1, 6)):
                broken[r.randrange(2, len(broken))] = r.choice([0, 1, 0x3F, 0x40, 0xC0, 0xFF, r.randrange(256)])
            return [bytes(broken[:r.randrange(len(broken) + 1)]), good]
    return [good]


def serve_names(host, is_second):
    class Udp(socketserver.BaseRequestHandler):
        def handle(self):
            for part in answer(self.request[0], is_second, False):
                self.request[1].sendto(part, self.client_address)

    class Tcp(socketserver.StreamRequestHandler):
        def handle(self):
            size = struct.unpack(">H", self.rfile.read(2))[0]
            for part in answer(self.rfile.read(size), is_second, True):
                whole = struct.pack(">H", len(part)) + part
                try:
                    self.wfile.write(whole[:1])     # en deux fois
                    time.sleep(0.01)
                    self.wfile.write(whole[1:])
                except OSError:
                    return

    for kind, handler in (socketserver.ThreadingUDPServer, Udp), (socketserver.ThreadingTCPServer, Tcp):
        kind.allow_reuse_address = True
        kind.daemon_threads = True
        threading.Thread(target=kind((host, 5300), handler).serve_forever, daemon=True).start()


def inside(program, broken):
    """Dans le réseau à part."""
    serve_names("127.0.0.53", False)
    serve_names("127.0.0.54", True)
    ears = [socket.create_server(("127.0.0.%d" % i, 7000), backlog=1000) for i in range(1, 10)]
    ears.append(socket.create_server(("::1", 7000), family=socket.AF_INET6, backlog=1000))
    failures = 0
    r = subprocess.run([program, *ANSWERS], capture_output=True, text=True, timeout=60)
    lines = r.stdout.split("\n")
    times = {m[1]: float(m[2]) for m in re.finditer(r"^(.*) (\S+)$", r.stderr, re.M)}
    for (name, wanted), got in zip(ANSWERS.items(), lines + [""] * len(ANSWERS)):
        late = times.get(name, 0) > SLOW.get(name, 0.4)
        if got != f"{name} : {wanted}" or late:
            failures += 1
            print(f"ÉCHEC {name!r}\n    attendu : {wanted}\n    obtenu  : {got}, en {times.get(name, -1):.2f} s")
    if r.returncode or "erreur" in r.stderr.lower():
        failures += 1
        print(f"code {r.returncode}\n{r.stderr[-600:]}")
    r = subprocess.run([program] + ["abime.essai"] * broken, capture_output=True, text=True, timeout=100 + broken)
    good = r.stdout.count("abime.essai : 127.0.0.1\n")
    if r.returncode or r.stdout.count("\n") != broken or good < broken // 3:
        failures += 1
        print(f"réponses abîmées : code {r.returncode}, {good} bonnes\n{r.stderr[-600:]}")
    print(f"noms : {len(ANSWERS)} noms et {broken} réponses abîmées, {failures or 'aucun'} échec{'s' if failures > 1 else ''}")
    sys.exit(1 if failures else 0)


def main():
    if sys.argv[1] == "--dedans":
        inside(sys.argv[2], int(sys.argv[3]))
    if not shutil.which("bwrap"):
        skipped("sans la commande bwrap, la recherche des noms n'est pas vérifiée")
        return
    with tempfile.TemporaryDirectory(prefix="gallop-noms-") as name:
        folder = Path(name)
        (folder / "hosts").write_text(HOSTS)
        (folder / "resolv.conf").write_text(RESOLV)
        program = folder / "noms"
        subprocess.run([str(Path(sys.argv[1]).resolve()), "build", "tests/reseau/noms.gp", "-o", str(program)], cwd=ROOT, check=True)
        own = ["--ro-bind", str(folder / "hosts"), "/etc/hosts", "--ro-bind", str(folder / "resolv.conf"), os.path.realpath("/etc/resolv.conf")]
        r = subprocess.run(["bwrap", "--unshare-net", "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc",
                            *own, "--", sys.executable, "-B", __file__, "--dedans", str(program), sys.argv[2] if len(sys.argv) > 2 else "100"], cwd=ROOT)
        sys.exit(r.returncode)


if __name__ == "__main__":
    main()
