using System;
using System.Linq;

class Program {
    static void Main() {
        var nombres = Enumerable.Range(1, 1000000).Select(x => (long)x).ToList();
        long total = 0;
        for (long tour = 1; tour <= 20; tour++) {
            total += nombres.Select(x => x * tour % 1000).Where(x => x % 3 == 0).Select(x => x + 1).Sum();
        }
        Console.WriteLine(total);
    }
}
