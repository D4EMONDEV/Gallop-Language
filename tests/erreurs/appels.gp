class P { var pv: int; method soigne(n: int) { pv += n; } }
method(int) f(a: int) { return a; }
method(int) g(a: int) { return a; }
method(int) g(a: string) { return 1; }
method(int) h(a: float, b: int) { return 1; }
method(int) h(a: int, b: float) { return 2; }

method main() {
    let p = P { pv: 1 };
    f(); //! attend 1 argument, 0 reçu
    f("a"); //! argument « a » de « f » : « int » attendu
    f(2.5); //! argument « a »
    g(true); //! aucune surcharge de « g » n'accepte (bool)
    h(1, 2); //! appel ambigu
    zut(); //! méthode inconnue « zut »
    P(); //! une valeur se crée avec P { champ: valeur }
    p(); //! est une variable
    p.vole(); //! n'a pas de méthode « vole »
    p.soigne; //! pour l'appeler, écrivez soigne()
    p.pv(); //! n'a pas de méthode « pv »
    p.mana = 1; //! n'a pas de champ « mana »
    "a".taille; //! n'a pas de champ « taille »
    printf("a", "b"); //! attend une seule valeur
    printf(); //! attend une seule valeur
    P { }; //! valeur manquante pour : pv | aucun effet
    P { pv: 1, pv: 2, mana: 3 }.soigne(1); //! donné deux fois | n'a pas de champ « mana »
}
