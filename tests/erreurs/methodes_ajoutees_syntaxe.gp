// Une méthode s'ajoute à un type en dehors de tout autre.
class Pile {
    method(int) string.a() { return 1; } //! Cette méthode s'ajoute à un autre type : elle ne s'écrit pas dans « Pile ». Solution : déplace-la en dehors.
    let n: int = 0;
}
extern "math.h" { method(double) string.cos(x: double); } //! Une fonction du C ne s'ajoute pas à un type.
method(int) string?.b() { return 1; } //! Une méthode s'ajoute à un type avec « . ». Solution : écris « . » ici, et garde « ?. » pour l'appeler sur une valeur qui peut être null.
method string.() { } //! Il manque le nom de la méthode.
method main() { }
