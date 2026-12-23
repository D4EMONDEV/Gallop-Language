// Un programme en trois fichiers : celui-ci, boutique/article.gp et boutique/panier.gp.
import boutique.article;
import boutique.panier;

method main() {
    let selle = Article { nom: "Selle", prix: 120 };
    let brosse = Article { nom: "Brosse", prix: 8 };

    let panier = Panier { };
    panier.ajoute(selle, 1);
    panier.ajoute(brosse, 3);
    println(panier.facture());
}
