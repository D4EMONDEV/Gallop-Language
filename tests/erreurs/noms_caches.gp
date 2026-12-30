// Une méthode d'une classe cache celle de Gallop qui a le même nom et le même nombre d'arguments.
class Voiture {
    method start(vitesse: int) { }
    method(int) min(a: string, b: string) { return 0; }
    method open(porte: int) { }
    method roule() {
        start(30);
        start("vite"); //! La méthode « start(int) » de ta classe n'attend pas ce que tu lui donnes. Pourquoi : ta méthode « start » cache celle de Gallop, qui a le même nom. Solution : pour te servir des deux, renomme la tienne.
        start(() => println("je roule")); //! La méthode « start(int) » de ta classe n'attend pas ce que tu lui donnes. Pourquoi : ta méthode « start » cache celle de Gallop, qui a le même nom. Solution : pour te servir des deux, renomme la tienne.
        println(min(1, 2)); //! La méthode « min(string, string) » de ta classe n'attend pas ces arguments. Pourquoi : ta méthode « min » cache celle de Gallop, qui a le même nom. Solution : pour te servir des deux, renomme la tienne.
        open("plan.pdf"); //! La méthode « open(int) » de ta classe n'attend pas ce que tu lui donnes. Pourquoi : ta méthode « open » cache celle de Gallop, qui a le même nom. Solution : pour te servir des deux, renomme la tienne.
        start(1, 2); //! « start(int) » attend 1 argument, et tu en donnes 2.
    }
}

method(int[]) ranges(t: int[]) {
    let x = t.sort(); //! Cet appel ne renvoie aucune valeur. Pourquoi : « sort » trie le tableau lui-même, au lieu d'en donner un autre. Solution : écris d'abord « t.sort(); », puis sers-toi de « t ».
    println(t.reverse().length); //! Cet appel ne renvoie aucune valeur. Pourquoi : « reverse » retourne le tableau lui-même, au lieu d'en donner un autre. Solution : écris d'abord « t.reverse(); », puis sers-toi de « t ».
    let y = t.shuffle(); //! Cet appel ne renvoie aucune valeur. Pourquoi : « shuffle » mélange le tableau lui-même, au lieu d'en donner un autre. Solution : écris d'abord « t.shuffle(); », puis sers-toi de « t ».
    let z = [3, 1, 2].sortDown(); //! Cet appel ne renvoie aucune valeur. Pourquoi : « sortDown » trie le tableau lui-même, au lieu d'en donner un autre. Solution : range-le d'abord dans une variable, « let t = ...; », puis écris « t.sortDown(); ».
    return t.sortBy(n => -n); //! Cet appel ne renvoie aucune valeur. Pourquoi : « sortBy » trie le tableau lui-même, au lieu d'en donner un autre. Solution : écris d'abord « t.sortBy(...); », puis sers-toi de « t ».
}

method main() {
    println(max(1, 2, 3)); //! « max » compare deux nombres, et tu en donnes 3. Solution : écris « [1, 2, 3].max()! », qui cherche dans un tableau.
    println(min(1.5, 2, "cette valeur est vraiment trop longue".length)); //! « min » compare deux nombres, et tu en donnes 3. Solution : écris « [1.5, 2, ...].min()! », qui cherche dans un tableau.
    println(max(1)); //! « max » attend 2 arguments, et tu en donnes 1. Solution : écris « max(a, b) ».
    println("bonjour".slice(0, 3)); //! « string » n'a pas de méthode « slice ». Solution : écris « substring(0, 3) ».
    println("bonjour".slice(2)); //! « string » n'a pas de méthode « slice ». Solution : écris « substring(2) ».
    println("bonjour".slice()); //! « string » n'a pas de méthode « slice ». Solution : écris « substring(début, fin) ».
    println("bonjour".substr(2, 4)); //! « string » n'a pas de méthode « substr ». Solution : utilise « substring(début, fin) ».
}
