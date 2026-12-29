enum Vide { //! Cet enum n'a aucun cas. Solution : donne-lui au moins un cas.
    method(Vide) autre() { return Vide.autre; } //! « autre » est une méthode : elle s'appelle sur une valeur. Solution : écris « Vide.Cas.autre(...) ».
    method(Vide) absent() { return Vide.Absent; } //! L'enum « Vide » n'a pas de cas « Absent ».
}
method main() {}
