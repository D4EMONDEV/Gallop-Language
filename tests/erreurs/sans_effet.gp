// Une ligne qui calcule une valeur sans la garder est toujours un oubli.
method main() {
    let s = " a "; let t = [3, 1]; let x = 2.4;
    s.trim(); //! « trim » ne change pas le texte, elle en donne un nouveau. Solution : écris par exemple « texte = texte.trim() ».
    s.substring(0, 1); //! « substring » ne change pas le texte, elle en donne un nouveau. Solution : écris par exemple « texte = texte.substring(...) ».
    s.split(","); //! « split » donne une valeur, et ne change rien. Solution : garde le résultat, « let x = ... ».
    t.max(); //! « max » donne une valeur, et ne change rien. Solution : garde le résultat, « let x = ... ».
    t.slice(0, 1); //! « slice » donne une valeur, et ne change rien. Solution : garde le résultat, « let x = ... ».
    round(x); //! « round » ne change pas le nombre qu'on lui donne, elle en calcule un autre. Solution : garde le résultat, « x = round(...) ».
    println(t[-1]); //! Il n'y a pas de place -1 : la première est 0. Solution : pour le dernier, écris « t.last() ».
    println(s[-2]); //! Il n'y a pas de place -2 : la première est 0. Solution : pour compter depuis la fin, écris « s[s.length - 2] ».
}
