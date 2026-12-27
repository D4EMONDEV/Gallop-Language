// Une méthode d'un type peut porter le nom d'une méthode intégrée, qui garde son sens ailleurs, et ici avec d'autres arguments.
interface Ferme { method exit(); }
class Porte implements Ferme {
    var estOuverte: bool = false;
    method open() { estOuverte = true; }
    method exit() { estOuverte = false; }
    method(string) sleep(nom: string, tours: int) { return "${nom} dort ${tours} tours"; }
    method montre() {
        open();
        println(estOuverte);
        println(open("absent.txt"));
        sleep(0.0);
        println(sleep("Rex", 2));
        exit();
        println(estOuverte);
    }
}
struct Boite { nom: string; method(string) readFile() { return "lit ${nom}"; } }
method(string) string.open() { return "ouvre ${this}"; }
method main() {
    Porte { }.montre();
    println(Boite { nom: "a" }.readFile());
    println("b".open());
    println(readFile("absent.txt") == null);
    println("${open("")} ${open("absent")} ${open("file:///etc/hosts")} ${open("https://a\nb")}");
}
