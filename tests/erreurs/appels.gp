class P { var pv: int; method soigne(n: int) { pv += n; } }
method(int) f(a: int) { return a; }
method(int) g(a: int) { return a; }
method(int) g(a: string) { return 1; }
method(int) h(a: float, b: int) { return 1; }
method(int) h(a: int, b: float) { return 2; }

method main() {
    let p = P { pv: 1 };
    f(); //! « f(int) » attend 1 argument, et tu n'en donnes pas.
    f("a"); //! Pour l'argument « a » de « f », j'attendais un « int », et tu donnes un « string ».
    f(2.5); //! Pour l'argument « a » de « f », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    g(true); //! Aucune méthode « g » n'accepte (bool).
    h(1, 2); //! Plusieurs méthodes « h » acceptent (int, int), et je ne sais pas laquelle choisir.
    zut(); //! Je ne connais pas la méthode « zut ».
    P(); //! « P » n'a pas de constructeur. Solution : écris « P { champ: valeur } ».
    p(); //! « p » est une variable, pas une méthode.
    p.vole(); //! « P » n'a pas de méthode « vole ».
    p.soigne; //! Cette ligne ne fait rien. Solution : « soigne » est une méthode ; pour l'appeler, écris « soigne() ».
    p.pv(); //! « P » n'a pas de méthode « pv ».
    p.mana = 1; //! « P » n'a pas de champ « mana ».
    "a".taille; //! « string » n'a pas de champ « taille ».
    printf("a", "b"); //! « printf » attend une seule valeur, et tu en donnes 2. Solution : pour en afficher plusieurs, écris « "${a} ${b}" ».
    printf(); //! « printf » attend une seule valeur, et tu n'en donnes pas. Solution : pour en afficher plusieurs, écris « "${a} ${b}" ».
    P { }; //! Il manque une valeur pour : pv. | Cette ligne ne fait rien.
    P { pv: 1, pv: 2, mana: 3 }.soigne(1); //! Tu donnes deux fois le champ « pv ». | « P » n'a pas de champ « mana ».
}
