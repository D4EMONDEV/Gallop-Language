#!/usr/bin/env python3
"""Parle à « gallop lsp » comme un éditeur de texte.

  1. une conversation complète, dont chaque réponse est connue
  2. chaque fichier .gp du projet : l'éditeur doit montrer les mêmes messages que « gallop check »
  3. chaque nom des programmes corrects : l'éditeur doit savoir ce qu'il est, et où il est déclaré
  4. chaque nom des exemples, effacé : l'éditeur doit le proposer
  5. des programmes abîmés au hasard, comme pendant la frappe : le serveur doit répondre à tout sans s'arrêter
  6. des noms choisis au hasard, renommés : l'arbre typé du programme doit rester le même
  7. ce que l'éditeur écrit lui-même : une ligne effacée au hasard doit revenir par une correction, un fichier déplacé rester
     importé, et les types affichés pouvoir s'écrire, sans que le programme change
  8. l'extension VS Code : ses couleurs connaissent les mots-clés du compilateur, ses morceaux de code se lisent, et elle
     traduit bien chaque réponse, si node est installé

Le serveur ne doit rien oublier de libérer : il est construit ici avec --leak-check.

Usage : editeur.py GALLOP [--windows] [nombre de programmes abîmés] [graine]

--windows : cette commande est gallop.exe, lancée par Wine ; voir tests/commande_windows.py. Elle ne passe alors que 1, 6 et 7.
"""
import difflib
import json
import os
import random
import queue
import re
import shutil
import subprocess
import sys
import tempfile
import threading
from bisect import bisect_right
from concurrent.futures import ProcessPoolExecutor
from functools import lru_cache
from pathlib import Path
from urllib.parse import unquote

import systeme
from cadres import avec_notes
from systeme import seen, skipped

ROOT = Path(__file__).resolve().parent.parent
IS_WINDOWS = "--windows" in sys.argv
args = [a for a in sys.argv[1:] if a != "--windows"]
gallop = str(Path(args[0]).resolve())
count = int(args[1]) if len(args) > 1 else 400
seed = int(args[2]) if len(args) > 2 else 1
env = dict(os.environ, NO_COLOR="1", LC_ALL="C.UTF-8")
TIMEOUT = 20
WORKERS = min(8, os.cpu_count() or 1)
WORD = re.compile(r"[^\W\d]\w*")


def uri_of(path):
    return systeme.uri_of(path, IS_WINDOWS)


def path_of(uri):
    return systeme.path_of(uri, IS_WINDOWS)


def units(text):
    """La longueur de ce texte pour un éditeur, en unités de 16 bits."""
    return len(text.encode("utf-16-le")) // 2


@lru_cache(64)
def starts_of(text):
    """Le début de chaque ligne."""
    return [0] + [i + 1 for i, c in enumerate(text) if c == "\n"]


def place(text, offset):
    row = bisect_right(starts_of(text), offset) - 1
    return {"line": row, "character": units(text[starts_of(text)[row]:offset])}


def offset_of(text, at):
    start = starts_of(text)[at["line"]]
    end = text.find("\n", start)
    line = text[start:] if end < 0 else text[start:end]
    encoded = line.encode("utf-16-le")
    assert at["character"] * 2 <= len(encoded), f"colonne hors de la ligne : {at}"
    return start + len(encoded[:at["character"] * 2].decode("utf-16-le"))


def is_text(path):
    """Un éditeur n'envoie que du texte : tests/erreurs contient aussi des octets sans signification."""
    try:
        return path.is_file() and path.read_text() is not None
    except UnicodeDecodeError:
        return False


def slice_of(text, extent):
    return text[offset_of(text, extent["start"]):offset_of(text, extent["end"])]


class Editor:
    """Un éditeur qui a lancé le serveur."""

    def __init__(self, server, snippets=True, folders=()):
        self.process = subprocess.Popen([server, "lsp", "--stdio"], env=env, stdin=subprocess.PIPE,
                                        stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.buffer = b""
        self.parts = queue.Queue()      # ce que dit le serveur, lu par une tâche : Windows ne sait pas attendre un tube un temps donné
        threading.Thread(target=self.listen, daemon=True).start()
        self.next = 0
        self.shown = {}     # les messages affichés, par adresse
        self.asked = None   # pour dire ce qui a arrêté le serveur
        item = {"completionItem": {"snippetSupport": snippets}}
        self.capabilities = self.ask("initialize", {
            "capabilities": {"textDocument": {"completion": item}}, "workspaceFolders": [{"uri": uri_of(f)} for f in folders]})
        self.tell("initialized", {})

    def write(self, message):
        body = json.dumps(message, ensure_ascii=False).encode()
        self.raw(b"Content-Length: %d\r\n\r\n%s" % (len(body), body))

    def raw(self, data):
        try:
            self.process.stdin.write(data)
            self.process.stdin.flush()
        except BrokenPipeError:
            self.stopped()

    def stopped(self):
        code = self.process.wait()
        raise AssertionError(f"le serveur s'est arrêté (code {code}) sur {self.asked}\n"
                             + self.process.stderr.read().decode(errors="replace")[-3000:])

    def listen(self):
        while data := os.read(self.process.stdout.fileno(), 1 << 16):
            self.parts.put(data)
        self.parts.put(b"")

    def fill(self):
        try:
            data = self.parts.get(timeout=TIMEOUT)
        except queue.Empty:
            self.process.kill()
            raise AssertionError(f"pas de réponse après {TIMEOUT} s : {self.asked}") from None
        if not data:
            self.stopped()
        self.buffer += data

    def read(self):
        while b"\r\n\r\n" not in self.buffer:
            self.fill()
        head, _, self.buffer = self.buffer.partition(b"\r\n\r\n")
        size = int(re.fullmatch(rb"Content-Length: (\d+)", head)[1])
        while len(self.buffer) < size:
            self.fill()
        body, self.buffer = self.buffer[:size], self.buffer[size:]
        message = json.loads(body)
        assert message["jsonrpc"] == "2.0"
        if message.get("method") == "textDocument/publishDiagnostics":
            self.shown[message["params"]["uri"]] = message["params"]["diagnostics"]
        return message

    def tell(self, method, params):
        self.asked = (method, params)
        self.write({"jsonrpc": "2.0", "method": method, "params": params})

    def reply(self, method, params):
        self.next += 1
        self.asked = (method, params)
        self.write({"jsonrpc": "2.0", "id": self.next, "method": method, "params": params})
        while True:
            message = self.read()
            if message.get("id") == self.next:
                return message

    def ask(self, method, params):
        message = self.reply(method, params)
        assert "error" not in message, message
        return message["result"]

    def open(self, uri, text):
        self.tell("textDocument/didOpen", {"textDocument": {"uri": uri, "languageId": "gallop", "version": 1, "text": text}})

    def change(self, uri, text):
        self.tell("textDocument/didChange", {"textDocument": {"uri": uri, "version": 2}, "contentChanges": [{"text": text}]})

    def close(self, uri):
        self.tell("textDocument/didClose", {"textDocument": {"uri": uri}})

    def about(self, method, uri, at=None, **others):
        params = {"textDocument": {"uri": uri}, **others}
        if at is not None:
            params["position"] = at
        return self.ask("textDocument/" + method, params)

    def errors(self, uri):
        """Les messages affichés pour ce fichier, une fois le serveur à jour."""
        self.about("codeLens", uri)
        return self.shown[uri]

    def quit(self):
        self.ask("shutdown", None)
        self.tell("exit", None)
        code = self.process.wait(TIMEOUT)
        errors = self.process.stderr.read().decode(errors="replace")
        assert code == 0 and not errors, f"fin du serveur : code {code}\n{errors[-3000:]}"


def equal(found, expected):
    assert found == expected, f"\n    obtenu  : {found}\n    attendu : {expected}"


# --- 1. Une conversation ---------------------------------------------------------------

GAME = """import outils.texte;

// Quelqu'un qui joue.
class Joueur {
    let nom: string;    // jamais vide
    method salue() { println("😀 ${nom}"); }
}

method main() {
    let zoé = Joueur { nom: "Zoé" };
    zoé.salue();
    println(crie("a"));
}

test "crie" { check(crie("a") == "a !"); }
"""
TEXT = """import outils.signes;

// Ajoute un point d'exclamation.
method(string) crie(s: string) { return s + SIGNE; }
"""


def conversation(server):
    with tempfile.TemporaryDirectory(prefix="gallop éditeur ") as folder:
        folder = Path(folder)
        (folder / "outils").mkdir()
        files = {"jeu.gp": GAME, "outils/texte.gp": TEXT, "outils/signes.gp": 'let SIGNE = " !";\n'}
        for name, text in files.items():
            (folder / name).write_text(text)
        # Un éditeur écrit parfois une adresse autrement ; il faut alors lui répondre avec la sienne.
        game, helper = uri_of(folder / "jeu.gp").replace("jeu", "%6aeu"), uri_of(folder / "outils/texte.gp")
        e = Editor(server)
        equal(e.capabilities["serverInfo"]["name"], "gallop")
        e.open(game, GAME)
        equal(e.errors(game), [])

        def at(mark, text=GAME):
            return place(text, text.index(mark) + len(mark))

        def hover(uri, mark, text=GAME):
            found = e.about("hover", uri, at(mark, text))
            return found and found["contents"]["value"]

        # Survol
        equal(hover(game, "class "), "```gallop\nclass Joueur {\n    let nom: string;\n}\n```\n\nQuelqu'un qui joue.")
        equal(hover(game, "😀 ${"), "```gallop\nlet nom: string\n```\n\nChamp de `Joueur`.\n\njamais vide")
        equal(hover(game, "println("), "```gallop\nlet nom: string\n```\n\nChamp de `Joueur`.\n\njamais vide"
              if GAME.index("println(") + 8 == GAME.index("nom}") else None)
        equal(hover(game, "\n    println("), "```gallop\nmethod(string) crie(s: string)\n```\n\nAjoute un point d'exclamation.")
        equal(hover(game, "import outils.te"), f"```gallop\nimport outils.texte;\n```\n\n{seen(folder) if IS_WINDOWS else folder}/outils/texte.gp")
        equal(slice_of(GAME, e.about("hover", game, at("    zo"))["range"]), "zoé")

        # Définition
        found = e.about("definition", game, at("😀 ${"))
        equal((found["uri"], offset_of(GAME, found["range"]["start"])), (game, GAME.index("nom: string")))
        found = e.about("definition", game, at("\n    println(c"))
        equal((unquote(found["uri"]), slice_of(TEXT, found["range"])), (unquote(helper), "crie"))
        found = e.about("definition", game, at("import outils"))
        equal(unquote(found["uri"]), unquote(helper))
        equal(e.about("definition", game, at("    print")), None)
        equal(e.about("definition", game, {"line": 1, "character": 0}), None)

        # Plan et boutons
        plan = e.about("documentSymbol", game)
        equal([(s["name"], s["kind"], [c["name"] for c in s["children"]]) for s in plan],
              [("Joueur", 5, ["nom", "salue"]), ("main", 12, []), ('test "crie"', 24, [])])
        equal(slice_of(GAME, plan[0]["range"]), GAME[GAME.index("class"):GAME.index("}\n}") + 3])
        lenses = e.about("codeLens", game)
        equal([(x["range"]["start"]["line"], x["command"]) for x in lenses], [
            (8, {"title": "▶ Lancer", "command": "gallop.run", "arguments": [game]}),
            (8, {"title": "Déboguer", "command": "gallop.debug", "arguments": [game]}),
            (14, {"title": "▶ Tester", "command": "gallop.test", "arguments": [game]})])

        # Une faute pendant la frappe, et ce que l'on peut quand même demander
        typed = GAME.replace("zoé.salue();", 'println("😀" + zoé.);')
        e.change(game, typed)
        equal([(m["severity"], slice_of(typed, m["range"]), m["message"]) for m in e.errors(game)],
              [(1, ")", "Il manque un nom après « . ».")])
        items = e.about("completion", game, at("+ zoé.", typed))
        equal([(i["label"], i["kind"], i["textEdit"]["newText"]) for i in items], [("nom", 5, "nom"), ("salue", 2, "salue()")])
        equal(items[0]["detail"], "let nom: string")
        equal(items[0]["documentation"]["value"], "jamais vide")
        equal(items[0]["textEdit"]["range"]["start"], at("+ zoé.", typed))
        equal(hover(game, "class Jou", typed).split("\n")[1], "class Joueur {")

        # Une note accompagne son erreur
        twice = GAME.replace("method main() {", "method crie2() { }\nmethod crie2() { }\nmethod main() {")
        e.change(game, twice)
        found = e.errors(game)
        equal(len(found), 1)
        equal([slice_of(twice, r["location"]["range"]) for r in found[0]["relatedInformation"]], ["crie2"])

        # Un autre fichier ouvert et modifié, pas encore enregistré
        e.change(game, GAME)
        e.open(helper, TEXT)
        equal((e.errors(game), e.errors(helper)), ([], []))
        renamed = TEXT.replace("crie", "hurle")
        e.change(helper, renamed)
        equal(e.errors(helper), [])
        equal(len(e.errors(game)), 2)       # deux appels de crie
        broken = TEXT.replace("SIGNE;", "SIGNE")
        e.change(helper, broken)
        equal([slice_of(broken, m["range"]) for m in e.errors(helper)], ["E"])     # il manque un « ; » après
        found = e.errors(game)
        equal([(slice_of(GAME, m["range"]), m["message"]) for m in found], [("outils.texte", "« texte.gp » contient 1 erreur")])
        equal(found[0]["relatedInformation"][0]["location"]["uri"], helper)

        # Fermé sans enregistrer : c'est de nouveau le texte du disque qui compte
        e.close(helper)
        equal((e.errors(game), e.shown[helper]), ([], []))
        (folder / "outils/signes.gp").unlink()
        e.tell("workspace/didChangeWatchedFiles", {"changes": [{"uri": uri_of(folder / "outils/signes.gp"), "type": 3}]})
        equal([m["message"] for m in e.errors(game)], ["« texte.gp » contient 1 erreur"])
        (folder / "outils/signes.gp").write_text(files["outils/signes.gp"])
        e.tell("workspace/didChangeWatchedFiles", {"changes": [{"uri": uri_of(folder / "outils/signes.gp"), "type": 1}]})
        equal(e.errors(game), [])

        # Un fichier jamais enregistré, et des demandes qui n'ont pas de sens
        e.open("untitled:Untitled-1", "method main() { let x = 1 }")
        equal(len(e.errors("untitled:Untitled-1")), 1)
        equal(e.about("hover", "file:///absent.gp", {"line": 0, "character": 0}), None)
        equal(e.about("hover", game, {"line": 999, "character": 999}), None)
        equal(e.about("hover", game, {"line": -1, "character": -1}), None)
        equal(e.reply("textDocument/inconnu", {})["error"]["code"], -32601)
        e.tell("$/inconnu", {})
        e.write([])
        e.raw(b"Content-Type: x\r\nContent-Length: 3\r\n\r\n{a}")
        equal(e.read()["error"]["code"], -32700)
        equal(e.errors(game), [])
        e.quit()

        # Un éditeur qui ne sait pas placer le curseur
        e = Editor(server, snippets=False)
        e.open(game, GAME.replace("zoé.salue();", "cri"))
        items = e.about("completion", game, place(GAME, GAME.index("zoé.salue") + 3))
        found = next(i for i in items if i["label"] == "crie")
        equal((found["textEdit"]["newText"], found["insertTextFormat"], found["detail"]), ("crie()", 1, "method(string) crie(s: string)"))
        e.process.stdin.close()     # il s'arrête sans prévenir
        equal(e.process.wait(TIMEOUT), 1)

        # Rien avant « initialize », et rien après « exit »
        p = subprocess.run([server, "lsp"], env=env, capture_output=True, timeout=TIMEOUT, input=b"".join(
            b"Content-Length: %d\r\n\r\n%s" % (len(m), m) for m in [
                b'{"id":1,"method":"textDocument/hover"}', b'{"method":"exit"}', b'{"id":2,"method":"initialize"}']))
        equal((p.returncode, json.loads(p.stdout.split(b"\r\n\r\n")[1])["error"]["code"]), (1, -32002))


PROJECT = {
    "projet/gallop.toml": '[project]\nname = "jeu"\nversion = "0.1.0"\n\n[packages]\ncartes = { path = "../cartes" }\n',
    "projet/main.gp": """import outils.plan;

class Chien implements Animal {
    let nom: string;
}

method main() {
    let p = Point { x: 1, y: 2 };
    let loin = distance(p, 2);
    println("${loin} ${plan.distance(1)}");
    println(match (Sens.Haut) { Haut => "haut"; });
}
""",
    "projet/outils/plan.gp": """// Un endroit.
struct Point { x: int; y: int; }
enum Sens { Haut, Tour(angle: int) }
interface Animal { method(string) cri(fois: int); method dort(); }
// Un seul nombre.
method(int) distance(x: int) { return x; }
method(int) distance(p: Point, fois: int) { return (p.x + p.y) * fois; }
""",
    "projet/outils/seul.gp": "let RIEN = 1;\n",
    "cartes/gallop.toml": '[project]\nname = "cartes"\nversion = "0.1.0"\n',
    "cartes/cartes.gp": "// Une carte à jouer.\nstruct Carte { valeur: int; }\nprivate let CACHE = 1;\n",
    "cartes/melange.gp": "method(int) melange(n: int) { return n; }\nstruct Point { z: int; }\n",
}


def project_conversation(server):
    """Ce que l'éditeur sait faire d'un projet entier, avec un paquet."""
    with tempfile.TemporaryDirectory(prefix="gallop éditeur ") as folder:
        folder = Path(folder)
        for name, text in PROJECT.items():
            (folder / name).parent.mkdir(parents=True, exist_ok=True)
            (folder / name).write_text(text)
        main, plan = uri_of(folder / "projet/main.gp"), uri_of(folder / "projet/outils/plan.gp")
        text, plan_text = PROJECT["projet/main.gp"], PROJECT["projet/outils/plan.gp"]
        e = Editor(server, folders=[folder / "projet"])
        e.open(main, text)

        def at(mark, text=text):
            return place(text, text.index(mark) + len(mark))

        def changed(answer, uri=main, text=text):
            return applied(text, answer["changes"].get(uri, []))

        def fixed(uri, text):
            """Applique la première correction, tant qu'il y en a."""
            titles = []
            while True:
                whole = {"start": place(text, 0), "end": place(text, len(text))}
                actions = e.about("codeAction", uri, range=whole, context={"diagnostics": []})
                if not actions:
                    return text, titles
                titles.append(actions[0]["title"])
                text = changed(actions[0]["edit"], uri, text)
                e.change(uri, text)

        # Les corrections : les méthodes d'une interface, et le cas d'un match
        equal([m["message"].split(" : ")[0] for m in e.errors(main)], ["Il manque à « Chien » ce que demande « Animal »", "Ce « match » oublie"])
        only = {"diagnostics": [], "only": ["refactor"]}
        equal(e.about("codeAction", main, range={"start": place(text, 0), "end": place(text, len(text))}, context=only), [])
        good, titles = fixed(main, text)
        equal(titles, ["Écrire les 2 méthodes qui manquent", "Ajouter le cas « Tour(angle) »"])
        equal(good, text.replace("string;\n}", """string;

    method(string) cri(fois: int) {
        return "";
    }

    method dort() {
    }
}""").replace('"haut"; }', '"haut"; Tour(angle) => ""; }'))
        equal(e.errors(main), [])

        # Un nom que deux fichiers déclarent
        both = good.replace("import outils.plan;", "import cartes.melange;\nimport outils.plan;")
        e.change(main, both)
        error = e.errors(main)[0]
        equal([a["title"] for a in actions_for(e, main, both, error)], ["Écrire « melange.Point »", "Écrire « plan.Point »"])
        # Sans import, trois noms manquent, et l'import de l'un donne les autres.
        alone = good.replace("import outils.plan;\n\n", "")
        e.change(main, alone)
        error = next(m for m in e.errors(main) if "Point" in m["message"])
        equal(sorted(a["title"] for a in actions_for(e, main, alone, error)), ["Ajouter « import cartes.melange; »", "Ajouter « import outils.plan; »"])
        e.change(main, good)

        # Compléter un import, et un nom qui n'est pas encore importé
        def offered(typed, mark):
            e.change(main, typed.replace("§", ""))
            return e.about("completion", main, place(typed, typed.index("§")))
        names = lambda items: [(i["label"], i["kind"], i["textEdit"]["newText"]) for i in items]
        equal(sorted(names(offered("import §\n" + good, "§"))), [
            ("cartes", 9, "cartes;"), ("cartes.melange", 17, "cartes.melange;"), ("outils.seul", 17, "outils.seul;")])
        equal(names(offered("import outils.§;\n" + good, "§")), [("seul", 17, "seul")])
        found = [i for i in offered(good.replace("let loin", "Car§\n    let loin"), "§") if i["label"] in ("Carte", "CACHE")]
        equal([(i["labelDetails"], i["documentation"]["value"]) for i in found], [({"description": "import cartes"}, "Une carte à jouer.")])
        equal(applied(good, found[0]["additionalTextEdits"]), "import cartes;\n" + good)
        e.change(main, good)

        # Les paramètres : chaque surcharge, celle qui convient d'abord
        help = e.about("signatureHelp", main, at("distance(p, ", good))
        equal([s["label"] for s in help["signatures"]], ["method(int) distance(x: int)", "method(int) distance(p: Point, fois: int)"])
        shown = help["signatures"][1]
        equal((help["activeSignature"], help["activeParameter"], [shown["label"][slice(*p["label"])] for p in shown["parameters"]]),
              (1, 1, ["p: Point", "fois: int"]))
        equal(help["signatures"][0]["documentation"]["value"], "Un seul nombre.")
        equal(e.about("signatureHelp", main, at("println(match (Sens.Haut) { ", good)), None)

        # Les types dans le code
        whole = {"start": place(good, 0), "end": place(good, len(good))}
        equal([(h["position"], h["label"], h["textEdits"][0]["newText"]) for h in e.about("inlayHint", main, range=whole)],
              [(at("let loin", good), ": int", ": int")])
        equal(e.about("inlayHint", main, range={"start": place(good, 0), "end": place(good, 20)}), [])

        # Chercher dans tout le projet, même dans un fichier fermé
        found = e.ask("workspace/symbol", {"query": "dis"})
        equal([(s["name"], s["kind"], s["containerName"], s["location"]["uri"]) for s in found], [("distance", 12, "plan.gp", plan)] * 2)
        equal([s["name"] for s in e.ask("workspace/symbol", {"query": "rien"})], ["RIEN"])

        # Utilisations et renommage, d'un fichier à l'autre
        uses = e.about("references", main, at("let p = Poi", good), context={"includeDeclaration": True})
        equal(sorted((u["uri"], u["range"]["start"]["line"]) for u in uses), sorted([(main, 14), (plan, 1), (plan, 6)]))
        answer = e.about("rename", main, at("let p = Poi", good), newName="Endroit")
        equal(changed(answer, text=good), good.replace("Point", "Endroit"))
        equal(changed(answer, plan, plan_text), plan_text.replace("Point", "Endroit"))
        for new, why in [("Sens", "« Sens » est déjà le nom d'un enum (plan.gp, ligne 3)."), ("if", "« if » est un mot de Gallop."),
                         ("2x", None)]:
            answer = e.reply("textDocument/rename", {"textDocument": {"uri": main}, "position": at("let p = Poi", good), "newName": new})
            assert why is None or answer["error"]["message"].startswith(why), answer
            equal(answer.get("error", {"code": -32803})["code"], -32803)
        answer = e.reply("textDocument/prepareRename", {"textDocument": {"uri": main}, "position": at("    print", good)})
        equal(answer["error"]["message"], "« println » fait partie de Gallop.")

        # Un fichier, puis un dossier, qui changent de nom
        moved = lambda old, new: e.ask("workspace/willRenameFiles", {
            "files": [{"oldUri": uri_of(folder / "projet" / old), "newUri": uri_of(folder / "projet" / new)}]})
        equal(changed(moved("outils/plan.gp", "carte.gp"), text=good), good.replace("outils.plan", "carte").replace("plan.", "carte."))
        equal(changed(moved("outils", "aide"), text=good), good.replace("outils.plan", "aide.plan"))
        equal(moved("outils/plan.gp", "outils/mon-plan.gp"), {"changes": {}})
        equal(moved("outils/plan.gp", "outils/plan.txt"), {"changes": {}})
        e.quit()


# --- 2. Les mêmes messages que « gallop check » ------------------------------------------

def expected_messages(path, text):
    result = subprocess.run([gallop, "check", str(path)], env=env, capture_output=True, timeout=TIMEOUT)
    lines = text.split("\n")
    found, others = [], {}
    for title, file, line, column, message, notes in avec_notes(result.stderr.decode()):
        if file == str(path):
            row, before = line - 1, column - 1
            content = lines[row].rstrip("\r")
            if before > 0 and (before >= len(content) or content[before] == " "):
                before = min(before, len(content)) - 1   # rien à souligner là : le caractère d'avant
            found.append(("Erreur" if title == "Erreur" else "Attention", message, row, units(content[:before]), notes))
        elif title == "Erreur":
            others[Path(file).name] = others.get(Path(file).name, 0) + 1
    return found, others, any(m[1].startswith("Je ne trouve pas le fichier") for m in found)


def grouped(found):
    """Comme « gallop check », qui ne montre qu'une fois une erreur qui revient, et dit où. L'éditeur, lui, souligne chaque endroit."""
    shown, again = [], {}
    for kind, message, row, column, notes in found:
        key = (message, str(notes))
        if kind == "Erreur" and key in again:
            again[key].add(row + 1)
            continue
        if kind == "Erreur":
            again[key] = set()
        shown.append((kind, message, row, column, notes))
    result = []
    for kind, message, row, column, notes in shown:
        rows = again.get((message, str(notes)), set()) if kind == "Erreur" else set()
        others = sorted(rows - {row + 1})
        place = ("" if not rows else " Pareil ailleurs sur cette ligne." if not others else f" Pareil à la ligne {others[0]}." if len(others) == 1
                 else f" Pareil aux lignes {', '.join(map(str, others[:-1]))} et {others[-1]}." if len(others) < 10
                 else f" Pareil aux lignes {', '.join(map(str, others[:8]))} et {len(others) - 8} autres.")
        cut = min([message.find(word) for word in (" Pourquoi : ", " Solution : ") if word in message] or [len(message)])
        result.append((kind, message[:cut] + place + message[cut:], row, column, [text for text, _ in notes]))
    return result


def same_messages(server, paths):
    e = Editor(server)
    for path in paths:
        text = path.read_bytes().decode("utf-8", errors="strict")
        expected, others, is_missing = expected_messages(path, text)
        uri = uri_of(path)
        e.open(uri, text)
        found = [("Erreur" if m["severity"] == 1 else "Attention", m["message"].replace("\n", " "), m["range"]["start"]["line"],
                  m["range"]["start"]["character"], [(r["message"], str(r["location"])) for r in m["relatedInformation"]]) for m in e.errors(uri)]
        # Un fichier importé se résume à son nombre d'erreurs, où chaque endroit compte.
        cut = len(found) - len(others)
        told = [re.fullmatch(r"« (.*) » contient (\d+) erreurs?", m[1]) for m in found[cut:]]
        assert all(told) and [t[1] for t in told] == list(others) and all(int(t[2]) >= others[t[1]] for t in told), (path, found[cut:], others)
        found = grouped(found[:cut])
        # Il cherche les imports aussi dans les dossiers qui contiennent celui-ci.
        is_better = is_missing and not any(m[1].startswith("Je ne trouve pas le fichier") for m in found)
        if found != expected and not is_better:
            wrong = next((i for i, pair in enumerate(zip(found, expected)) if pair[0] != pair[1]), -1)
            equal((path, len(found), found[wrong]), (path, len(expected), expected[wrong]))
        for m in e.shown[uri]:
            assert m["range"]["start"]["line"] == m["range"]["end"]["line"], (path, m)
        e.close(uri)
    e.quit()
    return len(paths)


# --- 3. Chaque nom -----------------------------------------------------------------------

def listed_names(path):
    listed = subprocess.run([gallop, "tokens", str(path)], env=env, capture_output=True, timeout=TIMEOUT).stdout.decode()
    return re.findall(r"^(\d+):(\d+)\+\d+ nom (.*)", listed, re.M)


def text_at(uri):
    return path_of(uri).read_text()


def every_name(server, jobs):
    e = Editor(server)
    total = 0
    for path, listed in jobs:
        text = path.read_text()
        starts = starts_of(text)
        uri = uri_of(path)
        e.open(uri, text)
        for row, column, name in listed:
            offset = starts[int(row) - 1] + int(column) - 1
            line = text[starts[int(row) - 1]:text.find("\n", offset)]
            is_word = name == "_" or name == "by" and " by " in line or name == "as" and ' as "' in line or name == "with" and " with {" in line \
                or name in ("is", "or") and not re.search(r"(let|var|[,(=&|:{;]) ?$", text[:offset]) or name in ("test", "extern", "link") and re.match(r"(test|extern) \"|extern [\w.]+ \{", line) \
                or name == "give" and re.search(r"[{;}\s]give ([\w\"'\[(]|-\d)", line) and "let give" not in line
            if line.startswith("import ") or is_word:
                continue
            total += 1
            at = place(text, offset)
            where = f"{path}:{row}:{column} {name}"
            hover = e.about("hover", uri, at)
            assert hover, f"{where} : rien à montrer"
            equal(slice_of(text, hover["range"]), name)
            assert name in hover["contents"]["value"], f"{where} : {hover}"
            found = e.about("definition", uri, at)
            if found:
                shown = slice_of(text_at(found["uri"]), found["range"])
                isFile = "```gallop\nimport " in hover["contents"]["value"]     # cartes, dans cartes.Point
                assert shown in (name, "constructor") or isFile and shown == "", f"{where} : {shown}"
        e.close(uri)
    e.quit()
    return total


# --- 4. La complétion --------------------------------------------------------------------

def every_completion(server, paths):
    e = Editor(server)
    total = 0
    for path in paths:
        text, uri = path.read_text(), uri_of(path)
        e.open(uri, text)
        for row, column, name in listed_names(path):
            offset = starts_of(text)[int(row) - 1] + int(column) - 1
            at = place(text, offset)
            line = text[offset - int(column) + 1:text.find("\n", offset)]
            found = e.about("definition", uri, at)
            is_declared = found and found["uri"] == uri and found["range"]["start"] == at
            if is_declared or name in ("test", "by", "with", "is", "or", "give", "_") or line.startswith("extern ") or line.startswith("import "):
                continue
            total += 1
            erased = text[:offset] + text[offset + len(name):]
            e.change(uri, erased)
            labels = [i["label"] for i in e.about("completion", uri, at) or []]
            assert name in labels, f"{path}:{row}:{column} {name} n'est pas proposé dans : {line.strip()}\n    {labels}"
            e.change(uri, text)
        e.close(uri)
    e.quit()
    return total


# --- 5. Pendant la frappe ----------------------------------------------------------------

PIECES = ["(", ")", "{", "}", "[", "]", ";", ",", ".", "?.", "=>", "=", "\"", "'", "${", "//", "\"\"\"", "let", "var", "method",
          "class", "enum", "struct", "interface", "match", "if", "else", "for", "return", "this", "null", "test", "import", "static",
          "constructor", "destructor", "x", "0", "é", "😀", "\n", " ", "!", "??", "1..", "<", "private", "weak", "string", "int?", "extends", "abstract", "protected", "super", "extern \"math.h\"", "extern", "link \"m\""]


def damage(rnd, text):
    """Ce que devient un programme pendant qu'on l'écrit."""
    kind = rnd.randrange(6)
    if kind == 0:
        return text[:rnd.randrange(len(text) + 1)]
    if kind == 1:   # une ligne en moins
        lines = text.split("\n")
        del lines[rnd.randrange(len(lines))]
        return "\n".join(lines)
    for _ in range(rnd.choice([1, 1, 2, 4])):
        at = rnd.randrange(len(text) + 1)
        if kind == 2:
            text = text[:at] + rnd.choice(PIECES) + text[at:]
        elif kind == 3:
            text = text[:at] + text[at + rnd.randrange(1, 12):]
        elif kind == 4:     # un mot remplacé par un autre du même fichier
            words = list(WORD.finditer(text))
            if len(words) > 1:
                old, new = rnd.sample(words, 2)
                text = text[:old.start()] + new[0] + text[old.end():]
        else:       # le début d'une nouvelle ligne
            words = WORD.findall(text) or ["x"]
            end = text.find("\n", at)
            end = len(text) if end < 0 else end
            text = text[:end] + f"\n    {rnd.choice(words)}{rnd.choice(['.', '(', ' ', '.x', '[0].', '?.', ' {', '!.', '()'])}" + text[end:]
    return text


def check_answers(e, rnd, uri, text):
    for m in e.errors(uri):
        slice_of(text, m["range"])
    offsets = [rnd.randrange(len(text) + 1) for _ in range(3)]
    ends = [m.end() for m in re.finditer(r"\w\b|\.", text)]
    offsets += rnd.sample(ends, min(5, len(ends)))
    for offset in offsets:
        at = place(text, offset)
        hover = e.about("hover", uri, at)
        if hover and "range" in hover:
            slice_of(text, hover["range"])
        found = e.about("definition", uri, at)
        if found and found["uri"] == uri:
            slice_of(text, found["range"])
        for item in e.about("completion", uri, at) or []:
            extent = item["textEdit"]["range"]
            equal(extent["end"], at)
            assert re.fullmatch(r"\w*", slice_of(text, extent)) and item["label"], item

    offset = rnd.choice(offsets)
    at = place(text, offset)
    whole = {"start": place(text, 0), "end": place(text, len(text))}
    help = e.about("signatureHelp", uri, at)
    if help:
        assert 0 <= help["activeSignature"] < len(help["signatures"]) and help["activeParameter"] >= 0, help
        for s in help["signatures"]:
            assert all(0 <= p["label"][0] < p["label"][1] <= units(s["label"]) for p in s["parameters"]), s
    for h in e.about("inlayHint", uri, range=whole) or []:
        assert re.match(r"\w", text[offset_of(text, h["position"]) - 1]) and h["label"].startswith(": "), h
    for action in e.about("codeAction", uri, range=whole, context={"diagnostics": []}) or []:
        assert applied(text, action["edit"]["changes"][uri]) != text, action
    for u in e.about("documentHighlight", uri, at) or []:
        slice_of(text, u["range"])
    for u in e.about("references", uri, at, context={"includeDeclaration": True}) or []:
        assert u["uri"] != uri or re.match(r"[\w.]+$", slice_of(text, u["range"])), u
    new = rnd.choice(["autre", "x", "Point"])
    renamed = e.reply("textDocument/rename", {"textDocument": {"uri": uri}, "position": at, "newName": new})
    old = re.search(r"\w*$", text[:offset])[0] + re.match(r"\w*", text[offset:])[0]
    assert "error" in renamed or renamed["result"]["changes"] or old == new, renamed

    def visit(items, outer):
        for s in items:
            start, end = (offset_of(text, s["range"][k]) for k in ("start", "end"))
            inner = [offset_of(text, s["selectionRange"][k]) for k in ("start", "end")]
            assert s["name"] and start <= inner[0] <= inner[1] <= end, s
            assert outer[0] <= start and end <= outer[1], s
            visit(s["children"], (start, end))
    visit(e.about("documentSymbol", uri) or [], (0, len(text)))


def damaged_programs(server, first, amount, files):
    e = Editor(server)
    for number in range(first, first + amount):
        rnd = random.Random(f"{seed}:{number}")
        text = damage(rnd, rnd.choice(files))
        uri = f"file:///nulle%20part/{number}.gp"
        try:
            e.open(uri, text)
            check_answers(e, rnd, uri, text)
        except AssertionError as error:
            saved = Path(tempfile.gettempdir()) / f"gallop-editeur-{seed}-{number}.gp"
            saved.write_text(text)
            raise AssertionError(f"programme abîmé {number}, gardé dans {saved}\n{str(error)[:3000]}") from None
        e.close(uri)
    e.quit()
    return amount


# --- 6. Renommer au hasard ---------------------------------------------------------------

def without(text, new, old):
    """L'arbre d'un programme, où l'un des deux noms prend la place de l'autre. Deux types du même nom s'affichent avec leur fichier."""
    text = re.sub(r" \((Gallop|[\w/\\]+\.gp)\)", "", text)
    return text.replace(new, old)


JSON = {"fromJson", "parseJson", "toJson", "Json", "JsonError"}
FRESH, ACCENTS = "bcdfghjklmnpqrstvwxz", "ñöüïëß"
KEPT = re.compile(r"fait partie de Gallop|garde ce nom|n'est pas un nom : il dit|le nom d'un fichier|, un fichier C|, une bibliothèque|Je ne sais pas ce que désigne")


def places_of(edits):
    """Les morceaux à changer dans un fichier, du dernier au premier."""
    return sorted(((e["range"]["start"]["line"], e["range"]["start"]["character"], e) for e in edits), key=lambda x: x[:2], reverse=True)


def applied(text, edits):
    for _, _, e in places_of(edits):
        text = text[:offset_of(text, e["range"]["start"])] + e["newText"] + text[offset_of(text, e["range"]["end"]):]
    return text


class Copy:
    """Une copie des programmes corrects, dans laquelle on change des noms."""

    def __init__(self, folder):
        self.folder = Path(folder)
        for name in ("examples", "tests/ok", "compiler"):
            shutil.copytree(ROOT / name, self.folder / name, ignore=shutil.ignore_patterns("*.out", ".*"))
        for path in self.folder.rglob("*.gp"):      # Python lit et écrit ces textes sans leurs \r, que l'arbre compte
            if b"\r\n" in path.read_bytes():
                path.write_bytes(path.read_bytes().replace(b"\r\n", b"\n"))
        self.known = {}

    def translated(self, path):
        """Ce programme avec tous ses types, et l'endroit où chaque nom est déclaré ; None s'il n'est pas correct."""
        result = subprocess.run([gallop, "types", str(path)], env=env, capture_output=True, timeout=TIMEOUT)
        # Ce que le langage fournit se voit d'un fichier qui ne donne pas le même nom à autre chose.
        return re.sub(r"(?m)^  voit .* de Gallop\n", "", result.stdout.decode()) if result.returncode == 0 else None

    def before(self, path):
        if path not in self.known:
            self.known[path] = self.translated(path)
        return self.known[path]

    def after(self, path, texts, moves={}):
        """Le même, une fois ces fichiers changés, puis ceux-là déplacés."""
        old = {p: p.read_bytes() for p in list(texts) + list(moves)}
        try:
            for p, text in texts.items():
                p.write_text(text)
            for p, new in moves.items():
                new.parent.mkdir(exist_ok=True)
                p.rename(new)
            return self.translated(path)
        finally:
            for p, new in moves.items():
                new.unlink()
            for p, data in old.items():
                p.write_bytes(data)

    def same(self, path, texts, what):
        # Un import écrit à une autre place change des lignes et des numéros, et l'ordre de ce qui est déclaré.
        before, after = self.before(path), self.after(path, texts)
        plain = lambda text: sorted(re.sub(r"\d+", "0", text or "").split("\n"))
        assert plain(after) == plain(before), f"{what} : {path.name} n'a plus le même sens\n" + "\n".join(list(
            difflib.unified_diff(before.split("\n"), (after or "").split("\n"), n=0, lineterm=""))[:12] if after else ["il ne se compile plus"])

    def programs(self):
        mains = [p for p in sorted(self.folder.glob("**/*.gp")) if p.parent.name in ("examples", "ok") or p.name in ("gallop.gp", "main.gp")]
        return [p for p in mains if re.search(r"^method main\(", p.read_text(), re.M)]

    def imported(self, main, name):
        path = main.parent / (name.replace(".", "/") + ".gp")
        return path if path.is_file() else None

    def files_of(self, main):
        """Un programme, et les fichiers qu'il importe directement."""
        asked = re.findall(r"^import ([\w.]+);", main.read_text(), re.M)
        return [main] + [p for p in (self.imported(main, name) for name in asked) if p]


def random_renames(server, first, amount):
    done = 0
    with tempfile.TemporaryDirectory(prefix="gallop-noms-") as folder:
        copy = Copy(folder)
        mains = copy.programs()
        e = Editor(server, folders=[copy.folder])
        for number in range(first, first + amount):
            rnd = random.Random(f"{seed}:{number}")
            main = rnd.choice(mains)
            path = rnd.choice(copy.files_of(main))
            text, names = path.read_text(), listed_names(path)
            if len(names) == 0:
                continue
            row, column, old = rnd.choice(names)
            at = place(text, starts_of(text)[int(row) - 1] + int(column) - 1)
            size = lambda n: (len(n), len(n.encode()))      # le même, pour que rien d'autre ne bouge dans l'arbre
            others = sorted({n for _, _, n in names if size(n) == size(old) and n not in (old, "_")})
            is_fresh = not others or rnd.random() < 0.5
            new = "".join(rnd.choice(FRESH if c.isascii() else ACCENTS) for c in old) if is_fresh else rnd.choice(others)
            if new == old or old.startswith("gp_"):
                continue
            if old in JSON:
                continue    # écrit une seule fois, il fait lire à Gallop tout ce qui sert au JSON, que l'arbre montre aussi : voir modules.gp
            where = f"{seed}:{number} {path.relative_to(folder)}:{row}:{column} {old} -> {new}"
            uri = uri_of(path)
            e.open(uri, text)
            params = {"textDocument": {"uri": uri}, "position": at}
            uses = e.ask("textDocument/references", params | {"context": {"includeDeclaration": True}})
            answer = e.reply("textDocument/rename", params | {"newName": new})
            e.close(uri)
            problem = answer.get("error", {}).get("message", "")
            if problem != f"« {old} » fait partie de Gallop.":      # ses utilisations ne se cherchent que dans ce programme
                check_uses(e, rnd, where, uri, at, uses)
            if KEPT.search(problem) and not problem.startswith(f"« {new} »"):
                continue
            if problem and (old, new) == ("ETE", "Ete"):
                continue    # dans un match, « Ete » serait ce cas et plus la constante, qui a justement cette valeur
            done += 1
            edits = answer["result"]["changes"] if not problem else {}
            if not problem:
                equal((where, sum(len(x) for x in edits.values())), (where, len(uses)))
            else:       # ce qui serait arrivé
                for u in uses:
                    edits.setdefault(u["uri"], []).append({"range": u["range"], "newText": new})
            texts = {path_of(u): applied(text_at(u), x) for u, x in edits.items()}
            for program in [main] + rnd.sample(mains, len(mains)):
                if program == main or program in texts:
                    before, after = copy.before(program), copy.after(program, texts)
                    is_same = after is not None and without(before, new, old) == without(after, new, old)
                    if problem and not is_same:
                        break       # le refus est justifié
                    assert is_same or problem, f"{where} : {program.name} n'a plus le même sens"
            else:
                assert not problem or new in KEYWORDS | {"main", "toString"}, f"{where} : refusé à tort : {problem}"
        e.quit()
    return done


def check_uses(e, rnd, where, uri, at, uses):
    """Chaque utilisation d'un nom doit donner la même liste."""
    if not uses:
        return
    spots = [(u["uri"], u["range"]["start"]["line"], u["range"]["start"]["character"]) for u in uses]
    assert len(set(spots)) == len(spots), f"{where} : le même endroit deux fois"
    assert any(u["uri"] == uri and u["range"]["start"]["line"] == at["line"]
               and u["range"]["start"]["character"] <= at["character"] <= u["range"]["end"]["character"] for u in uses), f"{where} : absent de la liste"
    other = rnd.choice(uses)
    e.open(other["uri"], text_at(other["uri"]))
    again = e.ask("textDocument/references", {
        "textDocument": {"uri": other["uri"]}, "position": other["range"]["start"], "context": {"includeDeclaration": True}})
    e.close(other["uri"])
    found = {(u["uri"], u["range"]["start"]["line"], u["range"]["start"]["character"]) for u in again}
    assert found == set(spots), f"{where} : autre liste depuis {other}\n    {sorted(found ^ set(spots))[:5]}"


# --- 7. Ce que l'éditeur écrit lui-même --------------------------------------------------

def every_edit(server, first, amount):
    done = 0
    with tempfile.TemporaryDirectory(prefix="gallop-ajouts-") as folder:
        copy = Copy(folder)
        mains = copy.programs()
        e = Editor(server, folders=[copy.folder])
        for number in range(first, first + amount):
            rnd = random.Random(f"{seed}:{number}")
            main = rnd.choice(mains)
            path = rnd.choice(copy.files_of(main))
            action = [missing_import, missing_import, missing_line, missing_method, moved_file, written_types, called_method, useless][number % 8]
            uri, text = uri_of(path), path.read_text()
            e.open(uri, text)
            try:
                done += action(e, rnd, copy, main, path, uri, text) or 0
            except AssertionError as error:
                raise AssertionError(f"{action.__name__} {seed}:{number} {path.relative_to(folder)} : {str(error)[:3000]}") from None
            e.close(uri)
        e.quit()
    return done


def actions_for(e, uri, text, error):
    return e.about("codeAction", uri, range=error["range"], context={"diagnostics": []}) or []


def missing_import(e, rnd, copy, main, path, uri, text):
    """Un import effacé revient par l'ampoule de l'erreur, ou en complétant le nom."""
    lines = [m for m in re.finditer(r"^import ([\w.]+);.*\n", text, re.M)]
    if not lines:
        return 0
    line = rnd.choice(lines)
    cut = text[:line.start()] + text[line.end():]
    e.change(uri, cut)
    unknown = [d for d in e.errors(uri) if re.match(r"Je ne connais pas (le nom|le type|la méthode) «|Pour un « .* », un cas est le nom d'une classe, et « .* » n'en est pas une", d["message"])]
    if not unknown:
        return 0            # un import inutile, ou une autre erreur
    error = rnd.choice(unknown)
    titles = {a["title"]: a for a in actions_for(e, uri, cut, error)}
    wanted = f"Ajouter « import {line[1]}; »"
    if wanted not in titles:
        target = copy.imported(main, line[1])
        assert target is None or re.search(r"^method(\(int\))? main\(", target.read_text(), re.M), f"{wanted} n'est pas proposé pour {error['message']} : {list(titles)}"
        return 0
    copy.same(main, {path: applied(cut, titles[wanted]["edit"]["changes"][uri])}, wanted)
    # En complétant ce nom, de même.
    end = offset_of(cut, error["range"]["start"])
    end += WORD.match(cut, end).end() - end
    if "." not in cut[end:end + 1]:
        found = [i for i in e.about("completion", uri, place(cut, end)) if i.get("labelDetails", {}).get("description") == f"import {line[1]}"]
        name = cut[offset_of(cut, error["range"]["start"]):end]
        item = next((i for i in found if i["label"] == name), None)
        assert item, f"{name} n'est pas proposé avec import {line[1]}"
        copy.same(main, {path: applied(cut, item["additionalTextEdits"])}, f"complète {name}")
    return 1


def missing_line(e, rnd, copy, main, path, uri, text):
    """Un cas de match effacé."""
    lines = list(re.finditer(r"^ +[\w, ]+(\([\w, ]*\))? => .*[;}]\n", text, re.M))
    if not lines:
        return 0
    line = rnd.choice(lines)
    cut = text[:line.start()] + text[line.end():]
    return corrected(e, copy, main, path, uri, cut, r"Ce « match » oublie|Un « match » sur .* doit se terminer", rnd)


def missing_method(e, rnd, copy, main, path, uri, text):
    """Une méthode effacée, que demandait une interface ou une classe « abstract »."""
    classes = [s for s in e.about("documentSymbol", uri) if s["kind"] == 5
               and re.search(r"\b(implements|extends)\b", text[offset_of(text, s["range"]["start"]):].split("{")[0])]
    methods = [m for c in classes for m in c["children"] if m["kind"] == 6]
    if not methods:
        return 0
    spans = [(offset_of(text, m["range"]["start"]), offset_of(text, m["range"]["end"])) for m in rnd.sample(methods, rnd.randrange(1, min(3, len(methods)) + 1))]
    cut = text
    for start, end in sorted(spans, reverse=True):
        cut = cut[:start] + cut[end:]
    return corrected(e, copy, main, path, uri, cut, r"Il manque à ", rnd)


def corrected(e, copy, main, path, uri, cut, message, rnd):
    """Chaque erreur de cette sorte doit disparaître avec la correction proposée, sans en amener d'autre."""
    e.change(uri, cut)
    before = [d["message"] for d in e.errors(uri)]
    if not any(re.match(message, m) for m in before):
        return 0
    text = cut
    for turn in range(20):
        errors = [d for d in e.errors(uri) if re.match(message, d["message"])]
        if not errors:
            break
        error = rnd.choice(errors)
        actions = actions_for(e, uri, text, error)
        actions = [a for a in actions if a["diagnostics"][0]["message"] == error["message"]]
        assert len(actions) == 1, f"{error['message']} : {[a['title'] for a in actions]}\n{cut}"
        text = applied(text, actions[0]["edit"]["changes"][uri])
        e.change(uri, text)
    # La valeur à renvoyer reste parfois à écrire.
    expected = r"^Il manque une valeur ici\.$|peut se terminer sans renvoyer de"
    if turn > 1:    # une classe a pu être corrigée avant sa classe parente, qui vient de recevoir la même méthode
        expected += r"|a déjà une méthode .*\nSolution : pour la remplacer, écris « override method »\.$"
    left = [m for m in (d["message"] for d in e.errors(uri) if d["severity"] == 1) if m not in before and not re.search(expected, m)]
    assert turn < 19 and not left, f"{before}\n→ {left}\n{text}"
    return 1


def moved_file(e, rnd, copy, main, path, uri, text):
    """Un fichier importé change de nom ou de dossier."""
    if path == main or 'extern "' in text or 'inside("' in text or "/compiler/" in str(path):      # inside("a.png") part du dossier du fichier
        return 0
    e.close(uri)
    root = main.parent
    folder = rnd.choice([path.parent, root, root / "rangement"])
    new = folder / ("nouveau" + "".join(rnd.choice(FRESH) for _ in range(5)) + ".gp")
    # Une fois sur trois, le nom d'un autre fichier du programme, rangé ailleurs : cartes.Point ne suffit alors plus.
    others = sorted(p.name for p in copy.files_of(main) if p not in (path, main))
    if others and rnd.random() < 0.34:
        new = root / "rangement" / rnd.choice(others)
    edits = e.ask("workspace/willRenameFiles", {"files": [{"oldUri": uri, "newUri": uri_of(new)}]})["changes"]
    texts = {path_of(u): applied(text_at(u), x) for u, x in edits.items()}
    assert main in texts or len(copy.files_of(main)) > 2, f"{main} n'a pas changé"
    before = copy.before(main)
    after = copy.after(main, texts, {path: new})
    e.open(uri, text)
    old_name, new_name = (p.relative_to(root).as_posix() for p in (path, new))      # comme les écrit « gallop types », sous Windows aussi
    # Un nom plus long, comme rangement.dessin.Point, décale ce qui le suit sur la ligne.
    plain = lambda text: without(re.sub(r"(?m), module .*$|\d+:\d+\+\d+", "", text), new_name, old_name)
    assert after and plain(after) == plain(before), f"vers {new_name} : {main.name} n'a plus le même sens"
    return 1


def useless(e, rnd, copy, main, path, uri, text):
    """Ce qui ne sert à rien est signalé, et l'ampoule rend le texte d'avant : un « var » qui ne change jamais, un import en double."""
    told = lambda: [d for d in e.errors(uri) if d["severity"] == 2]
    if any(d["severity"] == 1 for d in e.errors(uri)):
        return 0
    known = len(told())
    changes = [("Écrire « let »", text[:m.start(1)] + "var" + text[m.end(1):]) for m in re.finditer(r"^(?: {4})+(let) \w+ = (?!.*(=>|\{$))", text, re.M)]
    changes += [("Retirer cet import", text[:m.end()] + m[0] + text[m.end():]) for m in re.finditer(r"^import [\w.]+;.*\n", text, re.M)]
    if not changes:
        return 0
    title, worse = rnd.choice(changes)
    e.change(uri, worse)
    new = [d for d in told() if title in [a["title"] for a in actions_for(e, uri, worse, d)]]
    if len(told()) == known:
        assert "let" in title, f"rien n'est dit de l'import en double de {path}"
        e.change(uri, text)
        return 0        # ce « let » est un champ
    results = [applied(worse, a["edit"]["changes"][uri]) for d in new for a in actions_for(e, uri, worse, d) if a["title"] == title]
    assert text in results, f"{title} ne rend pas le texte d'avant : {path}\n{[d['message'] for d in told()]}"
    e.change(uri, text)
    return 1


def written_types(e, rnd, copy, main, path, uri, text):
    """Les types affichés dans le code, vraiment écrits."""
    found = e.about("inlayHint", uri, range={"start": place(text, 0), "end": place(text, len(text))})
    edits = [t for h in found for t in h.get("textEdits", [])]
    if not edits:
        return 0
    copy.same(main, {path: applied(text, edits)}, "types écrits")
    return len(edits)


def called_method(e, rnd, copy, main, path, uri, text):
    """À chaque appel, la méthode appelée est l'une de celles que montre la bulle."""
    calls = [m for m in re.finditer(r"(?<!method )\b([^\W\d]\w*)\(", text)]
    done = 0
    for call in rnd.sample(calls, min(6, len(calls))):
        hover = e.about("hover", uri, place(text, call.start(1)))
        code = re.match(r"```gallop\n(.*)\n```", (hover or {"contents": {"value": ""}})["contents"]["value"])
        if not code or not re.match(r"((private|protected|static|abstract) )*(method|constructor)", code[1]):
            continue
        if re.search(r"method(\(.*\))? " + call[1] + r"\($", text[:call.end()].split("\n")[-1]):
            continue        # sa déclaration
        help = e.about("signatureHelp", uri, place(text, call.end()))
        shown = [s["label"] for s in help["signatures"]] if help else []
        wanted = code[1].replace("constructor", call[1])
        # La bulle ne connaît pas encore les types qu'un appel choisit : Paire(a: A) au lieu de Paire(a: int).
        names = lambda text: re.findall(r"(\w+): ", text)
        assert wanted in shown or any("<" in s or re.search(r"\b[A-Z]\b", s) and names(s) == names(wanted) for s in shown), f"{call[0]} ligne {text.count(chr(10), 0, call.start()) + 1} : {wanted} n'est pas dans {shown}"
        done += 1
    return done


# --- 8. L'extension VS Code --------------------------------------------------------------

def extension():
    folder = ROOT / "editors/vscode"
    table = (ROOT / "compiler/token.gp").read_text().split("keywordTable() {")[1].split("\n}")[0]
    keywords = set(re.findall(r'"(\w+)"', table))
    rules = json.loads((folder / "syntaxes/gallop.tmLanguage.json").read_text())["repository"]
    patterns = [rules["types"]] + rules["keywords"]["patterns"] + rules["declarations"]["patterns"]
    colored = set()
    for text in (p.get("match", p.get("begin")) for p in patterns):
        colored |= {w for w in re.findall(r"[a-z]{2,}", re.sub(r"\\p\{\w+\}|\\[bspSwd]", " ", text))}
    equal(colored - {"as", "by", "give", "is", "or", "with", "test", "extern", "link", "uint"}, keywords)

    snippets = json.loads((folder / "snippets.json").read_text())
    for name, snippet in snippets.items():
        text = "\n".join(snippet["body"])
        text = re.sub(r"\$\{\d+:([^}]*)\}", r"\1", text).replace("check($0)", "check(true)").replace("=> $0", "=> x = 1").replace("$0", "")
        if not re.match(r"(method|class|struct|enum|test|extern)\b", text):
            text = f"method main() {{\n{text}\n}}"
        with tempfile.NamedTemporaryFile("w", suffix=".gp") as file:
            file.write(text)
            file.flush()
            result = subprocess.run([gallop, "tree", file.name], env=env, capture_output=True, timeout=TIMEOUT)
        assert result.returncode == 0, f"{name} :\n{text}\n{result.stderr.decode()}"

    node = shutil.which("node")
    if node:
        with tempfile.TemporaryDirectory(prefix="gallop-extension-") as empty:
            result = subprocess.run([node, str(ROOT / "tests/extension.js"), gallop, empty], env=env, capture_output=True, timeout=120)
        assert result.returncode == 0, result.stderr.decode()[-3000:]
    else:
        skipped("sans node, ce que l'extension fait de chaque réponse n'est pas vérifié")
    return len(snippets)


KEYWORDS = set(re.findall(r'"(\w+)"', (ROOT / "compiler/token.gp").read_text().split("keywordTable() {")[1].split("\n}")[0]))


def main():
    failures = 0

    def report(name, jobs):
        nonlocal failures
        total = 0
        for job in jobs:
            try:
                total += job.result() or 0
            except AssertionError as error:
                failures += 1
                print(f"ÉCHEC {name} : {error}")
        print(f"{name}{f' : {total}' if total else ''}")

    with tempfile.TemporaryDirectory(prefix="gallop-editeur-") as folder, ProcessPoolExecutor(WORKERS) as pool:
        server = f"{folder}/gallop"
        if IS_WINDOWS:
            share = max(1, -(-count // 4))
            report("conversations", [pool.submit(conversation, gallop), pool.submit(project_conversation, gallop)])
            report("noms changés", [pool.submit(random_renames, gallop, i, min(share, count - i)) for i in range(0, count, share)])
            report("textes écrits par l'éditeur", [pool.submit(every_edit, gallop, i, min(share, count - i)) for i in range(0, count, share)])
            sys.exit(1 if failures else 0)
        subprocess.run([gallop, "build", "--debug", "--leak-check", str(ROOT / "compiler/gallop.gp"), "-o", server], env=env, check=True)
        paths = sorted(p for p in ROOT.glob("**/*.gp") if not {"build", "packages"} & set(p.relative_to(ROOT).parts) and is_text(p))
        correct = [p for p in paths if p.relative_to(ROOT).parts[0] in ("examples", "compiler") or p.parent.name == "ok"]
        texts = [p.read_text() for p in paths if p.stat().st_size < 20000]
        share = max(1, -(-count // WORKERS))
        talk = pool.submit(conversation, server)
        messages = [pool.submit(same_messages, server, paths[i::4]) for i in range(4)]
        # Des parts égales, pour ne pas attendre un seul gros fichier.
        parts = [(p, found[i:i + 1500]) for p, found in zip(correct, pool.map(listed_names, correct)) for i in range(0, len(found), 1500)]
        names = [pool.submit(every_name, server, parts[i::WORKERS * 2]) for i in range(WORKERS * 2)]
        examples = [p for p in correct if p.relative_to(ROOT).parts[0] == "examples"]
        completions = [pool.submit(every_completion, server, examples[i::WORKERS]) for i in range(WORKERS)]
        damaged = [pool.submit(damaged_programs, server, i, min(share, count - i), texts) for i in range(0, count, share)]
        renames = [pool.submit(random_renames, server, i, min(share, count - i)) for i in range(0, count, share)]
        edits = [pool.submit(every_edit, server, i, min(share, count - i)) for i in range(0, count, share)]
        report("conversations", [talk, pool.submit(project_conversation, server)])
        report("fichiers aux mêmes messages que gallop check", messages)
        report("noms expliqués", names)
        report("noms proposés", completions)
        report("programmes abîmés", damaged)
        report("noms changés", renames)
        report("textes écrits par l'éditeur", edits)
        report("morceaux de code de l'extension", [pool.submit(extension)])
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
