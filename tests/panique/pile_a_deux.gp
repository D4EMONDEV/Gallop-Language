// « fini » s'appelle aussi elle-même, mais finit : ce n'est pas elle que l'on montre, même si la pile garde des traces de ses appels.
method(int) fini(n: int) { return if (n == 0) 0 else fini(n - 1) + n; }
class Page {
    let nom: string;
    method(int) lignes(n: int) {
        if (n % 3 == 0) { return verso(n + 1) + 1; }
        return lignes(n + 1 + fini(50) * 0) + 1; //! pile_a_deux.gp:7:16 « lignes » s'appelle elle-même trop de fois : il n'y a plus de place pour un appel de plus.
    }
    method(int) verso(n: int) { let t = nom + "${fini(50)}"; return lignes(n) + t.length; }
}
method main() { println(Page { nom: "un" }.lignes(3)); }
