// Les pauses, les durées et la date. L'heure change à chaque lancement : elle est comparée à celle que donne « date ».
import heure.jours;

class Alarme {
    let sonne: DateTime;
    var essais: int = 0;
    method(bool) estPassee(t: DateTime) { essais++; return t.hour > sonne.hour || t.hour == sonne.hour && t.minute >= sonne.minute; }
}

method durees() {
    let depart = clock();
    printf("3... ");
    sleep(0.05);
    println("Partez !");
    let duree = clock() - depart;
    println(duree >= 0.05 && duree < 20.0);
    let avant = clock();
    println(avant >= depart + duree);
    sleep(0);                       // un int convient aussi
    sleep(-3);                      // rien à attendre
    sleep(0.0 / 0.0);
    println(clock() - avant < 2.0);
    let presque = clock();
    sleep(0.99999999999);           // s'arrondit à la seconde
    println(clock() - presque > 0.9);
    var recule = false;
    var dernier = avant;
    for (let i in 1..1000) { let t = clock(); if (t < dernier) { recule = true; } dernier = t; }
    println(recule);
}

// « date » et now() à la même seconde donnent la même chose ; sinon, on recommence.
method(bool) estJuste(chemin: string) {
    for (let essai in 1..50) {
        let avant = now();
        if (runProgram("sh", ["-c", "date '+%Y-%m-%d %H:%M:%S %u' > \"$0\"", chemin]) ?? 1 != 0) { return false; }
        let apres = now();
        if (avant == apres) { return readFile(chemin) ?? "" == "${avant} ${avant.weekday}\n"; }
    }
    return false;
}

method main() {
    durees();
    let dossier = createTempFolder();
    if (dossier != null) {
        println(estJuste(dossier + "/date.txt"));
        deleteFile(dossier + "/date.txt");
        deleteFolder(dossier);
    }

    // Une DateTime est une struct comme une autre.
    let noel = DateTime { year: 2026, month: 12, day: 25, hour: 8, minute: 5, second: 0, weekday: 5 };
    println(noel);
    println("${noel.day}/${noel.month}/${noel.year}, ${nomDuJour(noel)}");
    println([noel, DateTime { year: 33, month: 4, day: 3, hour: 15, minute: 0, second: 9, weekday: 5 }]);
    var demain = noel;
    demain.day++;
    println(demain == noel);
    println("${demain} ${noel}");
    let fetes: string[DateTime] = [];
    fetes[noel] = "Noël";
    println(fetes);
    println(fetes[noel] ?? "?");
    let alarme = Alarme { sonne: noel };
    println("${alarme.estPassee(noel)} ${alarme.essais}");
    println(noel.toString().length);

    // Ces noms restent libres pour une variable.
    let now = now();
    let clock = 3;
    let sleep = now.year > 2000 && now.month >= 1 && now.month <= 12 && now.weekday >= 1 && now.weekday <= 7;
    println("${sleep} ${clock}");
}
