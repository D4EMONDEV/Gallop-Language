// Où est le soleil dans le ciel, à cet endroit, ce jour-là et à cette heure. C'est juste à une ou deux minutes près.

struct Ville { nom: string; latitude: double; longitude: double; }

// Elles ont toutes la même heure.
method(Ville[]) villes() {
    return [
        Ville { nom: "Lille", latitude: 50.63, longitude: 3.06 }, Ville { nom: "Bruxelles", latitude: 50.85, longitude: 4.35 }, Ville { nom: "Paris", latitude: 48.86, longitude: 2.35 },
        Ville { nom: "Strasbourg", latitude: 48.57, longitude: 7.75 }, Ville { nom: "Brest", latitude: 48.39, longitude: -4.49 }, Ville { nom: "Nantes", latitude: 47.22, longitude: -1.55 },
        Ville { nom: "Genève", latitude: 46.20, longitude: 6.14 }, Ville { nom: "Lyon", latitude: 45.76, longitude: 4.84 }, Ville { nom: "Bordeaux", latitude: 44.84, longitude: -0.58 },
        Ville { nom: "Toulouse", latitude: 43.60, longitude: 1.44 }, Ville { nom: "Marseille", latitude: 43.30, longitude: 5.37 }, Ville { nom: "Ajaccio", latitude: 41.92, longitude: 8.74 }
    ];
}
method(Ville) villeDe(nom: string) { return villes().find(v => v.nom == nom) ?? villes()[2]; }

struct Soleil {
    hauteur: double;            // en degrés au-dessus de l'horizon ; négative la nuit
    cap: double;                // en degrés depuis le nord, dans le sens d'une montre : 90 à l'est, 180 au sud
}

private method(double) enTour(degres: double) { return degres * PI / 180; }

// L'heure d'été, du dernier dimanche de mars au dernier dimanche d'octobre.
method(bool) estEnEte(t: DateTime) {
    let dernierDimanche = (mois: int) => { let fin = date(t.year, mois, 31); return fin.addDays(-(fin.weekday % 7)); };
    return t >= dernierDimanche(3).addHours(2) && t < dernierDimanche(10).addHours(3);
}

method(Soleil) soleilDe(ville: Ville, t: DateTime) {
    let jour = date(t.year, 1, 1).daysUntil(t) + 1;
    let b = 2 * PI * (jour - 81) / 364;
    let ecart = 9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b);           // la Terre ne tourne pas régulièrement autour du soleil, en minutes
    let penche = enTour(23.45) * sin(2 * PI * (284 + jour) / 365);
    let heure = t.hour + t.minute / 60.0 + t.second / 3600.0 - (if (estEnEte(t)) 2 else 1) + ville.longitude / 15 + ecart / 60;
    let angle = enTour(15 * (heure - 12));
    let la = enTour(ville.latitude);
    let hauteur = asin(sin(la) * sin(penche) + cos(la) * cos(penche) * cos(angle));
    let cap = atan2(sin(angle), cos(angle) * sin(la) - tan(penche) * cos(la)) * 180 / PI + 180;
    return Soleil { hauteur: hauteur * 180 / PI, cap: cap };
}

// La première minute de ce jour où le soleil est levé, puis la dernière.
method(DateTime[]) leverEtCoucher(ville: Ville, jour: DateTime) {
    let debut = date(jour.year, jour.month, jour.day);
    // Au bord de l'horizon, l'air le montre un peu plus haut qu'il n'est.
    let leve = (0..<1440).filter(m => soleilDe(ville, debut.addMinutes(m)).hauteur > -0.83);
    return [debut.addMinutes(leve[0]), debut.addMinutes(leve.last())];
}

private method(double) asin(x: double) { return atan2(x, sqrt(max(0, 1 - x * x))); }
