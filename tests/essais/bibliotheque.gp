// Chaque test a son propre processus, bibliothèques comprises.
extern "libc.so.6" {
    class Rien;
    method(int32) toupper(c: int32);
    method(int32) puts(s: string);
    method(int32) on_exit(f: (int32, Rien?) => void, r: Rien?);
    method(string) getenv(nom: string);
    let optind: int32;
}

test "appelle le C" { check(toupper(97) == 65); check(optind == 1); }

test "affiche dans l'ordre" {
    println("un");
    puts("deux");
    printf("trois");
}

test "un nombre trop grand" { println(toupper(5_000_000_000)); }

test "null" { println(getenv("GALLOP_NOM_INCONNU")); }

test "ce qui reste à faire à la fin" {
    on_exit((code, r) => println("fin du processus : ${code}"), null);
    check(toupper(98) == 66);
}

test "encore un" { check(toupper(99) == 67); }
