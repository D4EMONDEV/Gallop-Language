using System;
using System.IO;

class Program {
    static void Main(string[] args) {
        long total = 0, longs = 0;
        foreach (string ligne in File.ReadLines(args[0])) {
            string[] bouts = ligne.Split(';');
            total += long.Parse(bouts[1]);
            if (bouts[0].Length > 8) longs++;
        }
        Console.WriteLine($"{total} {longs}");
    }
}
