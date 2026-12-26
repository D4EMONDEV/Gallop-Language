struct DateTime { x: int; }
method main() {
    let t: DateTime = now(); //! « DateTime (heure_types.gp) » attendu, « DateTime (Gallop) » reçu
    println(now().x); //! « DateTime » n'a pas de champ « x »
    println(DateTime { x: 1 });
}
