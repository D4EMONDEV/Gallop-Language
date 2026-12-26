// Le jour qu'il est, et les mois du budget.
import french;

method(DateTime) aujourdhui() { return now().sansHeure(); }
method(DateTime) DateTime.sansHeure() { return date(year, month, day); }
method(DateTime) DateTime.debutDuMois() { return date(year, month, 1); }
method(string) DateTime.nomDuMois() { return "${capitalized(monthName())} ${year}"; }
