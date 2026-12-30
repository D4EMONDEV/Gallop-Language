// Une fonction trouvée par son adresse touche à une mémoire interdite : c'est elle que nomme le message, pas celle qui l'a trouvée.
//! so_adresse_plantage.gp:12:13 « strlen » a touché à une mémoire interdite.
extern "libc.so.6" { method(int64) dlsym(library: int64, name: string); }
extern find { method(int64) strlen(at: int64); }

method(int) find(name: string) {
    println("je cherche ${name}");
    return dlsym(0, name);
}

method main() {
    println(strlen(8));
}
