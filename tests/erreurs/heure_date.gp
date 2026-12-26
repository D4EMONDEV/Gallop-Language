// DateTime est une struct fournie par le langage.
method f(t: DateTime, d: DateTime?) {
    t.year = 3; //! le paramètre « t » n'est pas modifiable
    now().year = 3; //! affectation dans une copie temporaire
    println(d); //! une valeur de type « DateTime? » ne peut pas être affichée
    println(t.jour); //! « DateTime » n'a pas de champ « jour »
    println(t < 3); //! « < » ne s'applique pas à « DateTime » et « int »
    println(now() - t); //! « - » ne s'applique pas à « DateTime » et « DateTime »
    println(DateTime { year: 1, month: 2, day: 3 }); //! valeur manquante pour : hour, minute, second, weekday
    println(DateTime(2026, 1, 2)); //! une valeur se crée avec DateTime { champ: valeur }
    println(DateTime.padded(1, 2)); //! « private »
    println(padded(1, 2)); //! méthode inconnue « padded »
    let s: string = now(); //! « string » attendu, « DateTime » reçu ; utilisez string(...)
    println(t.weekday + now().hour);
}
