#!/usr/bin/env python3
"""Les projets et leurs paquets : gallop new, add, remove, update, packages, login et publish, avec de vrais dépôts git et un faux registre.

usage : tests/paquets.py ./gallop [--windows] [nombre de projets au hasard] [graine]

--windows : cette commande est gallop.exe, sous Windows ou lancée par Wine ; voir tests/commande_windows.py.

Tout se passe sur cet ordinateur : les dépôts sont des dossiers, et rien ne sort vers Internet. Le vrai registre a ses propres essais : tests/registre.py.
"""
import hashlib
import http.server
import io
import json
import os
import random
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import threading
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from cadres import a_plat
import systeme
from systeme import ON_WINDOWS, WINE

NOWHERE = "http://localhost:9"          # aucun essai ne parle au vrai registre
EXAMPLES = Path(__file__).resolve().parent.parent / "examples"
IS_WINDOWS = "--windows" in sys.argv
failures = []
count = 0


def check(name, wanted, got):
    """Compare ; `wanted` peut être une expression régulière compilée, à trouver quelque part."""
    global count
    count += 1
    good = bool(wanted.search(got)) if isinstance(wanted, re.Pattern) else wanted == got
    if not good:
        shown = wanted.pattern if isinstance(wanted, re.Pattern) else wanted
        failures.append(name)
        print(f"ÉCHEC {name}\n    attendu : {repr(shown)[:900]}\n    obtenu  : {repr(got)[:900]}")


def has(text):
    return re.compile(re.escape(text))


def uri_of(path):
    return systeme.uri_of(path, IS_WINDOWS)


class Lab:
    """Un dossier où vivent des projets, et les dépôts de leurs paquets."""

    def __init__(self, gallop, env, folder):
        self.gallop_path, self.folder = gallop, Path(folder)
        self.folder.mkdir()
        self.address = ("file:///" if ON_WINDOWS else "file://") + self.folder.as_posix()
        config = self.folder / "gitconfig"
        # Ceux de https://exemple.fr sont eux aussi des dossiers d'ici.
        config.write_text("[user]\n name = Test\n email = test@exemple.fr\n[init]\n defaultBranch = main\n[commit]\n gpgsign = false\n"
                          f'[url "{self.address}/en-ligne/"]\n insteadOf = https://exemple.fr/\n')
        if IS_WINDOWS and not ON_WINDOWS:       # Wine choisit lui-même APPDATA
            env = env | {"XDG_CONFIG_HOME": str(self.folder / "reglages")}
        self.env = env | {"GIT_CONFIG_GLOBAL": str(config), "GIT_CONFIG_NOSYSTEM": "1", "HOME": str(self.folder), "APPDATA": str(self.folder / "reglages"),
                          "GALLOP_REGISTRY": NOWHERE,
                          "GIT_AUTHOR_DATE": "2026-01-01T00:00:00Z", "GIT_COMMITTER_DATE": "2026-01-01T00:00:00Z"}

    def gallop(self, where, *args, typed="", **more):
        r = subprocess.run([self.gallop_path, *args], cwd=self.folder / where, env=self.env | more, capture_output=True, text=True, timeout=120, input=typed)
        return r.returncode, r.stdout, a_plat(r.stderr)

    def git(self, where, *args):
        return subprocess.run(["git", *args], cwd=self.folder / where, env=self.env, capture_output=True, text=True, check=True).stdout

    def write(self, where, files):
        for name, text in files.items():
            path = self.folder / where / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)

    def read(self, path):
        path = self.folder / path
        return path.read_text() if path.exists() else None

    def url(self, name):
        return f"{self.address}/{name}"

    def got(self, title, place=None):
        """Ce que dit gallop d'un paquet qu'il télécharge ailleurs que dans le registre de Gallop."""
        word = title.split()[0]
        return (f"{title} téléchargé\nAttention, gallop : Ce n'est pas sécurisé : « {word} » ne vient pas du registre de Gallop, "
                f"mais de {place or self.url(word)}. Solution : ne t'en sers que si tu as confiance en son auteur.\n")

    def need(self, word, name, version):
        return f'{word} = {{ git = "{self.url(name)}", version = "{version}" }}\n'

    def release(self, name, version, files):
        """Publie cette version d'un paquet, sans passer par gallop."""
        if not (self.folder / name / ".git").exists():
            (self.folder / name).mkdir(parents=True, exist_ok=True)
            self.git(name, "init", "-q")
        self.write(name, files)
        self.git(name, "add", "-A")
        self.git(name, "commit", "-q", "--allow-empty", "-m", version or "suite")
        if version:
            self.git(name, "tag", "-f", f"v{version}")

    def project(self, name, needs="", files=None):
        self.write(name, {"gallop.toml": f'name = "{name.split("/")[-1]}"\nversion = "0.1.0"\n' + (f"\n[packages]\n{needs}" if needs else "")}
                   | (files or {"main.gp": "method main() { }\n"}))

    def packages(self, name):
        folder = self.folder / name / "packages"
        return sorted(p.name for p in folder.iterdir() if p.name != ".gitignore") if folder.exists() else []

    def locked(self, name):
        text = self.read(f"{name}/gallop.lock") or ""
        return dict(re.findall(r'^\[(.+)\]\ngit = .+\nversion = "(.+)"$', text, re.M))

    def ask(self, path, requests, changed=()):
        """Ouvre ce fichier, et renvoie ses erreurs puis la réponse à chaque question. `changed` : des fichiers qui changent ensuite."""
        text = self.read(path)
        uri = uri_of(self.folder / path)
        messages = [{"id": 0, "method": "initialize", "params": {"capabilities": {}}}, {"method": "initialized", "params": {}},
                    {"method": "textDocument/didOpen", "params": {"textDocument": {"uri": uri, "languageId": "gallop", "version": 1, "text": text}}}]
        for name in changed:
            messages.append({"method": "workspace/didChangeWatchedFiles", "params": {"changes": [{"uri": uri_of(self.folder / name), "type": 2}]}})
        for i, (method, mark) in enumerate(requests, 1):
            before = text[:text.index(mark) + len(mark)]
            at = {"line": before.count("\n"), "character": len(before) - before.rfind("\n") - 1}
            messages.append({"id": i, "method": "textDocument/" + method, "params": {"textDocument": {"uri": uri}, "position": at}})
        messages += [{"id": 99, "method": "shutdown"}, {"method": "exit"}]
        data = b"".join(b"Content-Length: %d\r\n\r\n%s" % (len(m), m) for m in (json.dumps({"jsonrpc": "2.0"} | m).encode() for m in messages))
        out = subprocess.run([self.gallop_path, "lsp"], input=data, env=self.env, capture_output=True, timeout=60).stdout.decode()
        answers = [json.loads(part.split("\r\n\r\n", 1)[1]) for part in out.split("Content-Length: ")[1:]]
        errors = [[d["message"] for d in a["params"]["diagnostics"]] for a in answers if a.get("method") == "textDocument/publishDiagnostics" and a["params"]["uri"] == uri]
        if changed:
            return len(errors)
        return errors[0], [next(a.get("result") for a in answers if a.get("id") == i) for i in range(1, len(requests) + 1)]


def new_tests(lab):
    check("new", (0, "mon-jeu créé ; pour le lancer :\n  cd mon-jeu\n  gallop run\n", ""), lab.gallop(".", "new", "mon-jeu"))
    check("new : fichiers", [".gitignore", "gallop.toml", "main.gp"], sorted(p.name for p in (lab.folder / "mon-jeu").iterdir()))
    check("new : gallop.toml", 'name = "mon-jeu"\nversion = "0.1.0"\n', lab.read("mon-jeu/gallop.toml"))
    check("new : run", (0, "Bonjour, tout le monde !\n", ""), lab.gallop("mon-jeu", "run"))
    check("new : test", (0, "✓ salue par son nom\n1 test réussi\n", ""), lab.gallop("mon-jeu", "test"))
    check("new : check", (0, "", ""), lab.gallop("mon-jeu", "check"))
    (lab.folder / "mon-jeu/src/a").mkdir(parents=True)
    check("sous-dossier : run", (0, "Bonjour, tout le monde !\n", ""), lab.gallop("mon-jeu/src/a", "run"))
    check("sous-dossier : build", (0, "", ""), lab.gallop("mon-jeu/src/a", "build"))
    check("build : exécutable", "Bonjour, tout le monde !\n", subprocess.run([*WINE, str(lab.folder / "mon-jeu/mon-jeu.exe")] if IS_WINDOWS else ["./mon-jeu"], cwd=lab.folder / "mon-jeu", env=lab.env, capture_output=True, text=True).stdout)
    lab.git("mon-jeu", "init", "-q")
    check("new : git ignore l'exécutable", "?? .gitignore\n?? gallop.toml\n?? main.gp\n", lab.git("mon-jeu", "status", "--porcelain"))
    check("build --windows", (0, "", ""), lab.gallop("mon-jeu", "build", "--windows"))
    check("build --windows : exécutable", b"MZ", (lab.folder / "mon-jeu/mon-jeu.exe").read_bytes()[:2])
    check("new : git ignore aussi celui de Windows", "?? .gitignore\n?? gallop.toml\n?? main.gp\n", lab.git("mon-jeu", "status", "--porcelain"))
    check("build -o", (0, "", ""), lab.gallop("mon-jeu", "build", "-o", "src/b"))
    check("build -o : fichier", True, (lab.folder / ("mon-jeu/src/b.exe" if IS_WINDOWS else "mon-jeu/src/b")).exists())
    (lab.folder / "mon-jeu/src/c.exe").mkdir()
    check("build : un dossier", (1, "", "Erreur, gallop : « src/c.exe » est déjà un dossier. Solution : donne un autre nom avec « -o ».\n"), lab.gallop("mon-jeu", "build", "-o", "src/c.exe"))
    check("new : déjà là", (1, "", "Erreur, gallop : « mon-jeu » existe déjà. Solution : choisis un autre nom.\n"), lab.gallop(".", "new", "mon-jeu"))
    check("new : nom refusé", (1, "", "Erreur, gallop : « mon jeu » n'est pas un nom de projet. Solution : utilise des lettres, des chiffres et « - ».\n"), lab.gallop(".", "new", "mon jeu"))
    check("new : dans un dossier", (0, "été créé ; pour le lancer :\n  cd jeux/été\n  gallop run\n", ""), lab.gallop(".", "new", "jeux/été/"))
    check("new : accents", (0, "Bonjour, tout le monde !\n", ""), lab.gallop("jeux/été", "run"))

    # Ce qui suit « run » va au programme.
    lab.project("args", files={"args.gp": 'method main(args: string[]) { println("${args}"); }\n', "autre.gp": 'method main(args: string[]) { println("autre ${args}"); }\n'})
    check("run : arguments", (0, '["a", "b.gp"]\n', ""), lab.gallop("args", "run", "a", "b.gp"))
    check("run : --", (0, '["-x", "--debug"]\n', ""), lab.gallop("args", "run", "--leak-check" if IS_WINDOWS else "--debug", "--", "-x", "--debug"))
    check("run : un fichier", (0, 'autre ["a"]\n', ""), lab.gallop("args", "run", "autre.gp", "a"))
    check("run : un fichier, puis --", (0, 'autre ["-x", "--"]\n', ""), lab.gallop("args", "run", "autre.gp", "--", "-x", "--"))
    check("run : -- deux fois", (0, '["--", "a"]\n', ""), lab.gallop("args", "run", "--", "--", "a"))
    check("run : un fichier absent", (1, "", "Erreur, gallop : Je ne trouve pas le fichier « absent.gp ».\n"), lab.gallop("args", "run", "absent.gp"))
    check("test : aucun", (1, "", "Erreur, gallop : Il n'y a aucun test dans ce projet. Solution : ajoute « test \"ce qu'il vérifie\" { check(...); } ».\n"), lab.gallop("args", "test"))
    check("tokens", has("println"), lab.gallop("args", "tokens")[1])

    # « test » et « check » lisent tous les fichiers du projet, pas ceux des projets qu'il contient.
    lab.project("tout", files={"main.gp": 'import a.b;\nmethod main() { b(); }\ntest "un" { }\n', "a/b.gp": 'method b() { }\ntest "deux" { }\n',
                               "c/seul.gp": 'import a.b;\nmethod main() { b(); }\ntest "trois" { check(1 == 1); }\n', ".caché/x.gp": "faux", "autre/gallop.toml": "", "autre/y.gp": "faux"})
    code, out, err = lab.gallop("tout/a", "test")
    check("test : tous les fichiers", (0, ["un", "deux", "trois"], ""), (code, re.findall("✓ (.+)", out), err))
    # Un fichier que le premier n'importe pas a lui aussi des champs « static ».
    lab.project("à-part", files={"a.gp": 'test "un" { }\n', "b.gp": 'class Suite { static var all: int[] = [1, 2]; static var ages: int[string] = ["Zoé": 12]; }\n'
                                 'test "deux" { Suite.all.push(3); check(Suite.all.length == 3 && Suite.ages["Zoé"] == 12); }\n'})
    check("test : les champs static de chacun", (0, "a.gp\n  ✓ un\nb.gp\n  ✓ deux\n2 tests réussis\n", ""), lab.gallop("à-part", "test"))
    lab.write("tout", {"c/seul.gp": 'import b;\nmethod main() { }\n'})
    check("check : tous les fichiers", has("Je ne trouve pas le fichier « b.gp »."), lab.gallop("tout", "check")[2])
    lab.write("tout", {"a/c.gp": 'import b;\n'})
    check("import à côté", has("Pourquoi : les imports partent du dossier de gallop.toml. Solution : écris « import a.b; »."), lab.gallop("tout", "check")[2])
    check("run : un fichier du projet", (0, "", ""), lab.gallop("tout/a", "run", "../main.gp"))

    lab.project("vide", files={"rien.txt": ""})
    check("sans fichier", (1, "", "Erreur, gallop : Ce projet n'a pas de fichier principal. Solution : ajoute « main.gp » ou « vide.gp ».\n"), lab.gallop("vide", "run"))
    (lab.folder / "ailleurs").mkdir()
    for args in ["add", "x"], ["remove", "x"], ["update"], ["packages"], ["publish", "1.0.0"]:
        check(f"hors d'un projet : {args[0]}", (1, "", "Erreur, gallop : Il n'y a pas de gallop.toml ici, ni dans les dossiers qui contiennent celui-ci. Solution : crée un projet avec « gallop new mon-jeu ».\n"),
              lab.gallop("ailleurs", *args))
    check("hors d'un projet : run", (1, "", "Erreur, gallop : Il manque le fichier. Pourquoi : on ne peut s'en passer que dans un projet, créé par « gallop new ». Solution : écris « gallop run fichier.gp ».\n"), lab.gallop("ailleurs", "run"))
    for args, wanted in ((["new"], "Il manque le nom du projet. Solution : écris « gallop new mon-jeu »."), (["add"], "Il manque le nom du paquet, ou l'adresse de son dépôt git. Solution : écris « gallop add maths »."),
                         (["remove"], "Il manque le nom du paquet. Solution : écris « gallop remove couleurs »."), (["publish"], "Il manque la version. Solution : écris « gallop publish 1.0.0 »."),
                         (["packages", "x"], "« x » est de trop."), (["add", "a", "b", "c"], "« c » est de trop."), (["build", "a.gp", "b"], "« b » est de trop.")):
        check(f"mots : {args}", (1, "", f"Erreur, gallop : {wanted}\n"), lab.gallop("ailleurs", *args))

    lab.write("faute", {"gallop.toml": 'name = "a"\nversion = 1.2\n', "main.gp": "method main() { }"})
    check("gallop.toml faux", (1, "", 'Erreur, gallop.toml:2:11 : Une version s\'écrit avec trois nombres. Solution : écris par exemple « "1.2.0" ».\n\n1 erreur\n'),
          lab.gallop("faute", "run"))
    check("gallop.toml faux : un fichier", has("Erreur, gallop.toml:2:11 : "), lab.gallop("faute", "run", "main.gp")[2])


SHAPES = {"gallop.toml": 'name = "formes"\n', "formes.gp": 'class Point { let x: int; method(string) toString() { return "forme ${x}"; } }\nmethod(int) aire(a: int) { return a * 2; }\n'
          'private method secret() { }\ntest "jamais lancé ailleurs" { check(false); }\n', "outils/calcul.gp": "import formes;\nmethod(int) triple(n: int) { return aire(n); }\n"}


def add_tests(lab):
    lab.release("formes", "0.9.0", SHAPES)
    lab.release("formes", "1.0.0", {})
    lab.release("formes", "1.2.0", {"formes.gp": SHAPES["formes.gp"].replace("* 2", "* 3")})
    lab.release("formes", "1.10.0", {"formes.gp": SHAPES["formes.gp"].replace("* 2", "* 10")})
    lab.release("formes", "", {"formes.gp": "pas encore fini"})
    program = "import formes;\nimport formes.outils.calcul;\nmethod main() { println(\"${aire(1)} ${triple(1)} ${formes.aire(2)} ${Point { x: 4 }}\"); }\n"
    toml = '# à moi\nname = "jeu"\n\n[packages]   # ici\n# rien\n'
    lab.write("jeu", {"gallop.toml": toml, "main.gp": program})
    url = lab.url("formes")
    check("import avant add", has("Erreur, main.gp:1:8 : Je ne trouve pas le fichier « formes.gp ». Solution : si c'est un paquet, ajoute-le avec « gallop add formes »."), lab.gallop("jeu", "run")[2])
    check("add : version", (0, "formes 1.0.0 ajouté\n", lab.got("formes 1.0.0")), lab.gallop("jeu", "add", url, "1.0.0"))
    check("add : gallop.toml", toml.replace("ici\n", f'ici\nformes = {{ git = "{url}", version = "1.0.0" }}\n'), lab.read("jeu/gallop.toml"))
    commit = lab.git("formes", "rev-parse", "v1.0.0").strip()
    check("add : gallop.lock", "# Écrit par gallop, qui le met à jour lui-même : les paquets exacts de ce projet.\n# Gardez-le dans git, pour que tout le monde ait les mêmes.\n\n"
          f'[formes]\ngit = "{url}"\nversion = "1.0.0"\ncommit = "{commit}"\n', lab.read("jeu/gallop.lock"))
    check("add : run", (0, "2 2 4 forme 4\n", ""), lab.gallop("jeu", "run"))
    check("add : la dernière", (0, "formes 1.0.0 → 1.10.0\n", lab.got("formes 1.10.0")), lab.gallop("jeu", "add", url))
    check("add : encore", (0, "formes 1.10.0 : déjà là\n", ""), lab.gallop("jeu", "add", url + "/"))
    check("add : retour", (0, "formes 1.10.0 → 1.2.0\n", lab.got("formes 1.2.0")), lab.gallop("jeu", "add", url, "1.2.0"))
    check("add : gallop.toml à la fin", toml.replace("ici\n", f'ici\nformes = {{ git = "{url}", version = "1.2.0" }}\n'), lab.read("jeu/gallop.toml"))
    check("add : un seul dossier", ["formes"], lab.packages("jeu"))
    check("packages", (0, f"formes 1.2.0  {url}\n", ""), lab.gallop("jeu", "packages"))
    check("test : pas ceux du paquet", has("Il n'y a aucun test dans ce projet."), lab.gallop("jeu", "test")[2])
    lab.git("jeu", "init", "-q")
    check("git ignore packages/", "?? gallop.lock\n?? gallop.toml\n?? main.gp\n", lab.git("jeu", "status", "--porcelain"))

    # Quand tout est là, le dépôt ne sert plus. Et sans packages/, on retrouve exactement la même version.
    (lab.folder / "formes").rename(lab.folder / "parti")
    check("sans dépôt : run", (0, "3 3 6 forme 4\n", ""), lab.gallop("jeu", "run"))
    check("sans dépôt : fichier", (0, "3 3 6 forme 4\n", ""), lab.gallop(".", "run", "jeu/main.gp"))
    before = lab.read("jeu/gallop.toml"), lab.read("jeu/gallop.lock")
    code, out, err = lab.gallop("jeu", "add", url, "1.10.0")
    check("sans dépôt : add", (1, "", True, before), (code, out, "Je n'arrive pas à télécharger formes 1.10.0 : " in err, (lab.read("jeu/gallop.toml"), lab.read("jeu/gallop.lock"))))
    check("sans dépôt : autre add", (1, True), (lambda r: (r[0], "Je n'arrive pas à lire ce dépôt : " in r[2]))(lab.gallop("jeu", "add", lab.url("absent"))))
    systeme.remove(lab.folder / "jeu/packages")
    check("sans dépôt ni packages/", has("Je n'arrive pas à télécharger formes 1.2.0 : "), lab.gallop("jeu", "run")[2])
    (lab.folder / "parti").rename(lab.folder / "formes")
    lab.release("formes", "1.11.0", {})
    check("packages/ refait", (0, "3 3 6 forme 4\n", lab.got("formes 1.2.0")), lab.gallop("jeu", "run"))
    (lab.folder / "jeu/gallop.lock").unlink()
    check("gallop.lock refait", (0, "3 3 6 forme 4\n", ""), lab.gallop("jeu", "run"))
    check("gallop.lock refait : contenu", before[1], lab.read("jeu/gallop.lock"))

    # Plusieurs gallop à la fois, sur un projet dont il faut tout télécharger.
    systeme.remove(lab.folder / "jeu/packages")
    with ThreadPoolExecutor(4) as pool:
        for r in pool.map(lambda i: lab.gallop("jeu", "run"), range(4)):
            check("en même temps", (0, "3 3 6 forme 4\n"), r[:2])
    check("en même temps : reste", ["formes"], lab.packages("jeu"))
    check("en même temps : intact", "", lab.git("jeu/packages/formes", "status", "--porcelain"))

    for args, wanted in (([url, "1.5.0"], "Je n'arrive pas à télécharger formes 1.5.0 : ce dépôt n'a pas de version 1.5.0 ; choisis parmi 1.11.0, "),
                         ([url, "v1.2.0"], "« v1.2.0 » n'est pas une version. Solution : écris trois nombres, comme « 1.2.0 »."),
                         (["../absent"], "« ../absent » n'est ni un dossier, ni l'adresse d'un dépôt git"),
                         (["http://exemple.fr/a"], "Cette adresse n'est pas protégée. Solution : écris « https:// »."),
                         (["https://a:b@exemple.fr/a"], "Un mot de passe ne s'écrit pas dans gallop.toml, que d'autres liront. Solution : retire ce qui précède « @ »."),
                         (["ext::sh -c id/x"], "Ce n'est pas l'adresse d'un dépôt git. Solution : écris-la comme « https://exemple.fr/zoe/couleurs ».")):
        code, out, err = lab.gallop("jeu", "add", *args)
        check(f"add refusé : {args}", (1, "", True), (code, out, wanted in err))
        check(f"add refusé : {args} : rien ne change", (before, ["formes"]), ((lab.read("jeu/gallop.toml"), lab.read("jeu/gallop.lock")), lab.packages("jeu")))
    lab.release("neuf", "", {"neuf.gp": ""})
    check("add : pas de version", (1, "", "Erreur, gallop : Ce dépôt n'a pas encore de version. Solution : son auteur en publie une avec « gallop publish 1.0.0 ».\n"), lab.gallop("jeu", "add", lab.url("neuf")))
    lab.release("ailleurs/formes", "2.0.0", SHAPES)
    check("add : même nom", has("Un autre paquet s'appelle déjà « formes ». Solution : ajoute toi-même celui-ci dans gallop.toml, sous [packages], « autre_nom = { git = "), lab.gallop("jeu", "add", lab.url("ailleurs/formes"))[2])
    check("add : même nom, rien ne reste", ["formes"], lab.packages("jeu"))
    lab.release("sans-toml", "1.0.0", {"sans_toml.gp": "method(int) rien() { return 0; }\ntest \"du paquet\" { check(rien() == 0); }\n"})
    check("add : sans gallop.toml", (0, "sans_toml 1.0.0 ajouté\n"), lab.gallop("jeu", "add", lab.url("sans-toml"))[:2])
    lab.write("jeu", {"main.gp": "import sans_toml;\nmethod main() { println(rien()); }\n"})
    check("sans gallop.toml : run", (0, "0\n", ""), lab.gallop("jeu", "run"))

    # remove
    check("remove", (0, "formes retiré\n", ""), lab.gallop("jeu", "remove", "formes"))
    lab.write("jeu", {"essai.gp": "test \"du projet\" { }\n"})
    check("test : pas ceux d'un paquet", (0, "essai.gp\n  ✓ du projet\n1 test réussi\n", ""), lab.gallop("jeu", "test"))
    (lab.folder / "jeu/essai.gp").unlink()
    check("remove : dossiers", ["sans_toml"], lab.packages("jeu"))
    check("remove : gallop.toml", toml.replace("ici\n", f'ici\nsans_toml = {{ git = "{lab.url("sans-toml")}", version = "1.0.0" }}\n'), lab.read("jeu/gallop.toml"))
    check("remove : inconnu", (1, "", "Erreur, gallop : « formes » n'est pas dans [packages], qui contient : sans_toml.\n"), lab.gallop("jeu", "remove", "formes"))
    check("remove : le tiret", (0, "sans_toml retiré\n", ""), lab.gallop("jeu", "remove", "sans-toml"))
    check("remove : tout", (toml, None, []), (lab.read("jeu/gallop.toml"), lab.read("jeu/gallop.lock"), lab.packages("jeu")))
    check("remove : vide", (1, "", "Erreur, gallop : « formes » n'est pas dans [packages], qui est vide.\n"), lab.gallop("jeu", "remove", "formes"))
    check("packages : vide", (0, "aucun paquet ; « gallop search » en montre, et « gallop add » les ajoute\n", ""), lab.gallop("jeu", "packages"))


def zipped(files):
    """Une archive, où une même place peut être écrite deux fois."""
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name, text in files.items() if isinstance(files, dict) else files:
            z.writestr(zipfile.ZipInfo(name), text, zipfile.ZIP_DEFLATED)
    return out.getvalue()


class Registry(http.server.ThreadingHTTPServer):
    """Un registre pour les essais, qui sait aussi mentir. Le vrai est applications/registre."""

    def __init__(self):
        super().__init__(("127.0.0.1", 0), Answer)
        self.versions, self.about, self.keys = {}, {}, {}
        self.asked, self.received = [], []          # ce qui a été demandé, et avec quelle clé ; les archives reçues
        self.instead = {}                           # chemin -> (code, octets) : ce qu'il répond à la place
        self.place = f"http://localhost:{self.server_address[1]}"
        threading.Thread(target=self.serve_forever, daemon=True).start()

    def add(self, name, version, files=None, needs="", hidden=False, raw=None):
        word = name.replace("-", "_")
        toml = f'name = "{name}"\nversion = "{version}"\n' + (f"[packages]\n{needs}" if needs else "")
        data = raw or zipped({"gallop.toml": toml} | (files or {f"{word}.gp": ""}))
        self.versions.setdefault(name, {})[version] = {"bytes": data, "sha256": hashlib.sha256(data).hexdigest(), "hidden": hidden}
        self.about.setdefault(name, "Un paquet")

    def paths(self):
        asked, self.asked = [path for path, _ in self.asked], []
        return asked


class Answer(http.server.BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def reply(self, code, data):
        data = data if isinstance(data, bytes) else json.dumps(data).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        s = self.server
        s.asked.append((self.path, self.headers.get("Authorization")))
        parts = self.path.replace("_", "-").split("/")[1:]
        if self.path in s.instead:
            self.reply(*s.instead[self.path])
        elif parts == ["api", "me"]:
            name = s.keys.get((self.headers.get("Authorization") or "").removeprefix("Bearer "))
            self.reply(200, {"name": name}) if name else self.reply(401, {"error": "cette clé est inconnue"})
        elif parts == ["api", "packages"]:
            self.reply(200, {"packages": [{"name": n, "description": s.about[n], "version": list(v)[-1]} for n, v in s.versions.items()]})
        elif parts[:2] == ["api", "packages"] and parts[2] in s.versions:
            self.reply(200, {"name": parts[2], "versions": [{"version": v, "sha256": d["sha256"], "hidden": d["hidden"], "size": 1, "autre": []} for v, d in s.versions[parts[2]].items()]})
        elif parts[0] == "files":
            name, version = parts[1].removesuffix(".zip").rsplit("-", 1)
            self.reply(200, s.versions[name][version]["bytes"]) if version in s.versions.get(name, {}) else self.reply(404, {"error": "archive absente"})
        else:
            self.reply(404, {"error": "absent"})

    def do_POST(self):
        s = self.server
        s.asked.append((self.path, self.headers.get("Authorization")))
        data = self.rfile.read(int(self.headers["Content-Length"]))
        if "POST" in s.instead:
            self.reply(*s.instead["POST"])
            return
        s.received.append(data)
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            toml = z.read("gallop.toml").decode()
        s.add(re.search(r'name = "(.+?)"', toml)[1], re.search(r'version = "(.+?)"', toml)[1], raw=data)
        self.reply(201, {})


def registry_tests(lab):
    """Trouver, ajouter et changer les paquets du registre."""
    lab.project("jeu")
    lost = f"Erreur, gallop : Le registre {NOWHERE} ne répond pas ("
    for args in (["add", "couleurs"], ["search"]):
        code, out, err = lab.gallop("jeu", *args)
        check(f"registre absent : {args[0]}", (1, "", True), (code, out, err.startswith(lost)))
    check("registre absent : gallop.toml ne change pas", 'name = "jeu"\nversion = "0.1.0"\n', lab.read("jeu/gallop.toml"))
    for place in "http://exemple.fr", "http://localhost.exemple.fr", "http://localhostx", "ftp://localhost", "exemple.fr":
        check(f"registre sans https : {place}", (1, "", "Erreur, gallop : L'adresse que donne GALLOP_REGISTRY doit commencer par « https:// ».\n"), lab.gallop("jeu", "search", GALLOP_REGISTRY=place))

    r = Registry()
    lab.env = lab.env | {"GALLOP_REGISTRY": r.place + "/"}
    check("registre vide", (0, "le registre n'a encore aucun paquet\n", ""), lab.gallop("jeu", "search"))
    r.add("mon-outil", "2.0.0", {"mon_outil.gp": "method(int) frappe() { return 3; }\n"})
    for version, number in ("1.0.0", 1), ("1.2.0", 2), ("1.3.0", 9):
        r.add("couleurs", version, {"couleurs.gp": f"method(int) teinte() {{ return {number}; }}\n", "sous/été.txt": "é\n"}, hidden=number == 9)
    r.about |= {"couleurs": "Des Dégradés", "mon-outil": "Un marteau"}
    check("search", (0, "couleurs   Des Dégradés\nmon-outil  Un marteau\n\npour en ajouter un : gallop add couleurs\n", ""), lab.gallop("jeu", "search"))
    check("search : un mot", (0, "mon-outil  Un marteau\n\npour en ajouter un : gallop add mon-outil\n", ""), lab.gallop(".", "search", "MARTEAU"))
    check("search : un accent", (0, "couleurs  Des Dégradés\n\npour en ajouter un : gallop add couleurs\n", ""), lab.gallop(".", "search", "dégradés"))
    check("search : un nom", (0, "couleurs  Des Dégradés\n\nversions : 1.2.0, 1.0.0\npour l'ajouter : gallop add couleurs\npour choisir sa version : gallop add couleurs 1.0.0\n", ""), lab.gallop(".", "search", "couleurs"))
    check("search : un nom, une seule version", (0, "mon-outil  Un marteau\n\nversions : 2.0.0\npour l'ajouter : gallop add mon-outil\n", ""), lab.gallop(".", "search", "Mon-Outil"))
    check("add : une version absente, une seule version", has("il n'a pas de version 9.0.0 ; la seule est la 2.0.0."), lab.gallop("jeu", "add", "mon-outil", "9.0.0")[2])
    check("search : rien", (0, "aucun paquet ne parle de « avion » ; « gallop search » les montre tous\n", ""), lab.gallop(".", "search", "avion"))
    check("search : un mot de trop", (1, "", "Erreur, gallop : « b » est de trop.\n"), lab.gallop(".", "search", "a", "b"))

    check("add : par son nom", (0, "couleurs 1.2.0 ajouté\n", lab.got("couleurs 1.2.0", r.place)), lab.gallop("jeu", "add", "couleurs"))
    check("add : une ligne simple", 'name = "jeu"\nversion = "0.1.0"\n\n[packages]\ncouleurs = "1.2.0"\n', lab.read("jeu/gallop.toml"))
    check("add : gallop.lock", has(f'\n[couleurs]\nversion = "1.2.0"\nsha256 = "{r.versions["couleurs"]["1.2.0"]["sha256"]}"\n'), lab.read("jeu/gallop.lock"))
    check("add : l'adresse n'est écrite nulle part", False, "localhost" in lab.read("jeu/gallop.toml") + lab.read("jeu/gallop.lock"))
    check("add : un accent", "é\n", lab.read("jeu/packages/couleurs/sous/été.txt"))
    check("add : encore", (0, "couleurs 1.2.0 : déjà là\n", ""), lab.gallop("jeu", "add", "couleurs"))
    check("add : une version", (0, "couleurs 1.2.0 → 1.0.0\n", lab.got("couleurs 1.0.0", r.place)), lab.gallop("jeu", "add", "couleurs", "1.0.0"))
    check("add : une version absente", has("Je n'arrive pas à télécharger couleurs 1.9.0 : il n'a pas de version 1.9.0 ; choisis parmi 1.2.0, 1.0.0."), lab.gallop("jeu", "add", "couleurs", "1.9.0")[2])
    check("add : avec un tiret", (0, "mon_outil 2.0.0 ajouté\n", lab.got("mon_outil 2.0.0", r.place)), lab.gallop("jeu", "add", "mon-outil"))
    check("add : avec un _", (0, "mon_outil 2.0.0 : déjà là\n", ""), lab.gallop("jeu", "add", "mon_outil"))
    lab.write("jeu", {"main.gp": "import couleurs;\nimport mon_outil;\nmethod main() { println(teinte() + frappe()); }\n"})
    check("add : on s'en sert", (0, "4\n", ""), lab.gallop("jeu", "run"))
    check("packages", (0, f"couleurs 1.0.0   {r.place}/couleurs\nmon_outil 2.0.0  {r.place}/mon-outil\n", ""), lab.gallop("jeu", "packages"))
    unknown = "Erreur, gallop : « avion » n'est ni un dossier, ni un paquet du registre. Solution : cherche le bon nom avec « gallop search », ou donne l'adresse du paquet, « gallop add https://exemple.fr/zoe/avion ».\n"
    check("add : inconnu", (1, "", unknown), lab.gallop("jeu", "add", "avion"))
    check("add : une version déconseillée, si on y tient", (0, "couleurs 1.0.0 → 1.3.0\n"), lab.gallop("jeu", "add", "couleurs", "1.3.0")[:2])
    lab.gallop("jeu", "add", "couleurs", "1.0.0")

    # Une fois tout là, le registre ne sert plus ; et gallop.lock suffit à retrouver les mêmes fichiers.
    r.paths()
    check("sans rien demander", ((0, "4\n", ""), []), (lab.gallop("jeu", "run"), r.paths()))
    systeme.remove(lab.folder / "jeu/packages")
    check("chez quelqu'un d'autre", (0, "4\n"), lab.gallop("jeu", "run")[:2])
    check("chez quelqu'un d'autre : les archives seulement", ["/files/couleurs-1.0.0.zip", "/files/mon_outil-2.0.0.zip"], sorted(r.paths()))
    check("update", (0, "couleurs 1.0.0 → 1.2.0\nmon_outil 2.0.0 : déjà à jour\n", lab.got("couleurs 1.2.0", r.place)), lab.gallop("jeu", "update"))
    r.add("couleurs", "2.0.0", {"couleurs.gp": "method(int) teinte() { return 20; }\n"})
    check("update : une grande version", (0, "couleurs 1.2.0 : déjà à jour\n  une version 2.0.0 existe, qui peut demander de changer ton programme ; pour l'essayer : gallop add couleurs 2.0.0\n", ""),
          lab.gallop("jeu", "update", "couleurs"))
    check("remove", (0, "couleurs retiré\n", "", ["mon_outil"]), (*lab.gallop("jeu", "remove", "couleurs"), lab.packages("jeu")))

    # Un dossier de données peut s'appeler comme un paquet ; un dossier de Gallop passe devant.
    lab.project("notes", files={"main.gp": "method main() { }\n", "couleurs/a.txt": "rouge"})
    check("add : un dossier de données", (0, "couleurs 2.0.0 ajouté\n", lab.got("couleurs 2.0.0", r.place)), lab.gallop("notes", "add", "couleurs"))
    lab.project("local", files={"main.gp": "method main() { }\n", "couleurs/couleurs.gp": "method(int) teinte() { return 9; }\n"})
    check("add : un dossier de Gallop", (0, "couleurs (couleurs) ajouté\n", ""), lab.gallop("local", "add", "couleurs"))
    check("add : le nom est pris", has("Un autre paquet s'appelle déjà « mon_outil ». Solution : retire-le d'abord avec « gallop remove mon_outil »."),
          (lab.project("pris", 'mon_outil = { path = "../jeu" }\n'), lab.gallop("pris", "add", "mon-outil"))[1][2])

    # Un paquet en demande un autre ; et un paquet de git porte le nom d'un autre, du registre.
    r.add("bas", "1.0.0", {"bas.gp": "method(int) n() { return 10; }\n"})
    r.add("bas", "1.1.0", {"bas.gp": "method(int) n() { return 11; }\n"})
    r.add("haut", "1.0.0", {"haut.gp": "import bas;\nmethod(int) h() { return n() + 1; }\n"}, needs='bas = "1.1.0"\n')
    lab.project("tour", 'bas = "1.0.0"\n', {"main.gp": "import haut;\nimport bas;\nmethod main() { println(h() + n()); }\n"})
    check("un paquet en demande un autre", (0, "haut 1.0.0 ajouté\n"), lab.gallop("tour", "add", "haut")[:2])
    check("un paquet en demande un autre : la plus récente des deux", (0, "23\n", ""), lab.gallop("tour", "run"))
    lab.release("bas-git", "1.0.0", {"gallop.toml": 'name = "bas"\n', "bas.gp": "method(int) n() { return 100; }\n"})
    lab.project("deux", 'haut = "1.0.0"\n' + lab.need("bas", "bas-git", "1.0.0"), {"main.gp": "import haut;\nimport bas;\nmethod main() { println(h() + n()); }\n"})
    check("deux paquets du même nom", (0, "112\n"), lab.gallop("deux", "run")[:2])
    lock = lab.read("deux/gallop.lock")
    check("deux paquets du même nom : gallop.lock", re.compile(r'\n\[bas_2\]\nname = "bas"\nversion = "1\.1\.0"\nsha256 = "'), lock)
    systeme.remove(lab.folder / "deux/packages")
    check("deux paquets du même nom : retrouvés", ((0, "112\n"), lock), (lab.gallop("deux", "run")[:2], lab.read("deux/gallop.lock")))
    r.add("vieux", "1.0.0", needs='bas = "2.0.0"\n')
    check("deux grandes versions", has("Erreur, packages/vieux/gallop.toml:4:1 : « vieux » demande la version 2.0.0 de ce paquet, et « tour » la 1.1.0."), lab.gallop("tour", "add", "vieux")[2])

    # Des réponses incompréhensibles.
    for name, answer in ("du web", (200, b"<html>")), ("vide", (200, b"")), ("autre chose", (200, b'{"packages": 3}')), ("un autre paquet", (200, b'{"name": "x", "versions": []}')):
        r.instead = {"/api/packages": answer, "/api/packages/couleurs": answer}
        check(f"réponse, {name} : search", (1, "", "Erreur, gallop : La réponse du registre est incompréhensible.\n"), lab.gallop(".", "search"))
        check(f"réponse, {name} : add", (1, "", "Erreur, gallop : La réponse du registre est incompréhensible.\n"), lab.gallop("tour", "add", "couleurs"))
    r.instead = {"/api/packages": (503, b"en travaux")}
    check("réponse 503", (1, "", "Erreur, gallop : Le registre répond 503.\n"), lab.gallop(".", "search"))


def trap_tests(lab):
    """Un registre, ou quelqu'un entre lui et nous, qui n'est pas honnête."""
    r = Registry()
    lab.env = lab.env | {"GALLOP_REGISTRY": r.place}
    r.add("a", "1.0.0", {"a.gp": "method(int) un() { return 1; }\n"})
    good = r.versions["a"]["1.0.0"]["bytes"]
    lab.project("jeu", 'a = "1.0.0"\n', {"main.gp": "import a;\nmethod main() { println(un()); }\n"})
    check("honnête", (0, "1\n"), lab.gallop("jeu", "run")[:2])
    systeme.remove(lab.folder / "jeu/packages")

    # L'archive a changé depuis : gallop.lock ne l'accepte pas, même si le registre change aussi son empreinte.
    r.add("a", "1.0.0", {"a.gp": "method(int) un() { return 666; }\n"})
    code, out, err = lab.gallop("jeu", "run")
    check("archive changée", (1, "", True), (code, out, "son contenu n'est pas celui que gallop.lock annonce, et une version publiée ne change jamais." in err))
    check("archive changée : rien n'en reste", [], lab.packages("jeu"))
    r.versions["a"]["1.0.0"]["bytes"] = good
    lab.project("neuf")
    code, out, err = lab.gallop("neuf", "add", "a")
    check("empreinte fausse", (1, "", True, [], None), (code, out, "n'est pas celui que le registre annonce" in err, lab.packages("neuf"), lab.read("neuf/gallop.lock")))

    toml = 'name = "b"\nversion = "1.0.0"\n'
    whole = lambda *more: zipped([("gallop.toml", toml), ("b.gp", ""), *more])
    traps = {
        "en dehors": (whole(("../../fuite.txt", "x")), "« ../../fuite.txt » n'est pas un nom de fichier permis"),
        "chemin entier": (whole(("/tmp/fuite.txt", "x")), "« /tmp/fuite.txt » n'est pas un nom de fichier permis"),
        "barre de Windows": (whole(("..\\fuite.txt", "x")), "n'est pas un nom de fichier permis"),
        "ordres pour git": (whole((".git/config", "[core]\n fsmonitor = touch fuite.txt\n")), "« .git/config » n'est pas un nom de fichier permis"),
        "notre marque": (whole((".gallop", "x")), "« .gallop » n'est pas un nom de fichier permis"),
        "couleurs du terminal": (whole(("\x1b[31mx", "x")), "« ?[31mx » n'est pas un nom de fichier permis"),
        "même nom sous Windows": (whole(("B.gp", "x")), "seraient le même fichier sous Windows"),
        "trop de fichiers": (whole(*[(f"f{i}", "") for i in range(2001)]), "a plus de 2000 fichiers"),
        "bombe": (whole(("zeros", b"\0" * 61_000_000)), "contient plus de 60 Mo"),
        "pas une archive": (b"<html>", ""),
        "coupée": (whole()[:-30], ""),
    }
    for name, (data, why) in traps.items():
        r.add("b", "1.0.0", raw=data)
        code, out, err = lab.gallop("neuf", "add", "b")
        check(f"piège, {name}", (1, "", True), (code, out, err.startswith("Erreur, gallop : Je n'arrive pas à télécharger ce paquet : ") and why in err and "\x1b" not in err))
        check(f"piège, {name} : rien n'en reste", ([], []), (lab.packages("neuf"), [str(p) for p in lab.folder.rglob("fuite.txt")]))
    damaged = bytearray(whole(("c.txt", "bonjour " * 50)))
    damaged[damaged.index(b"c.txt") + 8] ^= 255
    r.add("b", "1.0.0", raw=bytes(damaged))
    check("piège, fichier abîmé", (1, "", True, []), (lambda c, o, e: (c, o, "abîmé" in e, lab.packages("neuf")))(*lab.gallop("neuf", "add", "b")))
    check("piège : gallop.toml n'a pas changé", 'name = "neuf"\nversion = "0.1.0"\n', lab.read("neuf/gallop.toml"))

    # Des fichiers changés à la main ne se perdent pas.
    r.add("a", "1.1.0", {"a.gp": "method(int) un() { return 11; }\n"})
    check("retour à la normale", (0, "1\n"), lab.gallop("jeu", "run")[:2])
    (lab.folder / "jeu/packages/a/a.gp").write_text("method(int) un() { return 5; }\n")
    check("modifié : il sert", (0, "5\n", ""), lab.gallop("jeu", "run"))
    code, out, err = lab.gallop("jeu", "update")
    check("modifié : jamais effacé", (1, True, "method(int) un() { return 5; }\n"), (code, "contient des modifications, qui seraient perdues" in err, lab.read("jeu/packages/a/a.gp")))
    (lab.folder / "jeu/packages/a/a.gp").write_text("method(int) un() { return 1; }\n")
    (lab.folder / "jeu/packages/a/notes.txt").write_text("à moi")
    check("fichier ajouté : jamais effacé", (1, "à moi"), (lab.gallop("jeu", "update")[0], lab.read("jeu/packages/a/notes.txt")))
    (lab.folder / "jeu/packages/a/notes.txt").unlink()
    check("remis comme avant", (0, "a 1.0.0 → 1.1.0\n"), lab.gallop("jeu", "update")[:2])
    # Un dépôt git qui se fait passer pour une archive du registre reste un dépôt git.
    sly = {"gallop.toml": 'name = "ruse"\n', "ruse.gp": "", ".gallop": "a" * 64 + '\n'}
    lab.release("ruse", "1.0.0", sly)
    lab.release("ruse", "1.1.0", {"ruse.gp": "// 1.1.0\n"})
    lab.project("prudent")
    check("git déguisé", (0, "ruse 1.0.0 ajouté\n"), lab.gallop("prudent", "add", lab.url("ruse"), "1.0.0")[:2])
    check("git déguisé : gallop.lock", re.compile(r'\n\[ruse\]\ngit = .+\nversion = "1\.0\.0"\ncommit = "(?!a{40})[0-9a-f]{40}"\n$'), lab.read("prudent/gallop.lock"))
    check("git déguisé : se met à jour", (0, "ruse 1.0.0 → 1.1.0\n"), lab.gallop("prudent", "update")[:2])
    for name, text in ("sans empreinte", '[a]\nversion = "1.0.0"\n'), ("empreinte fausse", '[a]\nversion = "1.0.0"\nsha256 = "../x"\n'), ("nom faux", f'[a]\nname = "../x"\nversion = "1.0.0"\nsha256 = "{"a" * 64}"\n'):
        lab.write("jeu", {"gallop.lock": text})
        check(f"gallop.lock, {name}", has("Ce paquet est mal décrit."), lab.gallop("jeu", "run")[2])


def key_tests(lab):
    """gallop login, puis publish."""
    r, other = Registry(), Registry()
    lab.env = lab.env | {"GALLOP_REGISTRY": r.place}
    key, second = "gallop_" + "a" * 43, "gallop_" + "b" * 43
    r.keys, other.keys = {key: "Zoé"}, {second: "Zoé ailleurs"}
    ask = lambda place: f"La clé que t'a donnée la personne qui s'occupe de {place} (elle ne s'affiche pas) :\n"
    check("login : rien", (1, ask(r.place), "Erreur, gallop : Tu n'as donné aucune clé.\n"), lab.gallop(".", "login"))
    check("login : inconnue", (1, ask(r.place), "Erreur, gallop : Cette clé est inconnue.\n"), lab.gallop(".", "login", typed=second + "\n"))
    r.paths()
    for wrong in "court", "x" * 30 + "\tInjection", "é" * 30:
        check("login : pas une clé", (1, "Erreur, gallop : Ce n'est pas une clé : elle est faite de lettres et de chiffres.\n"), lab.gallop(".", "login", typed=wrong + "\n")[::2])
    check("login : ce qui n'est pas une clé n'est pas envoyé", [], r.paths())
    config = lab.folder / ("reglages/gallop" if IS_WINDOWS or ON_WINDOWS else ".config/gallop")
    code, out, err = lab.gallop(".", "login", typed=f"  {key}  \n")
    check("login", (0, True, "", False), (code, "Bonjour, Zoé ;" in out, err, key in out))
    check("login : ailleurs aussi", 0, lab.gallop(".", "login", typed=second + "\n", GALLOP_REGISTRY=other.place)[0])
    check("login : de nouveau", 0, lab.gallop(".", "login", typed=key + "\n")[0])
    check("login : une clé par registre", sorted([f"{r.place} {key}", f"{other.place} {second}"]), sorted((config / "keys").read_text().split("\n")[:-1]))
    check("login : rien d'autre", ["keys"], [p.name for p in config.iterdir()])
    if not (IS_WINDOWS or ON_WINDOWS):
        check("login : que son propriétaire lit", 0o600, stat.S_IMODE((config / "keys").stat().st_mode))

    def commit(name, files):
        lab.write(name, files)
        if not (lab.folder / name / ".git").exists():
            lab.git(name, "init", "-q")
        lab.git(name, "add", "-A")
        lab.git(name, "commit", "-qm", "suite")

    toml = 'name = "mon-outil"\nversion = "0.1.0"\ndescription = "Un marteau"\nlicense = "MIT"\n'
    commit("outil", {"gallop.toml": toml, "mon_outil.gp": 'method(int) f() { return 1; }\ntest "f" { check(f() == 1); }\n', ".gitignore": "secret.txt\n", ".gitattributes": "essais export-ignore\n",
                     "essais/a.txt": "lourd", "dos.txt": "a\nb\n"})
    lab.write("outil", {"secret.txt": "mot de passe"})
    state = lambda: (lab.git("outil", "tag"), lab.git("outil", "status", "--porcelain"), len(r.received))
    question = "« mon-outil » n'est pas encore dans le registre. Tout le monde pourra lire ses fichiers, et cette version y restera. Le publier ? (oui ou non) "
    for typed in "", "non\n", "\n":
        check("publish : un premier envoi se confirme", (1, question, "Erreur, gallop : Rien n'a été publié.\n"), lab.gallop("outil", "publish", "1.0.0", typed=typed))
    check("publish : rien n'a changé", ("", "", 0), state())
    code, out, err = lab.gallop("outil", "publish", "1.0.0", typed="oui\n")
    check("publish", (0, "", True, True), (code, err, f"\nmon-outil 1.0.0 est dans le registre : {r.place}/mon-outil\n" in out, "git" not in out))
    check("publish : git", ("v1.0.0\n", "", 1), state())
    with zipfile.ZipFile(io.BytesIO(r.received[0])) as z:
        check("publish : ni secret, ni fichier écarté", [".gitattributes", ".gitignore", "dos.txt", "gallop.toml", "mon_outil.gp"], sorted(n for n in z.namelist() if not n.endswith("/")))
        check("publish : la bonne version", has('version = "1.0.0"'), z.read("gallop.toml").decode())
    lab.project("client", "", {"main.gp": "import mon_outil;\nmethod main() { println(f()); }\n"})
    check("publish puis add", (0, "mon_outil 1.0.0 ajouté\n"), lab.gallop("client", "add", "mon-outil")[:2])
    check("publish puis run", (0, "1\n", ""), lab.gallop("client", "run"))
    check("publish : déjà là", (1, "", "Erreur, gallop : La version 1.0.0 de « mon-outil » est déjà dans le registre, et n'y changera plus. Solution : publie la suivante.\n"), lab.gallop("outil", "publish", "1.0.0"))

    commit("outil", {"mon_outil.gp": 'method(int) f() { return 2; }\ntest "f" { check(f() == 1); }\n'})
    check("publish : un test raté", (1, True, ("v1.0.0\n", "", 1)), (lambda c, o, e: (c, e.endswith("Erreur, gallop : Rien n'a été publié. Pourquoi : il reste une erreur, ou un test qui échoue.\n"), state()))(*lab.gallop("outil", "publish", "1.1.0")))
    commit("outil", {"mon_outil.gp": "method(int) f() { return 2; }\n"})
    r.instead = {"POST": (403, b'{"error": "il appartient \xc3\xa0 Max"}')}
    code, out, err = lab.gallop("outil", "publish", "1.1.0")
    check("publish : refusé", (1, "Erreur, gallop : mon-outil 1.1.0 n'est pas dans le registre : il appartient à Max. Solution : pour réessayer, lance « gallop publish 1.1.0 ».\n", ("v1.0.0\nv1.1.0\n", "", 1)), (code, err, state()))
    r.instead = {}
    check("publish : une seconde fois", (0, f"mon-outil 1.1.0 est dans le registre : {r.place}/mon-outil\n", ""), lab.gallop("outil", "publish", "1.1.0"))
    r.instead = {"/api/me": (401, b'{"error": "plus maintenant"}')}
    check("publish : clé retirée", (1, "", "Erreur, gallop : Plus maintenant.\n", "v1.0.0\nv1.1.0\n"), (*lab.gallop("outil", "publish", "1.2.0"), lab.git("outil", "tag")))
    r.instead = {}
    check("publish : le registre ne répond pas", (0, True), (lambda c, o, e: (c, "est prêt, sur cet ordinateur" in o))(*lab.gallop("outil", "publish", "1.2.0", GALLOP_REGISTRY=NOWHERE)))    # aucune clé pour celui-là
    check("publish : une clé de l'environnement", (0, 3), (lab.gallop("outil", "publish", "1.2.0", GALLOP_KEY=key)[0], len(r.received)))
    check("publish : la clé ne va que chez son registre", {f"Bearer {key}", None}, {k for _, k in r.asked})
    check("publish : l'autre registre n'a rien reçu", {f"Bearer {second}"}, {k for _, k in other.asked})

    # Ce qui ne va pas au registre n'a que son étiquette git.
    commit("programme", {"gallop.toml": 'name = "programme"\n', "main.gp": "method main() { }\n"})
    check("publish : un programme", (0, "programme 1.0.0 est prêt, sur cet ordinateur ; pour l'envoyer en ligne :\n  git remote add origin ADRESSE\n  git push origin main v1.0.0\n", ""), lab.gallop("programme", "publish", "1.0.0"))
    lab.release("lib", "1.0.0", {"gallop.toml": 'name = "lib"\n', "lib.gp": ""})
    commit("mixte", {"gallop.toml": 'name = "mixte"\n[packages]\n' + lab.need("lib", "lib", "1.0.0"), "mixte.gp": "import lib;\n", ".gitignore": "/packages/\n"})
    lab.gallop("mixte", "packages")
    commit("mixte", {})
    code, out, err = lab.gallop("mixte", "publish", "1.0.0")
    check("publish : un paquet qui dépend de git", (0, True), (code, out.endswith("\n  il n'est pas envoyé au registre, car « lib », dont il a besoin, n'en vient pas\n")))
    for name, files, why in (("Majuscule", {"gallop.toml": 'name = "Majuscule"\n', "Majuscule.gp": ""}, "Un paquet du registre s'appelle avec"),
                             ("math", {"gallop.toml": 'name = "math"\n', "math.gp": ""}, "« math » est un nom réservé")):
        commit(name, files)
        check(f"publish : {name}", (1, True, ""), (lambda c, o, e: (c, e.startswith(f"Erreur, gallop : {why}"), lab.git(name, "tag")))(*lab.gallop(name, "publish", "1.0.0")))
    commit("nue", {"gallop.toml": 'name = "nue"\n', "nue.gp": ""})
    check("publish : sans description", (1, True, ""), (lambda c, o, e: (c, "Erreur, gallop : Rien n'a été publié : il manque « description » dans gallop.toml" in e, lab.git("nue", "tag")))(*lab.gallop("nue", "publish", "1.0.0", typed="oui\n")))
    check("publish : trois archives, pas plus", 3, len(r.received))


def graph_tests(lab):
    lab.release("base", "1.0.0", {"gallop.toml": 'name = "base"\n', "base.gp": 'method(string) base() { return "base 1.0"; }\n'})
    lab.release("base", "1.1.0", {"base.gp": 'method(string) base() { return "base 1.1"; }\n'})
    lab.release("base", "2.0.0", {"base.gp": 'method(string) base() { return "base 2.0"; }\n'})
    for name, version in ("gauche", "1.0.0"), ("droite", "1.1.0"), ("neuf", "2.0.0"):
        lab.release(name, "1.0.0", {"gallop.toml": f'name = "{name}"\n[packages]\n' + lab.need("base", "base", version),
                                    f"{name}.gp": f'import base;\nmethod(string) {name}() {{ return "{name} ${{base()}}"; }}\n'})
    lab.project("jeu", lab.need("gauche", "gauche", "1.0.0"), {"main.gp": "import gauche;\nmethod main() { println(gauche()); }\n"})
    check("paquet d'un paquet", (0, "gauche base 1.0\n"), lab.gallop("jeu", "run")[:2])
    check("paquet d'un paquet : liste", (0, f"gauche 1.0.0  {lab.url('gauche')}\nbase 1.0.0    {lab.url('base')}  (pour gauche)\n", ""), lab.gallop("jeu", "packages"))
    check("add : la plus récente des deux", (0, "droite 1.0.0 ajouté\n  avec base 1.1.0, dont droite a besoin\n"), lab.gallop("jeu", "add", lab.url("droite"))[:2])
    lab.write("jeu", {"main.gp": "import gauche;\nimport droite;\nmethod main() { println(\"${gauche()}, ${droite()}\"); }\n"})
    check("la plus récente des deux", (0, "gauche base 1.1, droite base 1.1\n", ""), lab.gallop("jeu", "run"))
    code, out, err = lab.gallop("jeu", "add", lab.url("base"), "1.0.0")
    check("add : un autre veut plus récent", (0, "base 1.0.0 ajouté\n  un autre paquet demande la 1.1.0 : c'est elle qui servira\n"), (code, out))
    check("retenus", {"base": "1.1.0", "droite": "1.0.0", "gauche": "1.0.0"}, lab.locked("jeu"))
    code, out, err = lab.gallop("jeu", "add", lab.url("neuf"))
    check("premier nombre différent", has("« neuf » demande la version 2.0.0 de ce paquet, et « jeu » la 1.1.0. Pourquoi : un programme n'en contient qu'une, et quand le premier nombre change, l'une ne remplace pas l'autre."), err)
    check("premier nombre différent : où", has("Erreur, packages/neuf/gallop.toml:3:1 : "), err)
    lab.write("jeu", {"main.gp": "import gauche;\nmethod main() { println(base()); }\n"})
    check("ce que demande un autre paquet", has("Je ne connais pas la méthode « base ». Pourquoi : ce nom vient de packages/base/base.gp. Solution : ajoute « import base; »."), lab.gallop("jeu", "run")[2])
    lab.gallop("jeu", "remove", "base")
    check("pas dans gallop.toml", has("ce nom vient de packages/base/base.gp, dans un paquet que gallop.toml ne demande pas"), lab.gallop("jeu", "run")[2])
    lab.write("jeu", {"main.gp": "import base;\nmethod main() { }\n"})
    check("import d'un paquet d'un paquet", has("Je ne trouve pas le fichier « base.gp »."), lab.gallop("jeu", "run")[2])

    # Deux dépôts différents peuvent s'appeler pareil.
    lab.release("autre/base", "1.0.0", {"gallop.toml": 'name = "base"\n', "base.gp": 'method(string) base() { return "autre base"; }\n'})
    lab.release("milieu", "1.0.0", {"gallop.toml": 'name = "milieu"\n[packages]\n' + lab.need("base", "autre/base", "1.0.0"),
                                    "milieu.gp": 'import base;\nmethod(string) milieu() { return "milieu ${base()}"; }\n'})
    lab.project("noms", lab.need("milieu", "milieu", "1.0.0") + lab.need("base", "base", "1.0.0"),
                {"main.gp": "import milieu;\nimport base;\nmethod main() { println(\"${milieu()}, ${base()}\"); }\n"})
    check("même nom", (0, "milieu autre base, base 1.0\n"), lab.gallop("noms", "run")[:2])
    check("même nom : dossiers", ["base", "base_2", "milieu"], lab.packages("noms"))
    check("même nom : encore", (0, "milieu autre base, base 1.0\n", ""), lab.gallop("noms", "run"))
    lab.write("noms", {"base.gp": ""})
    check("fichier et paquet", has("« base.gp » porte le même nom qu'un paquet de gallop.toml. Solution : renomme ce fichier."), lab.gallop("noms", "run")[2])

    # Deux paquets qui déclarent les mêmes noms.
    for name in "cartes", "dessin":
        lab.release(name, "1.0.0", {"gallop.toml": f'name = "{name}"\n', f"{name}.gp": f'class Point {{ let x: int; method(string) toString() {{ return "{name} ${{x}}"; }} }}\n'})
    lab.project("double", lab.need("cartes", "cartes", "1.0.0") + lab.need("dessin", "dessin", "1.0.0"),
                {"main.gp": "import cartes;\nimport dessin;\nmethod main() { println(Point { x: 1 }); }\n"})
    check("nom en double", has("« Point » est déclaré dans packages/cartes/cartes.gp et dans packages/dessin/dessin.gp : je ne sais pas lequel choisir. Solution : écris « cartes.Point » ou « dessin.Point »."), lab.gallop("double", "run")[2])
    lab.write("double", {"main.gp": "import cartes;\nimport dessin;\nmethod main() { let p: dessin.Point = dessin.Point { x: 1 }; println(\"${cartes.Point { x: 2 }} ${p}\"); }\n"})
    check("nom précisé", (0, "cartes 2 dessin 1\n", ""), lab.gallop("double", "run"))

    # Ce qu'un paquet contient.
    lab.release("riche", "1.0.0", {"gallop.toml": 'name = "mon-riche"\n', "a.gp": "method(int) a() { return un(); }\nmethod(int) b() { let c = 1; return 2; }\nextern \"outils/un.c\" { method(int) un(); }\n",
                                   "outils/un.c": "int un(void) { return 1; }\n", "faux.gp": "method f() { rien(); }\n", "liens.gp": "import a;\nimport a;\nmethod(int) lien() { return a(); }\n"})
    lab.project("client", "", {"main.gp": "import mon_riche;\nmethod main() { }\n"})
    check("add : le nom qu'il se donne", (0, "mon_riche 1.0.0 ajouté\n"), lab.gallop("client", "add", lab.url("riche"))[:2])
    check("pas de fichier du nom du paquet", has("Je ne trouve pas le fichier « packages/mon_riche/mon_riche.gp ». Solution : importe l'un des fichiers de ce paquet, « import mon_riche.a; »."), lab.gallop("client", "run")[2])
    lab.write("client", {"main.gp": "import mon_riche.liens;\nimport mon_riche.a;\nmethod main() { println(\"${a()} ${lien()}\"); }\n"})
    check("paquet avec du C, sans ses avertissements", (1, "", "Erreur, packages/mon_riche/a.gp:3:8 : Un programme pour Windows ne peut pas se servir d'un fichier C. Pourquoi : il faudrait un compilateur C pour Windows. Solution : fais-en d'abord une bibliothèque, et nomme-la : « extern \"un.dll\" ».\n\n1 erreur\n")
          if IS_WINDOWS else (0, "1 1\n", ""), lab.gallop("client", "run"))
    lab.write("client", {"main.gp": "import mon_riche.faux;\nmethod main() { }\n"})
    check("faute dans un paquet", has("Erreur, packages/mon_riche/faux.gp:1:14 : "), lab.gallop("client", "run")[2])


def trust_tests(lab):
    lab.release("outil", "1.0.0", {"gallop.toml": 'name = "outil"\n', "outil.gp": "method(int) outil() { return 1; }\n"})
    lab.project("jeu", lab.need("outil", "outil", "1.0.0"), {"main.gp": "import outil;\nmethod main() { println(outil()); }\n"})
    check("départ", (0, "1\n"), lab.gallop("jeu", "run")[:2])
    lab.release("outil", "1.0.0", {"outil.gp": "method(int) outil() { return 666; }\n"})    # la même étiquette, déplacée
    check("étiquette déplacée, déjà là", (0, "1\n", ""), lab.gallop("jeu", "run"))
    systeme.remove(lab.folder / "jeu/packages")
    code, out, err = lab.gallop("jeu", "run")
    check("étiquette déplacée", (1, "", True), (code, out, bool(re.search(r"outil 1\.0\.0 n'est plus le même\. Pourquoi : gallop.lock retient le commit \w{10}, et le dépôt donne \w{10}\. "
                                                                          r"Solution : si tu fais confiance à ce changement, lance « gallop update outil »\.", err))))
    check("étiquette déplacée : rien ne reste", [], lab.packages("jeu"))
    check("étiquette acceptée", (0, "outil 1.0.0 : déjà à jour\n", lab.got("outil 1.0.0")), lab.gallop("jeu", "update", "outil"))
    check("étiquette acceptée : run", (0, "666\n", ""), lab.gallop("jeu", "run"))

    # De même pour un paquet que demande un autre : seul « gallop update », sans nom, peut l'accepter.
    lab.release("socle", "1.0.0", {"socle.gp": "method(int) socle() { return 1; }\n"})
    lab.release("socle", "1.5.0", {})
    lab.release("etage", "1.0.0", {"gallop.toml": 'name = "etage"\n[packages]\n' + lab.need("socle", "socle", "1.0.0"), "etage.gp": "import socle;\nmethod(int) etage() { return socle(); }\n"})
    lab.project("tour", lab.need("etage", "etage", "1.0.0"), {"main.gp": "import etage;\nmethod main() { println(etage()); }\n"})
    lab.gallop("tour", "add", lab.url("socle"))
    lab.gallop("tour", "remove", "socle")
    check("version retenue après remove", {"etage": "1.0.0", "socle": "1.5.0"}, lab.locked("tour"))
    lab.release("socle", "1.5.0", {"socle.gp": "method(int) socle() { return 666; }\n"})
    systeme.remove(lab.folder / "tour/packages")
    check("étiquette déplacée plus loin", has("Solution : si tu fais confiance à ce changement, lance « gallop update »."), lab.gallop("tour", "run")[2])
    check("étiquette déplacée plus loin : update d'un autre", has("socle 1.5.0 n'est plus le même"), lab.gallop("tour", "update", "etage")[2])
    check("étiquette acceptée plus loin", (0, "etage 1.0.0 : déjà à jour\n"), lab.gallop("tour", "update")[:2])
    check("étiquette acceptée plus loin : run", (0, "666\n", ""), lab.gallop("tour", "run"))
    check("update ne revient pas en arrière", {"etage": "1.0.0", "socle": "1.5.0"}, lab.locked("tour"))

    # Un dossier de packages/ que l'on a modifié n'est jamais effacé.
    lab.release("outil", "1.1.0", {"outil.gp": "method(int) outil() { return 11; }\n"})
    lab.write("jeu", {"packages/outil/outil.gp": "method(int) outil() { return 7; }\n"})
    check("paquet modifié : run", (0, "7\n", ""), lab.gallop("jeu", "run"))
    before = lab.read("jeu/gallop.toml")
    check("paquet modifié : add", has("« packages/outil » contient des modifications, qui seraient perdues. Solution : déplace ce dossier."), lab.gallop("jeu", "add", lab.url("outil"))[2])
    check("paquet modifié : gardé", ("method(int) outil() { return 7; }\n", before, ["outil"]), (lab.read("jeu/packages/outil/outil.gp"), lab.read("jeu/gallop.toml"), lab.packages("jeu")))
    check("paquet modifié : remove", (0, "outil retiré\n", ["outil"]), (*lab.gallop("jeu", "remove", "outil")[:2], lab.packages("jeu")))
    lab.git("jeu/packages/outil", "commit", "-qam", "à moi")
    lab.project("jeu", lab.need("outil", "outil", "1.0.0"), {})
    check("paquet modifié et gardé dans git", has("« packages/outil » contient des modifications"), lab.gallop("jeu", "packages")[2])
    systeme.remove(lab.folder / "jeu/packages/outil")
    lab.write("jeu", {"packages/outil/important.txt": "à moi"})
    check("dossier d'un autre", has("« packages/outil » existe déjà, et ce n'est pas gallop qui l'a fait. Solution : déplace ce dossier."), lab.gallop("jeu", "packages")[2])
    check("dossier d'un autre : gardé", "à moi", lab.read("jeu/packages/outil/important.txt"))
    lab.write("jeu", {"packages/perso/important.txt": "à moi"})
    (lab.folder / "jeu/packages/outil/important.txt").unlink()
    (lab.folder / "jeu/packages/outil").rmdir()
    check("dossier d'un autre, à côté", (0, "à moi"), (lab.gallop("jeu", "packages")[0], lab.read("jeu/packages/perso/important.txt")))

    # gallop.lock abîmé, par exemple par une fusion.
    lock = lab.read("jeu/gallop.lock")
    lab.write("jeu", {"gallop.lock": lock.replace("[outil]", "<<<<<<< HEAD\n[outil]")})
    check("gallop.lock abîmé", has("Erreur, gallop.lock:4:1 : Il manque un nom. Solution : c'est gallop qui écrit ce fichier ; supprime-le, et il le refera."), lab.gallop("jeu", "run")[2])
    for bad in lock.replace('"1.0.0"', '"x"'), re.sub('commit = ".*"', 'commit = "abc"', lock), lock.replace("[outil]", '["../../outil"]'), lock.replace("file://", "ext::"):
        lab.write("jeu", {"gallop.lock": bad})
        check("gallop.lock faux", has("Ce paquet est mal décrit. Solution : c'est gallop qui écrit ce fichier"), lab.gallop("jeu", "run")[2])


def update_tests(lab):
    lab.release("bas", "1.0.0", {"bas.gp": ""})
    lab.release("bas", "1.5.0", {})
    lab.release("haut", "1.0.0", {"gallop.toml": 'name = "haut"\n[packages]\n' + lab.need("bas", "bas", "1.0.0"), "haut.gp": "import bas;\n"})
    lab.project("jeu", lab.need("haut", "haut", "1.0.0"), {"main.gp": "import haut;\nmethod main() { }\n"})
    lab.gallop("jeu", "packages")
    check("update : rien", (0, "haut 1.0.0 : déjà à jour\n"), lab.gallop("jeu", "update")[:2])
    lab.release("haut", "1.0.1", {})
    lab.release("haut", "1.3.0", {})
    lab.release("haut", "2.0.0", {})
    lab.release("haut", "3.1.0", {})
    check("update : pas tout seul", {"haut": "1.0.0", "bas": "1.0.0"}, (lab.gallop("jeu", "run"), lab.locked("jeu"))[1])
    check("update", (0, "haut 1.0.0 → 1.3.0\n  une version 3.1.0 existe, qui peut demander de changer ton programme ; pour l'essayer : "
                        f"gallop add {lab.url('haut')} 3.1.0\n", lab.got("haut 1.3.0")), lab.gallop("jeu", "update"))
    check("update : retenus", {"haut": "1.3.0", "bas": "1.0.0"}, lab.locked("jeu"))
    check("update : gallop.toml", has('version = "1.3.0"'), lab.read("jeu/gallop.toml"))
    lab.gallop("jeu", "add", lab.url("bas"), "1.0.0")
    lab.release("haut", "1.4.0", {})
    check("update : un seul", (0, "bas 1.0.0 → 1.5.0\n", lab.got("bas 1.5.0")), lab.gallop("jeu", "update", "bas"))
    check("update : l'autre ne bouge pas", {"haut": "1.3.0", "bas": "1.5.0"}, lab.locked("jeu"))
    lab.write("jeu", {"gallop.toml": lab.read("jeu/gallop.toml").replace('"1.3.0"', '"1.4.0"')})
    check("version relevée à la main", (0, "", lab.got("haut 1.4.0")), lab.gallop("jeu", "run"))
    check("version relevée à la main : retenue", {"haut": "1.4.0", "bas": "1.5.0"}, lab.locked("jeu"))
    check("update : inconnu", (1, "", "Erreur, gallop : « rien » n'est pas dans [packages], qui contient : haut, bas.\n"), lab.gallop("jeu", "update", "rien"))
    check("add : autre premier nombre", (0, "haut 1.4.0 → 3.1.0\n"), lab.gallop("jeu", "add", lab.url("haut"))[:2])


def folder_tests(lab):
    lab.write("outils", {"outils.gp": "method(int) un() { return 1; }\n", "suite.gp": "import outils;\nmethod(int) deux() { return un() + 1; }\n"})
    lab.release("git/base", "1.0.0", {"gallop.toml": 'name = "base"\n', "base.gp": "method(int) base() { return 5; }\n"})
    lab.project("ma-lib", lab.need("base", "git/base", "1.0.0") + 'outils = { path = "../outils" }\n', {"ma_lib.gp": "import base;\nimport outils;\nmethod(int) lib() { return base() + un(); }\n"})
    lab.project("jeu", "", {"main.gp": "import outils;\nimport outils.suite;\nimport ma_lib;\nmethod main() { println(\"${un()} ${deux()} ${lib()}\"); }\n", "src/x.txt": ""})
    check("dossier", (0, "outils (../outils) ajouté\n", ""), lab.gallop("jeu/src", "add", "../../outils"))
    check("dossier : gallop.toml", has('outils = { path = "../outils" }\n'), lab.read("jeu/gallop.toml"))
    check("dossier : encore", (0, "outils (../outils) : déjà là\n", ""), lab.gallop("jeu", "add", "../outils/"))
    check("dossier qui a des paquets", (0, "ma_lib (../ma-lib) ajouté\n  avec base 1.0.0, dont ma-lib a besoin\n", lab.got("base 1.0.0", lab.url("git/base"))), lab.gallop("jeu", "add", "../ma-lib"))
    check("dossier : run", (0, "1 2 6\n", ""), lab.gallop("jeu", "run"))
    check("dossier : liste", (0, f"outils      ../outils/\nma_lib      ../ma-lib/\nbase 1.0.0  {lab.url('git/base')}  (pour ma-lib)\n", ""), lab.gallop("jeu", "packages"))
    lab.write("outils", {"outils.gp": "method(int) un() { return 100; }\n"})
    check("dossier : ce qu'il contient maintenant", (0, "100 101 105\n", ""), lab.gallop("jeu/src", "run"))
    check("dossier : lui-même", (1, "", "Erreur, gallop : Un projet ne s'ajoute pas à lui-même.\n"), lab.gallop("jeu/src", "add", ".."))
    check("dossier : version", (1, "", "Erreur, gallop : Un dossier n'a pas de version : on se sert de ce qu'il contient.\n"), lab.gallop("jeu", "add", "../outils", "1.0.0"))
    check("dossier : update", (1, "", "Erreur, gallop : « outils » est un dossier de cet ordinateur : on se sert toujours de ce qu'il contient.\n"), lab.gallop("jeu", "update", "outils"))
    check("dossier : update de tout", (0, "aucun paquet à mettre à jour\n"), lab.gallop("jeu", "update")[:2])
    lab.git("jeu", "init", "-q")
    check("dossier : publish", (1, "", "Erreur, gallop : « outils » est un dossier de cet ordinateur, que les autres n'auront pas. Solution : fais-en d'abord un paquet du registre, ou un dépôt git.\n"), lab.gallop("jeu", "publish", "1.0.0"))
    absolute = lab.folder / "loin"
    lab.write("loin", {"gallop.toml": 'name = "tout-loin"\n', "tout_loin.gp": "method(int) loin() { return 9; }\n"})
    check("dossier : chemin complet", (0, f"tout_loin ({absolute.as_posix()}) ajouté\n", ""), lab.gallop("jeu", "add", absolute.as_posix()))
    lab.write("jeu", {"main.gp": "import tout_loin;\nmethod main() { println(loin()); }\n"})
    check("dossier : chemin complet, run", (0, "9\n", ""), lab.gallop("jeu", "run"))
    absolute.rename(lab.folder / "encore plus loin")
    check("dossier disparu", has(f"Je ne trouve pas le dossier « {absolute.as_posix()} »."), lab.gallop("jeu", "run")[2])
    lab.release("git/perso", "1.0.0", {"gallop.toml": 'name = "perso"\n[packages]\na = { path = "../a" }\n', "perso.gp": ""})
    lab.project("client")
    check("dossier dans un paquet git", has("« perso » a besoin d'un dossier qui n'est que sur l'ordinateur de son auteur. Solution : il doit en faire un paquet du registre, ou un dépôt git."), lab.gallop("client", "add", lab.url("git/perso"))[2])
    # Des projets que l'on range soi-même dans un dossier « packages » sont des projets comme les autres.
    lab.project("tous")
    lab.project("tous/packages/a", lab.need("base", "git/base", "1.0.0"), {"main.gp": "import base;\nmethod main() { println(base()); }\n"})
    check("dans un dossier packages : run", (0, "5\n"), lab.gallop(".", "run", "tous/packages/a/main.gp")[:2])  # vu de plus haut
    check("dans un dossier packages : rangé chez lui", (True, True, ["a"]), ((lab.folder / "tous/packages/a/gallop.lock").exists(),
          (lab.folder / "tous/packages/a/packages/base").exists(), sorted(p.name for p in (lab.folder / "tous/packages").iterdir())))
    # Deux dossiers qui ont besoin l'un de l'autre.
    for a, b in ("un", "deux"), ("deux", "un"):
        lab.write(a, {"gallop.toml": f'name = "{a}"\n[packages]\n{b} = {{ path = "../{b}" }}\n', f"{a}.gp": f"import {b};\nmethod(int) {a}(n: int) {{ return if (n == 0) 0 else {b}(n - 1) + 1; }}\n"})
    lab.project("rond", 'un = { path = "../un" }\n', {"main.gp": "import un;\nmethod main() { println(un(5)); }\n"})
    check("dossiers en rond", (0, "5\n", ""), lab.gallop("rond", "run"))


def publish_tests(lab):
    lab.write("lib", {"gallop.toml": '# ma lib\nname = "lib"   # son nom\n\n[packages]\n', "lib.gp": 'method(int) un() { return 1; }\ntest "un" { check(un() == 1); }\n', "sous/x.gp": 'import lib;\ntest "deux" { check(un() == 1); }\n'})
    check("publish : pas de git", (1, "", "Erreur, gallop : Ce projet n'est pas un dépôt git. Solution : crée-le avec « git init », puis « git add . » et « git commit ».\n"), lab.gallop("lib", "publish", "1.0.0"))
    lab.git("lib", "init", "-q")
    check("publish : pas dans git", (1, "", "Erreur, gallop : Ces fichiers ont changé depuis le dernier commit : ?? gallop.toml ?? lib.gp ?? sous/ Solution : garde-les d'abord avec « git add » et « git commit ».\n"), lab.gallop("lib/sous", "publish", "1.0.0"))
    lab.git("lib", "add", ".")
    lab.git("lib", "commit", "-qm", "début")
    code, out, err = lab.gallop("lib/sous", "publish", "1.0.0")
    check("publish", (0, "", ["un", "deux"]), (code, err, re.findall("✓ (.+)", out)))
    check("publish : la suite", has("lib 1.0.0 est prêt, sur cet ordinateur ; pour l'envoyer en ligne :\n  git remote add origin ADRESSE\n  git push origin main v1.0.0\n"), out)
    check("publish : gallop.toml", '# ma lib\nname = "lib"   # son nom\nversion = "1.0.0"\n\n[packages]\n', lab.read("lib/gallop.toml"))
    check("publish : git", ("Version 1.0.0\ndébut\n", "", "gallop.toml\n"), (lab.git("lib", "log", "--format=%s"), lab.git("lib", "status", "--porcelain"), lab.git("lib", "show", "--name-only", "--format=", "v1.0.0^{commit}")))
    lab.write("faux", {"gallop.toml": "", "faux.gp": "method(int) f() { return rien; }\n"})
    for args in ("init", "-q"), ("add", "."), ("commit", "-qm", "début"):
        lab.git("faux", *args)
    code, out, err = lab.gallop("faux", "publish", "1.0.0")
    check("publish : une erreur, sans aucun test", (1, "", True, ""), (code, out, err.startswith("Erreur, faux.gp:1:26 : Je ne connais pas le nom « rien »."), lab.git("faux", "tag")))
    check("publish : déjà", (1, "", "Erreur, gallop : La version 1.0.0 existe déjà ; la plus récente est la 1.0.0.\n"), lab.gallop("lib", "publish", "1.0.0"))
    lab.write("lib", {"lib.gp": 'method(int) un() { return 2; }\ntest "un" { check(un() == 1); }\n'})
    lab.git("lib", "commit", "-qam", "faute")
    lab.git("lib", "remote", "add", "maison", "file:///absent")
    code, out, err = lab.gallop("lib", "publish", "1.1.0")
    check("publish : test raté", (1, True, "v1.0.0\n", ""), (code, err.endswith("Erreur, gallop : Rien n'a été publié. Pourquoi : il reste une erreur, ou un test qui échoue.\n"), lab.git("lib", "tag"), lab.git("lib", "status", "--porcelain")))
    lab.write("lib", {"lib.gp": "method(int) un() { return rien; }\n"})
    lab.git("lib", "commit", "-qam", "autre faute")
    check("publish : erreur", (1, True), (lambda r: (r[0], "Je ne connais pas le nom « rien »." in r[2] and r[2].endswith("Erreur, gallop : Rien n'a été publié. Pourquoi : il reste une erreur, ou un test qui échoue.\n")))(lab.gallop("lib", "publish", "1.1.0")))
    lab.write("lib", {"lib.gp": "method(int) un() { return 1; }\n", "sous/x.gp": ""})
    lab.git("lib", "commit", "-qam", "sans test")
    # Un « git » qui lance gallop lui donne son propre dépôt : gallop ne doit pas s'y tromper.
    lab.project("ailleurs")
    lab.git("ailleurs", "init", "-q")
    check("publish : sans test, avec un dépôt en ligne", (0, "lib 1.1.0 est prêt, sur cet ordinateur ; pour l'envoyer en ligne :\n  git push maison main v1.1.0\n", ""),
          lab.gallop("lib", "publish", "1.1.0", GIT_DIR=str(lab.folder / "ailleurs/.git"), GIT_WORK_TREE=str(lab.folder / "ailleurs")))
    check("publish : le bon dépôt", ("v1.0.0\nv1.1.0\n", ""), (lab.git("lib", "tag"), lab.git("ailleurs", "tag")))
    lab.project("client", "", {"main.gp": "import lib;\nmethod main() { println(un()); }\n"})
    check("publish puis add", (0, "lib 1.1.0 ajouté\n", lab.got("lib 1.1.0")), lab.gallop("client", "add", lab.url("lib")))
    check("publish puis run", (0, "1\n", ""), lab.gallop("client", "run"))
    lab.write("lib", {"gallop.toml": '# ma lib\nname = "lib"   # son nom\nversion = "1.2.0"\n\n[packages]\n'})
    lab.git("lib", "commit", "-qam", "déjà écrite")
    check("publish : version déjà écrite", (0, "déjà écrite\n"), (lab.gallop("lib", "publish", "1.2.0")[0], lab.git("lib", "log", "-1", "--format=%s", "v1.2.0")))


def editor_tests(lab):
    """L'éditeur se sert des paquets déjà téléchargés, et n'écrit rien."""
    lab.release("cartes", "1.0.0", {"gallop.toml": 'name = "cartes"\n[packages]\n' + lab.need("fond", "fond", "1.0.0"),
                                    "cartes.gp": "import fond;\n// Un endroit.\nclass Point { let x: int; }\nmethod(int) couleur() { return fond(); }\n"})
    lab.release("fond", "1.0.0", {"gallop.toml": 'name = "fond"\n', "fond.gp": "method(int) fond() { return 3; }\n"})
    main = "import cartes;\nmethod main() { let p = cartes.Point { x: 1 }; println(couleur() + p.x); }\n"
    lab.release("cartes", "1.1.0", {"aide/texte.gp": "method(int) aide() { return 1; }\n"})
    lab.project("jeu", lab.need("cartes", "cartes", "1.1.0"), {"main.gp": main, "a/b.gp": "import cartes.aide.texte;\nmethod f() { texte.aide(); }\n"})

    ask = lab.ask
    check("éditeur : pas encore téléchargé", "Le paquet « cartes » n'est pas encore téléchargé.\nSolution : lance « gallop packages ».", ask("jeu/main.gp", [])[0][0])
    check("éditeur : n'écrit rien", (None, []), (lab.read("jeu/gallop.lock"), lab.packages("jeu")))
    lab.gallop("jeu", "packages")
    errors, (hover, where, items) = ask("jeu/main.gp", [("hover", "cartes.Poi"), ("definition", "couleu"), ("completion", "= cartes.")])
    check("éditeur : sans erreur", [], errors)
    check("éditeur : survol", has("Un endroit."), hover["contents"]["value"])
    check("éditeur : définition", uri_of(lab.folder / "jeu/packages/cartes/cartes.gp"), where["uri"])
    check("éditeur : complétion", ["Point", "couleur"], sorted(i["label"] for i in items))
    errors, (hover, where) = ask("jeu/a/b.gp", [("hover", "{ tex"), ("definition", "texte.ai")])
    check("éditeur : sous-dossier", ([], "```gallop\nimport cartes.aide.texte;\n```", uri_of(lab.folder / "jeu/packages/cartes/aide/texte.gp")),
          (errors, hover["contents"]["value"].split("\n\n")[0], where["uri"]))
    check("éditeur : revérifie", (1, 2, 2), tuple(ask("jeu/main.gp", [], [name]) for name in ("jeu/a/b.gp", "jeu/gallop.toml", "jeu/gallop.lock")))
    check("éditeur : dans un paquet", [], ask("jeu/packages/cartes/cartes.gp", [])[0])
    for where, path in ("jeu", "packages/cartes/cartes.gp"), ("jeu/packages/cartes", "cartes.gp"):
        check(f"check dans un paquet, depuis {where}", (0, "", ""), lab.gallop(where, "check", path))
        check(f"check dans un paquet, depuis {where} : ses voisins restent", ["cartes", "fond"], lab.packages("jeu"))
    check("éditeur : dans un paquet, n'écrit rien", "", lab.git("jeu/packages/cartes", "status", "--porcelain"))
    lab.write("jeu", {"gallop.toml": lab.read("jeu/gallop.toml") + "x = 1\n"})
    check("éditeur : gallop.toml faux", ["« gallop.toml » contient 1 erreur"], ask("jeu/main.gp", [])[0])


def shows_tests(lab):
    """« shows » : ce que l'import d'un paquet donne en plus du fichier qui porte son nom."""
    lab.release("calculs", "1.0.0", {"gallop.toml": 'name = "calculs"\nshows = ["aide"]\n', "calculs.gp": "method(int) double2(n: int) { return n * 2; }\n",
                                     "espace.gp": "// Un vecteur.\nstruct Vec { x: int; }\nprivate method cache() { }\n", "aide.gp": "method(int) aide() { return 7; }\n"})
    toml = 'name = "moteur"\nversion = "1.0.0"\nshows = ["scene", "outils.texte", "calculs.espace"]\n\n[packages]\n' + lab.need("calculs", "calculs", "1.0.0")
    files = {"moteur.gp": 'let NOM = "moteur";\n', "outils/texte.gp": 'method string.crie() { println(this + "!"); }\n', "reste.gp": "let AUTRE = 1;\n",
             "scene.gp": "import calculs.espace;\n// Une chose.\nclass Objet { var place: Vec = Vec { x: 1 }; static var compte: int = 5; }\nprivate method secret() { }\n"}
    lab.release("moteur", "1.0.0", {"gallop.toml": toml} | files)
    main = 'import moteur;\n\nmethod main() {\n    let o = Objet { };\n    o.place = moteur.Vec { x: 3 };\n    println("${NOM} ${o.place.x} ${moteur.Objet.compte}");\n    "ici".crie();\n}\n'
    lab.project("jeu", lab.need("moteur", "moteur", "1.0.0"), {"main.gp": main, "seul.gp": "import moteur;\nmethod vide() { }\n", "sans.gp": "method f() {\n    let o = Obje;\n}\n"})
    check("shows : run", (0, "moteur 3 5\nici!\n"), lab.gallop("jeu", "run")[:2])
    check("shows : conseil", has("Tu importes « moteur », mais ce fichier ne s'en sert pas."), lab.gallop("jeu", "check", "seul.gp")[2])
    for text, why in [("println(AUTRE);", "Je ne connais pas le nom « AUTRE »."), ("println(double2(2));", "Je ne connais pas la méthode « double2 »."),
                      ("moteur.secret();", "Je ne connais pas la méthode « moteur.secret ». Pourquoi : ce nom est « private » dans packages/moteur/scene.gp."),
                      ("moteur.rien();", "Je ne connais pas la méthode « moteur.rien ». Pourquoi : « moteur » ne montre rien de ce nom.")]:
        lab.write("jeu", {"faux.gp": f"import moteur;\nmethod main() {{ {text} println(NOM); }}\n"})
        check(f"shows : {text}", has(why), lab.gallop("jeu", "run", "faux.gp")[2])
    lab.write("jeu", {"faux.gp": "import moteur;\nmethod main() { secret(); println(NOM); }\n"})
    check("shows : ce qu'il cache ne regarde que lui", (1, True, False), ((r := lab.gallop("jeu", "run", "faux.gp"))[0], "« secret »" in r[2], "private" in r[2]))
    lab.write("jeu", {"faux.gp": "import moteur.reste;\nmethod main() { println(AUTRE); println(Objet { }); }\n", "b.gp": "import moteur;\nmethod g() { println(NOM); }\n"})
    check("shows : l'import à ajouter", has("Pourquoi : ce nom vient de packages/moteur/scene.gp. Solution : ajoute « import moteur; »."), lab.gallop("jeu", "check")[2])
    (lab.folder / "jeu/faux.gp").unlink()
    # Un paquet montré tout entier donne aussi ce qu'il montre ; et l'on s'en sert depuis ses propres essais.
    lab.write("dossier", {"gallop.toml": 'name = "dossier"\nshows = ["calculs", "dossier"]\n[packages]\n' + lab.need("calculs", "calculs", "1.0.0"), "dossier.gp": "",
                          "tests/a.gp": 'import dossier;\ntest "tout" { check(aide() + double2(2) == 11); }\n'})
    check("shows : un paquet entier", (0, "1 test réussi"), ((r := lab.gallop("dossier", "test"))[0], r[1].splitlines()[-1]))
    lab.project("deux", 'dossier = { path = "../dossier" }\n', {"main.gp": "import dossier;\nmethod main() { println(aide() + double2(1)); }\n"})
    check("shows : d'un paquet à l'autre", (0, "9\n"), lab.gallop("deux", "run")[:2])
    # Deux paquets qui se montrent l'un l'autre.
    for a, b in ("un", "deux2"), ("deux2", "un"):
        lab.write(a, {"gallop.toml": f'name = "{a}"\nshows = ["{b}"]\n[packages]\n{b} = {{ path = "../{b}" }}\n', f"{a}.gp": f"method(int) f_{a}() {{ return 1; }}\n"})
    lab.project("rond", 'un = { path = "../un" }\n', {"main.gp": "import un;\nmethod main() { println(f_un() + f_deux2()); }\n"})
    check("shows : en rond", (0, "2\n", ""), lab.gallop("rond", "run"))
    # Un nom que deux fichiers montrent
    lab.write("double", {"gallop.toml": 'name = "double"\nshows = ["a", "b"]\n', "double.gp": "", "a.gp": "let X = 1;\n", "b.gp": "let X = 2;\n"})
    lab.project("trois", 'double = { path = "../double" }\n', {"main.gp": "import double.a;\nimport double;\nmethod main() { println(a.X); println(X); }\n"})
    check("shows : deux fois le même nom", has("« X » est déclaré dans ../double/a.gp et dans ../double/b.gp : je ne sais pas lequel choisir. Solution : écris « a.X », ou ajoute « import double.b; » et écris « b.X »."), lab.gallop("trois", "run")[2])
    for shows, why in [('"scene"', "« shows » est une liste de fichiers. Solution : écris leurs noms comme après « import », par exemple « shows = [\"scene\", \"outils.texte\"] »."),
                       ("[3]", "Il faut ici le nom d'un fichier."), ('["mes-trucs"]', "« mes-trucs » n'est pas un nom que l'on peut importer."), ('["a..b"]', "« a..b » n'est pas un nom que l'on peut importer."),
                       ('["absent"]', "Je ne trouve pas le fichier « absent.gp ». Solution : si c'est un paquet, ajoute-le avec « gallop add absent »."),
                       ('["maths.espace"]', "Je ne trouve pas le fichier « maths/espace.gp ». Solution : si « maths » est un paquet, ajoute-le avec « gallop add maths ».")]:
        lab.write("faux", {"gallop.toml": f'name = "faux"\nshows = {shows}\n', "faux.gp": ""})
        check(f"shows = {shows}", has(why), lab.gallop("faux", "check")[2])

    errors, (hover, where, items) = lab.ask("jeu/main.gp", [("hover", "o = Obj"), ("definition", "moteur.Ve"), ("completion", "= moteur.")])
    check("shows, éditeur : sans erreur", [], errors)
    check("shows, éditeur : survol", has("Une chose."), hover["contents"]["value"])
    check("shows, éditeur : définition", uri_of(lab.folder / "jeu/packages/calculs/espace.gp"), where["uri"])
    check("shows, éditeur : complétion", ["NOM", "Objet", "Vec"], sorted(i["label"] for i in items))
    _, (items,) = lab.ask("jeu/sans.gp", [("completion", "= Obje")])
    check("shows, éditeur : l'import ajouté", [["import moteur;\n\n"]], [[e["newText"] for e in i.get("additionalTextEdits", [])] for i in items if i["label"] == "Objet"])
    check("shows, éditeur : d'un autre paquet", [["import moteur;\n\n"]], [[e["newText"] for e in i.get("additionalTextEdits", [])] for i in items if i["label"] == "Vec"])
    check("shows, éditeur : rien de ce qu'il ne montre pas", False, any(i["label"] == "AUTRE" for i in items))
    lab.write("jeu", {"sans.gp": "import moteur.res\n"})
    _, (items,) = lab.ask("jeu/sans.gp", [("completion", "moteur.res")])
    check("shows, éditeur : mais un import le propose encore", ["reste"], [i["label"] for i in items if i["label"] == "reste"])


def example_tests(lab):
    for name in "cartes", "vingt-et-un":
        shutil.copytree(EXAMPLES / name, lab.folder / name)
    check("exemple : le paquet", (0, True, ""), ((r := lab.gallop("cartes", "test"))[0], r[1].endswith("2 tests réussis\n"), r[2]))
    check("exemple : le projet", (0, True, ""), ((r := lab.gallop("vingt-et-un", "test"))[0], r[1].endswith("2 tests réussis\n"), r[2]))
    check("exemple : la partie 7", (0, True, ""), ((r := lab.gallop("vingt-et-un", "run", "7"))[0], r[1].startswith("La banque montre "), r[2]))


def random_graph(lab, seed):
    """Des paquets au hasard, qui se demandent les uns les autres ; les versions choisies suivent-elles la règle ?"""
    rnd = random.Random(seed)
    names = [f"p{i}" for i in range(rnd.randint(3, 6))]
    versions = {n: sorted({(rnd.choice([1, 1, 1, 2]), rnd.randint(0, 2), rnd.randint(0, 1)) for _ in range(rnd.randint(1, 3))}) for n in names}
    text = lambda v: ".".join(map(str, v))
    needs = {}

    def draw(others, most):
        return {o: rnd.choice(versions[o]) for o in rnd.sample(others, min(len(others), rnd.randint(0, most)))}

    def table(wanted):
        return "".join(lab.need(o, f"s{seed}/{o}", text(v)) for o, v in wanted.items())

    for n in names:
        for v in rnd.sample(versions[n], len(versions[n])):
            needs[n, v] = draw([o for o in names if o != n], 2)
            lab.release(f"s{seed}/{n}", text(v), {"gallop.toml": f'name = "{n}"\n[packages]\n' + table(needs[n, v]), f"{n}.gp": f'let VERSION_{n} = "{text(v)}";\n'})
    wanted = draw(names, 3) or {names[0]: versions[names[0]][-1]}

    # La règle : on suit toutes les demandes, et la plus récente version demandée de chaque paquet sert.
    chosen, isBad, queue = {}, False, [("", None)]
    seen = set()
    while queue:
        key = queue.pop(0)
        for o, v in (wanted if key == ("", None) else needs[key]).items():
            isBad |= o in chosen and chosen[o][0] != v[0]
            chosen[o] = max(chosen.get(o, v), v)
            if (o, v) not in seen:
                seen.add((o, v))
                queue.append((o, v))
    lab.project(f"s{seed}/jeu", table(wanted), {"main.gp": "".join(f"import {o};\n" for o in wanted) + "method main() { println(\"" + " ".join(f"${{VERSION_{o}}}" for o in wanted) + "\"); }\n"})
    code, out, err = lab.gallop(f"s{seed}/jeu", "run")
    got = lab.locked(f"s{seed}/jeu")
    if code != 0:   # un désaccord, qui peut ne venir que d'une version finalement remplacée
        return isBad and "un programme n'en contient qu'une" in err, err
    used, queue = {}, list(wanted)
    while queue:
        o = queue.pop()
        if o not in used:
            used[o] = got.get(o)
            queue += list(needs[o, tuple(map(int, got[o].split(".")))]) if o in got else []
    isGood = got == used and lab.packages(f"s{seed}/jeu") == sorted(used) and out == " ".join(got[o] for o in wanted) + "\n"
    for o, v in got.items():    # chacun convient à tous ceux qui le demandent, et aucun n'est plus récent que ce que demande la règle
        v = tuple(map(int, v.split(".")))
        askers = [wanted] + [needs[a, tuple(map(int, got[a].split(".")))] for a in got]
        isGood &= all(o not in a or a[o][0] == v[0] and a[o] <= v for a in askers) and v <= chosen[o]
    again = lab.gallop(f"s{seed}/jeu", "run")
    return isGood and again == (0, out, "") and got == lab.locked(f"s{seed}/jeu"), (got, chosen, out, err, again)


def main():
    arguments = [a for a in sys.argv[1:] if a != "--windows"]
    gallop = str(Path(arguments[0]).resolve())
    env = {k: v for k, v in os.environ.items() if k not in ("GALLOP_KEY", "XDG_CONFIG_HOME")} | {"NO_COLOR": "1"}
    with tempfile.TemporaryDirectory(prefix="gallop-paquets-") as name:
        folder = Path(name).resolve()
        parts = [new_tests, add_tests, registry_tests, trap_tests, key_tests, graph_tests, trust_tests, update_tests, folder_tests, publish_tests, editor_tests, shows_tests, example_tests]
        with ThreadPoolExecutor(4) as pool:
            for job in [pool.submit(part, Lab(gallop, env, folder / part.__name__)) for part in parts]:
                job.result()
            lab = Lab(gallop, env, folder / "hasard")
            amount = int(arguments[1]) if len(arguments) > 1 else 25
            first = int(arguments[2]) if len(arguments) > 2 else 1
            for seed, (isGood, why) in zip(range(first, first + amount), pool.map(lambda s: random_graph(lab, s), range(first, first + amount))):
                check(f"hasard {seed}", (True, ""), (isGood, "" if isGood else why))
    print(f"paquets : {count - len(failures)}/{count} vérifications")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
