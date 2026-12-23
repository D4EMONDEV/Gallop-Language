import imports.formes.cercle;

struct Carré { côté: double; }

private method(string) aide() { return "côté"; }

method(Carré) inscrit(c: Cercle) { return Carré { côté: c.rayon * 1.5 }; }
method(string) nomme(c: Carré) { return "carré de ${aide()} ${c.côté}"; }
method(int) main() { return 3; }
