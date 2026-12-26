public enum Saison {
    Hiver, Printemps, Ete, Automne,

    method(Saison) suivante() {
        return match (this) {
            Hiver => Saison.Printemps;
            Printemps => Saison.Ete;
            Ete => Saison.Automne;
            Automne => Saison.Hiver;
        };
    }
    method(string) nom() { return if (this == Saison.Ete) "Été" else "${this}"; }
}
