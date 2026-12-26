// Le même rôle que ../pousse.gp pour un programme Windows : c'est pousse.c, à côté, qui parle à Windows. Une ligne demande, une autre répond.
private class Lien { static var vers: Connection? = null; }

private method(string) demande(mots: string) {
    let c = Lien.vers ?? connect("127.0.0.1", (getEnv("POUSSE") ?? "").toInt()!);
    Lien.vers = c;
    c.write(mots + "\n");
    return c.readLine() ?? "";
}

method pousse_touche(rang: int, touche: int, enfonce: bool, repete: bool) { demande("touche ${rang} ${touche} ${if (enfonce) 1 else 0} ${if (repete) 1 else 0}"); }
method pousse_texte(rang: int, texte: string) { demande("texte ${rang} ${texte}"); }
method pousse_souris(rang: int, x: double, y: double) { demande("souris ${rang} ${floor(x)} ${floor(y)}"); }
method pousse_bouton(rang: int, bouton: int, enfonce: bool, x: double, y: double) {
    demande("bouton ${rang} ${bouton} ${if (enfonce) 1 else 0} ${floor(x)} ${floor(y)}");
}
// Le énième clic de suite au même endroit : Windows ne les compte pas pour nous.
method pousse_clic(rang: int, nombre: int, x: double, y: double) {
    for (let i in 1..nombre) { pousse_bouton(rang, 1, true, x, y); pousse_bouton(rang, 1, false, x, y); }
}
method pousse_molette(rang: int, y: double) { demande("molette ${rang} ${int(y * 120)}"); }
method poste(rang: int, message: int, a: int, b: int) { demande("poste ${rang} ${message} ${a} ${b}"); }
method pousse_autre(rang: int, type: int) { demande("autre ${rang} ${type}"); }
method change_taille(rang: int, largeur: int, hauteur: int) { demande("taille ${rang} ${largeur} ${hauteur}"); }
method(string) titre(rang: int) { return demande("titre ${rang}"); }
method(bool) est_plein(rang: int) { return demande("plein ${rang}") == "1"; }
method(int) ecran(rang: int, x: int, y: int) { return demande("ecran ${rang} ${x} ${y}").toInt() ?? -1; }
method(string) copie() { return demande("copie 0").replace("|", "\n"); }
method colle(texte: string) { demande("colle 0 ${texte.replace("\r", "").replace("\n", "|")}"); }
method frappe(touche: int) { pousse_touche(0, touche, true, false); pousse_touche(0, touche, false, false); }
method clique(x: double, y: double) { pousse_bouton(0, 1, true, x, y); pousse_bouton(0, 1, false, x, y); }
