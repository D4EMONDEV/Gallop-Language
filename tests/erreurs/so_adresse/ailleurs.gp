import so_adresse.loin;

// Ce que so_adresse.gp ne voit pas, ou voit deux fois.
private method(int) cachee(name: string) { return 0; }
method(int) ici(name: string) { return 1; }
method(int) la(name: string) { return if (name == "") plus_loin(name) else 2; }
