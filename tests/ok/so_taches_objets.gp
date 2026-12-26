// Un objet donné par une bibliothèque reste à la tâche qui l'a créé. Le destructeur de la copie n'y touche donc pas.
extern "libc.so.6" {
    class FILE;
    method(FILE) tmpfile();
    method(int32) fputs(t: string, f: FILE);
    method(int32) fgetc(f: FILE);
    method rewind(f: FILE);
    method(int32) fclose(f: FILE);
}

class Fichier {
    let nom: string;
    private let f: FILE;
    private let autre: FILE? = null;
    static var fermes: int = 0;
    constructor(nom: string) { this.nom = nom; f = tmpfile(); fputs("${nom} !", f); rewind(f); }
    method(int) lit() { return fgetc(f); }
    destructor() { println("ferme ${nom}"); fclose(f); }
}

class Boite { let f: Fichier; let g: FILE?; destructor() { println("boîte de ${f.nom}"); } }
struct Double { a: Fichier; b: FILE?; }

method main() {
    let a = Fichier("a");
    println(a.lit());
    println(start(() => { let b = Fichier("b"); return "${a.nom} ${b.lit()}"; }).wait());
    println(a.lit());
    let boite = Boite { f: a, g: tmpfile() };
    println(start(() => "${boite.f.nom} ${boite.g == null}").wait());
    let d = Double { a: a, b: tmpfile() };
    let c = Channel<Double>();
    c.send(d);
    println("${c.receive()!.b == null} ${d.b == null} ${a.lit()}");
    println([a, a, a].parallelMap(x => x.nom));
    fclose(boite.g!);
    fclose(d.b!);
}
