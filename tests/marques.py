"""Récrit les marques « //! » de tests/erreurs et de tests/panique d'après ce que dit ce compilateur, et montre celles qui changent.

usage : python3 tests/marques.py ./gallop

À lancer quand la phrase d'un message change, puis à relire avec « git diff ». Le nombre de messages et leurs lignes, eux, ne changent
jamais : une marque en trop ou qui manque est une erreur, et rien n'est écrit pour ce programme."""
import glob
import os
import re
import shutil
import subprocess
import sys
import threading
from concurrent.futures import ThreadPoolExecutor

from cadres import cadres

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def lance(gallop, mots):
    fini = subprocess.run([gallop, *mots], cwd=RACINE, capture_output=True, text=True, errors="replace", stdin=subprocess.DEVNULL,
                          env={**os.environ, "NO_COLOR": "1"})
    return fini.returncode, fini.stderr


def lis(chemin):
    return open(os.path.join(RACINE, chemin), encoding="utf-8", errors="surrogateescape", newline="").read()


def ecris(chemin, texte):
    """D'un seul coup : un autre programme, vérifié en même temps, importe peut-être ce fichier."""
    if texte == lis(chemin):
        return
    vrai = os.path.join(RACINE, chemin)
    neuf = f"{vrai}.{os.getpid()}-{threading.get_ident()}"
    with open(neuf, "w", encoding="utf-8", errors="surrogateescape", newline="") as fichier:
        fichier.write(texte)
    shutil.copymode(vrai, neuf)
    os.replace(neuf, vrai)


def marque(texte, coupe):
    """« | » sépare deux marques : d'un message qui en contient, on garde le plus long morceau."""
    return max(re.split(coupe, texte), key=len).strip()


def erreurs(gallop, chemin):
    """Dans un texte ou un commentaire mal fermé, la marque elle-même change ce que lit le compilateur : elle évite alors tout guillemet."""
    avant = None
    for coupe in (r"\|", r"[|\"'«»\\*/]"):
        souci, nouveaux = marquees(gallop, chemin, coupe)
        if souci:
            return souci, {}
        avant = avant or {f: lis(f) for f in nouveaux}
        for fichier, texte in nouveaux.items():
            ecris(fichier, texte)
        souci, encore = marquees(gallop, chemin, coupe)
        for fichier, texte in avant.items():
            ecris(fichier, texte)
        if not souci and encore == nouveaux:
            return None, nouveaux
    return f"{chemin} : les marques changent les messages", {}


def marquees(gallop, chemin, coupe):
    code, sortie = lance(gallop, ["check", chemin])
    par_ligne = {}
    for _, fichier, ligne, _, texte in cadres(sortie):
        par_ligne.setdefault((os.path.normpath(fichier), ligne), []).append(texte)
    nouveaux = {}
    voisins = [f for f in glob.glob(chemin[:-3] + "/**/*.gp", root_dir=RACINE, recursive=True) if os.path.isfile(os.path.join(RACINE, f))]
    for fichier in [chemin, *voisins]:
        lignes = lis(fichier).split("\n")
        for i, ligne in enumerate(lignes):
            dits = par_ligne.pop((os.path.normpath(fichier), i + 1), [])
            notes = ligne.split("//!", 1)[1].split("|") if "//!" in ligne else []
            if len(notes) != len(dits):
                return f"{fichier}:{i + 1} : {len(notes)} marques, et {len(dits)} messages {dits}", {}
            if notes:
                # Une erreur qui revient est dite avec la première : l'ordre d'une ligne ne vient donc pas toujours d'ici.
                dits.sort(key=lambda d: next((k for k, n in enumerate(notes) if n.strip() in d), len(notes)))
                fin = "\r" if ligne.endswith("\r") else ""
                lignes[i] = ligne.split("//!", 1)[0] + "//! " + " | ".join(marque(d, coupe) for d in dits) + fin
        nouveaux[fichier] = "\n".join(lignes)
    if par_ligne or code != 1:
        return f"{chemin} : code {code}, messages ailleurs {par_ligne}", {}
    return None, nouveaux


def panique(gallop, chemin):
    code, sortie = lance(gallop, ["run", chemin])
    dits = cadres(sortie)
    if code != 101 or not dits:
        return f"{chemin} : code {code}\n{sortie}", {}
    _, fichier, ligne, colonne, texte = dits[-1]
    phrase = re.split(r" (?:Pourquoi|Solution) : ", texte)[0]
    texte = lis(chemin)
    # Une marque sans endroit veut dire que plusieurs lignes conviennent.
    endroit = f"{os.path.basename(fichier)}:{ligne}:{colonne} " if fichier and re.search(r"//! \S+\.gp:\d", texte) else ""
    if endroit and re.search(r"//! " + re.escape(endroit.strip()) + r"\s*$", texte, re.M):
        return None, {}             # l'endroit seul : la phrase n'est pas la même avec --debug
    return None, {chemin: re.sub(r"//! [^\r\n]*", lambda _: "//! " + endroit + phrase, texte, count=1)}


def main():
    gallop = os.path.abspath(sys.argv[1])
    soucis = 0
    travaux = [(erreurs, "tests/erreurs/*.gp"), (panique, "tests/panique/*.gp")]
    with ThreadPoolExecutor(os.cpu_count()) as fils:
        for faire, motif in travaux:
            chemins = sorted(glob.glob(motif, root_dir=RACINE))
            for souci, nouveaux in fils.map(lambda c: faire(gallop, c), chemins):
                if souci:
                    soucis += 1
                    print(souci)
                for chemin, texte in nouveaux.items():
                    if texte != lis(chemin):
                        print(chemin)
                        ecris(chemin, texte)
    return 1 if soucis else 0


if __name__ == "__main__":
    sys.exit(main())
