"""Rassemble tous les messages de Gallop dans une page à relire : build/messages.html.

usage : python3 tests/messages.py ./gallop

Chaque message a un numéro, et un exemple pris dans les vérifications : tests/erreurs, tests/panique, tests/commandes.txt et tests/paquets.py. Deux
messages qui ne diffèrent que par un nom ou un nombre n'y sont qu'une fois. Ceux qu'aucune vérification ne montre viennent du code, à la fin. La page permet d'écrire ses corrections et de les copier ;
quand une phrase a changé dans le compilateur, tests/marques.py met les vérifications d'accord avec elle."""
import collections
import contextlib
import html
import io
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COMMON = 8          # vu dans autant de vérifications, un message est courant

# Le début du nom des fichiers de tests/erreurs, pour chaque chapitre.
CHAPTERS = [
    ("Les habitudes d'un autre langage", "habitudes"),
    ("Ponctuation et écriture", "accolade syntaxe lexique litteraux chaines caracteres commentaire utf8 multiligne flux"),
    ("Noms et déclarations", "noms declarations main public membres mutabilite facultatif casse constantes"),
    ("Types, copies et affichage", "types copier egalite affichage is un"),
    ("Null", "null dernier"),
    ("Calcul, conditions et boucles", "calcul operations operateurs bits suites compter hasard conditions si parcours"),
    ("Textes", "texte aligner remplacer saisie"),
    ("Tableaux et dictionnaires", "tableaux tri joindre dictionnaires cles"),
    ("Méthodes et fonctions", "methodes fonctions appels"),
    ("Classes, interfaces et héritage", "constructeurs interfaces heritage static destructeurs"),
    ("Types génériques", "generiques"),
    ("Enums et match", "enums match"),
    ("Exceptions", "exceptions"),
    ("Dates et heures", "heure dates"),
    ("Fichiers et système", "fichiers octets dossiers systeme emporter"),
    ("Import", "imports"),
    ("Tests", "tests"),
    ("JSON", "json"),
    ("Réseau, dessin et tâches", "reseau dessin taches"),
    ("Appeler du C", "externs so"),
]
RUNNING, COMMANDS = "Quand le programme tourne", "La commande gallop, les projets et les paquets"
RARE = "Plus rares, sans exemple"

# Les parties du compilateur qui ne montrent pas de message : l'aide de l'éditeur, les pages de la documentation, ce que Gallop écrit pour le C...
SILENT = "builtins lookup completion hints fixes dap lsp imports library_page bridge debug_values engine engine_linux engine_linux_arm64 engine_linux_x64 engine_windows engine_graphics".split() + [
    "graphics", "library", "network", "ranges", "server", "tasks", "json_text", "secrets", "tests", "zip"]


def run(gallop, *words):
    done = subprocess.run([gallop, *words], cwd=ROOT, capture_output=True, text=True, errors="replace", stdin=subprocess.DEVNULL, env=os.environ | {"NO_COLOR": "1"})
    return done.stderr


def frames(shown):
    """Chaque cadre : son titre, la ligne qu'il montre, ce qui la souligne, sa phrase, puis « Pourquoi » et « Solution »."""
    found, frame, state = [], None, None
    for line in shown.split("\n"):
        opening = re.match(r"╭─ (\S+)(?: ── (.*))?$", line)
        if opening:
            state = "code" if re.search(r":\d+:\d+$", opening[2] or "") else "text"
            frame = {"title": opening[1], "code": "", "marks": "", "text": []}
            found.append(frame)
        elif frame is None:
            continue
        elif state == "code":
            if re.fullmatch(r"│\s+\^+", line):
                frame["marks"], state = line[3:], "text"
            elif line.strip("│ "):
                frame["code"] = line[3:]
        elif line[:2] in ("├─", "╰─"):
            state = "more" if line[3:].startswith(("Pourquoi : ", "Solution : ")) else "note"
            if state == "more":
                frame["text"].append(line[3:])
            if line == "╰─":
                frame = None
        elif not line.startswith(("│", "   ")):
            frame = None
        elif state != "note" and line.strip("│ "):
            words = line[1:].strip() if line[0] == "│" else line.strip()
            if frame["text"]:
                frame["text"][-1] += " " + words
            else:
                frame["text"].append(words)
    return found


def model(frame):
    """Ce qui reste d'un message sans ses noms ni ses nombres."""
    return re.sub(r"-?\d+(\.\d+)?(e[+-]?\d+)?", "0", re.sub(r"« [^»]* »", "«»", " ".join(frame["text"])))


def of_packages(gallop):
    """Ce que montrent les vérifications des projets et des paquets."""
    import cadres
    shown = []
    flat = cadres.a_plat
    cadres.a_plat = lambda text: shown.append(text) or flat(text)
    sys.argv = ["paquets.py", gallop, "1"]
    import paquets
    with contextlib.redirect_stdout(io.StringIO()), contextlib.suppress(SystemExit):
        paquets.main()
    return re.sub(r"/tmp/gallop-paquets-\w+/\w+", "/home/zoe", re.sub(r"localhost:\d+", "localhost:8000", "\n".join(sorted(shown))))


def string_at(code, i):
    """Le texte qui commence à ce guillemet, « … » à la place de chaque valeur, et l'endroit où il finit."""
    text, i = "", i + 1
    while code[i] != '"':
        if code.startswith("${", i):
            depth, i, text = 1, i + 2, text + "…"
            while depth:
                if code[i] == '"':
                    i = string_at(code, i)[1]
                else:
                    depth += {"{": 1, "}": -1}.get(code[i], 0)
                    i += 1
        elif code[i] == "\\":
            text, i = text + {"n": "\n", "t": "\t"}.get(code[i + 1], code[i + 1]), i + 2
        else:
            text, i = text + code[i], i + 1
    return text, i + 1


def strings(code):
    """Les textes d'un fichier de Gallop ; ceux que réunit un « + » n'en font qu'un."""
    found, i, last = [], 0, None
    while i < len(code):
        if code.startswith("//", i):
            i = (code + "\n").index("\n", i)
        elif code.startswith('"""', i):
            i, last = code.index('"""', i + 3) + 3, None
        elif code[i] == "'":
            i += 4 if code[i + 1] == "\\" else 3
        elif code[i] == '"':
            text, end = string_at(code, i)
            if last is not None and re.fullmatch(r"\s*\+\s*", code[last:i]):
                found[-1] += text
            else:
                found.append(text)
            i = last = end
        else:
            i += 1
    return found


def unseen(known):
    """Les messages écrits dans le compilateur et dans son moteur qu'aucune vérification ne montre."""
    said = [" ".join(f["text"]) for f in known]
    rows = {}
    for path in sorted((ROOT / "compiler").glob("*.gp")) + sorted((ROOT / "runtime/engine").rglob("*.gp")):
        if path.parent.name == "compiler" and path.stem in SILENT:
            continue
        code = re.split(r'(?m)^test "', path.read_text())[0]
        for text in strings(code):
            text = re.sub(r"\n(?!Pourquoi : |Solution : )", " ", text.strip("\n"))
            parts = [re.sub(r"\s+", " ", re.sub(r"[│╭╰├─]+", " ", t)).strip() for t in text.split("\n")]
            if not re.match(r"[A-ZÉÀÊÇ«…]", parts[0]) or not all(re.search(r"[a-zà-ü»…)] ?[.»]$", p) for p in parts) or len(parts[0].split()) < 4:
                continue
            if not re.search(r"\w{3}", re.sub(r"« [^»]* »", "", parts[0])) or parts[0].startswith("GALLOP_"):
                continue        # un bout de code, ou l'aide de « gallop --help »
            shape = ".*?".join(re.escape(p) for p in re.split("…", " ".join(parts)))
            if not any(re.search(shape, t) for t in said):
                rows.setdefault(" ".join(parts), {"title": "Erreur", "code": "", "marks": "", "text": parts})
    return list(rows.values())


def gather(gallop):
    """[(chapitre, [message])], sans deux fois le même modèle."""
    chapters = [(title, []) for title in ["Les plus courants", *(t for t, _ in CHAPTERS), RUNNING, COMMANDS]]
    places = {title: rows for title, rows in chapters}
    known, seen = {}, collections.Counter()

    def add(title, shown):
        for key, frame in {model(f): f for f in reversed(frames(shown))}.items():
            seen[key] += 1
            frame["code"] = frame["code"].split("//!")[0].rstrip(" …")
            frame["marks"] = frame["marks"][:max(len(frame["code"]), frame["marks"].find("^") + 1)]
            if key not in known:
                known[key] = frame
                places[title].append(key)

    with ThreadPoolExecutor(os.cpu_count()) as pool:
        for title, words in CHAPTERS:
            paths = [p for w in words.split() for p in sorted((ROOT / "tests/erreurs").glob("*.gp")) if p.stem.split("_")[0] == w]
            for shown in pool.map(lambda p: run(gallop, "check", str(p.relative_to(ROOT))), paths):
                add(title, shown)
        for shown in pool.map(lambda p: run(gallop, "run", str(p.relative_to(ROOT))), sorted((ROOT / "tests/panique").glob("*.gp"))):
            add(RUNNING, shown)
        for path in "tests/essais/echecs.gp", "tests/essais/arret.gp":
            add(RUNNING, re.sub(r"(?m)^  (?=[╭│├╰ ])", "", subprocess.run([gallop, "test", path], cwd=ROOT, capture_output=True, text=True, errors="replace").stdout))
    add(COMMANDS, "\n".join(line[6:] if line.startswith("    ! ") else "" for line in (ROOT / "tests/commandes.txt").read_text().splitlines()))
    add(COMMANDS, of_packages(gallop))
    first = [key for title, rows in chapters for key in rows if title not in (RUNNING, COMMANDS) and seen[key] >= COMMON]
    result = [("Les plus courants", sorted(first, key=lambda k: -seen[k]))] + [(title, [k for k in rows if k not in first]) for title, rows in chapters[1:]]
    # Une même phrase et ses différentes solutions se suivent.
    ordered = lambda rows: [k for lead in dict.fromkeys(model({"text": known[r]["text"][:1]}) for r in rows) for k in rows if model({"text": known[k]["text"][:1]}) == lead]
    return [(title, [known[k] for k in (rows if title == "Les plus courants" else ordered(rows))]) for title, rows in result if rows] + [(RARE, unseen(known.values()))]


PAGE = """<!DOCTYPE html>
<html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Les messages de Gallop</title>
<style>
:root { color-scheme: light dark; --fond: light-dark(#f7f6f3, #17181c); --carte: light-dark(#ffffff, #212329); --texte: light-dark(#23242a, #e6e6ea); --doux: light-dark(#6d6f7a, #9a9caa);
  --bord: light-dark(#dddbd4, #353842); --erreur: light-dark(#c0392b, #ff7b6b); --autre: light-dark(#a06a00, #f0b849); --solution: light-dark(#1d7a46, #62d394); }
* { box-sizing: border-box; }
body { margin: 0 auto; max-width: 900px; padding: 20px 16px 90px; background: var(--fond); color: var(--texte); font: 16px/1.5 system-ui, sans-serif; }
h1 { font-size: 1.6rem; margin: 0 0 6px; } h2 { font-size: 1.2rem; margin: 40px 0 12px; }
p { margin: 6px 0; } .doux { color: var(--doux); }
#barre { position: sticky; top: 0; background: var(--fond); padding: 10px 0; z-index: 1; }
#cherche { width: 100%; padding: 11px 14px; font: inherit; color: inherit; background: var(--carte); border: 1px solid var(--bord); border-radius: 8px; }
nav { display: flex; flex-wrap: wrap; gap: 6px 14px; margin: 14px 0; } a { color: inherit; }
article { background: var(--carte); border: 1px solid var(--bord); border-radius: 8px; padding: 12px 14px; margin: 10px 0; scroll-margin-top: 80px; }
.tete { display: flex; gap: 10px; align-items: baseline; font-size: .88rem; } .titre { color: var(--erreur); font-weight: 600; } .autre .titre { color: var(--autre); } .numero { color: var(--doux); font-variant-numeric: tabular-nums; }
.tete button { margin-left: auto; }
pre { margin: 6px 0; overflow-x: auto; font: 13.5px/1.35 ui-monospace, "DejaVu Sans Mono", monospace; color: var(--doux); } pre b { color: var(--erreur); } .autre pre b { color: var(--autre); }
.phrase { font-weight: 600; } .solution b { color: var(--solution); }
button { font: inherit; font-size: .88rem; padding: 5px 12px; color: inherit; background: transparent; border: 1px solid var(--bord); border-radius: 7px; cursor: pointer; }
textarea { width: 100%; margin-top: 8px; padding: 9px 11px; font: inherit; color: inherit; background: var(--fond); border: 1px solid var(--bord); border-radius: 7px; }
#bas { position: fixed; left: 0; right: 0; bottom: 0; padding: 10px 16px; background: var(--carte); border-top: 1px solid var(--bord); } #bas > div { max-width: 868px; margin: auto; display: flex; gap: 12px; align-items: center; } #copie { margin-left: auto; }
[hidden] { display: none !important; }
</style></head><body>
<h1>Les messages de Gallop</h1>
<p>§NOMBRE§ messages, presque tous avec un exemple. « Corriger » ouvre une case où écrire ta version ; « Copier mes corrections », en bas, les rassemble. Elles restent là si tu fermes la page.</p>
<p class="doux">Les noms et les nombres de chaque exemple changent selon le programme. « … » est à la place d'un nom ou d'un nombre.</p>
<div id="barre"><input id="cherche" type="search" placeholder="Chercher un mot, ou un numéro" aria-label="Chercher un mot, ou un numéro"></div>
<nav>§MENU§</nav>
§CORPS§
<p id="rien" hidden>Aucun message ne contient ce mot.</p>
<div id="bas" hidden><div><span id="compte"></span><button id="copie">Copier mes corrections</button></div><div><textarea id="tout" rows="4" readonly hidden></textarea></div></div>
<script>
const cards = [...document.querySelectorAll("article")], fixes = new Map();
const byId = (id) => document.getElementById(id);
const plain = (e) => e.textContent.replaceAll("\\u00a0", " ");
const said = (card) => [...card.querySelectorAll(".dit")].map(plain).join("\\n");
// Les corrections restent là quand on ferme la page ; chacune est rangée avec la phrase qu'elle remplace, car un numéro peut changer.
const kept = () => { try { return JSON.parse(localStorage.getItem("gallop-corrections")) ?? {}; } catch { return {}; } };
function changed() {
    try { localStorage.setItem("gallop-corrections", JSON.stringify(Object.fromEntries([...fixes].map(([n, text]) => [said(byId("m" + n)), text])))); } catch { }
    byId("bas").hidden = fixes.size === 0; byId("tout").hidden = true;
    byId("compte").textContent = fixes.size > 1 ? `${fixes.size} corrections` : "1 correction";
}
function open(card, text) {
    const number = Number(card.id.slice(1)), before = said(card), area = document.createElement("textarea");
    area.rows = 3; area.setAttribute("aria-label", `Ta version du message ${number}`);
    area.value = text ?? before;
    area.addEventListener("input", () => {
        if (area.value.trim() && area.value !== before) fixes.set(number, area.value.trim()); else fixes.delete(number);
        changed();
    });
    card.append(area);
    return area;
}
byId("cherche").addEventListener("input", (e) => {
    const word = e.target.value.trim().toLowerCase();
    let left = 0;
    for (const c of cards) { c.hidden = word !== "" && !(/^\\d+$/.test(word) ? c.id === "m" + word : plain(c).toLowerCase().includes(word)); left += !c.hidden; }
    for (const s of document.querySelectorAll("section")) s.hidden = ![...s.querySelectorAll("article")].some((c) => !c.hidden);
    byId("rien").hidden = left > 0;
});
const all = () => [...fixes].sort((a, b) => a[0] - b[0]).map(([n, text]) => `${n}. Avant : ${said(byId("m" + n))}\\nAprès : ${text}`).join("\\n\\n");
document.addEventListener("click", (e) => {
    if (!e.target.matches("article button")) return;
    const card = e.target.closest("article");
    (card.querySelector("textarea") ?? open(card)).focus();
});
const old = kept();
for (const c of cards) if (old[said(c)]) { fixes.set(Number(c.id.slice(1)), old[said(c)]); open(c, old[said(c)]); }
if (fixes.size > 0) changed();
byId("copie").addEventListener("click", async () => {
    try { await navigator.clipboard.writeText(all()); byId("copie").textContent = "Copié"; setTimeout(() => { byId("copie").textContent = "Copier mes corrections"; }, 2000); }
    catch { byId("tout").value = all(); byId("tout").hidden = false; byId("tout").select(); }
});
</script></body></html>
"""


def card(number, frame):
    text = lambda t: html.escape(t, quote=False).replace("« ", "«\u00a0").replace(" »", "\u00a0»")      # jamais un guillemet seul en bout de ligne
    said = "".join(f'<p class="dit {"phrase" if i == 0 else "solution" if t.startswith("Solution") else "raison"}">'
                   + (text(t) if i == 0 else re.sub(r"^(\w+) :", r"<b>\1</b> :", text(t))) + "</p>" for i, t in enumerate(frame["text"]))
    code = f'<pre>{text(frame["code"])}\n<b>{frame["marks"]}</b></pre>' if frame["code"] else ""
    return (f'<article id="m{number}"{"" if frame["title"] == "Erreur" else " class=autre"}><div class="tete"><span class="numero">{number}</span><span class="titre">{frame["title"]}</span>'
            f"<button>Corriger</button></div>{code}{said}</article>")


def main():
    chapters = gather(str(Path(sys.argv[1]).resolve()))
    menu, body, number = [], [], 0
    for rank, (title, rows) in enumerate(chapters):
        menu.append(f'<a href="#c{rank}">{html.escape(title)}</a>')
        cards = []
        for frame in rows:
            number += 1
            cards.append(card(number, frame))
        body.append(f'<section><h2 id="c{rank}">{html.escape(title)}</h2>{"".join(cards)}</section>')
        print(f"{len(rows):5} {title}")
    (ROOT / "build").mkdir(exist_ok=True)
    page = PAGE.replace("§NOMBRE§", str(number)).replace("§MENU§", "".join(menu)).replace("§CORPS§", "\n".join(body))
    (ROOT / "build/messages.html").write_text(page)
    (ROOT / "build/messages.json").write_text(json.dumps([f for _, rows in chapters for f in rows], ensure_ascii=False, indent=1))
    print(f"messages : {number}, dans build/messages.html")


if __name__ == "__main__":
    main()
