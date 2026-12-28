import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;

class Main {
    record Joueur(String nom, long score) {}

    public static void main(String[] args) {
        long x = 42;
        long[] nombres = new long[3000000];
        for (int i = 0; i < nombres.length; i++) {
            x = x * 16807 % 2147483647;
            nombres[i] = x;
        }
        Arrays.sort(nombres);
        var joueurs = new ArrayList<Joueur>();
        for (int i = 0; i < 500000; i++) {
            x = x * 16807 % 2147483647;
            joueurs.add(new Joueur("j", x % 100000));
        }
        joueurs.sort(Comparator.comparingLong(Joueur::score));
        System.out.println(nombres[0] + " " + nombres[1500000] + " " + joueurs.get(250000).score());
    }
}
