#!/usr/bin/env python3
"""« gallop debug », vu par un faux éditeur : où le programme s'arrête, ce que contiennent ses variables, et que le suivre ne change rien à ce qu'il fait.

    python3 tests/debogueur.py ./gallop [n]
    python3 tests/debogueur.py build/windows/gallop.exe --windows [n]       avec Wine, ou sous un vrai Windows

D'abord les programmes de tests/debogueur, dont les lignes sont citées par leur commentaire. Ensuite, ceux de tests/ok avancent de n instructions (100 sans
autre indication) en montrant tout à chacune, puis finissent : leur affichage doit rester le même.
"""
import json, os, re, shutil, signal, socket, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from cadres import a_plat
from systeme import DISK, LINUX, ON_WINDOWS, WINE, runs_windows, seen, skipped

ROOT = Path(__file__).resolve().parent.parent
HERE = ROOT / "tests" / "debogueur"
gallop = str(Path(sys.argv[1]).resolve())
only = {a.split("=")[1] for a in sys.argv if a.startswith("--seul=")}
steps = next((int(a) for a in sys.argv[2:] if a.isdigit()), 100)
FOR_WINDOWS = "--windows" in sys.argv
command = [*WINE, gallop] if FOR_WINDOWS else [gallop]
env = {k: v for k, v in os.environ.items() if not (FOR_WINDOWS and k == "TMPDIR")} | {
    "LC_ALL": "C.UTF-8", "SDL_VIDEO_DRIVER": "dummy", "SDL_AUDIO_DRIVER": "dummy", "NO_COLOR": "1"}
PATIENCE = 90 if FOR_WINDOWS else 30
path_seen = seen if FOR_WINDOWS else str


class Editor:
    """Un programme suivi, et l'éditeur qui le suit."""

    def __init__(self, file, args=(), stdin=subprocess.DEVNULL, launch=True):
        self.file = Path(file).resolve()
        self.folder = Path(tempfile.mkdtemp(prefix="gallop-dap-"))
        self.output, self.errors = open(self.folder / "sortie", "wb"), open(self.folder / "erreurs", "wb")
        door = socket.create_server(("127.0.0.1", 0))
        self.process = subprocess.Popen([*command, "debug", "--editor", str(door.getsockname()[1]), path_seen(self.file), *args], cwd=ROOT / "tests", env=env,
                                        stdin=stdin, stdout=self.output, stderr=self.errors)
        door.settimeout(0.05)
        end = time.time() + PATIENCE
        self.socket = None
        while self.socket is None:
            try: self.socket = door.accept()[0]
            except TimeoutError:
                if self.process.poll() is not None or time.time() > end: raise AssertionError("ne se lance pas : " + self.text())
        door.close()
        self.socket.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.socket.settimeout(PATIENCE)
        self.stream = self.socket.makefile("rb")
        self.count = 0
        self.events = []
        self.said = ""
        if launch:
            self.do("initialize")
            self.do("launch")
            self.event("initialized")

    def __enter__(self): return self

    def __exit__(self, *problem):
        self.stream.close()
        self.socket.close()
        try: self.process.wait(5)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()
            if problem[0] is None: raise AssertionError("ne s'arrête pas quand l'éditeur s'en va")
        finally:
            self.output.close()
            self.errors.close()
            shutil.rmtree(self.folder)

    def text(self, *names):
        return "".join((self.folder / n).read_bytes().decode(errors="replace") for n in names or ("sortie", "erreurs"))

    def read(self):
        size = None
        while (line := self.stream.readline()) != b"\r\n":
            assert line, "le débogueur s'est arrêté : " + self.text()
            size = int(line.split(b":")[1])
        return json.loads(self.stream.read(size))

    def receive(self):
        message = self.read()
        if message["type"] == "event":
            if message["event"] == "output": self.said += message["body"]["output"]
            else: self.events.append(message)
            return None
        return message

    def ask(self, command, **arguments):
        self.count += 1
        text = json.dumps({"seq": self.count, "type": "request", "command": command, "arguments": arguments}).encode()
        self.socket.sendall(b"Content-Length: %d\r\n\r\n" % len(text) + text)
        while (answer := self.receive()) is None: pass
        assert answer["request_seq"] == self.count and answer["command"] == command, answer
        return answer

    def do(self, command, **arguments):
        answer = self.ask(command, **arguments)
        assert answer["success"], f"{command} : {answer['message']}"
        return answer.get("body", {})

    def event(self, *names):
        while True:
            for i, e in enumerate(self.events):
                if e["event"] in names: return self.events.pop(i)
            assert (message := self.receive()) is None, message

    # --- Avec des mots plus simples ---

    def line(self, comment, file=None):
        lines = (file or self.file).read_text().split("\n")
        found = [i + 1 for i, l in enumerate(lines) if l.endswith("// " + comment)]
        assert len(found) == 1, (comment, found)
        return found[0]

    def comment(self, frame):
        """Le commentaire de la ligne où en est cette méthode."""
        text = Path(frame["source"]["path"].removeprefix(DISK if FOR_WINDOWS else "")).read_text().split("\n")[frame["line"] - 1]
        return text.split("// ")[-1].strip()

    def stop_at(self, *wanted, file=None):
        """Chaque point : un commentaire, une ligne, ou l'un des deux avec sa condition et son message."""
        points = []
        for w in wanted:
            where, more = w if isinstance(w, tuple) else (w, {})
            points.append({"line": where if isinstance(where, int) else self.line(where, file)} | more)
        return self.do("setBreakpoints", source={"path": path_seen(file or self.file)}, breakpoints=points)["breakpoints"]

    def start(self): self.do("configurationDone"); return self.wait()

    def wait(self):
        """Où il s'arrête : la raison, puis le commentaire de la ligne ; « fin » et le code s'il est terminé."""
        e = self.event("stopped", "exited")
        self.body = e["body"]
        if e["event"] == "exited":
            self.event("terminated")
            self.do("disconnect")
            self.process.wait(PATIENCE)
            return "fin", self.body["exitCode"]
        self.thread = self.body["threadId"]
        self.frames = self.stack()
        return self.body["reason"], self.comment(self.frames[0]) if self.frames else None

    def stack(self, thread=None): return self.do("stackTrace", threadId=thread or self.thread)["stackFrames"]
    def go(self, command="continue"): self.do(command, threadId=self.thread); return self.wait()
    def names(self): return [f["name"] for f in self.frames]

    def variables(self, frame=0, scope=0):
        scopes = self.do("scopes", frameId=self.frames[frame]["id"])["scopes"]
        return self.open(scopes[scope]["variablesReference"]) if len(scopes) > scope else {}

    def open(self, reference, **page):
        return {v["name"]: v for v in self.do("variables", variablesReference=reference, **page)["variables"]}

    def value(self, text, frame=0, context="watch"):
        answer = self.ask("evaluate", expression=text, frameId=self.frames[frame]["id"], context=context)
        return answer["body"]["result"] if answer["success"] else "! " + answer["message"]


def same(found, expected): assert found == expected, f"\n    obtenu  {found!r}\n    attendu {expected!r}"


scenarios = {}
def scenario(action): scenarios[action.__name__] = action; return action
def scenario_linux(action): return action if FOR_WINDOWS else scenario(action)


# --- S'arrêter et avancer ------------------------------------------------------------

@scenario
def pas_a_pas():
    with Editor(HERE / "pas.gp") as e:
        e.stop_at("début")
        same(e.start(), ("breakpoint", "début"))
        path = [e.go("next")[1] for _ in range(6)]
        same(path, ["verse", "verse rien", "factorielle", "tableau", "tri", "somme"])
        path = [e.go("next")[1] for _ in range(6)]
        same(path, ["boucle", "tour", "tour", "tour", "tour", "choix"])
        path = [e.go("next") for _ in range(8)]
        same([p[1] for p in path], ["cas", "cas", "deux versions", "fonction", "appel", "applique", "referme", "paquet"])
        same(e.go("next"), ("fin", 0))
        same(e.text(), "3 a\n5\nfini bref\n24 13 dix! 8\nfini Zoé\n")


@scenario
def entrer_et_sortir():
    with Editor(HERE / "pas.gp") as e:
        e.stop_at("début")
        e.start()
        same(e.go("stepIn"), ("step", "constructeur"))
        same(e.names()[-1], "main")
        same(e.go("stepOut"), ("step", "début"))
        same(e.go("stepIn"), ("step", "verse"))
        same(e.go("stepIn"), ("step", "début de verse"))
        same(e.comment(e.frames[1]), "verse")               # l'appel, même si la suite est déjà l'instruction d'après
        same(e.go("next"), ("step", "versement"))
        same(e.go("next"), ("step", "verse rien"))          # revenu dans main, où l'appel était toute l'instruction
        same(e.go("next"), ("step", "factorielle"))
        for depth in range(1, 4):
            same(e.go("stepIn"), ("step", "début de factorielle"))
            same(len(e.frames), depth + 1)
            same(e.go("next"), ("step", "rappel"))
        same([e.value("n", i) for i in range(3)], ["2", "3", "4"])
        same(e.go("next"), ("step", "fin de factorielle"))  # sans s'arrêter dans l'appel qu'elle vient de faire
        same(len(e.frames), 4)
        same(e.go("stepOut"), ("step", "rappel"))
        same((len(e.frames), e.value("n")), (3, "3"))
        same(e.go("stepOut"), ("step", "rappel"))
        same(e.go("stepOut"), ("step", "factorielle"))
        same(e.go("next"), ("step", "tableau"))
        same(e.go("next"), ("step", "tri"))
        same(e.go("stepIn"), ("step", "somme"))             # le tri et sa petite fonction se font d'un seul pas
        e.stop_at("appel")
        same(e.go(), ("breakpoint", "appel"))
        same(e.go("stepIn"), ("step", "dans la fonction"))
        same(e.names(), [f"fonction de la ligne {e.line('fonction')}", "main"])
        same(e.go("stepOut"), ("step", "applique"))
        same(e.go("stepIn"), ("step", "début d'applique"))
        same(e.go("stepIn"), ("step", "applique"))          # x => x + 1
        same((len(e.frames), e.value("x"), e.frames[0]["column"] > e.frames[2]["column"]), (3, "4", True))
        same(e.go("stepOut"), ("step", "début d'applique"))
        same(e.go("next"), ("step", "referme"))
        same(e.go("stepIn"), ("step", "début de referme"))
        e.stop_at()
        same(e.go("stepIn"), ("step", "constructeur"))
        same(e.go(), ("fin", 0))


@scenario
def une_grande_place():
    with Editor(HERE / "place.gp") as e:
        e.stop_at("rempli", "dedans")
        same(e.start(), ("breakpoint", "rempli"))
        same((e.names(), e.value("n"), e.value("n", 0)), (["grande", "main"], "21", "21"))
        same(e.go(), ("breakpoint", "dedans"))
        same((e.names(), e.value("cases.length", 1), e.value("cases[2999]", 1)), (["petite", "grande", "main"], "3000", "21"))
        same(e.go("stepOut")[0], "step")
        same(e.go("next"), ("step", "calculé"))
        same((e.value("fois"), e.value("cases[0]")), ("42", "0"))
        same(e.go(), ("fin", 0))
        same(e.text(), "42\n")


@scenario
def un_objet_disparait():
    with Editor(HERE / "pas.gp") as e:
        e.stop_at("fin de referme")
        same(e.start(), ("breakpoint", "fin de referme"))
        same(e.go("next"), ("step", "paquet"))
        e.stop_at("destructeur")
        same(e.go(), ("breakpoint", "destructeur"))
        same(e.value("nom"), '"Zoé"')
        same(e.go(), ("fin", 0))


@scenario
def points_d_arret():
    with Editor(HERE / "pas.gp") as e:
        blank = e.line("tri") + 2
        points = e.stop_at("jamais", blank, 1, "générique", ("tour", {"condition": "i == 3 && somme > 0"}), ("tour", {"logMessage": "{i} : {somme}, {non}"}))
        same([p["verified"] for p in points], [False, True, False, True, True, True])
        same(points[1]["line"], e.line("somme"))
        assert "n'appelle pas" in points[0]["message"]
        same(e.start(), ("breakpoint", "somme"))
        same(e.go(), ("breakpoint", "tour"))
        same((e.value("i"), e.value("somme")), ("3", "3"))
        same(e.go(), ("breakpoint", "générique"))
        same(e.said, "".join(f"{i} : {s}, {{« non » n'existe pas ici}}\n" for i, s in [(1, 0), (2, 1), (3, 3), (4, 6)]))
        same([v["type"] for v in e.variables().values()], ["int[]"])
        same(e.go(), ("breakpoint", "générique"))
        same([v["type"] for v in e.variables().values()], ["string[]"])
        e.stop_at("deux fois", file=HERE / "paquet.gp")
        same(e.go(), ("breakpoint", "deux fois"))
        same(e.names(), ["deuxFois", "main"])
        same(e.go(), ("fin", 0))


@scenario
def condition_mal_ecrite():
    with Editor(HERE / "pas.gp") as e:
        e.stop_at(("tour", {"condition": "nada > 3"}))
        same(e.start(), ("breakpoint", "tour"))
        assert "« nada » n'existe pas ici" in e.said, e.said


@scenario
def points_remplaces():
    with Editor(HERE / "pas.gp") as e:
        e.stop_at("verse", "tri")
        e.stop_at("tri")
        same(e.start(), ("breakpoint", "tri"))
        e.stop_at("verse")
        same(e.go(), ("fin", 0))


@scenario
def sans_point_d_arret():
    with Editor(HERE / "pas.gp") as e: same(e.start(), ("fin", 0))


# --- Ce que contiennent les variables ------------------------------------------------

@scenario
def valeurs():
    with Editor(HERE / "valeurs.gp") as e:
        e.stop_at("tout", "nom caché", "dans la fonction", "attrapée", "n'importe laquelle")
        same(e.start(), ("breakpoint", "dans la fonction"))
        same((e.value("partagee"), e.value("partagee", 1)), ("5", "5"))
        same(e.go(), ("breakpoint", "nom caché"))
        same({n: v["value"] for n, v in e.variables().items()}, {"self": "1", "k": "0", "chien": "3"})
        same(e.go(), ("breakpoint", "attrapée"))
        same((e.value("e"), e.value("e.n + 1"), e.value("bloc")), ('Oups { raison: "non", n: 9 }', "10", "! « bloc » n'existe pas ici"))
        same(e.go(), ("breakpoint", "n'importe laquelle"))
        same(e.value("e"), 'Oups { raison: "non", n: 2 }')
        same(e.go(), ("breakpoint", "tout"))
        v = e.variables()
        found = {n: x["value"] for n, x in v.items()}
        long, numbers = found.pop("long"), found.pop("nombres")
        assert long.startswith('"x-----') and long.endswith('…"') and len(long) < 200, long
        assert numbers.startswith("[0, 1, 4, 9, 16,") and numbers.endswith("…]"), numbers
        same(found, {
            "entier": "-7", "grand": "9223372036854775807", "vrai": "true", "pi": "3.5", "simple": "0.1", "lettre": "'é'", "retour": "'\\n'",
            "vide": '""', "texte": '"Zoé dit \\"oui\\"\\n"', "point": "Point { x: 1, y: 2.0 }",
            "boite": 'Boite<string> { contenu: "a", petit: 1.5, oui: false, suite: Point { x: 3, y: 4.5 } }',
            "sans": "Boite<int?> { contenu: null, petit: 0.0, oui: true, suite: null }", "formes": '[Rond(3), Carre(1.5, "c"), Vide]',
            "forme": "Rond(8)", "aucune": "null", "sens": "Sud", "peutEtre": "Nord", "nulle": "null", "sept": "7", "rien": "null", "mot": '"mot"',
            "absent": "null", "ages": '["Zoé": 9, "Léa": 7]', "parCase": '[Case { x: 1, y: 2 }: "un"]', "videMap": "[]",
            "grille": "[[1, 2, 3], [4, 5, 6]]", "options": "[1, null]",
            "rex": 'Chien { nom: "Rex", ami: Chat { nom: "Mina", ami: null, vies: 9 }, os: 2 }', "mina": 'Chat { nom: "Mina", ami: null, vies: 9 }',
            "animaux": '[Chien { nom: "Rex", ami: Chat { nom: "Mina", ami: null, … }, … }, Chat { nom: "Mina", ami: null, vies: 9 }]',
            "bete": 'Chat { nom: "Mina", ami: null, vies: 9 }', "parti": "null",
            "boucle": "Noeud { valeur: 1, suivant: Noeud { valeur: 1, suivant: Noeud { valeur: 1, suivant: Noeud { … } } } }",
            "deux": "Noeud { valeur: 2, suivant: Noeud { valeur: 3, suivant: null } }", "doubler": "une fonction", "partagee": "9", "change": "une fonction",
        })
        same((v["nombres"]["type"], v["nombres"]["indexedVariables"], v["sept"]["type"], v["animaux"]["type"]), ("int[]", 250, "int?", "Animal[]"))
        same({n: x["value"] for n, x in e.open(v["nombres"]["variablesReference"], start=200, count=2).items()}, {"200": "40000", "201": "40401"})
        same({n: x["value"] for n, x in e.open(v["ages"]["variablesReference"]).items()}, {'"Zoé"': "9", '"Léa"': "7"})
        same({n: x["value"] for n, x in e.open(v["forme"]["variablesReference"]).items()}, {"rayon": "8"})
        first = e.open(v["animaux"]["variablesReference"])["0"]
        same([(n, x["type"]) for n, x in e.open(first["variablesReference"]).items()], [("nom", "string"), ("ami", "Bete?"), ("os", "int")])
        same((v["vide"]["variablesReference"], v["parti"]["variablesReference"], v["videMap"]["variablesReference"]), (0, 0, 0))
        same({n: x["value"] for n, x in e.variables(scope=1).items()}, {"Total.jeux": "4", "Total.noms": '["a", "b"]'})
        for text, expected in {
            "point.x + 1": "2", "boite.suite.y": "4.5", "sans.suite?.x": "null", "sans.suite.x": "! cette valeur est null : elle n'a pas de champ « x »",
            "nombres[12]": "144", "nombres[250]": "! indice 250 hors limites (longueur 250)", 'ages["Zoé"]': "9", 'ages["Max"] ?? 0': "0",
            "texte.length": "14", "texte[2]": "'é'", "nombres.length": "250", "grille[1][2]": "6", "grille[1].length": "3", "ages.length": "2",
            "rex.ami == mina": "true", "rex.ami == rex": "false", "rex.ami!.nom": '"Mina"', "animaux[0].os": "2", "sens == Direction.Sud": "true",
            "peutEtre != Direction.Nord": "false", "aucune == null": "true", "sept! * 2 - 1": "13", "7 / 2": "3", "7.0 / 2": "3.5", "7.5 % 2": "1.5", "1 / 0": "! division par zéro",
            "!vrai || entier < 0": "true", "if (vrai) 1 else 2": "1", "Total.jeux": "4", '"a" + mot': '"amot"', "lettre == 'é'": "true",
            "entier & 0xFF": "249", "point == boite": "false", "formes[1].nom": '"c"', "rex.cri()": "! « cri » n'est pas appelée : le programme est arrêté",
            "point.z": "! « Point » n'a pas de champ « z »", "nombres.z": "! « int[] » n'a pas de champ « z »", "1 +": "! expression mal écrite", "": "! expression mal écrite",
            "vrai + 1": "! cette opération n'a pas de sens entre ces valeurs", "x => x": "! ici, seuls se calculent les variables, les champs, les éléments et les opérations",
        }.items(): same((text, e.value(text)), (text, expected))
        same(len(e.value("long", context="clipboard")), 5002)
        same(e.go(), ("fin", 0))


# --- Erreurs et fautes ---------------------------------------------------------------

@scenario
def erreurs_perdues():
    with Editor(HERE / "erreurs.gp") as e:
        same(e.start(), ("exception", "lance"))             # attrape() et relance() attrapent les leurs
        same((e.body["text"], e.value("n")), ('Trop { n: 8, pourquoi: "grand" }', "8"))
        same(e.names(), ["lance", "autre", "main"])
        same(e.do("exceptionInfo", threadId=1)["exceptionId"], "Erreur que rien n'attrape")
        same(e.go(), ("fin", 101))
        assert "finally\n" in e.text() and "tout\n" in e.text(), e.text()


@scenario
def toutes_les_erreurs():
    with Editor(HERE / "erreurs.gp") as e:
        e.do("setExceptionBreakpoints", filters=["toutes"])
        same([e.start()] + [e.go() for _ in range(3)], [("exception", c) for c in ["lance", "lance", "relance", "lance"]])
        same(e.go(), ("fin", 101))


@scenario
def erreurs_ignorees():
    with Editor(HERE / "erreurs.gp") as e:
        e.do("setExceptionBreakpoints", filters=[])
        same(e.start(), ("fin", 101))


@scenario
def une_faute():
    with Editor(HERE / "fautes.gp") as e:
        same(e.start(), ("exception", "faute"))
        same(e.body["text"], "La place 3 n'existe pas : le tableau a 2 éléments, de 0 à 1.")
        same((e.names(), e.value("n", 3)), (["profond"] * 4 + ["main"], "3"))
        same(e.go(), ("fin", 101))
        assert "La place 3 n'existe pas" in e.text()


@scenario
def sans_fin():
    with Editor(HERE / "fautes.gp", ["sans fin"]) as e:
        same(e.start()[0], "exception")
        same(e.body["text"].split(" : ")[0], "« sansFin » s'appelle elle-même trop de fois")
        assert len(e.frames) > 1000 and set(e.names()) == {"sansFin"}
        same(e.go()[0], "fin")


@scenario
def memoire_abimee():
    """Un vrai Windows arrête lui-même un programme qui rend deux fois la même mémoire ; Wine et Linux font autrement."""
    if not (FOR_WINDOWS and ON_WINDOWS): return
    with tempfile.TemporaryDirectory() as folder:
        file = Path(folder, "abime.gp")
        file.write_text("""extern "kernel32.dll" {
    method(int64) GetProcessHeap();
    method(int64) HeapAlloc(heap: int64, flags: uint32, size: int64);
    method(int32) HeapFree(heap: int64, flags: uint32, at: int64);
}
method main() {
    let at = HeapAlloc(GetProcessHeap(), 0, 64);
    for (let _ in 0..<2) { HeapFree(GetProcessHeap(), 0, at); }
}
""", encoding="utf-8")
        with Editor(file) as e:
            same(e.start()[0], "exception")
            same(e.body["text"], "arrêt d'urgence")
            same(e.go(), ("fin", 134))


# --- Plusieurs tâches ----------------------------------------------------------------

@scenario
def taches():
    with Editor(HERE / "taches.gp") as e:
        e.stop_at(("calcul", {"condition": "i == 100"}), "résultat")
        seen = []
        got = e.start()
        while got[1] in ("calcul", "résultat"):
            n = e.value("n")
            if got[1] == "calcul": same(e.value("total"), str(4950 * int(n)))
            else: same(e.value("total"), str(20100 * int(n)))
            seen.append((got[1], n))
            assert e.names()[0] == "compte", e.names()
            for t in e.do("threads")["threads"]: e.stack(t["id"])
            got = e.go()
        same(sorted(seen), sorted((c, str(n)) for c in ("calcul", "résultat") for n in range(1, 7)))
        same((got, e.text()), (("fin", 0), "422100\n"))


@scenario
def pas_parmi_les_taches():
    """Un pas suit la même tâche, pendant que les autres avancent."""
    with Editor(HERE / "taches.gp") as e:
        e.stop_at(("calcul", {"condition": "n == 3 && i == 10"}))
        same(e.start(), ("breakpoint", "calcul"))
        for i in range(11, 60):
            thread = e.thread
            same(e.go("stepIn" if i % 2 else "next"), ("step", "calcul"))
            same((e.thread, e.value("n"), e.value("i")), (thread, "3", str(i)))
        e.stop_at("fin")
        same(e.go(), ("breakpoint", "fin"))
        same((e.thread, e.value("somme")), (1, "422100"))
        same(e.go(), ("fin", 0))


# --- Pendant qu'il tourne ------------------------------------------------------------

@scenario
def pause():
    with Editor(HERE / "boucle.gp") as e:
        e.do("configurationDone")
        for _ in range(5):
            time.sleep(0.02)
            assert not e.ask("evaluate", expression="n")["success"]
            e.do("pause", threadId=1)
            same(e.wait()[0], "pause")
            assert int(e.value("n")) > 0
            e.do("continue", threadId=1)
        e.stop_at("tour")                                   # posé pendant qu'il tourne
        same(e.wait(), ("breakpoint", "tour"))
        n = int(e.value("n"))
        same(e.go(), ("breakpoint", "tour"))
        same(int(e.value("n")), n + 1)
        e.stop_at()
        e.do("continue", threadId=1)
        assert e.ask("inconnue")["success"] is False
        e.do("terminate")
        e.event("terminated")


@scenario
def clavier():
    """Le programme lit lui-même son entrée, même s'il est arrêté puis relancé pendant qu'il attend."""
    with Editor(HERE / "clavier.gp", stdin=subprocess.PIPE) as e:
        e.stop_at("stop")
        e.do("configurationDone")
        for _ in range(3):
            time.sleep(0.02)
            e.do("pause", threadId=1)
            same(e.wait(), ("pause", "lire"))
            e.do("continue", threadId=1)
        e.process.stdin.write("Zoé\na\nb\nstop\n".encode())
        e.process.stdin.flush()
        same(e.wait(), ("breakpoint", "stop"))
        same(e.value("tours"), "2")
        same((e.go(), e.text()), (("fin", 0), "bonjour Zoé\n2\n"))


@scenario_linux
def ctrl_c():
    with Editor(HERE / "boucle.gp") as e:
        e.do("configurationDone")
        child = int(subprocess.run(["pgrep", "-P", str(e.process.pid)], stdout=subprocess.PIPE).stdout)
        for p in (e.process.pid, child): os.kill(p, signal.SIGINT)      # comme le fait un terminal
        same(e.wait(), ("fin", 130))
        same(e.process.returncode, 130)


@scenario
def l_editeur_s_en_va():
    with Editor(HERE / "boucle.gp") as e:
        e.do("configurationDone")
        child = None if FOR_WINDOWS else int(subprocess.run(["pgrep", "-P", str(e.process.pid)], stdout=subprocess.PIPE).stdout)
        e.socket.shutdown(socket.SHUT_RDWR)
        e.process.wait(PATIENCE if FOR_WINDOWS else 5)
        assert FOR_WINDOWS or not os.path.exists(f"/proc/{child}"), "le programme tourne encore"


@scenario
def programme_refuse():
    folder = Path(tempfile.mkdtemp(prefix="gallop-dap-"))
    try:
        (folder / "faux.gp").write_text("method main() { let x: int = \"a\"; }\n")
        for words, wanted in [(["--editor", "1", path_seen(folder / "faux.gp")], "« string »"), ([path_seen(folder / "faux.gp")], "C'est l'éditeur"),
                              (["--editor", "porte", path_seen(HERE / "boucle.gp")], "Il manque un numéro de port"),
                              (["--editor", "1", path_seen(HERE / "boucle.gp")], "Je n'arrive pas à joindre")]:
            r = subprocess.run([*command, "debug", *words], cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=PATIENCE)
            assert r.returncode in (1, 2) and wanted in a_plat(r.stdout.decode()), r.stdout.decode()
    finally: shutil.rmtree(folder)


# --- Suivre ne change rien -----------------------------------------------------------

def follow(path):
    """Avance dans ce programme en montrant tout, puis le laisse finir ; ce qui ne va pas, ou null."""
    args = path.with_suffix(".args").read_text().split("\n") if path.with_suffix(".args").exists() else []
    if args and args[-1] == "": args.pop()
    folder = Path(tempfile.mkdtemp(prefix="gallop-dap-"))
    try: return follow_with(path, [a.replace("$TMP", path_seen(folder)) for a in args])
    finally: shutil.rmtree(folder)


def follow_with(path, args):
    code = int(path.with_suffix(".code").read_text()) if path.with_suffix(".code").exists() else 0
    given = path.with_suffix(".in")
    with (open(given, "rb") if given.exists() else open(os.devnull, "rb")) as stdin, Editor(path, args, stdin) as e:
        e.do("setExceptionBreakpoints", filters=[])
        first = next((i + 1 for i, l in enumerate(path.read_text().split("\n")) if re.search(r"\bmain\(", l)), 1)
        e.stop_at(first)
        got = e.start()
        count = 0
        while got[0] != "fin" and count < steps:
            if got[0] in ("breakpoint", "step"):
                same(e.names()[-1] in ("main", "=>") or e.thread != 1, True)
                for i in range(min(len(e.frames), 3)):
                    for v in e.variables(i).values():
                        if v["value"].startswith("?"): raise AssertionError(f"{v} à {e.frames[i]}")
                        if v["variablesReference"]: e.open(v["variablesReference"], start=0, count=5)
            got = e.go(["stepIn", "stepIn", "next", "stepIn", "stepOut" if len(e.frames) > 1 else "next"][count % 5])
            count += 1
        if got[0] != "fin":
            e.stop_at()
            while got[0] != "fin": got = e.go()
        same(got[1], code)
        same(e.text("sortie"), path.with_suffix(".out").read_text())
        if path.with_suffix(".err").exists(): same(e.text("erreurs"), path.with_suffix(".err").read_text())
        return count


NOT_FOR_WINDOWS = ("est une bibliothèque de Linux", "ne peut pas se servir d'un fichier C")


def main():
    if FOR_WINDOWS and not runs_windows(): return skipped("débogueur : sauté, Wine n'est pas installé")
    failures, skips = [], []
    def attempt(name, action):
        try: return action()
        except Exception as problem:        # un délai dépassé compte aussi
            if FOR_WINDOWS and any(t in a_plat(str(problem)) for t in NOT_FOR_WINDOWS):
                skips.append(name)
                return 0
            failures.append(f"ÉCHEC {name} : {type(problem).__name__} {problem}")
            return 0

    start = time.time()
    with ThreadPoolExecutor(4 if FOR_WINDOWS else 8) as pool:
        chosen = {n: a for n, a in scenarios.items() if not only or n in only}
        list(pool.map(lambda n: attempt(n, chosen[n]), chosen))
        bad = len(failures)
        programs = [p for p in sorted((ROOT / "tests" / "ok").glob("*.gp")) if p.with_suffix(".out").exists() and (not only or p.stem in only) and not (FOR_WINDOWS and p.stem in LINUX)]
        counts = list(pool.map(lambda p: attempt(p.stem, lambda: follow(p)), programs))
    for f in failures: print(f)
    print(f"débogueur : {len(chosen) - bad}/{len(chosen)} situations")
    print(f"programmes suivis sans rien y changer : {len(programs) - len(skips) - len(failures) + bad}/{len(programs) - len(skips)}, {sum(counts)} pas"
          + (f", {len(skips)} sautés" if FOR_WINDOWS else ""))
    if "--durees" in sys.argv: print(f"{time.time() - start:.0f} s")
    sys.exit(1 if failures else 0)


main()
