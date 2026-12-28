def main():
    noms = ["cheval", "âne", "poney", "zèbre", "mule", "galop", "trot", "pas"]
    morceaux = []
    x = 42
    for _ in range(2000000):
        x = x * 16807 % 2147483647
        morceaux.append(f"{noms[x % 8]}{x % 500} ")
    texte = "".join(morceaux)
    compte = {}
    for mot in texte.strip().split(" "):
        compte[mot] = compte.get(mot, 0) + 1
    grand = texte.upper().replace("CHEVAL", "Cheval")
    print(len(texte), len(compte), compte.get("poney7", 0), len(grand.split("Cheval")))


main()
