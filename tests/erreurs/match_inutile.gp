enum Dir { Nord, Sud }
method main() {
    let d = Dir.Nord;
    match (d) { Nord => {} Sud => {} else => {} } //! « else » ne sert à rien : tous les cas sont déjà traités.
    match (true) { true => {} false => {} else => {} } //! « else » ne sert à rien : tous les cas sont déjà traités.
    let erreur: int = ""; //! Pour la variable « erreur », j'attendais un « int », et tu donnes un « string ».
}
