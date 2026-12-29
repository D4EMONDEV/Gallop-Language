exception Panne { message: string; method(string) toString() { return message; } }

method main() {
    throw Panne { message: "le disque est plein" }; //! exception_contenu.gp:4:5 Personne n'attrape cette erreur : Panne : le disque est plein
}
