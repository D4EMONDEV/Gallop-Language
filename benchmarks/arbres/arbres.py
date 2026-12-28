class Noeud:
    __slots__ = ("gauche", "droite")

    def __init__(self, gauche, droite):
        self.gauche = gauche
        self.droite = droite


def arbre(hauteur):
    if hauteur == 0:
        return Noeud(None, None)
    return Noeud(arbre(hauteur - 1), arbre(hauteur - 1))


def compte(n):
    total = 1
    if n.gauche:
        total += compte(n.gauche)
    if n.droite:
        total += compte(n.droite)
    return total


print(sum(compte(arbre(17)) for _ in range(40)))
