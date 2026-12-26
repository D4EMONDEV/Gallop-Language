// Une méthode s'ajoute à un type en dehors de tout autre.
class Pile {
    method(int) string.a() { return 1; } //! une méthode qui s'ajoute à un type s'écrit en dehors de « Pile »
    let n: int = 0;
}
extern "math.h" { method(double) string.cos(x: double); } //! une fonction du C ne s'ajoute pas à un type
method(int) string?.b() { return 1; } //! écrivez « . » : une méthode s'ajoute à un type ; sur une valeur qui peut être null, c'est l'appel qui s'écrit avec « ?. »
method string.() { } //! nom de méthode attendu
method main() { }
