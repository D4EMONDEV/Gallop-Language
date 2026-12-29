// Les mauvais usages d'un Json.
struct Point { x: int; y: int; }

method main() {
    let doc = parseJson("{}");
    println(doc.nom);           //! « Json » n'a pas de champ « nom ». Solution : écris « json["nom"] ».
    println(doc.length);        //! « Json » n'a pas de champ « length ». Solution : utilise « items().length » ou « fields().length ».
    println(doc[1.5]);          //! Un Json se lit avec un nom de champ ou un numéro, pas avec un « double ». Solution : écris « doc["nom"] » ou « doc[0] ».
    println(doc[true]);         //! Un Json se lit avec un nom de champ ou un numéro, pas avec un « bool ». Solution : écris « doc["nom"] » ou « doc[0] ».
    doc["x"] = Json.Int(3);     //! Un Json lu avec « [ ] » ne se change pas ainsi. Solution : passe par ses champs, « doc.fields()["nom"] = valeur », ou ses éléments, « doc.items()[0] = valeur ».
    for (let x in doc) { println(x); }  //! « for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un « Json ». Solution : parcours « items() », les éléments d'un tableau, ou « fields() », les champs d'un objet.
    if (doc["x"] == null) { println("rien"); }  //! Cette valeur de type « Json » n'est jamais null. Solution : utilise « isNull() ».
    let n: int = doc["age"];    //! Pour la variable « n », j'attendais un « int », et tu donnes un « Json ». Solution : utilise « toInt() », qui vaut null si ce n'en est pas un.
    let r: double = doc["age"]; //! Pour la variable « r », j'attendais un « double », et tu donnes un « Json ». Solution : utilise « toDouble() », qui vaut null si ce n'en est pas un.
    let m: string = doc["nom"]; //! Pour la variable « m », j'attendais un « string », et tu donnes un « Json ». Solution : utilise « text() », qui vaut null si ce n'en est pas un.
    let p: Point = doc["p"];    //! Pour la variable « p », j'attendais un « Point », et tu donnes un « Json ». Solution : utilise « fromJson<Point>(...) ».
    let j: Json = 3;            //! Pour la variable « j », j'attendais un « Json », et tu donnes un « int ». Solution : écris « Json.Int(...) ».
    let k: Json = "a";          //! Pour la variable « k », j'attendais un « Json », et tu donnes un « string ». Solution : écris « Json.Text(...) ».
    println(doc["a"].at("b"));  //! « at » est « private » : seules les méthodes de « Json » peuvent s'en servir.
    println(doc["a"].asString());   //! « Json » n'a pas de méthode « asString ». Solution : utilise « text() ».
    println(doc["a"].toInteger());  //! « Json » n'a pas de méthode « toInteger ». Solution : utilise « toInt() ».
    let maybe: Json? = null;
    println(maybe["x"]);        //! « maybe », de type « Json? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?? » ou « ! ».
    println(doc["a"] + 1);      //! « + » ne s'applique pas à un « Json » et un « int ».
    if (doc["ok"]) { println("ok"); }   //! Pour la condition, j'attendais un « bool », et tu donnes un « Json ». Solution : utilise « toBool() », qui vaut null si ce n'en est pas un.
}
