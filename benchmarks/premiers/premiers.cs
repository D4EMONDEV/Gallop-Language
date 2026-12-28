using System;

class Program {
    static void Main() {
        int n = 20000000, compte = 0;
        var premier = new bool[n + 1];
        Array.Fill(premier, true);
        for (int i = 2; i <= n; i++) {
            if (premier[i]) {
                compte++;
                for (long j = (long)i * i; j <= n; j += i) premier[j] = false;
            }
        }
        Console.WriteLine(compte);
    }
}
