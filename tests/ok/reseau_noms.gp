// Les noms du réseau sont des mots courants : ceux que le programme déclare passent devant, sans gêner le reste.
import reseau_noms.outils;

class Connection { let n: int; method(string) connect() { return "connecté ${n}"; } }
struct Response { code: int; }
method(int) connect(a: int) { return a + 1; }
method(string) listen(s: string) { return "j'écoute ${s}"; }

method(int) fail(n: int) { return n; }
method(string) reason() { return "la mienne"; }

method main() {
    let download = 3;
    var serve = "servi";
    println("${connect(2)} ${Connection { n: 5 }.connect()} ${Response { code: 4 }} ${listen("la pluie")} ${download} ${serve}");
    println("${fail(1)} ${reason()} ${reponse().status} ${attends()}");
    let coder = urlEncode;
    println(["a b", "é"].map(coder));
    try { throw NetworkError { message: "moi-même" }; } catch (e) { println(e); }
}
