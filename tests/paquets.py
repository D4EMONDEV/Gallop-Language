#!/usr/bin/env python3
"""Les projets et leurs paquets : gallop new, add, remove, update, packages et publish, avec de vrais dépôts git.

usage : tests/paquets.py ./gallop [--windows] [nombre de projets au hasard] [graine]

--windows : cette commande est gallop.exe, sous Windows ou lancée par Wine ; voir tests/commande_windows.py.

Tout se passe sur cet ordinateur : les dépôts sont des dossiers, et rien ne sort vers Internet.
"""
import json
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import systeme
from systeme import ON_WINDOWS, WINE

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
        # Le dépôt de Gallop, où est la liste des paquets, et ceux de https://exemple.fr sont eux aussi des dossiers d'ici.
        config.write_text("[user]\n name = Test\n email = test@exemple.fr\n[init]\n defaultBranch = main\n[commit]\n gpgsign = false\n"
                          f'[url "{self.address}/en-ligne/gallop"]\n insteadOf = https://github.com/D4EMONDEV/Gallop-Language\n'
                          f'[url "{self.address}/en-ligne/"]\n insteadOf = https://exemple.fr/\n')
        self.env = env | {"GIT_CONFIG_GLOBAL": str(config), "GIT_CONFIG_NOSYSTEM": "1", "HOME": str(self.folder),
                          "GIT_AUTHOR_DATE": "2026-01-01T00:00:00Z", "GIT_COMMITTER_DATE": "2026-01-01T00:00:00Z"}

    def gallop(self, where, *args, **more):
        r = subprocess.run([self.gallop_path, *args], cwd=self.folder / where, env=self.env | more, capture_output=True, text=True, timeout=120,
                           stdin=subprocess.DEVNULL)
        return r.returncode, r.stdout, r.stderr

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
    check("build : un dossier", (1, "", "gallop: « src/c.exe » est déjà un dossier ; donnez un autre nom avec -o\n"), lab.gallop("mon-jeu", "build", "-o", "src/c.exe"))
    check("new : déjà là", (1, "", "gallop: « mon-jeu » existe déjà\n"), lab.gallop(".", "new", "mon-jeu"))
    check("new : nom refusé", (1, "", "gallop: « mon jeu » ne convient pas : un nom de projet s'écrit avec des lettres, des chiffres et « - »\n"), lab.gallop(".", "new", "mon jeu"))
    check("new : dans un dossier", (0, "été créé ; pour le lancer :\n  cd jeux/été\n  gallop run\n", ""), lab.gallop(".", "new", "jeux/été/"))
    check("new : accents", (0, "Bonjour, tout le monde !\n", ""), lab.gallop("jeux/été", "run"))

    # Ce qui suit « run » va au programme.
    lab.project("args", files={"args.gp": 'method main(args: string[]) { println("${args}"); }\n', "autre.gp": 'method main(args: string[]) { println("autre ${args}"); }\n'})
    check("run : arguments", (0, '["a", "b.gp"]\n', ""), lab.gallop("args", "run", "a", "b.gp"))
    check("run : --", (0, '["-x", "--debug"]\n', ""), lab.gallop("args", "run", "--leak-check" if IS_WINDOWS else "--debug", "--", "-x", "--debug"))
    check("run : un fichier", (0, 'autre ["a"]\n', ""), lab.gallop("args", "run", "autre.gp", "a"))
    check("run : un fichier absent", (1, "", "gallop: fichier introuvable : « absent.gp »\n"), lab.gallop("args", "run", "absent.gp"))
    check("test : aucun", (1, "", "gallop: ce projet : aucun test ; ajoutez « test \"ce qu'il vérifie\" { check(...); } »\n"), lab.gallop("args", "test"))
    check("tokens", has("println"), lab.gallop("args", "tokens")[1])

    # « test » et « check » lisent tous les fichiers du projet, pas ceux des projets qu'il contient.
    lab.project("tout", files={"main.gp": 'import a.b;\nmethod main() { b(); }\ntest "un" { }\n', "a/b.gp": 'method b() { }\ntest "deux" { }\n',
                               "c/seul.gp": 'import a.b;\nmethod main() { b(); }\ntest "trois" { check(1 == 1); }\n', ".caché/x.gp": "faux", "autre/gallop.toml": "", "autre/y.gp": "faux"})
    code, out, err = lab.gallop("tout/a", "test")
    check("test : tous les fichiers", (0, ["un", "deux", "trois"], ""), (code, re.findall("✓ (.+)", out), err))
    lab.write("tout", {"c/seul.gp": 'import b;\nmethod main() { }\n'})
    check("check : tous les fichiers", has("fichier introuvable : « b.gp »"), lab.gallop("tout", "check")[2])
    lab.write("tout", {"a/c.gp": 'import b;\n'})
    check("import à côté", has("les imports partent du dossier de gallop.toml : écrivez « import a.b; »"), lab.gallop("tout", "check")[2])
    check("run : un fichier du projet", (0, "", ""), lab.gallop("tout/a", "run", "../main.gp"))

    lab.project("vide", files={"rien.txt": ""})
    check("sans fichier", (1, "", "gallop: ce projet n'a pas de fichier principal : ajoutez main.gp ou vide.gp\n"), lab.gallop("vide", "run"))
    (lab.folder / "ailleurs").mkdir()
    for args in ["add", "x"], ["remove", "x"], ["update"], ["packages"], ["publish", "1.0.0"]:
        check(f"hors d'un projet : {args[0]}", (1, "", "gallop: aucun gallop.toml ici, ni dans les dossiers qui contiennent celui-ci ; « gallop new mon-jeu » crée un projet\n"),
              lab.gallop("ailleurs", *args))
    check("hors d'un projet : run", (1, "", "gallop: fichier manquant : gallop run fichier.gp ; sans fichier, il faut être dans un projet, créé par « gallop new »\n"), lab.gallop("ailleurs", "run"))
    for args, wanted in ((["new"], "il manque le nom du projet : gallop new mon-jeu"), (["add"], "il manque le nom du paquet, ou l'adresse de son dépôt git : gallop add couleurs"),
                         (["remove"], "il manque le nom du paquet : gallop remove couleurs"), (["publish"], "il manque la version : gallop publish 1.0.0"),
                         (["packages", "x"], "argument en trop « x »"), (["add", "a", "b", "c"], "argument en trop « c »"), (["build", "a.gp", "b"], "argument en trop « b »")):
        check(f"mots : {args}", (1, "", f"gallop: {wanted}\n"), lab.gallop("ailleurs", *args))

    lab.write("faute", {"gallop.toml": 'name = "a"\nversion = 1.2\n', "main.gp": "method main() { }"})
    check("gallop.toml faux", (1, "", 'erreur: une version s\'écrit avec trois nombres, comme "1.2.0"\n  --> gallop.toml:2:11\n 2 | version = 1.2\n   |           ^~~\n1 erreur\n'),
          lab.gallop("faute", "run"))
    check("gallop.toml faux : un fichier", has("--> gallop.toml:2:11"), lab.gallop("faute", "run", "main.gp")[2])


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
    check("import avant add", has("fichier introuvable : « formes.gp » ; si c'est un paquet, ajoutez-le avec « gallop add formes »"), lab.gallop("jeu", "run")[2])
    check("add : version", (0, "formes 1.0.0 ajouté\n", "gallop: formes 1.0.0 téléchargé\n"), lab.gallop("jeu", "add", url, "1.0.0"))
    check("add : gallop.toml", toml.replace("ici\n", f'ici\nformes = {{ git = "{url}", version = "1.0.0" }}\n'), lab.read("jeu/gallop.toml"))
    commit = lab.git("formes", "rev-parse", "v1.0.0").strip()
    check("add : gallop.lock", "# Écrit par gallop, qui le met à jour lui-même : les paquets exacts de ce projet.\n# Gardez-le dans git, pour que tout le monde ait les mêmes.\n\n"
          f'[formes]\ngit = "{url}"\nversion = "1.0.0"\ncommit = "{commit}"\n', lab.read("jeu/gallop.lock"))
    check("add : run", (0, "2 2 4 forme 4\n", ""), lab.gallop("jeu", "run"))
    check("add : la dernière", (0, "formes 1.0.0 → 1.10.0\n", "gallop: formes 1.10.0 téléchargé\n"), lab.gallop("jeu", "add", url))
    check("add : encore", (0, "formes 1.10.0 : déjà là\n", ""), lab.gallop("jeu", "add", url + "/"))
    check("add : retour", (0, "formes 1.10.0 → 1.2.0\n", "gallop: formes 1.2.0 téléchargé\n"), lab.gallop("jeu", "add", url, "1.2.0"))
    check("add : gallop.toml à la fin", toml.replace("ici\n", f'ici\nformes = {{ git = "{url}", version = "1.2.0" }}\n'), lab.read("jeu/gallop.toml"))
    check("add : un seul dossier", ["formes"], lab.packages("jeu"))
    check("packages", (0, f"formes 1.2.0  {url}\n", ""), lab.gallop("jeu", "packages"))
    check("test : pas ceux du paquet", has("aucun test"), lab.gallop("jeu", "test")[2])
    lab.git("jeu", "init", "-q")
    check("git ignore packages/", "?? gallop.lock\n?? gallop.toml\n?? main.gp\n", lab.git("jeu", "status", "--porcelain"))

    # Quand tout est là, le dépôt ne sert plus. Et sans packages/, on retrouve exactement la même version.
    (lab.folder / "formes").rename(lab.folder / "parti")
    check("sans dépôt : run", (0, "3 3 6 forme 4\n", ""), lab.gallop("jeu", "run"))
    check("sans dépôt : fichier", (0, "3 3 6 forme 4\n", ""), lab.gallop(".", "run", "jeu/main.gp"))
    before = lab.read("jeu/gallop.toml"), lab.read("jeu/gallop.lock")
    code, out, err = lab.gallop("jeu", "add", url, "1.10.0")
    check("sans dépôt : add", (1, "", True, before), (code, out, "impossible de télécharger formes 1.10.0 : " in err, (lab.read("jeu/gallop.toml"), lab.read("jeu/gallop.lock"))))
    check("sans dépôt : autre add", (1, True), (lambda r: (r[0], "impossible de lire ce dépôt : " in r[2]))(lab.gallop("jeu", "add", lab.url("absent"))))
    systeme.remove(lab.folder / "jeu/packages")
    check("sans dépôt ni packages/", has("impossible de télécharger formes 1.2.0 : "), lab.gallop("jeu", "run")[2])
    (lab.folder / "parti").rename(lab.folder / "formes")
    lab.release("formes", "1.11.0", {})
    check("packages/ refait", (0, "3 3 6 forme 4\n", "gallop: formes 1.2.0 téléchargé\n"), lab.gallop("jeu", "run"))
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

    for args, wanted in (([url, "1.5.0"], "impossible de télécharger formes 1.5.0 : ce dépôt n'a pas de version 1.5.0 ; la plus récente est la 1.11.0"),
                         ([url, "v1.2.0"], "« v1.2.0 » ne convient pas : une version s'écrit avec trois nombres, comme 1.2.0"),
                         (["../absent"], "« ../absent » n'est ni un dossier, ni l'adresse d'un dépôt git"),
                         (["http://exemple.fr/a"], "« http://exemple.fr/a » : cette adresse n'est pas protégée ; écrivez https://"),
                         (["https://a:b@exemple.fr/a"], "« https://a:b@exemple.fr/a » : un mot de passe ne s'écrit pas dans gallop.toml, que d'autres liront ; retirez ce qui précède « @ »"),
                         (["ext::sh -c id/x"], "« ext::sh -c id/x » : l'adresse d'un dépôt git s'écrit https://exemple.fr/zoe/couleurs")):
        code, out, err = lab.gallop("jeu", "add", *args)
        check(f"add refusé : {args}", (1, "", True), (code, out, wanted in err))
        check(f"add refusé : {args} : rien ne change", (before, ["formes"]), ((lab.read("jeu/gallop.toml"), lab.read("jeu/gallop.lock")), lab.packages("jeu")))
    lab.release("neuf", "", {"neuf.gp": ""})
    check("add : pas de version", (1, "", "gallop: ce dépôt n'a pas encore de version ; son auteur en publie une avec « gallop publish 1.0.0 »\n"), lab.gallop("jeu", "add", lab.url("neuf")))
    lab.release("ailleurs/formes", "2.0.0", SHAPES)
    check("add : même nom", has("un autre paquet s'appelle déjà « formes » ; ajoutez vous-même celui-ci dans gallop.toml, sous [packages] : autre_nom = { git = "), lab.gallop("jeu", "add", lab.url("ailleurs/formes"))[2])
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
    check("remove : inconnu", (1, "", "gallop: « formes » n'est pas dans [packages], qui contient : sans_toml\n"), lab.gallop("jeu", "remove", "formes"))
    check("remove : le tiret", (0, "sans_toml retiré\n", ""), lab.gallop("jeu", "remove", "sans-toml"))
    check("remove : tout", (toml, None, []), (lab.read("jeu/gallop.toml"), lab.read("jeu/gallop.lock"), lab.packages("jeu")))
    check("remove : vide", (1, "", "gallop: « formes » n'est pas dans [packages], qui est vide\n"), lab.gallop("jeu", "remove", "formes"))
    check("packages : vide", (0, "aucun paquet ; « gallop search » en montre, et « gallop add » les ajoute\n", ""), lab.gallop("jeu", "packages"))


def catalog_tests(lab):
    """La liste des paquets, et ce que l'on y prend par son nom."""
    lab.project("jeu")
    lost = "impossible de lire la liste des paquets"
    for args in (["add", "couleurs"], ["search"]):
        code, out, err = lab.gallop("jeu", *args)
        check(f"sans liste : {args[0]}", (1, "", True), (code, out, err.startswith(f"gallop: {lost} : ")))
    check("sans liste : gallop.toml ne change pas", 'name = "jeu"\nversion = "0.1.0"\n', lab.read("jeu/gallop.toml"))

    entry = lambda name, place, about: f'[{name}]\ngit = "https://exemple.fr/{place}"\ndescription = "{about}"\n\n'
    lab.release("en-ligne/gallop", "", {"packages.toml": "# ici\n\n" + entry("mon-outil", "outil", "Un marteau") + entry("couleurs", "couleurs", "Des Dégradés")
                                        + entry("vide", "vide", "Rien encore") + entry("perdu", "perdu", "Parti") + '[mauvais]\ngit = "file:///etc"\n'})
    lab.release("en-ligne/couleurs", "1.0.0", {"gallop.toml": 'name = "couleurs"\nversion = "1.0.0"\n', "couleurs.gp": "method(int) teinte() { return 1; }\n"})
    lab.release("en-ligne/couleurs", "1.2.0", {"couleurs.gp": "method(int) teinte() { return 2; }\n"})
    lab.release("en-ligne/outil", "2.0.0", {"gallop.toml": 'name = "autre-nom"\nversion = "2.0.0"\n', "autre_nom.gp": "method(int) frappe() { return 3; }\n"})
    lab.release("en-ligne/vide", "", {"vide.gp": ""})

    check("search", (0, "couleurs   Des Dégradés\nmon-outil  Un marteau\nperdu      Parti\nvide       Rien encore\n\npour en ajouter un : gallop add couleurs\n", ""), lab.gallop("jeu", "search"))
    check("search : un mot", (0, "mon-outil  Un marteau\n\npour en ajouter un : gallop add mon-outil\n", ""), lab.gallop(".", "search", "MARTEAU"))
    check("search : un accent", (0, "couleurs  Des Dégradés\n\npour en ajouter un : gallop add couleurs\n", ""), lab.gallop(".", "search", "dégradés"))
    check("search : rien", (0, "aucun paquet ne parle de « avion » ; « gallop search » les montre tous\n", ""), lab.gallop(".", "search", "avion"))
    check("search : un mot de trop", (1, "", "gallop: argument en trop « b »\n"), lab.gallop(".", "search", "a", "b"))

    check("add : par son nom", (0, "couleurs 1.2.0 ajouté\n", "gallop: couleurs 1.2.0 téléchargé\n"), lab.gallop("jeu", "add", "couleurs"))
    check("add : garde l'adresse", has('\n[packages]\ncouleurs = { git = "https://exemple.fr/couleurs", version = "1.2.0" }\n'), lab.read("jeu/gallop.toml"))
    check("add : encore", (0, "couleurs 1.2.0 : déjà là\n", ""), lab.gallop("jeu", "add", "couleurs"))
    check("add : par son nom, une version", (0, "couleurs 1.2.0 → 1.0.0\n", "gallop: couleurs 1.0.0 téléchargé\n"), lab.gallop("jeu", "add", "couleurs", "1.0.0"))
    check("add : le nom de la liste", (0, "mon_outil 2.0.0 ajouté\n", "gallop: mon_outil 2.0.0 téléchargé\n"), lab.gallop("jeu", "add", "mon-outil"))
    check("add : avec un _", (0, "mon_outil 2.0.0 : déjà là\n", ""), lab.gallop("jeu", "add", "mon_outil"))
    lab.write("jeu", {"main.gp": "import couleurs;\nimport mon_outil;\nmethod main() { println(teinte() + frappe()); }\n"})
    check("add : on s'en sert", (0, "4\n", ""), lab.gallop("jeu", "run"))
    check("add : inconnu", (1, "", "gallop: « avion » n'est ni un dossier, ni un paquet de la liste, que montre « gallop search » ; les autres s'ajoutent par "
                            "leur adresse : gallop add https://exemple.fr/zoe/avion\n"), lab.gallop("jeu", "add", "avion"))
    check("add : pas dans la liste s'il est mal écrit", (1, True), (lambda r: (r[0], "« mauvais » n'est ni" in r[2]))(lab.gallop("jeu", "add", "mauvais")))
    check("add : sans version", has("ce dépôt n'a pas encore de version"), lab.gallop("jeu", "add", "vide")[2])
    check("add : dépôt parti", has("impossible de lire ce dépôt : "), lab.gallop("jeu", "add", "perdu")[2])

    # Un dossier de données peut s'appeler comme un paquet ; un dossier de Gallop passe devant.
    lab.project("notes", files={"main.gp": "method main() { }\n", "couleurs/a.txt": "rouge"})
    check("add : un dossier de données", (0, "couleurs 1.2.0 ajouté\n", "gallop: couleurs 1.2.0 téléchargé\n"), lab.gallop("notes", "add", "couleurs"))
    lab.project("local", files={"main.gp": "method main() { }\n", "couleurs/couleurs.gp": "method(int) teinte() { return 9; }\n"})
    check("add : un dossier de Gallop", (0, "couleurs (couleurs) ajouté\n", ""), lab.gallop("local", "add", "couleurs"))

    # Une liste abîmée ne sert pas, mais n'empêche rien d'autre.
    lab.release("en-ligne/gallop", "", {"packages.toml": "[couleurs"})
    check("liste abîmée", (1, "", f"gallop: {lost} : packages.toml est mal écrit\n"), lab.gallop(".", "search"))
    check("liste abîmée : par l'adresse", (0, "couleurs 1.0.0 → 1.2.0\n", "gallop: couleurs 1.2.0 téléchargé\n"), lab.gallop("jeu", "add", "https://exemple.fr/couleurs"))
    check("rien ne traîne", [], [p.name for p in Path(lab.env.get("TMPDIR") or tempfile.gettempdir()).iterdir() if (p / "gallop/packages.toml").exists() or (p / "gallop/HEAD").exists()])


def list_tests(lab):
    """packages.toml, tel qu'il est dans ce dépôt."""
    text = (EXAMPLES.parent / "packages.toml").read_text()
    entries = re.findall(r'^\[([\w-]+)\]\ngit = "(https://[^"@]+)"\ndescription = "([^"]{10,70}[^".])"$', text, re.M)
    names = [e[0] for e in entries]
    check("la liste : bien écrite", len(re.findall(r"^\[", text, re.M)), len(entries))
    check("la liste : par ordre alphabétique, sans double", sorted(set(names)), names)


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
    check("premier nombre différent", has("« neuf » demande la version 2.0.0 de ce paquet, et « jeu » la 1.1.0 : un programme n'en contient qu'une"), err)
    check("premier nombre différent : où", has("--> packages/neuf/gallop.toml:3:1"), err)
    lab.write("jeu", {"main.gp": "import gauche;\nmethod main() { println(base()); }\n"})
    check("ce que demande un autre paquet", has("méthode inconnue « base » ; ce nom vient de packages/base/base.gp : ajoutez « import base; »"), lab.gallop("jeu", "run")[2])
    lab.gallop("jeu", "remove", "base")
    check("pas dans gallop.toml", has("ce nom vient de packages/base/base.gp, dans un paquet que gallop.toml ne demande pas"), lab.gallop("jeu", "run")[2])
    lab.write("jeu", {"main.gp": "import base;\nmethod main() { }\n"})
    check("import d'un paquet d'un paquet", has("fichier introuvable : « base.gp »"), lab.gallop("jeu", "run")[2])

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
    check("fichier et paquet", has("« base.gp » porte le même nom qu'un paquet de gallop.toml ; renommez ce fichier"), lab.gallop("noms", "run")[2])

    # Deux paquets qui déclarent les mêmes noms.
    for name in "cartes", "dessin":
        lab.release(name, "1.0.0", {"gallop.toml": f'name = "{name}"\n', f"{name}.gp": f'class Point {{ let x: int; method(string) toString() {{ return "{name} ${{x}}"; }} }}\n'})
    lab.project("double", lab.need("cartes", "cartes", "1.0.0") + lab.need("dessin", "dessin", "1.0.0"),
                {"main.gp": "import cartes;\nimport dessin;\nmethod main() { println(Point { x: 1 }); }\n"})
    check("nom en double", has("« Point » est déclaré dans packages/cartes/cartes.gp et dans packages/dessin/dessin.gp ; précisez : cartes.Point ou dessin.Point"), lab.gallop("double", "run")[2])
    lab.write("double", {"main.gp": "import cartes;\nimport dessin;\nmethod main() { let p: dessin.Point = dessin.Point { x: 1 }; println(\"${cartes.Point { x: 2 }} ${p}\"); }\n"})
    check("nom précisé", (0, "cartes 2 dessin 1\n", ""), lab.gallop("double", "run"))

    # Ce qu'un paquet contient.
    lab.release("riche", "1.0.0", {"gallop.toml": 'name = "mon-riche"\n', "a.gp": "method(int) a() { return un(); }\nmethod(int) b() { let c = 1; return 2; }\nextern \"outils/un.c\" { method(int) un(); }\n",
                                   "outils/un.c": "int un(void) { return 1; }\n", "faux.gp": "method f() { rien(); }\n", "liens.gp": "import a;\nimport a;\nmethod(int) lien() { return a(); }\n"})
    lab.project("client", "", {"main.gp": "import mon_riche;\nmethod main() { }\n"})
    check("add : le nom qu'il se donne", (0, "mon_riche 1.0.0 ajouté\n"), lab.gallop("client", "add", lab.url("riche"))[:2])
    check("pas de fichier du nom du paquet", has("fichier introuvable : « packages/mon_riche/mon_riche.gp » ; importez l'un des fichiers de ce paquet : « import mon_riche.a; »"), lab.gallop("client", "run")[2])
    lab.write("client", {"main.gp": "import mon_riche.liens;\nimport mon_riche.a;\nmethod main() { println(\"${a()} ${lien()}\"); }\n"})
    check("paquet avec du C, sans ses avertissements", (1, "", "gallop: packages/mon_riche/a.gp se sert de « outils/un.c » : un programme pour Windows ne peut pas encore appeler une bibliothèque écrite en C\n")
          if IS_WINDOWS else (0, "1 1\n", ""), lab.gallop("client", "run"))
    lab.write("client", {"main.gp": "import mon_riche.faux;\nmethod main() { }\n"})
    check("faute dans un paquet", has("--> packages/mon_riche/faux.gp:1:14"), lab.gallop("client", "run")[2])


def trust_tests(lab):
    lab.release("outil", "1.0.0", {"gallop.toml": 'name = "outil"\n', "outil.gp": "method(int) outil() { return 1; }\n"})
    lab.project("jeu", lab.need("outil", "outil", "1.0.0"), {"main.gp": "import outil;\nmethod main() { println(outil()); }\n"})
    check("départ", (0, "1\n"), lab.gallop("jeu", "run")[:2])
    lab.release("outil", "1.0.0", {"outil.gp": "method(int) outil() { return 666; }\n"})    # la même étiquette, déplacée
    check("étiquette déplacée, déjà là", (0, "1\n", ""), lab.gallop("jeu", "run"))
    systeme.remove(lab.folder / "jeu/packages")
    code, out, err = lab.gallop("jeu", "run")
    check("étiquette déplacée", (1, "", True), (code, out, bool(re.search(r"outil 1\.0\.0 n'est plus le même : gallop.lock retient le commit \w{10}, et le dépôt donne \w{10} ; si vous faites "
                                                                          r"confiance à ce changement, lancez « gallop update outil »", err))))
    check("étiquette déplacée : rien ne reste", [], lab.packages("jeu"))
    check("étiquette acceptée", (0, "outil 1.0.0 : déjà à jour\n", "gallop: outil 1.0.0 téléchargé\n"), lab.gallop("jeu", "update", "outil"))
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
    check("étiquette déplacée plus loin", has("si vous faites confiance à ce changement, lancez « gallop update »\n  --> packages/etage/gallop.toml:3:1"), lab.gallop("tour", "run")[2])
    check("étiquette déplacée plus loin : update d'un autre", has("socle 1.5.0 n'est plus le même"), lab.gallop("tour", "update", "etage")[2])
    check("étiquette acceptée plus loin", (0, "etage 1.0.0 : déjà à jour\n"), lab.gallop("tour", "update")[:2])
    check("étiquette acceptée plus loin : run", (0, "666\n", ""), lab.gallop("tour", "run"))
    check("update ne revient pas en arrière", {"etage": "1.0.0", "socle": "1.5.0"}, lab.locked("tour"))

    # Un dossier de packages/ que l'on a modifié n'est jamais effacé.
    lab.release("outil", "1.1.0", {"outil.gp": "method(int) outil() { return 11; }\n"})
    lab.write("jeu", {"packages/outil/outil.gp": "method(int) outil() { return 7; }\n"})
    check("paquet modifié : run", (0, "7\n", ""), lab.gallop("jeu", "run"))
    before = lab.read("jeu/gallop.toml")
    check("paquet modifié : add", has("« packages/outil » contient des modifications, qui seraient perdues ; déplacez ce dossier"), lab.gallop("jeu", "add", lab.url("outil"))[2])
    check("paquet modifié : gardé", ("method(int) outil() { return 7; }\n", before, ["outil"]), (lab.read("jeu/packages/outil/outil.gp"), lab.read("jeu/gallop.toml"), lab.packages("jeu")))
    check("paquet modifié : remove", (0, "outil retiré\n", ["outil"]), (*lab.gallop("jeu", "remove", "outil")[:2], lab.packages("jeu")))
    lab.git("jeu/packages/outil", "commit", "-qam", "à moi")
    lab.project("jeu", lab.need("outil", "outil", "1.0.0"), {})
    check("paquet modifié et gardé dans git", has("« packages/outil » contient des modifications"), lab.gallop("jeu", "packages")[2])
    systeme.remove(lab.folder / "jeu/packages/outil")
    lab.write("jeu", {"packages/outil/important.txt": "à moi"})
    check("dossier d'un autre", has("« packages/outil » existe déjà et ne vient pas de gallop ; déplacez ce dossier"), lab.gallop("jeu", "packages")[2])
    check("dossier d'un autre : gardé", "à moi", lab.read("jeu/packages/outil/important.txt"))
    lab.write("jeu", {"packages/perso/important.txt": "à moi"})
    (lab.folder / "jeu/packages/outil/important.txt").unlink()
    (lab.folder / "jeu/packages/outil").rmdir()
    check("dossier d'un autre, à côté", (0, "à moi"), (lab.gallop("jeu", "packages")[0], lab.read("jeu/packages/perso/important.txt")))

    # gallop.lock abîmé, par exemple par une fusion.
    lock = lab.read("jeu/gallop.lock")
    lab.write("jeu", {"gallop.lock": lock.replace("[outil]", "<<<<<<< HEAD\n[outil]")})
    check("gallop.lock abîmé", has("ce fichier est écrit par gallop : supprimez-le, et il le refera"), lab.gallop("jeu", "run")[2])
    for bad in lock.replace('"1.0.0"', '"x"'), re.sub('commit = ".*"', 'commit = "abc"', lock), lock.replace("[outil]", '["../../outil"]'), lock.replace("file://", "ext::"):
        lab.write("jeu", {"gallop.lock": bad})
        check("gallop.lock faux", has("ce paquet est mal décrit ; ce fichier est écrit par gallop"), lab.gallop("jeu", "run")[2])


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
    check("update", (0, "haut 1.0.0 → 1.3.0\n  une version 3.1.0 existe, qui peut demander de changer votre programme ; pour l'essayer : "
                        f"gallop add {lab.url('haut')} 3.1.0\n", "gallop: haut 1.3.0 téléchargé\n"), lab.gallop("jeu", "update"))
    check("update : retenus", {"haut": "1.3.0", "bas": "1.0.0"}, lab.locked("jeu"))
    check("update : gallop.toml", has('version = "1.3.0"'), lab.read("jeu/gallop.toml"))
    lab.gallop("jeu", "add", lab.url("bas"), "1.0.0")
    lab.release("haut", "1.4.0", {})
    check("update : un seul", (0, "bas 1.0.0 → 1.5.0\n", "gallop: bas 1.5.0 téléchargé\n"), lab.gallop("jeu", "update", "bas"))
    check("update : l'autre ne bouge pas", {"haut": "1.3.0", "bas": "1.5.0"}, lab.locked("jeu"))
    lab.write("jeu", {"gallop.toml": lab.read("jeu/gallop.toml").replace('"1.3.0"', '"1.4.0"')})
    check("version relevée à la main", (0, "", "gallop: haut 1.4.0 téléchargé\n"), lab.gallop("jeu", "run"))
    check("version relevée à la main : retenue", {"haut": "1.4.0", "bas": "1.5.0"}, lab.locked("jeu"))
    check("update : inconnu", (1, "", "gallop: « rien » n'est pas dans [packages], qui contient : haut, bas\n"), lab.gallop("jeu", "update", "rien"))
    check("add : autre premier nombre", (0, "haut 1.4.0 → 3.1.0\n"), lab.gallop("jeu", "add", lab.url("haut"))[:2])


def folder_tests(lab):
    lab.write("outils", {"outils.gp": "method(int) un() { return 1; }\n", "suite.gp": "import outils;\nmethod(int) deux() { return un() + 1; }\n"})
    lab.release("git/base", "1.0.0", {"gallop.toml": 'name = "base"\n', "base.gp": "method(int) base() { return 5; }\n"})
    lab.project("ma-lib", lab.need("base", "git/base", "1.0.0") + 'outils = { path = "../outils" }\n', {"ma_lib.gp": "import base;\nimport outils;\nmethod(int) lib() { return base() + un(); }\n"})
    lab.project("jeu", "", {"main.gp": "import outils;\nimport outils.suite;\nimport ma_lib;\nmethod main() { println(\"${un()} ${deux()} ${lib()}\"); }\n", "src/x.txt": ""})
    check("dossier", (0, "outils (../outils) ajouté\n", ""), lab.gallop("jeu/src", "add", "../../outils"))
    check("dossier : gallop.toml", has('outils = { path = "../outils" }\n'), lab.read("jeu/gallop.toml"))
    check("dossier : encore", (0, "outils (../outils) : déjà là\n", ""), lab.gallop("jeu", "add", "../outils/"))
    check("dossier qui a des paquets", (0, "ma_lib (../ma-lib) ajouté\n  avec base 1.0.0, dont ma-lib a besoin\n", "gallop: base 1.0.0 téléchargé\n"), lab.gallop("jeu", "add", "../ma-lib"))
    check("dossier : run", (0, "1 2 6\n", ""), lab.gallop("jeu", "run"))
    check("dossier : liste", (0, f"outils      ../outils/\nma_lib      ../ma-lib/\nbase 1.0.0  {lab.url('git/base')}  (pour ma-lib)\n", ""), lab.gallop("jeu", "packages"))
    lab.write("outils", {"outils.gp": "method(int) un() { return 100; }\n"})
    check("dossier : ce qu'il contient maintenant", (0, "100 101 105\n", ""), lab.gallop("jeu/src", "run"))
    check("dossier : lui-même", (1, "", "gallop: un projet ne s'ajoute pas à lui-même\n"), lab.gallop("jeu/src", "add", ".."))
    check("dossier : version", (1, "", "gallop: un dossier n'a pas de version : on se sert de ce qu'il contient\n"), lab.gallop("jeu", "add", "../outils", "1.0.0"))
    check("dossier : update", (1, "", "gallop: « outils » est un dossier de cet ordinateur : on se sert toujours de ce qu'il contient\n"), lab.gallop("jeu", "update", "outils"))
    check("dossier : update de tout", (0, "aucun paquet à mettre à jour\n"), lab.gallop("jeu", "update")[:2])
    lab.git("jeu", "init", "-q")
    check("dossier : publish", (1, "", "gallop: « outils » est un dossier de cet ordinateur, que les autres n'auront pas ; faites-en d'abord un paquet git\n"), lab.gallop("jeu", "publish", "1.0.0"))
    absolute = lab.folder / "loin"
    lab.write("loin", {"gallop.toml": 'name = "tout-loin"\n', "tout_loin.gp": "method(int) loin() { return 9; }\n"})
    check("dossier : chemin complet", (0, f"tout_loin ({absolute.as_posix()}) ajouté\n", ""), lab.gallop("jeu", "add", absolute.as_posix()))
    lab.write("jeu", {"main.gp": "import tout_loin;\nmethod main() { println(loin()); }\n"})
    check("dossier : chemin complet, run", (0, "9\n", ""), lab.gallop("jeu", "run"))
    absolute.rename(lab.folder / "encore plus loin")
    check("dossier disparu", has(f"dossier introuvable : « {absolute.as_posix()} »"), lab.gallop("jeu", "run")[2])
    lab.release("git/perso", "1.0.0", {"gallop.toml": 'name = "perso"\n[packages]\na = { path = "../a" }\n', "perso.gp": ""})
    lab.project("client")
    check("dossier dans un paquet git", has("« perso » a besoin d'un dossier qui n'est que sur l'ordinateur de son auteur ; il doit en faire un paquet git"), lab.gallop("client", "add", lab.url("git/perso"))[2])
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
    check("publish : pas de git", (1, "", "gallop: ce projet n'est pas un dépôt git ; créez-le avec « git init », puis « git add . » et « git commit »\n"), lab.gallop("lib", "publish", "1.0.0"))
    lab.git("lib", "init", "-q")
    check("publish : pas dans git", (1, "", "gallop: ces fichiers ont changé depuis le dernier commit ; gardez-les d'abord avec « git add » et « git commit » :\n  ?? gallop.toml\n  ?? lib.gp\n  ?? sous/\n"), lab.gallop("lib/sous", "publish", "1.0.0"))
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
    check("publish : une erreur, sans aucun test", (1, "", True, ""), (code, out, err.startswith("erreur: nom inconnu « rien »"), lab.git("faux", "tag")))
    check("publish : déjà", (1, "", "gallop: la version 1.0.0 existe déjà ; la plus récente est la 1.0.0\n"), lab.gallop("lib", "publish", "1.0.0"))
    lab.write("lib", {"lib.gp": 'method(int) un() { return 2; }\ntest "un" { check(un() == 1); }\n'})
    lab.git("lib", "commit", "-qam", "faute")
    lab.git("lib", "remote", "add", "maison", "file:///absent")
    code, out, err = lab.gallop("lib", "publish", "1.1.0")
    check("publish : test raté", (1, True, "v1.0.0\n", ""), (code, err.endswith("gallop: rien n'a été publié\n"), lab.git("lib", "tag"), lab.git("lib", "status", "--porcelain")))
    lab.write("lib", {"lib.gp": "method(int) un() { return rien; }\n"})
    lab.git("lib", "commit", "-qam", "autre faute")
    check("publish : erreur", (1, True), (lambda r: (r[0], "nom inconnu « rien »" in r[2] and r[2].endswith("gallop: rien n'a été publié\n")))(lab.gallop("lib", "publish", "1.1.0")))
    lab.write("lib", {"lib.gp": "method(int) un() { return 1; }\n", "sous/x.gp": ""})
    lab.git("lib", "commit", "-qam", "sans test")
    # Un « git » qui lance gallop lui donne son propre dépôt : gallop ne doit pas s'y tromper.
    lab.project("ailleurs")
    lab.git("ailleurs", "init", "-q")
    check("publish : sans test, avec un dépôt en ligne", (0, "lib 1.1.0 est prêt, sur cet ordinateur ; pour l'envoyer en ligne :\n  git push maison main v1.1.0\n", ""),
          lab.gallop("lib", "publish", "1.1.0", GIT_DIR=str(lab.folder / "ailleurs/.git"), GIT_WORK_TREE=str(lab.folder / "ailleurs")))
    check("publish : le bon dépôt", ("v1.0.0\nv1.1.0\n", ""), (lab.git("lib", "tag"), lab.git("ailleurs", "tag")))
    lab.project("client", "", {"main.gp": "import lib;\nmethod main() { println(un()); }\n"})
    check("publish puis add", (0, "lib 1.1.0 ajouté\n", "gallop: lib 1.1.0 téléchargé\n"), lab.gallop("client", "add", lab.url("lib")))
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

    def ask(path, requests, changed=()):
        """Ouvre ce fichier, et renvoie ses erreurs puis la réponse à chaque question. `changed` : des fichiers qui changent ensuite."""
        text = lab.read(path)
        uri = uri_of(lab.folder / path)
        messages = [{"id": 0, "method": "initialize", "params": {"capabilities": {}}}, {"method": "initialized", "params": {}},
                    {"method": "textDocument/didOpen", "params": {"textDocument": {"uri": uri, "languageId": "gallop", "version": 1, "text": text}}}]
        for name in changed:
            messages.append({"method": "workspace/didChangeWatchedFiles", "params": {"changes": [{"uri": uri_of(lab.folder / name), "type": 2}]}})
        for i, (method, mark) in enumerate(requests, 1):
            before = text[:text.index(mark) + len(mark)]
            at = {"line": before.count("\n"), "character": len(before) - before.rfind("\n") - 1}
            messages.append({"id": i, "method": "textDocument/" + method, "params": {"textDocument": {"uri": uri}, "position": at}})
        messages += [{"id": 99, "method": "shutdown"}, {"method": "exit"}]
        data = b"".join(b"Content-Length: %d\r\n\r\n%s" % (len(m), m) for m in (json.dumps({"jsonrpc": "2.0"} | m).encode() for m in messages))
        out = subprocess.run([lab.gallop_path, "lsp"], input=data, env=lab.env, capture_output=True, timeout=60).stdout.decode()
        answers = [json.loads(part.split("\r\n\r\n", 1)[1]) for part in out.split("Content-Length: ")[1:]]
        errors = [[d["message"] for d in a["params"]["diagnostics"]] for a in answers if a.get("method") == "textDocument/publishDiagnostics" and a["params"]["uri"] == uri]
        if changed:
            return len(errors)
        return errors[0], [next(a.get("result") for a in answers if a.get("id") == i) for i in range(1, len(requests) + 1)]

    check("éditeur : pas encore téléchargé", "le paquet « cartes » n'est pas encore téléchargé ; lancez « gallop packages »", ask("jeu/main.gp", [])[0][0])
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
    env = dict(os.environ, NO_COLOR="1")
    with tempfile.TemporaryDirectory(prefix="gallop-paquets-") as name:
        folder = Path(name).resolve()
        parts = [new_tests, add_tests, catalog_tests, list_tests, graph_tests, trust_tests, update_tests, folder_tests, publish_tests, editor_tests, example_tests]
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
