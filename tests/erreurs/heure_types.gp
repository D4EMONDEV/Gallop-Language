struct DateTime { x: int; }
method main() {
    let t: DateTime = now(); //! Pour la variable « t », j'attendais un « DateTime (heure_types.gp) », et tu donnes un « DateTime (Gallop) ».
    println(now().x); //! « DateTime » n'a pas de champ « x ».
    println(DateTime { x: 1 });
}
