// Le texte d'origine ne change pas, et ces méthodes s'appellent toujours sur une valeur.
let TRAIT = "-".alignLeft(10, '-'); //! elle ne peut pas appeler « alignLeft »
method f(s: string, n: int, b: bool, c: char, x: double) {
    s.alignLeft(10); //! « alignLeft » ne change pas le texte, elle en donne un nouveau ; écrivez par exemple : println(nom.alignLeft(...))
    n.alignRight(10); //! « alignRight » ne change pas le texte, elle en donne un nouveau
    println(s.alignLeft); //! « alignLeft » est une méthode ; pour l'appeler, écrivez alignLeft()
    println(n.alignLeft); //! « alignLeft » est une méthode ; pour l'appeler, écrivez alignLeft()
    println(b.alignCenter); //! « alignCenter » est une méthode
    println(n.largeur); //! « int » n'a pas de champs
    println(s.padLeft(4)); //! « string » n'a pas de méthode « padLeft » ; utilisez alignRight(largeur)
    println(s.padStart(4)); //! « string » n'a pas de méthode « padStart » ; utilisez alignRight(largeur)
    println(s.padRight(4)); //! « string » n'a pas de méthode « padRight » ; utilisez alignLeft(largeur)
    println(s.padEnd(4)); //! « string » n'a pas de méthode « padEnd » ; utilisez alignLeft(largeur)
    println(s.center(4)); //! « string » n'a pas de méthode « center » ; utilisez alignCenter(largeur)
    println(s.align(4)); //! « string » n'a pas de méthode « align »
    println(alignLeft(s, 4)); //! méthode inconnue « alignLeft »
    println(-5.alignRight(4)); //! « - » ne s'applique pas à « string » ; pour un nombre négatif : (-5).alignRight(...)
    println(-x.alignCenter(4)); //! « - » ne s'applique pas à « string » ; pour un nombre négatif : (-5).alignCenter(...)
    println(-s.trim()); //! « - » ne s'applique pas à « string »
    println(-7.foo()); //! « int » n'a pas de méthode « foo »
    let largeur: int = n.alignRight(3); //! « int » attendu, « string » reçu
    println(c.alignLeft(3) + x.alignLeft(3) + b.alignLeft(3));
}
