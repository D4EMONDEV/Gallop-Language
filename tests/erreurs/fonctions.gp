class J { let nom: string; method(string) carte() { return nom; } }
method(int) triple(n: int) { return n * 3; }
method(int) sur(n: int) { return n; }
method(int) sur(n: string) { return 1; }

method types(j: J?) {
    let f = x => x + 1; //! impossible de deviner le type des paramètres ; précisez-le : (x: type) => ...
    let g = (x: int, y) => x; //! précisez-le : (x: int, y: type) => ...
    let h = sur; //! « sur » a plusieurs surcharges ; précisez le type attendu
    let i = () => null; //! impossible de deviner le type renvoyé par cette fonction
    let k: (int) => int = (x, y) => x; //! « (int) => int » attendu, mais cette fonction a 2 paramètres
    let l: (int) => int = (x: string) => 3; //! le paramètre « x » doit donc être de type « int »
    let m: (int) => int = x => "a"; //! valeur renvoyée : « int » attendu, « string » reçu
    let n: (int) => int = x => { if (x > 1) { return 1; } }; //! peut se terminer sans renvoyer de valeur de type « int »
    let o: (int) => int = x => println(x); //! « int » attendu, mais cet appel ne renvoie aucune valeur
    let p: (int) => void = x => x + 1; //! ne renvoie aucune valeur : cette expression n'a aucun effet
    let q: (int) => void = x => { return x; }; //! ne renvoie aucune valeur ; écrivez « return; »
    let r: int = triple; //! mais ceci est une fonction ; « triple » est une méthode : pour l'appeler, écrivez triple()
    let s: (bool) => int = sur; //! ce qui ne convient pas à « sur »
    let t: (int) => string = triple; //! « (int) => string » attendu, ce qui ne convient pas à « triple »
    let u = j.carte; //! cette valeur de type « J? » peut être null
    let v = [x => x]; //! impossible de deviner le type des éléments de « v »
    let w = (x: int) => { if (x > 1) { return 1; } return "a"; }; //! doivent avoir le même type : « int » et « string »
    let y = (x: int) => { if (x > 1) { return 1; } return; }; //! peut se terminer sans renvoyer de valeur de type « int »
}

method main() {}
