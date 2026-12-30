method main() {
    let points = ["Zoé": 9223372036854775806];
    for (let nom in ["Max", "Zoé", "Zoé"]) {
        (points[nom] ?? 0) += 1; //! trop_grand_dictionnaire.gp:4:9 9223372036854775807 + 1 est trop grand pour un « int ».
        println(points);
    }
}
