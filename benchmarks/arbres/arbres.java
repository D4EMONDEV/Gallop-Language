class Main {
    record Noeud(Noeud gauche, Noeud droite) {}

    static Noeud arbre(int hauteur) {
        if (hauteur == 0) return new Noeud(null, null);
        return new Noeud(arbre(hauteur - 1), arbre(hauteur - 1));
    }

    static long compte(Noeud n) {
        long total = 1;
        if (n.gauche != null) total += compte(n.gauche);
        if (n.droite != null) total += compte(n.droite);
        return total;
    }

    public static void main(String[] args) {
        long total = 0;
        for (int i = 0; i < 40; i++) total += compte(arbre(17));
        System.out.println(total);
    }
}
