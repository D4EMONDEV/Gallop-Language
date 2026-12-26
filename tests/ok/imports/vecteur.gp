public struct Vecteur {
    x: int = 0;
    y: int = 0;

    method ajoute(v: Vecteur) { x += v.x; y += v.y; }
    method(Vecteur) plus(v: Vecteur) { var somme = this; somme.ajoute(v); return somme; }
    method(int) norme1() { return (if (x < 0) -x else x) + (if (y < 0) -y else y); }
    method(string) texte() { return "(${x} ; ${y})"; }
}
