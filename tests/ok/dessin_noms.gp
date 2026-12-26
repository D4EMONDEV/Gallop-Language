// Window, Image, Color ou Key sont des mots courants : ceux que le programme déclare passent devant, sans gêner le reste.
import dessin_noms.outils;

enum Color { Red, Black }
class Window { let largeur: int; method(int) show() { return largeur * 2; } }
struct Image { nom: string; }
enum Key { A, B(n: int) }
method(string) rgb(a: int) { return "rgb ${a}"; }

// Des noms que la partie du langage écrite en Gallop garde pour elle.
method(int) solid(n: int) { return n + 1; }
method(bool) isInside(n: int) { return n > 0; }
method(string) reason() { return "la mienne"; }

method main() {
    let Sound = "un son";
    println("${Color.Red} ${Window { largeur: 4 }.show()} ${Image { nom: "chat" }} ${Key.B(3)} ${rgb(5)} ${Sound}");
    println("${solid(1)} ${isInside(1)} ${reason()} ${carre().colorAt(1, 1)} ${ailleurs()}");
    try { throw MediaError { message: "moi-même" }; } catch (e) { println(e); }
}
