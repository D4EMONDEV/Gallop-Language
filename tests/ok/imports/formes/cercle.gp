import imports.formes.carré;   // carré.gp importe aussi cercle.gp

struct Cercle { rayon: double; }

private method(string) aide() { return "rayon"; }

method(Cercle) cercle(rayon: double) { return Cercle { rayon: rayon }; }
method(double) aire(c: Cercle) { return 3.0 * c.rayon * c.rayon; }
method(string) nomme(c: Cercle) { return "cercle de ${aide()} ${c.rayon} (${inscrit(c).côté})"; }

// Ce « main » ne sert que si l'on lance ce fichier seul.
method main() { println("jamais affiché"); }
