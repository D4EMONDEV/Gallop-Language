struct Note { nom: string; points: int; }
method main() {
    let notes = [Note { nom: "a", points: 3 }];
    notes.sortDown(); //! « sortDown » ne sait pas classer des « Note ». Solution : donne un critère, « sortDownBy(x => ...) ».
    notes.sortDownBy(n => n); //! Un critère de tri est un nombre, un caractère, un texte ou une date, et tu donnes un « Note ».
    [1, 2].sortDown(x => x); //! « sortDown » attend 0 argument, et tu en donnes 1. Solution : écris « sortDownBy(x => ...) ».
    let fixe: int[2] = [1, 2];
    fixe.sortDown(); //! « sortDown » modifie le tableau, mais « fixe » est déclaré avec « let ». Solution : déclare-le avec « var ».
}
