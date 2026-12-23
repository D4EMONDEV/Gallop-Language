enum Dir { Nord, Sud }
method main() {
    let d = Dir.Nord;
    match (d) { Nord => {} Sud => {} else => {} } //! « else » est inutile
    match (true) { true => {} false => {} else => {} } //! « else » est inutile
    let erreur: int = ""; //! « int » attendu
}
