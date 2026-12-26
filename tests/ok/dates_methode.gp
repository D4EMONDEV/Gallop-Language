// Une méthode du programme qui s'appelle « date » passe devant.
method(string) date(jour: int, mois: string) { return "le ${jour} ${mois}"; }
method main() {
    println(date(25, "décembre"));
    let date = 3;
    println(date);
}
