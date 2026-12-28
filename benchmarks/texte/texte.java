import java.util.HashMap;

class Main {
    public static void main(String[] args) {
        String[] noms = {"cheval", "âne", "poney", "zèbre", "mule", "galop", "trot", "pas"};
        var morceaux = new StringBuilder();
        long x = 42;
        for (int i = 0; i < 2000000; i++) {
            x = x * 16807 % 2147483647;
            morceaux.append(noms[(int) (x % 8)]).append(x % 500).append(' ');
        }
        String texte = morceaux.toString();
        var compte = new HashMap<String, Integer>();
        for (String mot : texte.trim().split(" ")) compte.merge(mot, 1, Integer::sum);
        String grand = texte.toUpperCase().replace("CHEVAL", "Cheval");
        System.out.println(texte.length() + " " + compte.size() + " " + compte.getOrDefault("poney7", 0) + " " + grand.split("Cheval", -1).length);
    }
}
