import sys


def main(chemin):
    total = longs = 0
    with open(chemin, encoding="utf8") as f:
        for ligne in f:
            bouts = ligne.split(";")
            total += int(bouts[1])
            if len(bouts[0]) > 8:
                longs += 1
    print(total, longs)


main(sys.argv[1])
