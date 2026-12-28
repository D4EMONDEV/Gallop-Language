def main():
    vus = {}
    x = 42
    for _ in range(5000000):
        x = x * 16807 % 2147483647
        cle = x % 1000003
        vus[cle] = vus.get(cle, 0) + 1
    print(len(vus), sum(cle * n % 7 for cle, n in vus.items()))


main()
