use std::collections::HashMap;

fn main() {
    let mut vus: HashMap<i64, i64> = HashMap::new();
    let mut x: i64 = 42;
    for _ in 0..5000000 {
        x = x * 16807 % 2147483647;
        *vus.entry(x % 1000003).or_insert(0) += 1;
    }
    let mut total = 0;
    for (cle, n) in &vus { total += cle * n % 7; }
    println!("{} {}", vus.len(), total);
}
