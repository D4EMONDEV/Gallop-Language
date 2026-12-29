method ecarts(a: int[], b: int[], n: int) { for (let i in 0..<n) { b[i] = a[i + 1] - a[i]; } }     //! par_deux_fin.gp:1:75 La place 40 n'existe pas : le tableau a 40 éléments, de 0 à 39.
method main() {
    let a = (0..<40).map(x => x * x);
    let b = [0; 40];
    ecarts(a, b, 39); println(b);
    ecarts(a, b, 41);
}
