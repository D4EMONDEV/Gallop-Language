method ecarts(a: int[], b: int[]) { for (let i in 0..<a.length) { b[i] = a[i] - a[i - 1]; } }     //! par_deux_debut.gp:1:81 La place -1 n'existe pas : le tableau a 40 éléments, de 0 à 39.
method main() {
    let a = (0..<40).map(x => x * x);
    ecarts(a, [0; 40]);
}
