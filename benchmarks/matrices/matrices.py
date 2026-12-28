def remplit(n, k):
    return [[float((i * k + j) % 10) for j in range(n)] for i in range(n)]


def main():
    n = 500
    a = remplit(n, 3)
    b = remplit(n, 7)
    c = remplit(n, 0)
    for i in range(n):
        for j in range(n):
            somme = 0.0
            for k in range(n):
                somme += a[i][k] * b[k][j]
            c[i][j] = somme
    print(int(sum(c[i][i] for i in range(n))))


main()
