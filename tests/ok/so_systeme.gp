// Des bibliothèques déjà compilées, sans leur fichier .h et sans compilateur C.
let Z_BEST_COMPRESSION = 9;     // une constante de zlib.h : elle n'est pas dans la bibliothèque

extern "libz.so.1" {
    method(int32) compress2(vers: uint8[], taille: int64[], de: uint8[], n: int, niveau: int32);
    method(int32) uncompress(vers: uint8[], taille: int64[], de: uint8[], n: int);
    method(uint32) crc32(debut: int, texte: string, n: int);
    method(string) zlibVersion();
}

extern "libc.so.6" {
    class FILE;
    class Rien;
    struct Division { quotient: int32; reste: int32; }
    struct Quotient { quotient: int64; reste: int64; }
    struct Temps {
        seconde: int32; minute: int32; heure: int32; jour: int32; mois: int32; annee: int32; semaine: int32; rang: int32; ete: int32;
        decalage: int64; zone: string?;
    }
    struct Mot { texte: string; n: int32; }
    struct Nombre { n: int32; }
    method(Division) div(a: int32, b: int32);
    method(Quotient) ldiv(a: int, b: int);
    method qsort(t: int32[], n: int, taille: int, f: (Nombre?, Nombre?) => int);
    method qsort(t: Mot[], n: int, taille: int, f: (Mot?, Mot?) => int32);
    method(int32) snprintf(vers: uint8[], n: int, forme: string, x: double, s: string?, i: int);
    method(int64) timegm(t: Temps[]);
    method(string?) asctime(t: Temps?);
    method(int32) puts(s: string);
    method(int32) strcmp(a: string, b: string);
    method(int32) toupper(c: int32);
    method(int32) on_exit(f: (int32, Rien?) => void, r: Rien?);
    method(int32) posix_memalign(vers: Rien?[], bord: int, n: int);
    method free(r: Rien?);
    method(FILE?) fopen(chemin: string, mode: string);
    method(int32) fclose(f: FILE);
    let optind: int32;
    let optarg: string?;
    let program_invocation_name: string;
    let stderr: FILE;
}

// L'exposant et la mantisse, un résultat de 16 octets, ou deux nombres à virgule dans un seul registre.
extern "libm.so.6" {
    struct Complexe { re: double; im: double; }
    struct Petit { re: float; im: float; }
    method(double) cabs(z: Complexe);
    method(float) cabsf(z: Petit);
    method(Complexe) csqrt(z: Complexe);
    method(Petit) csqrtf(z: Petit);
    method(double) frexp(x: double, n: int32[]);
    method(float) hypotf(x: float, y: float);
}

class Suivi {
    static var comparaisons: int = 0;
}

method compresse() {
    let texte = "Gallop ! Gallop ! Gallop ! Gallop !".toBytes();
    let petit = [0; 100];
    let taille = [100];
    println(compress2(petit, taille, texte, texte.length, Z_BEST_COMPRESSION));
    println(taille[0] < texte.length);
    let retour = [0; 50];
    let n = [50];
    println(uncompress(retour, n, petit.slice(0, taille[0]), taille[0]));
    println(retour.slice(0, n[0]).toText() ?? "");
    println(uncompress(retour, n, [1, 2, 3], 3));       // -3 : ces données ne viennent pas de zlib
    println("${crc32(0, "abc", 3)} ${zlibVersion() != ""}");
}

method calcule() {
    println(div(-17, 5));
    println(ldiv(-9_000_000_000, 7));
    println("${cabs(Complexe { re: 3.0, im: 4.0 })} ${cabsf(Petit { re: 3.0, im: 4.0 })}");
    println(csqrt(Complexe { re: -4.0, im: 0.0 }));
    println(csqrtf(Petit { re: -4.0, im: 0.0 }));
    let exposant = [0];
    println("${frexp(48.0, exposant)} ${exposant}");
    println(hypotf(6.0, 8.0));
    println("${strcmp("a", "b") < 0} ${char(toupper(97))}");
}

method range() {
    let t = [5, 3, -8, 2, 100, 0];
    qsort(t, t.length, 4, (a, b) => { Suivi.comparaisons++; return a!.n - b!.n; });
    println("${t} ${Suivi.comparaisons > 5}");
    // Le C déplace des struct qui contiennent des textes.
    let mots = "zèbre âne chat ours chien".split(' ').map(m => Mot { texte: "${m}!", n: m.length });
    qsort(mots, mots.length, 16, (a, b) => strcmp(a!.texte, b!.texte));
    for (let m in mots) { println(m); }
    let vide: int[] = [];
    qsort(vide, 0, 4, (a, b) => 0);
    println(vide);
}

method date() {
    let place = [0; 60];
    let n = snprintf(place, 60, "%.2f %s %ld", 3.14159, "ok", 5_000_000_000);
    println(place.slice(0, n).toText() ?? "");
    let t = [Temps { annee: 126, mois: 11, jour: 26, heure: 12, minute: 3, seconde: 1, semaine: 0, rang: 0, ete: 0, decalage: 0, zone: null }];
    println(timegm(t));
    println("${t[0].semaine} ${t[0].rang} ${t[0].zone ?? "aucune"}");
    println((asctime(t[0]) ?? "").trim());
}

method main() {
    compresse();
    calcule();
    range();
    date();
    println("${optind} ${optarg ?? "rien"} ${program_invocation_name != ""} ${match (1) { optind => "un"; else => "autre"; }}");
    let f = fopen("/dev/null", "r");
    if (f != null) { println(fclose(f)); }
    println(fopen("/dossier/absent", "r") == null);
    // Un objet que la bibliothèque range dans la case qu'on lui donne.
    let cases: Rien?[] = [null];
    println("${posix_memalign(cases, 64, 100)} ${cases[0] != null}");
    free(cases[0]);
    // Ce qu'affichent les deux langages reste dans l'ordre, même à la toute fin.
    printf("avant, ");
    puts("pendant");
    println("après");
    runProgram("echo", ["un autre programme"]);
    println("encore après");
    on_exit((code, r) => { println("tout est fini : ${code}"); }, null);
}
