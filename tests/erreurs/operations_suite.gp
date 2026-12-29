class J { let nom: string; var score: int; }

method suite(js: J[], t: int[], n: int?[]) {
    t.insert(1, "a"); //! Pour la valeur de « insert », j'attendais un « int », et tu donnes un « string ».
    t.remove(1); //! « int[] » n'a pas de méthode « remove ». Solution : utilise « removeAt(position) ».
    t.clear(1); //! « clear » attend 0 argument, et tu en donnes 1.
    t.removeAt(); //! « removeAt » attend 1 argument, et tu n'en donnes pas. Solution : écris « removeAt(position) ».
    t.join(","); //! « join » assemble des textes, pas des « int ». Solution : convertis-les d'abord avec « map(x => string(x)) ».
    js.join(","); //! « join » assemble des textes, pas des « J ».
    ["a"].join(3); //! Pour le séparateur de « join », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    t.map(x => println(x)); //! Cet appel ne renvoie aucune valeur.
    t.map(x => null); //! Je n'arrive pas à deviner le type des éléments que donne « map ».
    t.map(x => []); //! Je n'arrive pas à deviner le type des éléments que donne « map ».
    t.slice(); //! « slice » attend 1 ou 2 arguments, et tu n'en donnes pas. Solution : écris « slice(début, fin exclue) ».
    n.sort(); //! « sort » ne sait pas classer des « int? ». Solution : donne un critère, « sortBy(x => ...) ».
    n.contains(1); //! « contains » ne sait pas comparer des « int? ». Solution : utilise « find » ou « any » avec une condition, « x => ... ».
    n.map(x => x + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    let d: double[] = t.map(x => x); //! Pour la variable « d », j'attendais un « double[] », et tu donnes un « int[] ».
    println(js.find(j => j.score == 1).nom); //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ».
    println(t.sort); //! « sort » est une méthode. Solution : pour l'appeler, écris « sort() ».
    "abc".map(c => c); //! « string » n'a pas de méthode « map ». Solution : un texte se parcourt directement, « for (let c in texte) » ou « texte.all(c => ...) ».
}

method main() {}
