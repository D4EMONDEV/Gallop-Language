class Main {
    static double[][] remplit(int n, int k) {
        double[][] m = new double[n][n];
        for (int i = 0; i < n; i++) {
            for (int j = 0; j < n; j++) m[i][j] = (i * k + j) % 10;
        }
        return m;
    }

    public static void main(String[] args) {
        int n = 500;
        double[][] a = remplit(n, 3), b = remplit(n, 7), c = remplit(n, 0);
        for (int i = 0; i < n; i++) {
            for (int j = 0; j < n; j++) {
                double somme = 0;
                for (int k = 0; k < n; k++) somme += a[i][k] * b[k][j];
                c[i][j] = somme;
            }
        }
        double total = 0;
        for (int i = 0; i < n; i++) total += c[i][i];
        System.out.println((long) total);
    }
}
