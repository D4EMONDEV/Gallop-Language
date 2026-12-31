"""Sort les messages de gallop de leur cadre : voir compiler/frame.gp et runtime/engine/frame.gp."""
import re


PAREIL = re.compile(r" Pareil (?:à la ligne (\d+)|aux lignes ([\d, ]+) et (\d+)(?: autres)?|ailleurs sur cette ligne)\.")


def cadres(sortie):
    """[(titre, chemin, ligne, colonne, texte)] ; le texte est sur une seule ligne, sans les autres endroits que montre le cadre. Une erreur
    qui revient sur d'autres lignes compte une fois pour chacune."""
    trouves = []
    for titre, chemin, ligne, colonne, texte, _ in avec_notes(sortie):
        pareil = PAREIL.search(texte)
        texte = PAREIL.sub("", texte)
        trouves.append((titre, chemin, ligne, colonne, texte))
        if pareil:
            trouves += [(titre, chemin, int(rang), 0, texte) for rang in re.findall(r"\d+", pareil[0])]
    return trouves


def avec_notes(sortie):
    """De même, puis ce que disent les notes : ├─ jeu.gp:2:9 ── Déclaré ici"""
    trouves = []
    cadre = None
    etat = None         # code, phrase, suite (« Pourquoi », « Solution ») ou note
    for ligne in sortie.split("\n"):
        debut = re.match(r"╭─ (\S+)(?: ── (.*))?$", ligne)
        if debut:
            endroit = re.match(r"(.*?):(\d+)(?::(\d+))?$", debut[2] or "")
            cadre = [debut[1], endroit[1] if endroit else debut[2] or "", int(endroit[2]) if endroit else 0, int(endroit[3] or 0) if endroit else 0, [], []]
            trouves.append(cadre)
            etat = "code" if endroit and endroit[3] else "phrase"
        elif cadre is None:
            continue
        elif etat == "code":
            if re.fullmatch(r"│\s+\^+", ligne):
                etat = "phrase"
        elif ligne[:2] in ("├─", "╰─"):
            texte = ligne[3:]
            etat = "suite" if texte.startswith(("Pourquoi : ", "Solution : ")) else "note"
            if etat == "suite":
                cadre[4].append(texte)
            elif texte:
                cadre[5].append([texte])
            if ligne == "╰─":
                cadre = None
        elif not ligne.startswith(("│", "   ")):
            cadre = None
        elif etat == "note":        # le reste de son texte, puis la ligne qu'elle montre et ce qui la souligne
            if re.fullmatch(r"│\s+\^+", ligne):
                cadre[5][-1].pop()
                etat = "fin"
            elif ligne.strip("│ "):
                cadre[5][-1].append(ligne[1:].strip())
        elif etat != "fin" and ligne.strip("│ "):
            cadre[4].append(ligne[1:].strip() if ligne[0] == "│" else ligne.strip())
    return [(titre, chemin, rang, colonne, " ".join(morceaux), [" ".join(n).split(" ── ", 1)[-1] for n in notes])
            for titre, chemin, rang, colonne, morceaux, notes in trouves]


def a_plat(sortie):
    """La même sortie, où chaque cadre tient sur une ligne : « Erreur, jeu.gp:8:9 : La phrase. Pourquoi : ... Solution : ... »."""
    lignes, reste = [], sortie.split("\n")
    i = 0
    while i < len(reste):
        if not reste[i].startswith("╭─ "):
            lignes.append(reste[i])
            i += 1
            continue
        fin = next(j for j in range(i, len(reste)) if reste[j].startswith("╰─"))
        while fin + 1 < len(reste) and reste[fin + 1].startswith("   "):      # la suite de la solution
            fin += 1
        (titre, chemin, ligne, colonne, texte, _), = avec_notes("\n".join(reste[i:fin + 1]) + "\n")
        place = ":".join(str(p) for p in (chemin, ligne, colonne) if p)
        lignes.append(f"{titre}{", " if place else ""}{place} : {texte}")
        i = fin + 1
    return "\n".join(lignes)
