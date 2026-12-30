// La variable d'un parcours ne se change pas : le message dit ce qu'elle est, et comment changer ce que l'on parcourt.
struct Part { life: int = 1; method hurt() { life--; } method heal(n: int) { life += n; } }
class Box { let all: Part[] = []; }
method(Part[]) make() { return [Part { }]; }

method main() {
    let ps = [Part { }; 3];
    let box = Box { };
    let ages = ["Zoé": Part { }];
    let canal = Channel<Part>();
    for (let p in ps) { p.life -= 1; } //! Tu ne peux pas changer « p » : c'est une copie de l'élément. Solution : écris « for (let i, p in ps) », puis change « ps[i] ».
    for (let k, p in ps) { p = Part { }; } //! Tu ne peux pas changer « p » : c'est une copie de l'élément. Solution : change « ps[k] ».
    for (let k, p in ps) { k += 1; } //! Tu ne peux pas changer « k » : la boucle lui donne sa valeur à chaque tour. Solution : copie « k » dans une « var ».
    for (let p in ps) { p.hurt(); } //! « hurt » modifie la struct, mais « p » est une copie de l'élément. Solution : écris « for (let i, p in ps) », puis « ps[i].hurt() ».
    for (let k, p in box.all) { p.heal(2); } //! « heal » modifie la struct, mais « p » est une copie de l'élément. Solution : écris « box.all[k].heal(...) ».
    for (let nom, p in ages) { p.life = 2; } //! Tu ne peux pas changer « p » : c'est une copie de l'élément. Solution : donne sa nouvelle valeur à « ages[nom] ».
    for (let nom in ages) { nom = "a"; } //! Tu ne peux pas changer « nom » : c'est une copie de la clé. Solution : copie « nom » dans une « var ».
    for (let p in make()) { p.life = 2; } //! Tu ne peux pas changer « p » : c'est une copie de l'élément. Solution : copie « p » dans une « var ».
    for (let l in "abc") { l = 'x'; } //! Tu ne peux pas changer « l » : c'est une copie de la lettre. Solution : copie « l » dans une « var ».
    for (let n in 0..3) { n += 1; } //! Tu ne peux pas changer « n » : la boucle lui donne sa valeur à chaque tour. Solution : copie « n » dans une « var ».
    for (let m in canal) { m.hurt(); } //! « hurt » modifie la struct, mais « m » est une copie du message. Solution : copie « m » dans une « var ».
    let i = 0;
    for (let p in ps) { p.life = i; } //! Tu ne peux pas changer « p » : c'est une copie de l'élément. Solution : écris « for (let j, p in ps) », puis change « ps[j] ».
}
