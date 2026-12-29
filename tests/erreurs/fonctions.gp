class J { let nom: string; method(string) carte() { return nom; } }
method(int) triple(n: int) { return n * 3; }
method(int) sur(n: int) { return n; }
method(int) sur(n: string) { return 1; }

method types(j: J?) {
    let f = x => x + 1; //! Je n'arrive pas à deviner le type des paramètres. Solution : écris « (x: type) => ... ».
    let g = (x: int, y) => x; //! Je n'arrive pas à deviner le type des paramètres. Solution : écris « (x: int, y: type) => ... ».
    let h = sur; //! Il y a plusieurs méthodes « sur ». Solution : dis laquelle tu attends, « let f: (type) => type = sur ».
    let i = () => null; //! Je n'arrive pas à deviner le type que renvoie cette fonction. Solution : écris le type de la variable.
    let k: (int) => int = (x, y) => x; //! Pour la variable « k », j'attendais « (int) => int », mais cette fonction a 2 paramètres.
    let l: (int) => int = (x: string) => 3; //! Pour la variable « l », j'attendais « (int) => int ». Solution : donne au paramètre « x » le type « int ».
    let m: (int) => int = x => "a"; //! Pour la valeur renvoyée, j'attendais un « int », et tu donnes un « string ».
    let n: (int) => int = x => { if (x > 1) { return 1; } }; //! Cette fonction peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.
    let o: (int) => int = x => println(x); //! Cette fonction doit renvoyer un « int », et cet appel ne renvoie rien.
    let p: (int) => void = x => x + 1; //! La fonction attendue ici ne renvoie aucune valeur, et cette expression n'a aucun effet.
    let q: (int) => void = x => { return x; }; //! La fonction attendue ici ne renvoie aucune valeur. Solution : écris « return; ».
    let r: int = triple; //! Pour la variable « r », j'attendais un « int », et tu donnes une fonction. Solution : « triple » est une méthode ; pour l'appeler, écris « triple() ».
    let s: (bool) => int = sur; //! Pour la variable « s », j'attendais « (bool) => int », ce qui ne convient pas à « sur ».
    let t: (int) => string = triple; //! Pour la variable « t », j'attendais « (int) => string », ce qui ne convient pas à « triple ».
    let u = j.carte; //! Cette valeur, de type « J? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    let v = [x => x]; //! Je n'arrive pas à deviner le type des éléments de « v ». Solution : écris-le, « v: type[] = ... », ou « type[clé] » pour un dictionnaire.
    let w = (x: int) => { if (x > 1) { return 1; } return "a"; }; //! Les valeurs renvoyées par une fonction doivent avoir le même type, et tu mélanges « int » et « string ».
    let y = (x: int) => { if (x > 1) { return 1; } return; }; //! Cette fonction peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.
}

method main() {}
