// Les mauvais usages d'un Json.
struct Point { x: int; y: int; }

method main() {
    let doc = parseJson("{}");
    println(doc.nom);           //! « Json » n'a pas de champ « nom » ; écrivez ["nom"]
    println(doc.length);        //! utilisez items().length ou fields().length
    println(doc[1.5]);          //! un Json se lit avec le nom d'un champ ou un numéro
    println(doc[true]);         //! pas avec un « bool »
    doc["x"] = Json.Int(3);     //! ne se modifie pas ainsi
    for (let x in doc) { println(x); }  //! parcourez items()
    if (doc["x"] == null) { println("rien"); }  //! n'est jamais null ; utilisez isNull()
    let n: int = doc["age"];    //! « int » attendu, « Json » reçu ; utilisez toInt()
    let r: double = doc["age"]; //! utilisez toDouble()
    let m: string = doc["nom"]; //! utilisez text()
    let p: Point = doc["p"];    //! utilisez fromJson<Point>(...)
    let j: Json = 3;            //! « Json » attendu, « int » reçu ; écrivez Json.Int(...)
    let k: Json = "a";          //! écrivez Json.Text(...)
    println(doc["a"].at("b"));  //! « at » est « private »
    println(doc["a"].asString());   //! n'a pas de méthode « asString » ; utilisez text()
    println(doc["a"].toInteger());  //! utilisez toInt()
    let maybe: Json? = null;
    println(maybe["x"]);        //! peut être null
    println(doc["a"] + 1);      //! ne s'applique pas à « Json » et « int »
    if (doc["ok"]) { println("ok"); }   //! « bool » attendu, « Json » reçu ; utilisez toBool()
}
