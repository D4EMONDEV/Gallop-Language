class Ami { var age: int?; let nom: string?; }
method trouve(d: int[string]) {
    d["a"] += 1; //! « += » : cette clé peut être absente ; dites d'où partir : (d["a"] ?? 0) += ...
    d["a"] ?? 0 += 1; //! ajoutez des parenthèses : (d["a"] ?? 0) += ...
    (d["a"] ?? 0) = 1; //! « = » range la valeur même s'il n'y a rien ; écrivez d["a"] = ...
    (d["a"] ?? "0") += 1; //! « int » et « string »
    (d["a"] ?? 0) += 1.5; //! « int » attendu, « double » reçu
    (d["a"] ?? 0) += "b"; //! « int »
    (d.get("a", 1) ?? 0) += 1; //! copie temporaire
    (d[2] ?? 0) += 1; //! string
    (inconnu["a"] ?? 0) += 1; //! nom inconnu « inconnu »
}
method amis(a: Ami, b: Ami?, n: int, m: int?) {
    (a.age ?? 0) += 1;
    (b?.age ?? 0) += 1; //! si ce qui est devant « ?. » est null, le résultat n'aurait pas de place
    (a.nom ?? "") += "x"; //! déclaré avec « let »
    var x = n;
    (x ?? 0) += 1; //! « ?? » est inutile
    (m ?? 0) += 1; //! m
    ("ab"[0] ?? 'c') += 1; //! les chaînes ne sont pas modifiables
}
method main() {}
