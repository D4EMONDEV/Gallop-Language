class Joueur:
    __slots__ = ("nom", "score")

    def __init__(self, nom, score):
        self.nom = nom
        self.score = score


def main():
    x = 42
    nombres = []
    for _ in range(3000000):
        x = x * 16807 % 2147483647
        nombres.append(x)
    nombres.sort()
    joueurs = []
    for _ in range(500000):
        x = x * 16807 % 2147483647
        joueurs.append(Joueur("j", x % 100000))
    joueurs.sort(key=lambda j: j.score)
    print(nombres[0], nombres[1500000], joueurs[250000].score)


main()
