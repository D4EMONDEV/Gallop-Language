using System;

class Noeud {
    public Noeud Gauche, Droite;
}

class Program {
    static Noeud Arbre(int hauteur) {
        if (hauteur == 0) return new Noeud();
        return new Noeud { Gauche = Arbre(hauteur - 1), Droite = Arbre(hauteur - 1) };
    }

    static long Compte(Noeud n) {
        long total = 1;
        if (n.Gauche != null) total += Compte(n.Gauche);
        if (n.Droite != null) total += Compte(n.Droite);
        return total;
    }

    static void Main() {
        long total = 0;
        for (int i = 0; i < 40; i++) total += Compte(Arbre(17));
        Console.WriteLine(total);
    }
}
