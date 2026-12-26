// Une course de chevaux, avec des boucles sur des nombres : gallop run examples/course.gp

let PISTE = 40;
let BORNE = 10;     // une borne tous les 10 pas

class Cheval {
    let nom: string;
    var position: int = 0;
    var arrivee: int = 0;       // le tour où il a fini, 0 s'il court encore

    method galope(tour: int, elan: int) {
        if (arrivee > 0) { return; }
        position += match (elan) {
            0 => 0;             // il s'arrête pour brouter
            1..5 => 2;
            6..<9 => 4;
            else => 6;
        };
        if (position >= PISTE) { position = PISTE; arrivee = tour; }
    }

    method(string) piste() {
        var ligne = "";
        for (let x in 0..PISTE) {
            ligne += if (x == position) nom[0] else if (x % BORNE == 0) '|' else if (x < position) '.' else ' ';
        }
        return ligne;
    }
}

method(string) commentaire(tours: int) {
    return match (tours) {
        0..12 => "au grand galop";
        13..15 => "au petit galop";
        16..20 => "au trot";
        else => "en se promenant";
    };
}

method main() {
    let chevaux = [Cheval { nom: "Épona" }, Cheval { nom: "Jolly" }, Cheval { nom: "Tornado" }, Cheval { nom: "Pégase" }];
    for (let i in 3..1 by -1) { printf("${i}... "); sleep(0.5); }
    println("Partez !");

    for (let tour in 1..100) {
        for (let cheval in chevaux) { cheval.galope(tour, random(0..9)); }
        if (tour % 5 == 0) {
            println("\nTour ${tour}");
            for (let cheval in chevaux) { println(cheval.piste()); }
            sleep(0.5);     // le temps de voir la course avancer
        }
        if (chevaux.all(c => c.arrivee > 0)) { break; }
    }

    println("\nArrivée");
    chevaux.sortBy(c => c.arrivee);
    for (let i, cheval in chevaux) {
        println("${i + 1}. ${cheval.nom}, ${cheval.arrivee} tours, ${commentaire(cheval.arrivee)}");
    }
}
