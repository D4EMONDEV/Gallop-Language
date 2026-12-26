// Les dates se décalent et se mesurent avec des méthodes, et se comparent entre elles.
method f(a: DateTime, b: DateTime?, n: int, s: string) {
    println(a < b); //! « < » : cette valeur de type « DateTime? » peut être null
    println(a < n); //! « < » ne s'applique pas à « DateTime » et « int »
    println(a - a); //! « - » ne s'applique pas à « DateTime » et « DateTime » ; écrivez début.daysUntil(fin)
    println(a + 3); //! « + » ne s'applique pas à « DateTime » et « int » ; écrivez date.addDays(nombre)
    println(3 + a); //! « + » ne s'applique pas à « int » et « DateTime » ; écrivez date.addDays(nombre)
    println("le " + a); //! « + » ne s'applique pas à « string » et « DateTime » ; utilisez l'interpolation
    a.addDays(3); //! « addDays » ne change pas la date, elle en donne une nouvelle ; écrivez : t = t.addDays(...)
    a.daysUntil(a); //! cette expression n'a aucun effet : « daysUntil » donne une valeur
    println(a.addDays("a")); //! argument « n » de « addDays » : « int » attendu, « string » reçu
    println(a.addDays(1.5)); //! « int » attendu, « double » reçu
    println(a.addWeeks(1)); //! « DateTime » n'a pas de méthode « addWeeks »
    println(a.order()); //! « order » est « private »
    println(DateTime.parse(s)); //! « parse » est « private »
    println(s.toDate()); //! une valeur de type « DateTime? » ne peut pas être affichée
    println(s.toDate(1)); //! « toDate » attend 0 argument, 1 reçu
    println(b.year); //! cette valeur de type « DateTime? » peut être null
    println(DAY); //! nom inconnu « DAY »
    [b].sort(); //! « sort » ne sait pas classer des « DateTime? »
    let g = date; //! « date » n'est pas une valeur ; écrivez date(2026, 12, 25) ou date(2026, 12, 25, 20, 30, 0)
    println(a < a.addDays(n) && a.daysUntil(a.addMonths(n)) > 0);
}
