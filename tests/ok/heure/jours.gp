let JOURS: string[7] = ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"];

method(string) nomDuJour(t: DateTime) { return JOURS[t.weekday - 1]; }
