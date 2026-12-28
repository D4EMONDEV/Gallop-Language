fn remplit(n: usize, k: usize) -> Vec<Vec<f64>> {
    (0..n).map(|i| (0..n).map(|j| ((i * k + j) % 10) as f64).collect()).collect()
}

fn main() {
    let n = 500;
    let a = remplit(n, 3);
    let b = remplit(n, 7);
    let mut c = remplit(n, 0);
    for i in 0..n {
        for j in 0..n {
            let mut somme = 0.0;
            for k in 0..n { somme += a[i][k] * b[k][j]; }
            c[i][j] = somme;
        }
    }
    let mut total = 0.0;
    for i in 0..n { total += c[i][i]; }
    println!("{}", total as i64);
}
