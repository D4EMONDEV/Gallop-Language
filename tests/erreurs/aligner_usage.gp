// Le texte d'origine ne change pas, et ces méthodes s'appellent toujours sur une valeur.
let TRAIT = "-".alignLeft(10, '-'); //! Une constante ne peut pas appeler « alignLeft ». Pourquoi : elle est calculée avant de lancer le programme.
method f(s: string, n: int, b: bool, c: char, x: double) {
    s.alignLeft(10); //! « alignLeft » ne change pas le texte, elle en donne un nouveau. Solution : écris par exemple « println(nom.alignLeft(...)) ».
    n.alignRight(10); //! « alignRight » ne change pas le texte, elle en donne un nouveau. Solution : écris par exemple « println(nom.alignRight(...)) ».
    println(s.alignLeft); //! « alignLeft » est une méthode. Solution : pour l'appeler, écris « alignLeft() ».
    println(n.alignLeft); //! « alignLeft » est une méthode. Solution : pour l'appeler, écris « alignLeft() ».
    println(b.alignCenter); //! « alignCenter » est une méthode. Solution : pour l'appeler, écris « alignCenter() ».
    println(n.largeur); //! « int » n'a pas de champs.
    println(s.padLeft(4)); //! « string » n'a pas de méthode « padLeft ». Solution : utilise « alignRight(largeur) ».
    println(s.padStart(4)); //! « string » n'a pas de méthode « padStart ». Solution : utilise « alignRight(largeur) ».
    println(s.padRight(4)); //! « string » n'a pas de méthode « padRight ». Solution : utilise « alignLeft(largeur) ».
    println(s.padEnd(4)); //! « string » n'a pas de méthode « padEnd ». Solution : utilise « alignLeft(largeur) ».
    println(s.center(4)); //! « string » n'a pas de méthode « center ». Solution : utilise « alignCenter(largeur) ».
    println(s.align(4)); //! « string » n'a pas de méthode « align ».
    println(alignLeft(s, 4)); //! Je ne connais pas la méthode « alignLeft ».
    println(-5.alignRight(4)); //! « - » ne s'applique pas à un « string ». Solution : pour un nombre négatif, écris « (-5).alignRight(...) ».
    println(-x.alignCenter(4)); //! « - » ne s'applique pas à un « string ». Solution : pour un nombre négatif, écris « (-5).alignCenter(...) ».
    println(-s.trim()); //! « - » ne s'applique pas à un « string ».
    println(-7.foo()); //! « int » n'a pas de méthode « foo ».
    let largeur: int = n.alignRight(3); //! Pour la variable « largeur », j'attendais un « int », et tu donnes un « string ».
    println(c.alignLeft(3) + x.alignLeft(3) + b.alignLeft(3));
}
