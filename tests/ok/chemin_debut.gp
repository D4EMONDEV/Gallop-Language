// Demander un chemin complet avant toute autre chose : rien n'a encore été affiché, ni aucun texte construit.

method main() {
    let racine = fullPath("/");
    println(racine ?? "rien");
}
