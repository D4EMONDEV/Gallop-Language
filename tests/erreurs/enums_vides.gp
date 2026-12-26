enum Vide { //! un enum doit avoir au moins un cas
    method(Vide) autre() { return Vide.autre; } //! « autre » est une méthode ; appelez-la sur une valeur : Vide.Cas.autre(...)
    method(Vide) absent() { return Vide.Absent; } //! l'enum « Vide » n'a pas de cas « Absent »
}
method main() {}
