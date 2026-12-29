// Le registre des paquets de Gallop. Dans ce dossier :
//
//     gallop run cle Zoé               donne à Zoé une clé pour publier
//     gallop run servir                répond à la commande gallop et aux navigateurs, sur http://localhost:8420
//
// Ce qu'il garde est dans le dossier que nomme REGISTRE_DONNEES, ou « donnees » ici même. Voir README.md pour l'installer sur un serveur.
import commands;
import french;
import magasin;
import reponses;
import website;

private let PORT = 8420;

method(int) main(args: string[]) {
    let app = Commands("Le registre des paquets de Gallop");
    app.command("servir", "répond aux demandes, jusqu'à ce qu'on l'arrête", a => servir());
    app.command("cle NOM", "donne une clé à cette personne ; l'ancienne ne marche plus", a => {
        println("La clé de ${a.text("NOM")}, à lui donner par un moyen sûr. Elle ne sera plus jamais affichée :\n\n    ${ouvre().nouvelleCle(a.text("NOM"))}\n");
        println("Cette personne lance « gallop login », puis la colle.");
        return 0;
    });
    app.command("fermer NOM", "cette personne ne peut plus publier ; ses paquets restent", a =>
        dis(ouvre().fermeCle(a.text("NOM")), "${a.text("NOM")} ne peut plus publier", "personne de ce nom n'a de clé"));
    app.command("personnes", "ceux qui publient", a => {
        for (let m in ouvre().membres()) { println("${m.nom} : ${count(m.paquets, "paquet")}${if (m.cles == 0) ", sans clé" else ""}"); }
        return 0;
    });
    app.command("paquets", "tous les paquets et leurs versions", a => paquets());
    app.command("masquer PAQUET VERSION", "ne propose plus cette version, sans gêner ceux qui s'en servent", a => change(a, Etat.Masquee, "n'est plus proposée"));
    app.command("montrer PAQUET VERSION", "la propose de nouveau", a => change(a, Etat.Visible, "est de nouveau proposée"));
    app.command("retirer PAQUET VERSION", "efface ses fichiers pour toujours ; les projets qui s'en servent ne la trouveront plus", a => {
        let titre = "${a.text("PAQUET")} ${a.text("VERSION")}";
        let reponse = readLine("Effacer ${titre} pour toujours ? Écrivez « ${titre} » pour le confirmer : ");
        return if (reponse == titre) change(a, Etat.Retiree, "est effacée") else dis(false, "", "rien n'a été effacé");
    });
    app.command("donner PAQUET NOM", "ce paquet appartient maintenant à cette personne", a => {
        ouvre().donne(a.text("PAQUET"), a.text("NOM"));
        return dis(true, "${a.text("PAQUET")} appartient à ${a.text("NOM")}", "");
    });
    app.command("copier DOSSIER", "copie tout ce que garde le registre dans ce dossier, même pendant qu'il sert", a =>
        dis(true, "copie faite ; ${count(ouvre().copie(a.text("DOSSIER")), "nouvelle archive")}", ""));
    app.command("verifier", "relit chaque archive et la compare à son empreinte", a => {
        let abimees = ouvre().abimees();
        return dis(abimees.length == 0, "toutes les archives sont intactes", "archives abîmées ou absentes : ${abimees.join(", ")}");
    });
    try { return app.run(args); } catch (e: WebError) { return dis(false, "", e.message); }
}

private method(int) dis(estFait: bool, fait: string, sinon: string) {
    if (estFait) { println(fait); return 0; }
    eprintln(sinon);
    return 1;
}

private method(Magasin) ouvre() { return Magasin(getEnv("REGISTRE_DONNEES") ?? "donnees"); }

private method(int) change(a: Arguments, etat: Etat, fait: string) {
    let titre = "${a.text("PAQUET")} ${a.text("VERSION")}";
    return dis(ouvre().change(a.text("PAQUET"), a.text("VERSION"), etat), "${titre} ${fait}", "${titre} n'est pas dans le registre");
}

private method(int) paquets() {
    let m = ouvre();
    let tous = m.catalogue();
    for (let p in tous) { println("${p.paquet} (${p.auteur}) : ${m.versionsDe(p.paquet).map(v => if (v.etat == Etat.Visible) v.version else "${v.version} masquée").join(", ")}"); }
    return dis(tous.length > 0, "${count(tous.length, "paquet")}", "aucun paquet");
}

// N'écoute que cet ordinateur : c'est Nginx qui parle au reste du monde, en https.
private method(int) servir() {
    let m = ouvre();
    let port = (getEnv("REGISTRE_PORT") ?? "").toInt() ?? PORT;
    eprintln("registre prêt sur http://localhost:${port}, avec ${count(m.catalogue().length, "paquet")}");
    try { let site = leSite(m);
        serve("127.0.0.1", port, r => site.answer(r)); } catch (e: NetworkError) { return dis(false, "", e.message); }
    return 0;
}
