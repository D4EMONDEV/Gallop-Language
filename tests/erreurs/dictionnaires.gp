method main() {
    let ages = ["a": 1];
    ages["a"] += 1; //! cette clé peut être absente ; dites d'où partir : (ages["a"] ?? 0) += ...
    ages["a"]--; //! (ages["a"] ?? 0) -= ...
    let x = ages["a"] + 1; //! peut être null
    println(ages["a"]); //! testez d'abord qu'elle n'est pas null
    ages[1] = 2; //! clé : « string » attendu, « int » reçu
    ages["b"] = "c"; //! affectation : « int » attendu, « string » reçu
    ages["b"] = null; //! ne peut pas être null
    ages.push(3); //! pour ajouter une valeur : dictionnaire[clé] = valeur
    ages.get("a"); //! get(clé, valeur si absente)
    ages.get("a", null); //! valeur par défaut de « get »
    ages.contains(1); //! clé de « contains » : « string » attendu
    ages.truc(); //! « int[string] » n'a pas de méthode « truc »
    println(ages["a"]); //! ne peut pas être affichée ; testez d'abord
    println(ages.keys); //! « keys » est une méthode
}
