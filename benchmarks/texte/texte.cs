using System;
using System.Collections.Generic;
using System.Text;

class Program {
    static void Main() {
        string[] noms = { "cheval", "âne", "poney", "zèbre", "mule", "galop", "trot", "pas" };
        var morceaux = new StringBuilder();
        long x = 42;
        for (int i = 0; i < 2000000; i++) {
            x = x * 16807 % 2147483647;
            morceaux.Append(noms[x % 8]).Append(x % 500).Append(' ');
        }
        string texte = morceaux.ToString();
        var compte = new Dictionary<string, int>();
        foreach (string mot in texte.Trim().Split(' ')) {
            compte.TryGetValue(mot, out int n);
            compte[mot] = n + 1;
        }
        string grand = texte.ToUpper().Replace("CHEVAL", "Cheval");
        Console.WriteLine($"{texte.Length} {compte.Count} {compte.GetValueOrDefault("poney7")} {grand.Split("Cheval").Length}");
    }
}
