// Le critère de tri vide le tableau qui contient celui que l'on trie.
method main() {
    let t: string[2][] = [["b" + "", "a" + ""]];
    t[0].sortBy(m => { if (t.length > 0) { t.pop(); } return m; }); //! tableau_fixe_disparu.gp:4:5 La place 0 n'existe pas : le tableau est vide.
}
