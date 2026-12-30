// Un tour écrit un nombre dans une case, puis l'y relit : c'est ce nombre-là qui compte, pas celui qui s'y trouvait avant la boucle.
method remplit(b: int, w: int[], z: int[]) {
    for (let i in 0..<w.length) { z[i] = wrap(b * 3 + 1); z[i] += w[i]; } //! trop_grand_relu.gp:3:59 9223372036854775807 + 1 est trop grand pour un « int ».
}
method main() {
    let w = [0; 40].copy(); let z = [0; 40].copy();
    remplit(3074457345618258602, w, z);
    println(z[39]);
    w[37] = 1;
    remplit(3074457345618258602, w, z);
}
