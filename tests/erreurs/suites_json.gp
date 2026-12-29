struct Boite { nom: string; r: int..; }
method main() {
    println(toJson(0..5)); //! « toJson » ne sait pas écrire « int.. ».
    println(fromJson<Boite>("{}")); //! « fromJson » ne sait pas lire « Boite », dont le champ « r » est de type « int.. ».
}
