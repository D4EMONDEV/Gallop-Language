// Des noms venus après les autres : un programme peut les donner à ses propres méthodes, qui passent devant.
class Fichier { let nom: string; method(bool) isLink() { return nom == "lien"; } }
method(bool) isLink(n: int) { return n > 3; }
method(string) fileDate(nom: string) { return "le jour de ${nom}"; }
method(bool) isExecutable() { return false; }

method main() {
    println("${isLink(4)} ${isLink(1)} ${Fichier { nom: "lien" }.isLink()}");
    println("${fileDate("fête")} ${isExecutable()} ${setFileDate("", now())}");
    let isTerminal = true;
    println(isTerminal);
}
