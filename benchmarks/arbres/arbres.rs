struct Noeud {
    gauche: Option<Box<Noeud>>,
    droite: Option<Box<Noeud>>,
}

fn arbre(hauteur: i32) -> Box<Noeud> {
    if hauteur == 0 {
        return Box::new(Noeud { gauche: None, droite: None });
    }
    Box::new(Noeud { gauche: Some(arbre(hauteur - 1)), droite: Some(arbre(hauteur - 1)) })
}

fn compte(n: &Noeud) -> i64 {
    let mut total = 1;
    if let Some(g) = &n.gauche { total += compte(g); }
    if let Some(d) = &n.droite { total += compte(d); }
    total
}

fn main() {
    let mut total = 0;
    for _ in 0..40 { total += compte(&arbre(17)); }
    println!("{}", total);
}
