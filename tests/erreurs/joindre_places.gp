method main() {
    let a = [1, 2];
    a.insertAt(0, 1); //! « int[] » n'a pas de méthode « insertAt ». Solution : utilise « insert(position, valeur) ».
    a.addAt(0, 1); //! « int[] » n'a pas de méthode « addAt ». Solution : utilise « insert(position, valeur) ».
    a.insert(0, 1);
}
