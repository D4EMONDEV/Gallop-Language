fn main() {
    let n = 20000000usize;
    let mut premier = vec![true; n + 1];
    let mut compte = 0;
    for i in 2..=n {
        if premier[i] {
            compte += 1;
            for j in (i * i..=n).step_by(i) { premier[j] = false; }
        }
    }
    println!("{}", compte);
}
