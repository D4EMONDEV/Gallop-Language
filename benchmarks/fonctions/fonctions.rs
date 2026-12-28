fn main() {
    let nombres: Vec<i64> = (1..=1000000).collect();
    let mut total = 0;
    for tour in 1..=20 {
        total += nombres.iter().map(|x| x * tour % 1000).filter(|x| x % 3 == 0).map(|x| x + 1).sum::<i64>();
    }
    println!("{}", total);
}
