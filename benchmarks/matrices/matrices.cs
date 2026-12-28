using System;

class Program {
    static double[][] Remplit(int n, int k) {
        var m = new double[n][];
        for (int i = 0; i < n; i++) {
            m[i] = new double[n];
            for (int j = 0; j < n; j++) m[i][j] = (i * k + j) % 10;
        }
        return m;
    }

    static void Main() {
        int n = 500;
        double[][] a = Remplit(n, 3), b = Remplit(n, 7), c = Remplit(n, 0);
        for (int i = 0; i < n; i++) {
            for (int j = 0; j < n; j++) {
                double somme = 0;
                for (int k = 0; k < n; k++) somme += a[i][k] * b[k][j];
                c[i][j] = somme;
            }
        }
        double total = 0;
        for (int i = 0; i < n; i++) total += c[i][i];
        Console.WriteLine((long)total);
    }
}
