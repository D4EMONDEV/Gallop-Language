// Ce que conseillent les messages de tests/erreurs/parcours_changer.gp marche.
struct Part { life: int = 1; method hurt() { life--; } }

method main() {
    let ps = [Part { life: 5 }; 3];
    for (let i, p in ps) { ps[i].life -= p.life - i; }
    for (let i, p in ps) { if (p.life > 0) { ps[i].hurt(); } }
    println(ps);
    var fixed: Part[2] = [Part { }, Part { life: 9 }];
    for (let i, p in fixed) { fixed[i].life = p.life * 10; }
    println(fixed);
    let ages = ["Zoé": Part { }, "Max": Part { life: 4 }];
    for (let nom, p in ages) { ages[nom] = Part { life: p.life + 1 }; }
    println(ages);
    for (let n in 0..2) { var m = n; m += 10; println(m); }
}
