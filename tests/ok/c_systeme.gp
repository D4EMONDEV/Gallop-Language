// Des bibliothèques du système.
extern "math.h" link "m" {
    let M_E: double;
    method(double) cbrt(x: double);
    method(double) hypot(x: double, y: double);
}

extern "string.h" {
    method(int) strlen(s: string);
    method(int) strcmp(a: string, b: string);
    method(string?) strstr(s: string, cherche: string);
    method(int) strverscmp(a: string, b: string);       // une extension de Linux
    method(string) strerror(code: int);
}

extern "errno.h" { let ENOENT: int; let EACCES: int; let EPERM: int; }

extern "stdio.h" {
    class FILE;
    let stdout: FILE;
    let EOF: int;
    method(FILE?) fopen(chemin: string, mode: string);
    method(int) fputs(s: string, f: FILE);
    method(int) fputc(c: char, f: FILE);
    method(int) fflush(f: FILE?);
    method(int) fclose(f: FILE);
}

extern "stdlib.h" { method(int) abs(x: int); private method(string?) getenv(nom: string); }
extern "stdio.h" link "m", "c" { method(int) fgetc(f: FILE); }

class Fichier {
    private let f: FILE;
    constructor(f: FILE) { this.f = f; }
    destructor() { fclose(f); }

    method(string) reste() {
        var texte = "";
        while (true) {
            let c = fgetc(f);
            if (c == EOF) { return texte; }
            texte += char(c);
        }
    }
}

method(string) raison(code: int) {
    return match (code) { 0 => "rien"; ENOENT => "absent"; EACCES, EPERM => "interdit"; else => "autre"; };
}

// Un texte calculé pendant l'exécution a lui aussi la fin que le C attend.
method longueurs() {
    var ajoute = "";
    for (let c in "éléphant") { ajoute += c; }
    ajoute += "s" + "12";
    let lignes = ["un", "deux"].join("\n");
    let dossier = createTempFolder()!;
    writeFile("${dossier}/a.txt", "cinq!");
    let calcules = [ajoute, lignes, "${ajoute}!", "abc".toUpper(), "a-b".replace("-", "+++"), "abcdef".substring(1, 4), "x".alignRight(9),
                    string(['a', 'b']), "un deux".split(" ")[1], "a" + 'é', readFile("${dossier}/a.txt")!, " z ".trim(), string(-3.5)];
    println("${calcules.map(s => strlen(s))}");
    deleteFile("${dossier}/a.txt");
    deleteFolder(dossier);
    println("${strstr("${ajoute}...", "ph".trim()) ?? "absent"} ${strverscmp("v9", "v10") < 0}");
}

method(bool) finie(c: int?) { return match (c) { null => true; EOF => true; else => false; }; }

method main() {
    longueurs();
    println("${cbrt(8)} ${hypot(3, 4)} ${round(M_E * 100)}");
    println("${strlen("été")} ${strcmp("a", "b") < 0} ${strstr("Bonjour", "jour") ?? ""} ${strstr("Bonjour", "nuit") == null}");
    println("${ENOENT > 0 && strerror(ENOENT) != strerror(0)} ${EOF} ${abs(-5)} ${getenv("INEXISTANT") ?? "rien"}");
    printf("");
    fputs("écrit par le C\n", stdout);
    fputc('!', stdout);
    fputs("\n", stdout);
    fflush(null);
    println("${fopen("/inexistant/a", "r") == null}");
    let f = fopen("/dev/null", "r");
    if (f != null) { println("« ${Fichier(f).reste()} »"); }
    println("${stdout == stdout} ${[1.0, 8].map(cbrt)}");
    println("${[0, ENOENT, EPERM, 999].map(raison)} ${finie(null)} ${finie(EOF)} ${finie(1)}");
    let ouverts = [stdout, fopen("/dev/null", "r")!];
    fclose(ouverts.pop());
    println("${ouverts.contains(stdout)} ${ouverts == [stdout]}");
}
