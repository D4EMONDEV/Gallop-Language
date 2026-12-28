#!/usr/bin/env python3
"""Le réseau : tests/reseau/client.gp face à un faux site, bien élevé ou non, puis un vrai client face à tests/reseau/serveur.gp.

usage : tests/reseau.py ./gallop [--debug] [--windows]

Tout se passe sur cet ordinateur : rien ne sort vers Internet. Avec --windows, les programmes sont faits pour Windows, et se lancent dans Wine ou
sur un vrai Windows. Il faut alors que ce système fasse confiance à une autorité inventée, et AUTORITES dit comment : avec Wine, c'est le
fichier de Linux où sont les siennes, que l'on doit pouvoir écrire ; sous Windows, « magasin » permet de l'ajouter à celles de cet ordinateur,
puis de l'en retirer, ce qui demande d'en être l'administrateur. Sans AUTORITES, https n'est pas vérifié sous Windows.
"""
import hashlib
import http.client
import os
import random
import re
import shutil
import socket
import socketserver
import ssl
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from systeme import ON_WINDOWS, WINE, memory, skipped

ROOT = Path(__file__).resolve().parent.parent
IS_WINDOWS = "--windows" in sys.argv
LAUNCH = WINE if IS_WINDOWS else []
failures = []
count = 0


def check(name, wanted, got):
    """Compare ; `wanted` peut être une expression régulière compilée."""
    global count
    count += 1
    good = bool(wanted.fullmatch(got)) if isinstance(wanted, re.Pattern) else wanted == got
    if not good:
        shown = wanted.pattern if isinstance(wanted, re.Pattern) else wanted
        failures.append(name)
        print(f"ÉCHEC {name}\n    attendu : {repr(shown)[:600]}\n    obtenu  : {repr(got)[:600]}")


AUTHORITY = "Essai de Gallop"
BIG = "".join(random.Random(1).choices("abcdé\n", k=400_000)).encode()
ENORMOUS = 30_000_000
IMAGE = random.Random(2).randbytes(300_000)


def chunked(data, sizes=(1, 7, 5000, 70_000), extra=b"", trailer=b""):
    out, at, i = b"", 0, 0
    while at < len(data):
        part = data[at:at + sizes[i % len(sizes)]]
        out += b"%x%s\r\n%s\r\n" % (len(part), extra, part)
        at += len(part)
        i += 1
    return out + b"0\r\n" + trailer + b"\r\n"


def page(body, status=b"200 OK", headers=b""):
    return b"HTTP/1.1 " + status + b"\r\nContent-Length: %d\r\n" % len(body) + headers + b"\r\n" + body


def move(status, to):
    return page(b"", b"%d Ailleurs" % status, b"Location: " + to + b"\r\n")


# Ce que le faux site répond à chaque adresse, octet par octet, et ce que Gallop doit en faire.
CASES = {
    "/simple": (page("été\nfin".encode()), "200\ncontent-length: 9\n\nété\nfin"),
    "/absente": (page(b"rien", b"404 Not Found"), "404\ncontent-length: 4\n\nrien"),
    "/sans-raison": (b"HTTP/1.1 200\r\nContent-Length: 2\r\n\r\nok", "200\ncontent-length: 2\n\nok"),
    "/fermeture": (b"HTTP/1.0 200 OK\r\n\r\ntout ce qui vient", "200\n\ntout ce qui vient"),
    "/lignes-unix": (b"HTTP/1.1 200 OK\nContent-Length: 2\n\nok", "200\ncontent-length: 2\n\nok"),
    "/morceaux": (b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n" + chunked("un deux été trois".encode(), (1, 3, 4)), "200\ntransfer-encoding: chunked\n\nun deux été trois"),
    "/morceaux-riches": (b"HTTP/1.1 200 OK\r\ntransfer-encoding: Chunked\r\n\r\n" + chunked(b"abcdef", (2,), b";nom=x", b"X-Fin: oui\r\n"), "200\ntransfer-encoding: Chunked\n\nabcdef"),
    "/morceaux-vides": (b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n", "200\ntransfer-encoding: chunked\n\n"),
    "/morceaux-faux": (b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\nabc\r\n0\r\n\r\n", "panne : réponse incompréhensible\n"),
    "/morceaux-negatifs": (b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n-5\r\nabc\r\n0\r\n\r\n", "panne : réponse incompréhensible\n"),
    "/morceaux-plus": (b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n+3\r\nabc\r\n0\r\n\r\n", "panne : réponse incompréhensible\n"),
    "/morceaux-enormes": (b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nffffffffffffffffffff\r\nabc", "panne : réponse incompréhensible\n"),
    "/morceaux-decales": (b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n2\r\nabc\r\n0\r\n\r\n", "panne : réponse incompréhensible\n"),
    "/morceaux-coupes": (b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nabc", "panne : la connexion a été coupée avant la fin\n"),
    "/morceaux-sans-fin": (b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabc\r\n", "panne : la connexion a été coupée avant la fin\n"),
    "/coupe": (b"HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\nabc", "panne : la connexion a été coupée avant la fin\n"),
    "/coupe-en-tete": (b"HTTP/1.1 200 OK\r\nContent-Le", "panne : la connexion a été coupée avant la fin\n"),
    "/muet": (b"", "panne : localhost a fermé la connexion sans répondre\n"),
    "/autre": (b"SSH-2.0-OpenSSH_9.6\r\n", "panne : localhost ne parle pas HTTP\n"),
    "/autre-code": (b"HTTP/1.1 abc OK\r\n\r\n", "panne : localhost ne parle pas HTTP\n"),
    "/taille-fausse": (b"HTTP/1.1 200 OK\r\nContent-Length: beaucoup\r\n\r\nabc", "panne : réponse incompréhensible\n"),
    "/taille-negative": (b"HTTP/1.1 200 OK\r\nContent-Length: -3\r\n\r\nabc", "panne : réponse incompréhensible\n"),
    "/taille-double": (b"HTTP/1.1 200 OK\r\nContent-Length: 3\r\nContent-Length: 3\r\n\r\nabc", "200\ncontent-length: 3, 3\n\nabc"),
    "/compresse": (b"HTTP/1.1 200 OK\r\nTransfer-Encoding: gzip\r\n\r\nabc", "panne : réponse incompréhensible\n"),
    "/repetes": (page(b"", headers=b"Set-Cookie: a=1\r\nset-cookie: b=2\r\nX-Vide:\r\nsans deux points\r\n"), "200\ncontent-length: 0\nset-cookie: a=1, b=2\nx-vide: \n\n"),
    "/attendez": (b"HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 103 Early Hints\r\nLink: x\r\n\r\n" + page(b"enfin"), "200\ncontent-length: 5\n\nenfin"),
    "/rien": (b"HTTP/1.1 204 No Content\r\n\r\n", "204\n\n"),
    "/inchangee": (b"HTTP/1.1 304 Not Modified\r\nContent-Length: 5\r\n\r\n", "304\ncontent-length: 5\n\n"),
    "/latin": (page("été à 5 €".replace("€", "E").encode("latin-1"), headers=b"Content-Type: text/html; charset=ISO-8859-1\r\n"),
               "200\ncontent-length: 9\ncontent-type: text/html; charset=ISO-8859-1\n\nété à 5 E"),
    "/octets": (page(b"a\0b\xffc"), "200\ncontent-length: 5\n\na\ufffdb\ufffdc"),
    "/nul": (page(b"a\0b"), "200\ncontent-length: 3\n\na\ufffdb"),
    "/latin-double": (page(b"\xc3\xa9", headers=b"Content-Type: text/plain; charset=ISO-8859-1\r\n"),
                      "200\ncontent-length: 2\ncontent-type: text/plain; charset=ISO-8859-1\n\n\u00c3\u00a9"),
    "/marque": (page(b"\xef\xbb\xbfA"), "200\ncontent-length: 4\n\n\ufeffA"),
    "/longue-ligne": (b"HTTP/1.1 200 OK\r\nX-Long: " + b"a" * 100_000 + b"\r\n\r\n", "panne : ligne trop longue\n"),
    "/trop-d-en-tetes": (b"HTTP/1.1 200 OK\r\n" + b"X-Un: " + b"a" * 50 + b"\r\n" + b"X-Un: aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\r\n" * 2000 + b"\r\n", "panne : en-tête trop long\n"),
    "/vers-simple": (move(302, b"/simple"), "200\ncontent-length: 9\n\nété\nfin"),
    "/dossier/ici": (move(301, b"la"), "200\ncontent-length: 5\n\nvoila"),
    "/dossier/la": (page(b"voila"), "200\ncontent-length: 5\n\nvoila"),
    "/boucle": (move(302, b"/boucle"), re.compile(r"panne : trop de redirections à partir de http://localhost:\d+/boucle\n")),
    "/vers-ftp": (move(302, b"ftp://x/y"), "panne : adresse incomplète : « ftp://x/y » ; elle commence par http:// ou https://\n"),
    "/espace%20et%20%C3%A9t%C3%A9?q=%C3%A9%20%22": (page(b"trouve"), "200\ncontent-length: 6\n\ntrouve"),
    "/?seul": (page(b"racine"), "200\ncontent-length: 6\n\nracine"),
}


class Site(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


class Handler(socketserver.BaseRequestHandler):
    """Lit une demande, et répond ce que dit CASES. /echo renvoie la demande telle qu'elle est arrivée."""

    def handle(self):
        data = b""
        self.request.settimeout(2)
        try:
            while b"\r\n\r\n" not in data:
                part = self.request.recv(65536)
                if not part:
                    return
                data += part
            head, body = data.split(b"\r\n\r\n", 1)
            size = re.search(rb"(?i)\r\ncontent-length: (\d+)", head)
            while size and b" /part " not in head and len(body) < int(size[1]):
                body += self.request.recv(65536)
            verb, path = head.split(b" ")[:2]
            path = path.decode()
            if path == "/part":                 # sans rien lire de plus, ni rien répondre
                return
            if path == "/echo":
                answer = page(head + b"\n\n" + body)
            elif path == "/empreinte":
                kind = re.search(rb"(?i)\r\ncontent-type: (\S+)", head)
                answer = page(b"%s %s %d %s" % (verb, kind[1], len(body), hashlib.sha256(body).hexdigest().encode()))
            elif path.startswith("/vers/"):     # /vers/307/echo
                _, _, status, rest = path.split("/", 3)
                answer = move(int(status), b"/" + rest.encode())
            elif path.startswith("/chez/"):     # /chez/8080/echo : un autre site, puisque son port est différent
                _, _, port, rest = path.split("/", 3)
                answer = move(302, f"http://localhost:{port}/{rest}".encode())
            elif path == "/gros":
                answer = page(BIG)
            elif path == "/gros-morceaux":
                answer = b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n" + chunked(BIG)
            elif path == "/image":
                answer = page(IMAGE)
            elif path == "/image-morceaux":
                answer = b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n" + chunked(IMAGE)
            elif path == "/goutte":             # un octet à la fois
                self.request.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                for byte in b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n" + chunked(b"lentement", (2,)):
                    self.request.sendall(bytes([byte]))
                    time.sleep(0.001)
                return
            else:
                answer = CASES.get(path, (page(b"inconnue: " + path.encode(), b"404 Not Found"),))[0]
            if verb == b"HEAD":
                answer = answer.split(b"\r\n\r\n")[0] + b"\r\n\r\n"
            self.request.sendall(answer)
        except (OSError, ValueError):
            pass


class SecureSite(Site):
    context = None
    names = []      # ceux que les visiteurs ont demandés

    def get_request(self):
        connection, address = super().get_request()
        connection.settimeout(20)
        return self.context.wrap_socket(connection, server_side=True, do_handshake_on_connect=True), address

    def handle_error(self, request, address):
        pass


def start(kind=Site, context=None):
    server = kind(("127.0.0.1", 0), Handler)
    server.context = context
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server.server_address[1]


def certificates(folder):
    """Une autorité inventée, et trois certificats : bon, expiré, et d'un autre site."""
    def openssl(*arguments):
        r = subprocess.run(["openssl", *arguments], cwd=folder, capture_output=True, text=True)
        assert r.returncode == 0, f"openssl {arguments} :\n{r.stderr}"

    openssl("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", "ca.key", "-out", "ca.pem", "-days", "2", "-subj", f"/CN={AUTHORITY}",
            "-addext", "basicConstraints=critical,CA:TRUE")
    found = {}
    past = ["-not_before", "20250101000000Z", "-not_after", "20250102000000Z"]
    for name, names, dates in ("bon", "DNS:localhost,IP:127.0.0.1", ["-days", "2"]), ("autre", "DNS:exemple.fr", ["-days", "2"]), ("expire", "DNS:localhost", past):
        (folder / f"{name}.ext").write_text(f"subjectAltName={names}\n")
        openssl("req", "-newkey", "rsa:2048", "-nodes", "-keyout", f"{name}.key", "-out", f"{name}.csr", "-subj", "/CN=x")
        openssl("x509", "-req", "-in", f"{name}.csr", "-CA", "ca.pem", "-CAkey", "ca.key", "-CAcreateserial", "-out", f"{name}.pem", *dates,
                "-extfile", f"{name}.ext")
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(folder / f"{name}.pem", folder / f"{name}.key")
        context.sni_callback = lambda _, asked, __: SecureSite.names.append(asked)
        found[name] = context
    return found


def trust(file):
    """Ce Windows fait confiance à cette autorité. Renvoie de quoi l'oublier."""
    if not ON_WINDOWS:
        Path(os.environ["AUTORITES"]).write_bytes(file.read_bytes())
        return lambda: None
    subprocess.run(["certutil", "-addstore", "-f", "Root", str(file)], check=True, capture_output=True)
    return lambda: subprocess.run(["certutil", "-delstore", "Root", AUTHORITY], check=True, capture_output=True)


def client_tests(program, env, folder):
    port = start()
    other = start()
    site = f"http://localhost:{port}"

    def ask(*arguments, **variables):
        r = subprocess.run([*LAUNCH, program, *arguments], capture_output=True, timeout=60, env=env | variables)
        return r.stdout.decode() + r.stderr.decode() + (f"code {r.returncode}" if r.returncode else "")

    with ThreadPoolExecutor(6) as pool:
        asked = {path: pool.submit(ask, "get", site + path) for path in CASES}
        for path, (_, wanted) in CASES.items():
            check(f"httpGet {path}", wanted, asked[path].result())

    check("adresse à compléter", CASES["/espace%20et%20%C3%A9t%C3%A9?q=%C3%A9%20%22"][1], ask("get", f' {site}/espace et été?q=é "#fin '))
    check("sans chemin", CASES["/?seul"][1], ask("get", f"HTTP://localhost:{port}?seul"))
    addresses = socket.getaddrinfo("localhost", 0, type=socket.SOCK_STREAM)
    for family, _, _, _, address in addresses:      # souvent ::1 et 127.0.0.1 : le site peut n'attendre que sur l'une des deux
        with socket.create_server(address[:2], family=family) as one:
            def answer(s):
                c = s.accept()[0]
                c.recv(65536)       # une connexion fermée sans avoir lu la demande perdrait la réponse sous Windows
                c.sendall(page(b"ici"))
                c.close()
            threading.Thread(target=answer, args=(one,), daemon=True).start()
            check(f"localhost, {address[0]}", "200\ncontent-length: 3\n\nici", ask("get", f"http://localhost:{one.getsockname()[1]}/"))
    lines = BIG.decode().split("\n")
    for path in "/gros", "/gros-morceaux":
        check(f"httpGet {path}", f"{len(BIG.decode())} {len(lines)}\n", ask("longueurs", site + path))
    check("goutte à goutte", "200\ntransfer-encoding: chunked\n\nlentement", ask("get", site + "/goutte"))

    echo = f"{site}/echo"
    base = f"HTTP/1.1\nHost: localhost:{port}\nUser-Agent: Gallop\nAccept: */*\n"

    def sent(*arguments):
        text = ask(*arguments).replace("\r\n", "\n")
        return text.split("\n\n", 1)[1] if "\n\n" in text else text

    check("demande GET", f"GET /echo {base}Connection: close\n\n", sent("get", echo))
    check("demande POST", f"POST /echo {base}Content-Length: 5\nContent-Type: text/plain; charset=utf-8\nConnection: close\n\nété", sent("post", echo, "été"))
    check("POST en JSON", f'POST /echo {base}Content-Length: 8\nContent-Type: application/json\nConnection: close\n\n{{"a": 1}}', sent("post", echo, '{"a": 1}'))
    check("POST vide", f"POST /echo {base}Content-Length: 0\nContent-Type: text/plain; charset=utf-8\nConnection: close\n\n", sent("post", echo, ""))
    check("en-têtes choisis", f"PUT /echo HTTP/1.1\nHost: localhost:{port}\nContent-Length: 1\nConnection: close\nuser-agent: moi\nAccept: a/b\nContent-Type: x/y\n\nz",
          sent("request", "put", echo, "z", "user-agent", "moi", "Accept", "a/b", "Content-Type", "x/y"))
    check("en-tête piégé", f"GET /echo {base}Connection: close\nX-A: b X-Faux: c\n\n", sent("request", "GET", echo, "", "X-A", "b\nX-Faux: c"))
    check("HEAD", "200\ncontent-length: 9\n\n", ask("request", "HEAD", site + "/simple", ""))
    check("méthode impossible", "panne : méthode impossible : « GET /x »\n", ask("request", "GET /x", echo, ""))
    for status, wanted in (301, "GET"), (302, "GET"), (303, "GET"), (307, "POST"), (308, "POST"):
        got = sent("post", f"{site}/vers/{status}/echo", "abc")
        check(f"POST puis {status}", (wanted, wanted == "POST"), (got.split(" ")[0], got.endswith("\n\nabc")))
    check("Content-Type après un 302", False, "content-" in sent("request", "POST", f"{site}/vers/302/echo", "abc", "content-type", "a/b").lower())
    secret = ("Authorization", "secret", "Cookie", "c=1", "X-Autre", "x")
    check("secret, même site", True, "Authorization: secret" in sent("request", "GET", f"{site}/vers/302/echo", "", *secret))
    got = sent("request", "GET", f"{site}/chez/{other}/echo", "", *secret)
    check("secret, autre site", (False, False, True), ("secret" in got, "c=1" in got, "X-Autre: x" in got))

    for name in "/image", "/image-morceaux":
        target = folder / f"image{len(name)}.png"
        target.write_bytes(b"ancien")
        check(f"download {name}", "rangé\n", ask("download", site + name, str(target)))
        check(f"contenu de {name}", True, target.read_bytes() == IMAGE)
    # bytes() : ce que le site envoie, même quand « body » ne peut pas le garder tel quel
    for name, wanted, kept in (("/simple", "été\nfin".encode(), True), ("/latin", "été à 5 E".encode("latin-1"), False), ("/octets", b"a\0b\xffc", False), ("/nul", b"a\0b", False),
                               ("/latin-double", b"\xc3\xa9", False),
                               ("/rien", b"", True), ("/marque", b"\xef\xbb\xbfA", True), ("/morceaux", "un deux été trois".encode(), True), ("/gros", BIG, True),
                               ("/image", IMAGE, False), ("/image-morceaux", IMAGE, False)):
        target = folder / "octets.bin"
        target.write_bytes(b"ancien")
        check(f"octets de {name}", f"true true {str(kept).lower()}\n", ask("octets", site + name, str(target)))
        check(f"contenu des octets de {name}", True, target.read_bytes() == wanted)
    # httpRequest avec des octets
    for name, data in (("une image", IMAGE), ("du texte", "été\n".encode()), ("rien", b""), ("tous", bytes(range(256)))):
        target.write_bytes(data)
        wanted = f"PUT application/octet-stream {len(data)} {hashlib.sha256(data).hexdigest()}"
        for path in "/empreinte", "/vers/307/empreinte":
            check(f"octets envoyés : {name}, {path}", f"200\ncontent-length: {len(wanted)}\n\n{wanted}", ask("envoie-octets", "PUT", site + path, str(target)))
    target = folder / "gardé.txt"
    target.write_bytes(b"ancien")
    check("download absent", f"panne : localhost répond 404 Not Found pour {site}/nulle\n", ask("download", site + "/nulle", str(target)))
    check("download coupé", "panne : la connexion a été coupée avant la fin\n", ask("download", site + "/coupe", str(target)))
    check("l'ancien fichier reste", (b"ancien", False), (target.read_bytes(), Path(f"{target}.part").exists()))
    check("download impossible", re.compile("panne : impossible d'écrire « /absent/x.part » : .*\n"), ask("download", site + "/image", "/absent/x"))

    for url, wanted in {
        "exemple.fr": "panne : adresse incomplète : « exemple.fr » ; elle commence par http:// ou https://\n",
        "http://": "panne : adresse incorrecte : « http:// »\n",
        "http://localhost:abc/": "panne : adresse incorrecte : « http://localhost:abc/ »\n",
        "http://localhost:99999/": "panne : port impossible : 99999 ; il va de 1 à 65535\n",
        "http://localhost:1/": "panne : connexion refusée : localhost:1\n",
        "http://moi:secret@localhost/": "panne : un nom et un mot de passe dans l'adresse ne sont pas acceptés ; utilisez l'en-tête Authorization\n",
        "http://[::1]:1/": "panne : connexion refusée : ::1:1\n",
        f"https://localhost:{port}/": "panne : localhost ne répond pas en https\n",
    }.items():
        check(f"adresse {url}", wanted, ask("get", url))

    # https : seule compte l'autorité donnée par SSL_CERT_FILE.
    if not shutil.which("openssl"):
        return skipped("sans la commande openssl, https n'est pas vérifié")
    if IS_WINDOWS and not os.environ.get("AUTORITES"):
        return skipped("sans AUTORITES, https n'est pas vérifié")
    contexts = certificates(folder)
    trusted = {"SSL_CERT_FILE": str(folder / "ca.pem")}
    ports = {name: start(SecureSite, context) for name, context in contexts.items()}
    simple = CASES["/simple"][1]
    check("autorité inconnue", "panne : le certificat de localhost est refusé : aucune autorité connue ne l'a signé\n",
          ask("get", f"https://localhost:{ports['bon']}/simple", SSL_CERT_FILE="/dev/null"))
    forget = trust(folder / "ca.pem") if IS_WINDOWS else lambda: None
    try:
        secure_tests(ask, folder, site, ports, trusted)
    finally:
        forget()


def secure_tests(ask, folder, site, ports, trusted):
    simple = CASES["/simple"][1]
    SecureSite.names.clear()
    check("https", simple, ask("get", f"https://localhost:{ports['bon']}/simple", **trusted))
    check("nom annoncé", ["localhost"], SecureSite.names)
    check("https par le numéro", simple, ask("get", f"https://127.0.0.1:{ports['bon']}/simple", **trusted))
    check("https gros", f"{len(BIG.decode())} {BIG.count(b"\n") + 1}\n", ask("longueurs", f"https://localhost:{ports['bon']}/gros-morceaux", **trusted))
    long = "x" * (30_000 if IS_WINDOWS else 100_000)        # Windows ne donne pas plus de 32 767 lettres à un programme
    check("https POST", True, ask("post", f"https://localhost:{ports['bon']}/echo", long, **trusted).endswith("\n\n" + long))
    big = folder / "gros.txt"
    big.write_text("x" * 20_000_000)
    for where in f"https://localhost:{ports['bon']}", site:
        check(f"parti pendant l'envoi {where[:5]}", re.compile("panne : (l'autre a fermé la connexion|la connexion a été coupée|localhost a fermé la connexion sans répondre)\n"),
              ask("envoie", where + "/part", str(big), **trusted))
    check("https coupé", re.compile("panne : la connexion a été coupée( avant la fin)?\n"), ask("get", f"https://localhost:{ports['bon']}/coupe", **trusted))
    check("certificat d'un autre", "panne : le certificat de localhost est refusé : il appartient à un autre site\n", ask("get", f"https://localhost:{ports['autre']}/simple", **trusted))
    check("certificat d'un autre, par le numéro", "panne : le certificat de 127.0.0.1 est refusé : il appartient à un autre site\n", ask("get", f"https://127.0.0.1:{ports['autre']}/simple", **trusted))
    check("certificat expiré", "panne : le certificat de localhost est refusé : il a expiré\n", ask("get", f"https://localhost:{ports['expire']}/simple", **trusted))


def server_tests(program, env, folder):
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    files = folder / "fichiers"
    files.mkdir()
    (files / "image.png").write_bytes(IMAGE)
    (files / "été.html").write_text("<p>été</p>")
    (files / "gros.txt").write_bytes(BIG * 5)
    (files / "enorme.bin").write_bytes(b"e" * ENORMOUS)
    (folder / "secret.txt").write_text("secret")
    errors = open(folder / "erreurs.txt", "wb")
    output = open(folder / "sortie.txt", "wb")
    server = subprocess.Popen([*LAUNCH, program, str(port), str(folder)], env=env, stdout=output, stderr=errors)

    def raw(data, timeout=10.0):
        """Envoie ces octets tels quels, et donne tout ce qui revient."""
        with socket.create_connection(("127.0.0.1", port), timeout=timeout) as c:
            c.sendall(data)
            got = b""
            try:
                while part := c.recv(65536):
                    got += part
            except (ConnectionResetError, TimeoutError) as e:
                got += f"<{type(e).__name__}>".encode()
            return got

    def ask(verb, path, body=None, headers=None):
        c = http.client.HTTPConnection("127.0.0.1", port, timeout=20)
        c.request(verb, path, body, headers or {})
        r = c.getresponse()
        data = r.read()
        c.close()
        return r.status, r.getheader("Content-Type"), data

    try:
        for _ in range(200):
            try:
                socket.create_connection(("127.0.0.1", port), timeout=1).close()
                break
            except OSError:
                time.sleep(0.02)
        plain = "text/plain; charset=utf-8"
        check("serve /", (200, "text/html; charset=utf-8", "<h1>Bienvenue é</h1>".encode()), ask("GET", "/"))
        check("serve JSON", (200, "application/json", b'{"total": 3}'), ask("GET", "/json"))
        check("serve 404", (404, plain, "Pas de page /été ici".encode()), ask("GET", "/%C3%A9t%C3%A9%20ici"))
        check("plus dans un chemin", (404, plain, b"Pas de page /a+b"), ask("GET", "/a+b"))
        check("octet nul dans un fichier", (404, plain, b"Introuvable"), ask("GET", "/nul"))
        check("demande lue", (200, plain, "GET /demande a=1|mot=thé & café|vide= 127.0.0.1\nxyz\n".encode()),
              ask("GET", "/demande?mot=th%C3%A9+%26%20caf%C3%A9&a=1&vide&&", headers={"X-Essai": "xyz"}))
        check("texte reçu", (200, plain, "POST /demande  127.0.0.1\n-\nété\nfin".encode()), ask("POST", "/demande", "été\nfin".encode()))
        for name, data in (("une image", IMAGE), ("un texte", "été\nfin".encode()), ("un octet nul", b"a\0b"), ("rien", b"")):
            found = hashlib.sha256(data).hexdigest()
            check(f"octets reçus : {name}", (200, plain, f"PUT image/png {len(data)} {found}".encode()), ask("PUT", "/empreinte", data, headers={"Content-Type": "image/png"}))
        check("octets reçus par morceaux", (200, plain, f"POST - {len(IMAGE)} {hashlib.sha256(IMAGE).hexdigest()}".encode()),
              ask("POST", "/empreinte", iter([IMAGE[:70_001], IMAGE[70_001:]])))
        check("texte par morceaux", (200, plain, b"POST /demande  127.0.0.1\n-\nabcdef"),
              ask("POST", "/demande", iter([b"abc", b"def"])))
        check("formulaire", (200, plain, "nom=Zoé|ville=Aix en Provence".encode()), ask("POST", "/formulaire", "nom=Zo%C3%A9&ville=Aix+en+Provence"))
        check("serve 204", (204, None, b""), ask("GET", "/vide"))
        check("HEAD", b"", raw(b"HEAD /json HTTP/1.1\r\n\r\n").split(b"\r\n\r\n", 1)[1])
        moved = raw(b"GET /ailleurs HTTP/1.1\r\n\r\n")
        check("en-têtes de la réponse", b"HTTP/1.1 302 Found\r\nContent-Length: 0\r\nConnection: close\r\nLocation: /\r\nX-Piege: a  X-Faux: b\r\n"
              b"Content-Type: text/plain; charset=utf-8\r\n\r\n", moved)
        check("exception", (500, plain, b"Erreur du serveur"), ask("GET", "/panne"))
        check("grosse réponse", 2_000_001, len(ask("GET", "/gros")[2]))
        big = b"z" * 3_000_000
        check("gros texte reçu", True, ask("POST", "/demande", big)[2].endswith(b"\n" + big))
        check("adresse complète", True, b"Bienvenue" in raw(f"GET http://localhost:{port}/ HTTP/1.1\r\n\r\n".encode()))

        check("fichier", (200, "image/png", True), (lambda r: (r[0], r[1], r[2] == IMAGE))(ask("GET", "/fichiers/image.png")))
        check("fichier accentué", (200, "text/html; charset=utf-8", "<p>été</p>".encode()), ask("GET", "/fichiers/%C3%A9t%C3%A9.html"))
        check("gros fichier", True, ask("GET", "/fichiers/gros.txt")[2] == BIG * 5)
        check("fichier absent", (404, plain, b"Introuvable"), ask("GET", "/fichiers/rien.txt"))
        check("dossier", (404, plain, b"Introuvable"), ask("GET", "/fichiers/"))
        for path in "/fichiers/../secret.txt", "/fichiers/%2e%2e/secret.txt", "/fichiers/..%2fsecret.txt", "/fichiers/x/../../secret.txt":
            check(f"dossier fermé {path}", b"HTTP/1.1 400", raw(f"GET {path} HTTP/1.1\r\n\r\n".encode())[:12])
        check("octet nul", b"HTTP/1.1 404", raw(b"GET /fichiers/image.png%00.txt HTTP/1.1\r\n\r\n")[:12])

        for name, data, wanted in (
            ("n'importe quoi", b"bonjour\r\n\r\n", b"HTTP/1.1 400"),
            ("sans version", b"GET /\r\n\r\n", b"HTTP/1.1 400"),
            ("chemin relatif", b"GET x HTTP/1.1\r\n\r\n", b"HTTP/1.1 400"),
            ("ligne vide", b"\r\n\r\n", b"HTTP/1.1 400"),
            ("taille fausse", b"POST /demande HTTP/1.1\r\nContent-Length: abc\r\n\r\n", b"HTTP/1.1 400"),
            ("taille négative", b"POST /demande HTTP/1.1\r\nContent-Length: -1\r\n\r\n", b"HTTP/1.1 400"),
            ("trop gros", b"POST /demande HTTP/1.1\r\nContent-Length: 99999999999\r\n\r\nabc", b"HTTP/1.1 413"),
            ("trop gros, déjà en route", b"POST /demande HTTP/1.1\r\nContent-Length: 99999999999\r\n\r\n" + b"a" * 5_000_000, b"HTTP/1.1 413"),
            ("trop gros, par morceaux", b"POST /demande HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n" + (b"100000\r\n" + b"a" * 0x100000 + b"\r\n") * 65, b"HTTP/1.1 413"),
            ("en-tête sans fin", b"GET / HTTP/1.1\r\nX: " + b"a" * 200_000, b"HTTP/1.1 431"),
            ("morceau faux", b"POST /demande HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\nxx\r\n", b"HTTP/1.1 400"),
            ("octets", bytes(range(256)) + b"\r\n\r\n", b"HTTP/1.1 400"),
        ):
            check(f"refus : {name}", wanted, raw(data)[:12])
        waits = raw(b"POST /demande HTTP/1.1\r\nExpect: 100-continue\r\nContent-Length: 2\r\n\r\nab")
        check("100-continue", (True, True), (waits.startswith(b"HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 200"), waits.endswith(b"\nab")))

        # Des connexions muettes, à moitié parties ou coupées net ne bloquent pas les autres.
        silent = [socket.create_connection(("127.0.0.1", port)) for _ in range(20)]
        silent[0].sendall(b"GET / HT")
        before = time.monotonic()
        check("malgré les muettes", 200, ask("GET", "/")[0])
        check("sans attendre", True, time.monotonic() - before < 2)
        silent[0].sendall(b"TP/1.1\r\n\r\n")
        check("la suite arrive plus tard", b"HTTP/1.1 200", silent[0].recv(12))
        for c in silent:
            c.close()
        for _ in range(20):
            c = socket.create_connection(("127.0.0.1", port))
            c.sendall(b"GET /gros HTTP/1.1\r\n\r\n")
            c.close()
        check("après des départs", 200, ask("GET", "/")[0])
        # Ceux qui envoient ou reçoivent lentement non plus.
        slow = [socket.create_connection(("127.0.0.1", port)) for _ in range(40)]
        for c in slow[:20]:
            c.sendall(b"POST /demande HTTP/1.1\r\nContent-Length: 6\r\n\r\nabc")
        for c in slow[20:]:
            c.sendall(b"GET /fichiers/enorme.bin HTTP/1.1\r\n\r\n")
        time.sleep(0.2)
        before = time.monotonic()
        check("malgré les lents", {200}, {ask("GET", "/")[0] for _ in range(50)})
        check("sans attendre les lents", True, time.monotonic() - before < 3)
        for c in slow[:20]:
            c.sendall(b"def")
        check("les lents aussi", {True}, {b"".join(iter(lambda: c.recv(65536), b"")).endswith(b"\n-\nabcdef") for c in slow[:20]})
        check("rien ne manque aux lents", {ENORMOUS}, {len(b"".join(iter(lambda: c.recv(1 << 20), b"")).split(b"\r\n\r\n", 1)[1]) for c in slow[20:23]})
        for c in slow:
            c.close()
        # La fonction du programme n'est jamais appelée deux fois à la fois : elle compte juste.
        before = int(ask("GET", "/compte")[2])
        with ThreadPoolExecutor(32) as pool:
            list(pool.map(lambda _: ask("GET", "/compte"), range(500)))
        check("un compte exact", before + 501, int(ask("GET", "/compte")[2]))
        with ThreadPoolExecutor(16) as pool:
            check("beaucoup à la fois", {(200, b"true")}, {(r[0], r[2]) for r in pool.map(lambda _: ask("GET", "/total"), range(400))})
        rss = lambda: memory(server)[0]
        first = rss()
        with ThreadPoolExecutor(8) as pool:
            list(pool.map(lambda _: ask("POST", "/demande?a=b", b"abc" * 3000), range(1500)))
        check("mémoire stable", True, rss() - first < (40_000 if "ASAN_OPTIONS" in env else 2_000))
        check("toujours debout", None, server.poll())
    finally:
        server.terminate()
        server.wait(10)
        errors.close()
        output.close()
    shown = (folder / "erreurs.txt").read_text()
    check("l'affichage n'attend pas", f"ouvert sur {port}\n", (folder / "sortie.txt").read_text())
    check("l'exception se voit", 'erreur en répondant à GET /panne : Oups { path: "/panne" }\n', shown)


def main():
    arguments = [a for a in sys.argv[1:] if not a.startswith("--")]
    options = [a for a in sys.argv[1:] if a.startswith("--")]
    gallop = str(Path(arguments[0]).resolve())
    env = dict(os.environ, NO_COLOR="1")
    for name in "http_proxy", "https_proxy", "SSL_CERT_DIR", "SSL_CERT_FILE", *(["TMPDIR"] if IS_WINDOWS else []):
        env.pop(name, None)
    with tempfile.TemporaryDirectory(prefix="gallop-reseau-") as name:
        folder = Path(name)
        for program in "client", "serveur":
            subprocess.run([gallop, "build", *options, f"tests/reseau/{program}.gp", "-o", str(folder / f"{program}.exe")], cwd=ROOT, env=env, check=True)
        client_tests(str(folder / "client.exe"), env, folder)
        server_tests(str(folder / "serveur.exe"), env, folder)
    print(f"réseau : {count - len(failures)}/{count} vérifications")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
