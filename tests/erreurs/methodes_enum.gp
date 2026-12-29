enum Dir {
    Nord, Sud

    method(Dir) opposee() { return if (this == Nord) Dir.Sud else Dir.Nord; } //! Je ne connais pas le nom « Nord ». Solution : écris « Dir.Nord ».
    method Sud() {} //! « Dir » a déjà un cas « Sud ».
    method change() { this = Dir.Sud; } //! « this » ne se remplace pas. Solution : renvoie plutôt la nouvelle valeur.
    method(bool) manque() { return match (this) { Nord => true; }; } //! Ce « match » oublie : Sud. Solution : ajoute ces cas, ou « else ».
    method champ() { this.n = 1; } //! « Dir » n'a pas de champ « n ». Solution : les données d'un cas se lisent avec « is » ou « match ».
    method inutile() { opposee; } //! Cette ligne ne fait rien. Solution : « opposee » est une méthode ; pour l'appeler, écris « opposee() ».
    method deux(x: int) {}
    method deux(y: int) {} //! « deux(int) » existe déjà avec ces paramètres.
    method(int) sans() {} //! « sans » peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.
}
enum Forme {
    Point, Rond(r: double),

    method(double) aire() { return this.r; } //! « Forme » n'a pas de champ « r ». Solution : les données d'un cas se lisent avec « is » ou « match ».
    method(double) direct() { return r; } //! Je ne connais pas le nom « r ».
    method(bool) pareil(n: int) { return this == n; } //! « == » ne s'applique pas à un « Forme » et un « int ».
    method println() {} //! « println » est déjà une méthode de Gallop. Solution : choisis un autre nom.
}
method main() {}
