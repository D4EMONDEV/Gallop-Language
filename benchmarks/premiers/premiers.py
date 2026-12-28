def main():
    n = 20000000
    premier = bytearray([1]) * (n + 1)
    compte = 0
    for i in range(2, n + 1):
        if premier[i]:
            compte += 1
            for j in range(i * i, n + 1, i):
                premier[j] = 0
    print(compte)


main()
