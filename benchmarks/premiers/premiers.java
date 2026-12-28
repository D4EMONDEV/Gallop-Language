import java.util.Arrays;

class Main {
    public static void main(String[] args) {
        int n = 20000000, compte = 0;
        boolean[] premier = new boolean[n + 1];
        Arrays.fill(premier, true);
        for (int i = 2; i <= n; i++) {
            if (premier[i]) {
                compte++;
                for (long j = (long) i * i; j <= n; j += i) premier[(int) j] = false;
            }
        }
        System.out.println(compte);
    }
}
