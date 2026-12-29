class Ami { var age: int?; let nom: string?; }
method trouve(d: int[string]) {
    d["a"] += 1; //! Cette clé peut être absente : « += » ne sait pas d'où partir. Solution : écris « (d["a"] ?? 0) += ... ».
    d["a"] ?? 0 += 1; //! Il manque des parenthèses. Solution : écris « (d["a"] ?? 0) += ... ».
    (d["a"] ?? 0) = 1; //! « = » range la valeur même s'il n'y a rien. Solution : écris « d["a"] = ... ».
    (d["a"] ?? "0") += 1; //! Les deux côtés de « ?? » doivent avoir le même type, et tu mélanges « int » et « string ».
    (d["a"] ?? 0) += 1.5; //! Pour cette affectation, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    (d["a"] ?? 0) += "b"; //! « + » ne s'applique pas à un « int » et un « string ». Solution : mets la valeur dans le texte, « "${...}" ».
    (d.get("a", 1) ?? 0) += 1; //! Tu changes ici une copie, qui disparaît aussitôt. Solution : range d'abord le résultat dans une « var ».
    (d[2] ?? 0) += 1; //! Pour la clé, j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    (inconnu["a"] ?? 0) += 1; //! Je ne connais pas le nom « inconnu ».
}
method amis(a: Ami, b: Ami?, n: int, m: int?) {
    (a.age ?? 0) += 1;
    (b?.age ?? 0) += 1; //! Si ce qui est devant « ?. » est null, le résultat n'aurait pas de place. Solution : teste-le d'abord, « if (let x = ...) { ... } ».
    (a.nom ?? "") += "x"; //! Tu ne peux plus changer « nom » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    var x = n;
    (x ?? 0) += 1; //! « ?? » ne sert à rien ici : « int » n'est jamais null.
    (m ?? 0) += 1; //! Tu ne peux pas changer le paramètre « m ». Solution : copie-le dans une « var ».
    ("ab"[0] ?? 'c') += 1; //! Tu ne peux pas changer un caractère d'un texte. Solution : fais un nouveau texte.
}
method main() {}
