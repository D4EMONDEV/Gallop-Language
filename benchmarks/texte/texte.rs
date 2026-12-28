use std::collections::HashMap;
use std::fmt::Write;

fn main() {
    let noms = ["cheval", "âne", "poney", "zèbre", "mule", "galop", "trot", "pas"];
    let mut texte = String::new();
    let mut x: i64 = 42;
    for _ in 0..2000000 {
        x = x * 16807 % 2147483647;
        write!(texte, "{}{} ", noms[(x % 8) as usize], x % 500).unwrap();
    }
    let mut compte: HashMap<&str, i64> = HashMap::new();
    for mot in texte.trim().split(' ') { *compte.entry(mot).or_insert(0) += 1; }
    let grand = texte.to_uppercase().replace("CHEVAL", "Cheval");
    println!("{} {} {} {}", texte.chars().count(), compte.len(), compte.get("poney7").unwrap_or(&0), grand.split("Cheval").count());
}
