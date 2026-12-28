using System;
using System.Collections.Generic;

class Program {
    static void Main() {
        var vus = new Dictionary<long, long>();
        long x = 42;
        for (int i = 0; i < 5000000; i++) {
            x = x * 16807 % 2147483647;
            long cle = x % 1000003;
            vus.TryGetValue(cle, out long n);
            vus[cle] = n + 1;
        }
        long total = 0;
        foreach (var e in vus) total += e.Key * e.Value % 7;
        Console.WriteLine($"{vus.Count} {total}");
    }
}
