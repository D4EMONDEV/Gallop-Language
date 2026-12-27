struct Note { nom: string; points: int; }
method main() {
    let notes = [Note { nom: "a", points: 3 }];
    notes.sortDown(); //! « sortDown » ne sait pas classer des « Note » ; donnez un critère : sortDownBy(x => ...)
    notes.sortDownBy(n => n); //! un critère de tri est un nombre, un char, une string ou une date
    [1, 2].sortDown(x => x); //! pour choisir le critère, utilisez sortDownBy(x => ...)
    let fixe: int[2] = [1, 2];
    fixe.sortDown(); //! fixe
}
