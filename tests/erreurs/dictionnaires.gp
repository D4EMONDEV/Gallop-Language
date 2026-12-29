method main() {
    let ages = ["a": 1];
    ages["a"] += 1; //! Cette clé peut être absente : « += » ne sait pas d'où partir. Solution : écris « (ages["a"] ?? 0) += ... ».
    ages["a"]--; //! Cette clé peut être absente : « -= » ne sait pas d'où partir. Solution : écris « (ages["a"] ?? 0) -= ... ».
    let x = ages["a"] + 1; //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    println(ages["a"]); //! Je ne sais pas afficher un « int? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    ages[1] = 2; //! Pour la clé, j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    ages["b"] = "c"; //! Pour cette affectation, j'attendais un « int », et tu donnes un « string ».
    ages["b"] = null; //! Pour cette affectation, j'attendais un « int », et tu donnes null. Solution : pour accepter null, déclare le type « int? ».
    ages.push(3); //! « int[string] » n'a pas de méthode « push ». Solution : pour ajouter une valeur, écris « dictionnaire[clé] = valeur ».
    ages.get("a"); //! « get » attend 2 arguments, et tu en donnes 1. Solution : écris « get(clé, valeur si absente) ».
    ages.get("a", null); //! Pour la valeur par défaut de « get », j'attendais un « int », et tu donnes null. Solution : pour accepter null, déclare le type « int? ».
    ages.contains(1); //! Pour la clé de « contains », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    ages.truc(); //! « int[string] » n'a pas de méthode « truc ».
    println(ages["a"]); //! Je ne sais pas afficher un « int? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    println(ages.keys); //! « keys » est une méthode. Solution : pour l'appeler, écris « keys() ».
}
