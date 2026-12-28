using System;
using System.Collections.Generic;
using System.Linq;

class Joueur {
    public string Nom;
    public long Score;
}

class Program {
    static void Main() {
        long x = 42;
        var nombres = new List<long>();
        for (int i = 0; i < 3000000; i++) {
            x = x * 16807 % 2147483647;
            nombres.Add(x);
        }
        nombres.Sort();
        var joueurs = new List<Joueur>();
        for (int i = 0; i < 500000; i++) {
            x = x * 16807 % 2147483647;
            joueurs.Add(new Joueur { Nom = "j", Score = x % 100000 });
        }
        joueurs = joueurs.OrderBy(j => j.Score).ToList();
        Console.WriteLine($"{nombres[0]} {nombres[1500000]} {joueurs[250000].Score}");
    }
}
