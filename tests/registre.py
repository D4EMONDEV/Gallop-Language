#!/usr/bin/env python3
"""Le registre des paquets, applications/registre, face à la vraie commande gallop, et à des visiteurs mal élevés.

usage : tests/registre.py ./gallop [--debug]

Tout se passe sur cet ordinateur, dans un dossier provisoire. La première fois, les paquets dont le registre se sert sont téléchargés.
"""
import hashlib
import http.client
import io
import json
import os
import re
import shutil
import signal
import socket
import sqlite3
import subprocess
import sys
import tempfile
import time
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from systeme import skipped

HERE = Path(__file__).resolve().parent.parent
failures = []
count = 0


def check(name, wanted, got):
    global count
    count += 1
    if wanted != got:
        failures.append(name)
        print(f"ÉCHEC {name}\n    attendu : {repr(wanted)[:700]}\n    obtenu  : {repr(got)[:700]}")


def zipped(files):
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name, text in files:
            z.writestr(zipfile.ZipInfo(name), text, zipfile.ZIP_DEFLATED)
    return out.getvalue()


def package(name, version, *more, toml=""):
    return zipped([("gallop.toml", f'name = "{name}"\nversion = "{version}"\ndescription = "Pour essayer"\n{toml}'), (f"{name.replace('-', '_')}.gp", "method(int) un() { return 1; }\n"), *more])


class Server:
    """Le registre, lancé pour de vrai."""

    def __init__(self, program, folder, env):
        self.program, self.data = program, folder / "donnees"
        with socket.create_server(("127.0.0.1", 0)) as s:
            self.port = s.getsockname()[1]
        self.env = env | {"REGISTRE_DONNEES": str(self.data), "REGISTRE_PORT": str(self.port), "TZ": "UTC"}
        self.place = f"http://localhost:{self.port}"
        self.log = open(folder / "journal.txt", "ab")
        self.run = None

    def start(self):
        self.run = subprocess.Popen([self.program, "servir"], env=self.env, stderr=self.log, stdout=self.log)
        for _ in range(200):
            try:
                socket.create_connection(("127.0.0.1", self.port), 1).close()
                return
            except OSError:
                time.sleep(0.05)
        raise RuntimeError("le registre ne démarre pas")

    def stop(self, how=signal.SIGTERM):
        self.run.send_signal(how)
        self.run.wait(10)

    def command(self, *args, typed=""):
        r = subprocess.run([self.program, *args], env=self.env, input=typed, capture_output=True, text=True, timeout=60)
        return r.returncode, r.stdout, r.stderr

    def key(self, name):
        return re.search(r"^    (gallop_[A-Za-z0-9]{43})$", self.command("cle", name)[1], re.M)[1]

    def ask(self, path, verb="GET", data=None, **headers):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=60)
        c.putrequest(verb, path, skip_accept_encoding=True)
        for name, value in headers.items():
            c.putheader(name, value)
        if data is not None:
            c.putheader("Content-Length", str(len(data)))
        c.endheaders(data)
        r = c.getresponse()
        body = r.read()
        c.close()
        return r.status, {k.lower(): v for k, v in r.getheaders()}, body

    def visit(self, path):
        """Comme un navigateur, qui suit une adresse remplacée par une autre."""
        status, headers, body = self.ask(path, Accept="text/html")
        while status == 301:
            assert re.match(r"/(?!/)", headers["location"]), headers["location"]        # « //ailleurs.fr » sortirait du registre
            status, headers, body = self.ask(headers["location"], Accept="text/html")
        return status, headers, body

    def send(self, key, data):
        status, _, body = self.ask("/api/packages", "POST", data, Authorization=f"Bearer {key}")
        return status, json.loads(body).get("error", "")

    def index(self, name):
        return json.loads(self.ask(f"/api/packages/{name}")[2])


def server_tests(s):
    """Ce que le registre accepte, refuse et montre."""
    zoe, max_ = s.key("Zoé"), s.key("Max")
    check("vide", (200, {"packages": []}), (lambda r: (r[0], json.loads(r[2])))(s.ask("/api/packages")))
    check("sans clé", 401, s.ask("/api/packages", "POST", b"x")[0])
    for wrong in "", "Bearer", "Bearer ", "Bearer rien", f"Basic {zoe}", f"Bearer {zoe}x", f"Bearer {zoe[:-1]}", "Bearer ' or 1=1 --":
        check(f"fausse clé {wrong[:12]}", (401, 401), (s.ask("/api/me", Authorization=wrong)[0], s.ask("/api/packages", "POST", package("vol", "1.0.0"), Authorization=wrong)[0]))
    check("à qui est cette clé", (200, {"name": "Zoé"}), (lambda r: (r[0], json.loads(r[2])))(s.ask("/api/me", Authorization=f"Bearer {zoe}")))

    un = package("mon-outil", "1.0.0", ("README.md", "# Mon outil\n\nUn *marteau* ![x](a.png) ![y](https://espion.fr/b.png)\n\n<script>alert(1)</script>\n"), ("a.png", b"\x89PNG"),
                 ("page.html", "<script>alert(1)</script>"), ("dossier/été & co.txt", "é"), toml='license = "MIT <b>"\n')
    check("publier", (201, ""), s.send(zoe, un))
    check("publier deux fois", (409, "la version 1.0.0 de « mon-outil » existe déjà, et une version publiée ne change jamais"), s.send(zoe, un))
    check("publier chez un autre", 403, s.send(max_, package("mon-outil", "1.1.0"))[0])
    one = s.index("mon_outil")["versions"][0]
    check("la fiche", (one["version"], one["sha256"], one["size"], one["hidden"], one["packages"]), ("1.0.0", hashlib.sha256(un).hexdigest(), len(un), False, {}))
    for name in "mon-outil", "mon_outil":
        status, headers, body = s.ask(f"/files/{name}-1.0.0.zip")
        check(f"l'archive {name}", (200, "application/zip", True, un), (status, headers["content-type"], "immutable" in headers["cache-control"], body))
    status, headers, body = s.ask("/files/mon-outil-1.0.0.zip", "HEAD")
    check("l'archive, sans la prendre", (200, str(len(un)), b""), (status, headers["content-length"], body))

    refused = {
        "rien": (b"", ""), "du texte": (b"bonjour", ""), "coupée": (un[:-10], ""),
        "sans gallop.toml": (zipped([("a.gp", "")]), "il manque gallop.toml"),
        "sans description": (zipped([("gallop.toml", 'name = "nu"\nversion = "1.0.0"\n'), ("nu.gp", "")]), "il manque « description »"),
        "nom réservé": (package("math", "1.0.0"), "nom réservé"), "nom long": (package("a" * 41, "1.0.0"), "un paquet du registre s'appelle"),
        "nom sans son fichier": (zipped([("gallop.toml", 'name = "nu"\nversion = "1.0.0"\ndescription = "x"\n')]), "il manque nu.gp"),
        "version": (package("nu", "1.0"), "« version »"), "sort de son dossier": (package("nu", "1.0.0", ("../../x", "")), "nom de fichier permis"),
        "dossier de git": (package("nu", "1.0.0", (".git/config", "")), "nom de fichier permis"), "bombe": (package("nu", "1.0.0", ("z", b"\0" * 61_000_000)), "plus de 60 Mo"),
        "besoin de git": (package("nu", "1.0.0", toml='[packages]\na = { git = "https://a.fr/b", version = "1.0.0" }\n'), "ne vient pas du registre"),
        "besoin absent": (package("nu", "1.0.0", toml='[packages]\nfantome = "1.0.0"\n'), "« fantome » 1.0.0"),
        "besoin trop récent": (package("nu", "1.0.0", toml='[packages]\nmon_outil = "1.0.1"\n'), "« mon-outil » 1.0.1"),
        "besoin de soi": (package("nu", "1.0.0", toml='[packages]\nnu = "1.0.0"\n'), "besoin de lui-même"),
    }
    for name, (data, why) in refused.items():
        status, error = s.send(zoe, data)
        check(f"refusé, {name}", (422, True), (status, why in error))
    check("refusé, trop lourd", (413, "un paquet pèse 10 Mo au plus"), s.send(zoe, package("nu", "1.0.0", ("z", os.urandom(10_000_001)))))
    check("aucun refus ne laisse de trace", (["mon-outil-1.0.0.zip"], 404), (sorted(p.name for p in (s.data / "archives").iterdir()), s.ask("/api/packages/nu")[0]))
    check("un paquet qui en demande un autre", (201, ""), s.send(max_, package("haut", "1.0.0", toml='[packages]\nmon_outil = "1.0.0"\n')))
    check("ses besoins", {"mon-outil": "1.0.0"}, s.index("haut")["versions"][0]["packages"])

    # Les pages.
    for path in "/", "/?q=marteau", "/mon-outil", "/mon_outil", "/mon-outil/1.0.0", "/mon-outil/1.0.0/fichiers", "/mon-outil/1.0.0/fichiers/README.md", "/mon-outil/1.0.0/fichiers/page.html", "/-/aide":
        status, headers, body = s.ask(path)
        text = body.decode()
        check(f"page {path}", (200, "text/html; charset=utf-8", "nosniff", True, False, False),
              (status, headers["content-type"], headers["x-content-type-options"], headers["content-security-policy"].startswith("default-src 'none'"), "<script" in text, "<b>" in text))
    text = s.ask("/mon-outil")[2].decode()
    check("la page d'un paquet", [], [w for w in ("gallop add mon-outil<", "<em>marteau</em>", 'src="/mon-outil/1.0.0/brut/a.png"', "MIT &lt;b&gt;", hashlib.sha256(un).hexdigest()) if w not in text])
    check("la page d'un paquet ne prévient aucun autre site", False, "espion" in re.sub(r">[^<]*<", "><", text))
    check("une image", (200, "image/png", b"\x89PNG"), (lambda r: (r[0], r[1]["content-type"], r[2]))(s.ask("/mon-outil/1.0.0/brut/a.png")))
    status, headers, body = s.ask("/mon-outil/1.0.0/brut/page.html")
    check("une page web n'en est plus une", (200, "text/plain; charset=utf-8", True), (status, headers["content-type"], "sandbox" in headers["content-security-policy"]))
    check("un nom accentué", "é".encode(), s.ask("/mon-outil/1.0.0/brut/dossier/%C3%A9t%C3%A9%20%26%20co.txt")[2])
    check("la feuille de style", (200, "text/css; charset=utf-8"), (lambda r: (r[0], r[1]["content-type"]))(s.ask("/-/style.css")))
    for path in ("/rien", "/mon-outil/9.9.9", "/mon-outil/1.0.0/brut/absent", "/mon-outil/1.0.0/autre/a.png", "/mon-outil/1.0.0/brut", "/mon-outil/1.0.0/brut/dossier", "/mon-outil/1.0.0/brut//etc/passwd",
                 "/-/", "/-/rien", "//rien.fr/", "/api", "/api/", "/api/packages/a/b", "/files/", "/files/.zip", "/files/-.zip", "/files/mon-outil-1.0.0", "/files/registre.db", "/files/mon-outil-1.0.0.zip/x",
                 "/%3Cscript%3E", "/mon-outil'--", "/%00", "/a%2Fb"):
        status, _, body = s.visit(path)
        check(f"absent {path}", (404, False), (status, b"<script" in body))
    check("une page n'a qu'une adresse", ["/", "/api/packages", "/mon-outil?q=a%26b"], [s.ask(p)[1].get("location") for p in ("//", "/api/packages/", "/mon-outil/?q=a%26b")])
    for path in "/mon-outil/1.0.0/brut/../../../registre.db", "/mon-outil/1.0.0/brut/%2e%2e/%2e%2e/%2e%2e/registre.db", "/..", "/files/../registre.db":
        check(f"sortir du dossier {path}", 400, s.ask(path)[0])
    for verb in "POST", "PUT", "DELETE", "PATCH":
        check(f"{verb} n'a pas de sens ici", (405, 405), (s.ask("/", verb, b"")[0], s.ask("/api/packages/mon-outil", verb, b"")[0]))
    check("une demande incorrecte n'arrête rien", 200, (s.ask("/", "GET", None, Host="x" * 5000), s.ask("/"))[1][0])
    return zoe, max_


def command_tests(s, zoe, max_):
    """Les commandes de la personne qui s'occupe du registre, pendant qu'il sert."""
    s.send(zoe, package("mon-outil", "1.1.0"))
    s.send(zoe, package("mon-outil", "2.0.0"))
    last = lambda: json.loads(s.ask("/api/packages")[2])["packages"][1]["version"]
    check("la plus récente", "2.0.0", last())
    check("masquer", (0, "mon-outil 2.0.0 n'est plus proposée\n", ""), s.command("masquer", "mon-outil", "2.0.0"))
    check("masquer : plus proposée, toujours là", ("1.1.0", True, 200), (last(), s.index("mon-outil")["versions"][0]["hidden"], s.ask("/files/mon-outil-2.0.0.zip")[0]))
    check("montrer", (0, "2.0.0"), (s.command("montrer", "mon_outil", "2.0.0")[0], last()))
    check("masquer : absente", (1, "", "mon-outil 3.0.0 n'est pas dans le registre\n"), s.command("masquer", "mon-outil", "3.0.0"))
    check("retirer : sans confirmer", (1, 200), (s.command("retirer", "mon-outil", "2.0.0", typed="oui\n")[0], s.ask("/files/mon-outil-2.0.0.zip")[0]))
    check("retirer", (0, 404, "1.1.0"), (s.command("retirer", "mon-outil", "2.0.0", typed="mon-outil 2.0.0\n")[0], s.ask("/files/mon-outil-2.0.0.zip")[0], last()))
    check("retirer : ce numéro ne resservira pas", 409, s.send(zoe, package("mon-outil", "2.0.0"))[0])
    check("donner", (0, "mon-outil appartient à Max\n", ""), s.command("donner", "mon-outil", "Max"))
    check("donner : l'un ne peut plus, l'autre si", (403, 201), (s.send(zoe, package("mon-outil", "1.2.0"))[0], s.send(max_, package("mon-outil", "1.2.0"))[0]))
    check("personnes", (0, "Max : 2 paquets\nZoé : 0 paquet\n", ""), s.command("personnes"))
    check("fermer", (0, "Zoé ne peut plus publier\n", ""), s.command("fermer", "Zoé"))
    check("fermer : la clé ne marche plus", 401, s.send(zoe, package("nouveau", "1.0.0"))[0])
    check("paquets", (0, "haut (Max) : 1.0.0\nmon-outil (Max) : 1.2.0, 1.1.0, 1.0.0\n2 paquets\n", ""), s.command("paquets"))
    with sqlite3.connect(s.data / "registre.db") as db:
        check("aucune clé n'est écrite en clair", [], [k for k, in db.execute("select cle from personnes where cle is not null") if not re.fullmatch("[0-9a-f]{64}", k)])
    check("le journal ne dit aucune clé", False, "gallop_" in Path(s.log.name).read_text())

    # La sauvegarde, puis un registre refait avec elle.
    copy = s.data.parent / "copie"
    check("copier", (0, "copie faite ; 4 nouvelles archives\n", ""), s.command("copier", str(copy)))
    check("copier : ce qui manque seulement", (0, "copie faite ; 0 nouvelle archive\n", ""), s.command("copier", str(copy)))
    check("verifier", (0, "toutes les archives sont intactes\n", ""), s.command("verifier"))
    again = Server(s.program, s.data.parent, s.env)
    again.data = copy
    again.env["REGISTRE_DONNEES"] = str(copy)
    again.start()
    same = ["/api/packages", "/api/packages/mon-outil", "/files/mon-outil-1.0.0.zip", "/mon-outil", "/mon-outil/1.0.0/brut/a.png"]
    check("un registre refait avec sa sauvegarde", [s.ask(p)[2] for p in same], [again.ask(p)[2] for p in same])
    again.stop()
    (copy / "archives/haut-1.0.0.zip").write_bytes(b"abime")
    check("verifier : une archive abîmée", (1, "", "archives abîmées ou absentes : haut 1.0.0\n"), again.command("verifier"))


def crowd_tests(s, key):
    """Beaucoup de monde à la fois, et des arrêts brutaux."""
    begin = time.time()
    with ThreadPoolExecutor(40) as pool:
        got = list(pool.map(lambda i: s.ask(["/", "/mon-outil", "/api/packages/mon-outil", "/files/mon-outil-1.0.0.zip"][i % 4])[0], range(2000)))
    check("deux mille demandes", {200}, set(got))
    speed = 2000 / (time.time() - begin)
    with ThreadPoolExecutor(8) as pool:
        got = sorted(r[0] for r in pool.map(lambda _: s.send(key, package("course", "1.0.0")), range(8)))
    check("huit envois de la même version : un seul gagne", [201] + [409] * 7, got)

    # Quelqu'un qui commence et ne finit jamais ne gêne personne.
    slow = [socket.create_connection(("127.0.0.1", s.port)) for _ in range(50)]
    for c in slow:
        c.sendall(b"POST /api/packages HTTP/1.1\r\nContent-Length: 1000000\r\n\r\nabc")
    begin = time.time()
    check("cinquante visiteurs qui ne finissent pas", (200, True), (s.ask("/")[0], time.time() - begin < 2))
    for c in slow:
        c.close()

    # Coupé net pendant des envois : ce qui a été accepté est là, entier, et le reste peut être renvoyé.
    accepted = []
    for turn in range(3):
        with ThreadPoolExecutor(1) as pool:
            def many():
                for i in range(200):
                    try:
                        if s.send(key, package("coupe", f"{turn}.0.{i}", ("gros.bin", os.urandom(200_000))))[0] == 201:
                            accepted.append(f"{turn}.0.{i}")
                    except (OSError, http.client.HTTPException):
                        return
            job = pool.submit(many)
            time.sleep(0.25 + turn * 0.13)
            s.stop(signal.SIGKILL)
            job.result()
        s.start()
    known = {v["version"] for v in s.index("coupe")["versions"]}
    check("coupé net : tout ce qui a été accepté est là", (True, True), (len(accepted) > 3, set(accepted) <= known))
    check("coupé net : rien d'abîmé", (0, "toutes les archives sont intactes\n", ""), s.command("verifier"))
    return speed


def whole_tests(s, gallop, folder, env):
    """De « gallop login » à « gallop run », sans rien d'inventé."""
    env = env | {"GALLOP_REGISTRY": s.place}

    def run(where, *args, typed=""):
        r = subprocess.run([gallop, *args], cwd=folder / where, env=env, input=typed, capture_output=True, text=True, timeout=120)
        return r.returncode, r.stdout, r.stderr

    key = s.key("Léa")
    check("gallop login", 0, run(".", "login", typed=key + "\n")[0])
    run(".", "new", "couleurs")
    (folder / "couleurs/gallop.toml").write_text('name = "couleurs"\nversion = "0.1.0"\ndescription = "Des couleurs"\n')
    (folder / "couleurs/couleurs.gp").write_text('method(string) rouge() { return "rouge"; }\ntest "rouge" { check(rouge() == "rouge"); }\n')
    (folder / "couleurs/image.bin").write_bytes(bytes(range(256)) * 500)
    for args in ("init", "-q"), ("add", "."), ("commit", "-qm", "début"):
        subprocess.run(["git", *args], cwd=folder / "couleurs", env=env, check=True)
    code, out, err = run("couleurs", "publish", "1.0.0", typed="oui\n")
    check("gallop publish", (0, True, ""), (code, f"couleurs 1.0.0 est dans le registre : {s.place}/couleurs\n" in out, err))
    check("gallop search", (0, "couleurs  Des couleurs\n\nversions : 1.0.0\npour l'ajouter : gallop add couleurs\n", ""), run(".", "search", "couleurs"))
    run(".", "new", "jeu")
    check("gallop add", (0, "couleurs 1.0.0 ajouté\n"), run("jeu", "add", "couleurs")[:2])
    (folder / "jeu/main.gp").write_text("import couleurs;\nmethod main() { println(rouge()); }\n")
    check("gallop run", (0, "rouge\n", ""), run("jeu", "run"))
    check("un fichier d'octets arrive entier", bytes(range(256)) * 500, (folder / "jeu/packages/couleurs/image.bin").read_bytes())
    os.rename(folder / "couleurs/couleurs.gp", folder / "couleurs/teintes.gp")
    (folder / "couleurs/main.gp").unlink()          # celui de « gallop new » : avec lui, c'est un programme, qui n'a rien à envoyer
    subprocess.run(["git", "add", "-A"], cwd=folder / "couleurs", env=env, check=True)
    subprocess.run(["git", "commit", "-qm", "un autre nom"], cwd=folder / "couleurs", env=env, check=True)
    code, out, err = run("couleurs", "publish", "1.1.0")
    check("gallop publish sans fichier d'entrée le dit", (0, "  il n'est pas envoyé au registre, car il lui manque « couleurs.gp », le fichier que donne « import couleurs; »", ""),
          (code, out.rstrip("\n").split("\n")[-1], err))
    s.stop()
    check("le registre arrêté ne gêne pas ce qui est déjà là", (0, "rouge\n", ""), run("jeu", "run"))
    check("le registre arrêté", (1, True), (lambda r: (r[0], "ne répond pas" in r[2]))(run("jeu", "add", "couleurs")))
    s.start()


STUBS = {       # à la place des commandes du serveur : elles notent ce qu'on leur demande, et échouent quand l'essai le veut
    "id": 'if [ "$1" = -u ]; then echo 0; else [ -f "$ETAT/compte" ]; fi',
    "dpkg": '[ -f "$ETAT/paquets" ]',
    "apt-get": '[ "$1" != install ] || touch "$ETAT/paquets"',
    "adduser": 'touch "$ETAT/compte"',
    "chown": "true", "journalctl": "true", "sleep": "true",
    "systemctl": """case "$*" in "restart gallop-registre") rm -f "$ETAT/repond"
        if grep -q CASSE "$RACINE/opt/gallop-registre/registre"; then exit 0; fi
        if [ -f "$ETAT/sans-bac" ] && [ -f "$RACINE/etc/systemd/system/gallop-registre.service.d/bac-a-sable.conf" ]; then exit 1; fi
        touch "$ETAT/repond" ;; esac""",
    "curl": '[ -f "$ETAT/repond" ]',
    "nginx": '[ ! -f "$ETAT/nginx-refuse" ]',
}


def install_tests(folder):
    """serveur/installe.sh, avec de fausses commandes et un faux « / »."""
    root, state, stubs, parcel = (folder / n for n in ("racine", "etat", "fausses", "colis"))
    for path in root / "etc/nginx/sites-available", root / "etc/nginx/sites-enabled", root / "proc/net", state, stubs:
        path.mkdir(parents=True)
    (root / "proc/net/if_inet6").touch()
    shutil.copytree(HERE / "applications/registre/serveur", parcel)
    for name, text in STUBS.items():
        (stubs / name).write_text(f'#!/bin/sh\necho "{name} $*" >> "$ETAT/journal"\n{text}\n')
        (stubs / name).chmod(0o755)
    env = {"PATH": f"{stubs}:{os.environ['PATH']}", "RACINE": str(root), "ETAT": str(state)}

    def run(*args, program=None):
        if program:
            (parcel / "registre").write_text(program)
        (state / "journal").write_text("")
        r = subprocess.run(["sh", str(parcel / "installe.sh"), *args], env=env, capture_output=True, text=True, timeout=60)
        return r.returncode, r.stdout + r.stderr

    read = lambda name: (root / name).read_text() if (root / name).exists() else None
    site, installed, sandbox = "etc/nginx/sites-available/gallop-registre", "opt/gallop-registre/registre", "etc/systemd/system/gallop-registre.service.d/bac-a-sable.conf"
    check("installer : sans le programme", (1, True), (lambda c, o: (c, "envoie.sh" in o))(*run()))
    (parcel / "registre").write_text("un")
    check("installer : sans adresse", (1, True), (lambda c, o: (c, "donnez l'adresse" in o))(*run()))
    for wrong in "exemple", "a.fr/x", "a.fr;reboot", "-d.fr", "a b.fr", "$(id).fr", "A.fr":
        check(f"installer : fausse adresse {wrong}", (1, True), (lambda c, o: (c, "n'est pas une adresse" in o))(*run(wrong)))
    code, out = run("paquets.exemple.fr", "vieux.exemple.fr")
    check("installer", (0, True, "un"), (code, "certbot certonly --webroot -w /var/www/gallop-registre --cert-name gallop-registre -d paquets.exemple.fr -d vieux.exemple.fr --deploy-hook" in out, read(installed)))
    check("installer : le site sans certificat", (True, False), ("server_name paquets.exemple.fr vieux.exemple.fr;" in read(site), "443" in read(site)))
    check("installer : ses droits", (0o700, 0o2750), ((root / "var/lib/gallop-registre").stat().st_mode & 0o7777, (root / "var/backups/gallop-registre").stat().st_mode & 0o7777))
    check("installer : ce qui manquait", True, "apt-get install -y -q --no-install-recommends nginx certbot libsqlite3-0 curl" in (state / "journal").read_text())
    (root / "etc/letsencrypt/live/gallop-registre").mkdir(parents=True)
    (root / "etc/letsencrypt/live/gallop-registre/fullchain.pem").touch()
    code, out = run()
    check("installer : avec le certificat", (0, True, True), (code, "en ligne : https://paquets.exemple.fr\n" in out, read(site).count("server_name paquets.exemple.fr vieux.exemple.fr;") == 2))
    check("installer : rien de trop la seconde fois", (False, False), tuple(w in (state / "journal").read_text() for w in ("apt-get", "adduser")))
    check("mettre à jour", (0, "deux", "un"), (run(program="deux")[0], read(installed), read(installed + ".avant")))
    code, out = run(program="CASSE")
    check("mettre à jour : l'ancienne revient", (1, "deux", True, True), (code, read(installed), "l'ancienne a été remise, et répond" in out, (state / "repond").exists()))
    (state / "sans-bac").touch()
    check("installer : sans bac à sable", (0, True, None), (lambda c, o: (c, "ne permet pas d'enfermer" in o, read(sandbox)))(*run(program="trois")))
    before = read(site)
    (state / "nginx-refuse").touch()
    check("installer : Nginx refuse", (1, True, before), (lambda c, o: (c, "Nginx refuse" in o, read(site)))(*run("autre.exemple.fr")))
    (state / "nginx-refuse").unlink()
    (root / "proc/net/if_inet6").unlink()
    check("installer : sans IPv6", (0, False), (run()[0], "[::]" in read(site)))


def nginx_tests(s, gallop, folder, env):
    """La vraie configuration de Nginx, avec un certificat d'ici ; seuls les numéros de port et les chemins changent."""
    place = folder / "nginx"
    (place / "temp").mkdir(parents=True)
    (place / "defi/.well-known/acme-challenge").mkdir(parents=True)
    (place / "defi/.well-known/acme-challenge/essai").write_text("preuve")
    ports = []
    for _ in range(2):
        with socket.create_server(("127.0.0.1", 0)) as c:
            ports.append(c.getsockname()[1])
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", "cle.pem", "-out", "certificat.pem", "-days", "2", "-subj", "/CN=localhost",
                    "-addext", "subjectAltName=DNS:localhost"], cwd=place, check=True, capture_output=True)
    config = HERE / "applications/registre/serveur"
    text = (config / "nginx-commun.conf").read_text() + (config / "nginx-https.conf").read_text()
    for old, new in (("DOMAINES", "localhost"), ("listen 80;", f"listen 127.0.0.1:{ports[0]};"), ("listen 443 ssl;", f"listen 127.0.0.1:{ports[1]} ssl;"),
                     ("    listen [::]:80;\n", ""), ("    listen [::]:443 ssl;\n", ""), ("/etc/letsencrypt/live/gallop-registre/fullchain.pem", str(place / "certificat.pem")),
                     ("/etc/letsencrypt/live/gallop-registre/privkey.pem", str(place / "cle.pem")), ("/var/www/gallop-registre", str(place / "defi")), ("127.0.0.1:8420", f"127.0.0.1:{s.port}")):
        assert old in text, old
        text = text.replace(old, new)
    temps = "".join(f"{kind}_temp_path {place}/temp/{kind};\n" for kind in ("client_body", "proxy", "fastcgi", "uwsgi", "scgi"))
    (place / "nginx.conf").write_text(f"daemon off;\npid {place}/pid;\nerror_log {place}/erreurs.txt;\nevents {{ }}\nhttp {{\naccess_log {place}/visites.txt;\n{temps}{text}}}\n")
    server = subprocess.Popen(["nginx", "-p", str(place), "-c", str(place / "nginx.conf"), "-e", str(place / "erreurs.txt")], stderr=subprocess.PIPE)
    try:
        for _ in range(100):
            try:
                socket.create_connection(("127.0.0.1", ports[1]), 1).close()
                break
            except OSError:
                time.sleep(0.05)

        def curl(*args):
            r = subprocess.run(["curl", "-s", "--cacert", str(place / "certificat.pem"), *args], capture_output=True, text=True)
            return r.stdout

        site = f"https://localhost:{ports[1]}"
        env = env | {"GALLOP_REGISTRY": site, "SSL_CERT_FILE": str(place / "certificat.pem")}
        run = lambda where, *args, typed="": subprocess.run([gallop, *args], cwd=folder / where, env=env, input=typed, capture_output=True, text=True, timeout=60)
        check("nginx : http mène à https", "301 https://localhost/x", curl("-o", "/dev/null", "-w", "%{http_code} %{redirect_url}", f"http://localhost:{ports[0]}/x"))
        check("nginx : la preuve pour Let's Encrypt", "preuve", curl(f"http://localhost:{ports[0]}/.well-known/acme-challenge/essai"))
        check("nginx : une page", "200", curl("-o", "/dev/null", "-w", "%{http_code}", site + "/"))
        head = curl("-I", site + "/").lower()
        check("nginx : ses protections", [], [w for w in ("strict-transport-security: max-age=31536000", "content-security-policy: default-src 'none'", "x-content-type-options: nosniff") if w not in head])
        key = s.key("Nina")
        check("nginx : gallop login", 0, run(".", "login", typed=key + "\n").returncode)
        check("nginx : gallop search", True, "couleurs" in run(".", "search").stdout)
        run(".", "new", "loin")
        check("nginx : gallop add", (0, "couleurs 1.0.0 ajouté\n"), (lambda r: (r.returncode, r.stdout))(run("loin", "add", "couleurs")))
        big = folder / "gros.zip"
        for size, wanted in (9_000_000, "201"), (10_500_000, "413"), (13_000_000, "413"):
            big.write_bytes(package("gros", "1.0.0", ("z", os.urandom(size))))
            check(f"nginx : envoyer {size} octets", wanted, curl("-o", "/dev/null", "-w", "%{http_code}", "-H", f"Authorization: Bearer {key}", "-H", "Expect:", "--data-binary", f"@{big}", site + "/api/packages"))
        with ThreadPoolExecutor(20) as pool:
            got = list(pool.map(lambda _: curl("-o", "/dev/null", "-w", "%{http_code}", site + "/"), range(300)))
        check("nginx : trop de demandes à la fois", ({"200", "429"}, True), (set(got), got.count("200") >= 60))
        check("nginx : la clé n'est pas dans son journal", False, "gallop_" in (place / "visites.txt").read_text())
    finally:
        server.terminate()
        server.wait(10)


def main():
    gallop = str(Path(sys.argv[1]).resolve())
    with tempfile.TemporaryDirectory(prefix="gallop-registre-") as name:
        folder = Path(name).resolve()
        env = {k: v for k, v in os.environ.items() if k not in ("GALLOP_KEY", "XDG_CONFIG_HOME")} | {
            "HOME": str(folder), "NO_COLOR": "1", "GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": "test@exemple.fr", "GIT_COMMITTER_NAME": "Test", "GIT_COMMITTER_EMAIL": "test@exemple.fr"}
        program = str(folder / "registre")
        # Dans une copie : le dossier des sources ne reçoit rien.
        for part in "applications/registre", "applications/site", "compiler":
            shutil.copytree(HERE / part, folder / "sources" / part)
        for args in ["build", *sys.argv[2:], "-o", program], ["check"], ["test", "--leak-check"]:
            r = subprocess.run([gallop, *args], cwd=folder / "sources/applications/registre", env=env | {"HOME": os.environ["HOME"]}, capture_output=True, text=True)
            if r.returncode != 0:
                sys.exit(f"registre : gallop {args[0]} échoue :\n{r.stdout}{r.stderr}")
        shutil.rmtree(folder / "sources")
        s = Server(program, folder, env)
        s.start()
        try:
            zoe, max_ = server_tests(s)
            command_tests(s, zoe, max_)
            speed = crowd_tests(s, max_)
            whole_tests(s, gallop, folder, env)
            install_tests(folder)
            if shutil.which("nginx") and shutil.which("curl"):
                nginx_tests(s, gallop, folder, env)
            else:
                skipped("Nginx ou curl manque : sa configuration n'est pas vérifiée")
        finally:
            s.stop(signal.SIGKILL)
        journal = Path(s.log.name).read_text()
        check("aucune panne imprévue dans le journal", [], [line for line in journal.split("\n") if line.startswith(("erreur", "╭─ Erreur"))])
    print(f"registre : {count - len(failures)}/{count} vérifications, {speed:.0f} demandes par seconde")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
