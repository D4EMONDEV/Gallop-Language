// DateTime est une struct fournie par le langage.
method f(t: DateTime, d: DateTime?) {
    t.year = 3; //! Tu ne peux pas changer le paramètre « t ». Solution : copie-le dans une « var ».
    now().year = 3; //! Tu changes ici une copie, qui disparaît aussitôt. Solution : range d'abord le résultat dans une « var ».
    println(d); //! Je ne sais pas afficher un « DateTime? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    println(t.jour); //! « DateTime » n'a pas de champ « jour ».
    println(t < 3); //! « < » ne s'applique pas à un « DateTime » et un « int ».
    println(now() - t); //! « - » ne s'applique pas à un « DateTime » et un « DateTime ». Solution : écris « début.daysUntil(fin) ».
    println(DateTime { year: 1, month: 2, day: 3 }); //! Il manque une valeur pour : hour, minute, second, weekday.
    println(DateTime(2026, 1, 2)); //! « DateTime » n'a pas de constructeur. Solution : écris « date(2026, 12, 25) », ou « date(2026, 12, 25, 20, 30, 0) ».
    println(DateTime.padded(1, 2)); //! « padded » est « private » : seules les méthodes de « DateTime » peuvent s'en servir.
    println(padded(1, 2)); //! Je ne connais pas la méthode « padded ».
    let s: string = now(); //! Pour la variable « s », j'attendais un « string », et tu donnes un « DateTime ». Solution : utilise « string(...) » ou « "${...}" ».
    println(t.weekday + now().hour);
}
