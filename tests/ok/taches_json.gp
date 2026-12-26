// Lire et écrire du JSON dans une tâche : chacune a ses propres messages d'erreur, et sa propre pile.

method main() {
    var profond = "0";
    for (let i in 1..990) { profond = "[${profond}]"; }
    let t = start(() => toJson(parseJson(profond)).length);
    println(t.wait());

    let u = start(() => fromJson<int>("trois"));
    let v = start(() => fromJson<bool>("4"));
    try { println(u.wait()); } catch (e: JsonError) { println(e.message); }
    try { println(v.wait()); } catch (e: JsonError) { println(e.message); }
}
