fn main() {
    let texte = std::fs::read_to_string(std::env::args().nth(1).unwrap()).unwrap();
    let mut total = 0i64;
    let mut longs = 0;
    for ligne in texte.lines() {
        let bouts: Vec<&str> = ligne.split(';').collect();
        total += bouts[1].parse::<i64>().unwrap();
        if bouts[0].chars().count() > 8 { longs += 1; }
    }
    println!("{} {}", total, longs);
}
