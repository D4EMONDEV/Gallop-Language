class Cheval { let nom: string; }

method(string) crier(s: string) { return s + "!"; }

method main() {
    let nom = "Épona";
    let prénom = "accentué";
    println("${nom} ${nom.length} ${prénom} ${"".length}");
    println("a\tb\\n \"cité\" \$ $5 100% \${x} \u{1F40E} \u{E9}??/");
    println("imbriqué ${crier("dans ${crier("une ${nom}")}")} fin");
    println("accolades { } ${"{" + "}"} ${Cheval { nom: "Jolly" }.nom}");
    println("${nom == "Épona"} ${nom != "Épona"} ${nom == "Epona"} ${"a" + "b" == "ab"}");
    println("" + "");
    var s = "x";
    s += "y" + s;
    println(s + s + "${1}${2}");
    printf("%d %s %n\n");
    println("${// commentaire et retour à la ligne permis ici
        1 + 1}");
    println(12); println(1.5); println(true);
}
