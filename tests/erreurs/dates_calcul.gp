// Les dates se décalent et se mesurent avec des méthodes, et se comparent entre elles.
method f(a: DateTime, b: DateTime?, n: int, s: string) {
    println(a < b); //! « < » ne marche pas avec null, et cette valeur de type « DateTime? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    println(a < n); //! « < » ne s'applique pas à un « DateTime » et un « int ».
    println(a - a); //! « - » ne s'applique pas à un « DateTime » et un « DateTime ». Solution : écris « début.daysUntil(fin) ».
    println(a + 3); //! « + » ne s'applique pas à un « DateTime » et un « int ». Solution : écris « date.addDays(nombre) ».
    println(3 + a); //! « + » ne s'applique pas à un « int » et un « DateTime ». Solution : écris « date.addDays(nombre) ».
    println("le " + a); //! « + » ne s'applique pas à un « string » et un « DateTime ». Solution : mets la valeur dans le texte, « "${...}" ».
    a.addDays(3); //! « addDays » ne change pas la date, elle en donne une nouvelle. Solution : écris « t = t.addDays(...) ».
    a.daysUntil(a); //! Cette ligne ne fait rien : « daysUntil » donne une valeur, et personne ne s'en sert.
    println(a.addDays("a")); //! Pour l'argument « n » de « addDays », j'attendais un « int », et tu donnes un « string ».
    println(a.addDays(1.5)); //! Pour l'argument « n » de « addDays », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    println(a.addWeeks(1)); //! « DateTime » n'a pas de méthode « addWeeks ».
    println(a.order()); //! « order » est « private » : seules les méthodes de « DateTime » peuvent s'en servir.
    println(DateTime.parse(s)); //! « parse » est « private » : seules les méthodes de « DateTime » peuvent s'en servir.
    println(s.toDate()); //! Je ne sais pas afficher un « DateTime? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ».
    println(s.toDate(1)); //! « toDate » attend 0 argument, et tu en donnes 1.
    println(b.year); //! Cette valeur, de type « DateTime? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(DAY); //! Je ne connais pas le nom « DAY ».
    [b].sort(); //! « sort » ne sait pas classer des « DateTime? ». Solution : donne un critère, « sortBy(x => ...) ».
    let g = date; //! « date » n'est pas une valeur. Solution : écris « date(2026, 12, 25) », ou « date(2026, 12, 25, 20, 30, 0) ».
    println(a < a.addDays(n) && a.daysUntil(a.addMonths(n)) > 0);
}
