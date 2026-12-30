// Des fonctions qui ne sont dans aucun bloc de bibliothèque : une méthode du programme donne leur adresse, une seule fois chacune.
extern "libc.so.6" {
    struct Division { quotient: int32; reste: int32; }
    method(int64) dlsym(library: int64, name: string);
}

exception NotFound { message: string; }
class Asked { static var names: string[] = []; }

method(int) find(name: string) {
    Asked.names.push(name);
    if (name == "labs") { throw NotFound { message: "pas de « ${name} »" }; }
    return dlsym(0, name);
}

extern find {
    method(int32) abs(n: int32);
    method(int64) labs(n: int64);
    method(double) ldexp(x: double, n: int32);
    method(int64) strlen(text: string);
    method(Division) div(a: int32, b: int32);
    method(string?) getenv(name: string);
    method free(at: int64);
    method qsort(t: int64[], n: int64, size: int64, by: (int64, int64) => int32);
    let environ: int64;
}

// Celle-ci en appelle d'autres pour répondre, dont une qu'elle cherche elle-même ailleurs.
method(int) other(name: string) { return if (strlen(name) == 4) find(name) else 0; }
extern other { private method(int32) atoi(text: string); }

interface Counter { method(int) count(text: string); }
class Letters implements Counter { method(int) count(text: string) { return strlen(text); } }

method(string) tryLabs(n: int) {
    try { return "${labs(n)}"; }
    catch (e: NotFound) { return e.message; }
}

method main() {
    println(abs(-12) + abs(-30));
    println(ldexp(1.5, 4));
    println(Letters { }.count("été"));
    println(div(17, 5));
    println(div(-17, 5).reste);
    println(getenv("GALLOP_QUI_N_EXISTE_PAS") ?? "rien");
    free(0);
    let t = [5, 3, 9];
    qsort(t, 3, 8, (a, b) => 0);
    println(t.length);
    println(environ != 0);
    println(atoi("41") + 1);
    println(tryLabs(-3));
    println(tryLabs(-4));                       // cherchée de nouveau, puisqu'elle n'a pas été trouvée
    let f = abs;
    println([-1, 2, -3].map(f));
    println([-1, 2, -3].map(n => abs(n)));
    println(Asked.names);
}
