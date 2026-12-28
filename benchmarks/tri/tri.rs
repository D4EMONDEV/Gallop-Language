struct Joueur {
    #[allow(dead_code)]
    nom: &'static str,
    score: i64,
}

fn main() {
    let mut x: i64 = 42;
    let mut nombres: Vec<i64> = Vec::new();
    for _ in 0..3000000 {
        x = x * 16807 % 2147483647;
        nombres.push(x);
    }
    nombres.sort();
    let mut joueurs: Vec<Box<Joueur>> = Vec::new();
    for _ in 0..500000 {
        x = x * 16807 % 2147483647;
        joueurs.push(Box::new(Joueur { nom: "j", score: x % 100000 }));
    }
    joueurs.sort_by_key(|j| j.score);
    println!("{} {} {}", nombres[0], nombres[1500000], joueurs[250000].score);
}
