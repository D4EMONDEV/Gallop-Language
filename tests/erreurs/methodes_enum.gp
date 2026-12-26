enum Dir {
    Nord, Sud

    method(Dir) opposee() { return if (this == Nord) Dir.Sud else Dir.Nord; } //! nom inconnu « Nord » ; écrivez Dir.Nord
    method Sud() {} //! « Dir » a déjà un cas « Sud »
    method change() { this = Dir.Sud; } //! « this » ne se remplace pas ; renvoyez plutôt la nouvelle valeur
    method(bool) manque() { return match (this) { Nord => true; }; } //! ce « match » ne traite pas : Sud
    method champ() { this.n = 1; } //! « Dir » n'a pas de champ « n » ; les données d'un cas se lisent avec « is » ou « match »
    method inutile() { opposee; } //! « opposee » est une méthode : pour l'appeler, écrivez opposee()
    method deux(x: int) {}
    method deux(y: int) {} //! « deux(int) » est déjà définie
    method(int) sans() {} //! renvoyer
}
enum Forme {
    Point, Rond(r: double),

    method(double) aire() { return this.r; } //! « Forme » n'a pas de champ « r » ; les données d'un cas se lisent avec « is » ou « match »
    method(double) direct() { return r; } //! nom inconnu « r »
    method(bool) pareil(n: int) { return this == n; } //! « == » ne s'applique pas à « Forme » et « int »
    method println() {} //! « println » est une méthode intégrée
}
method main() {}
