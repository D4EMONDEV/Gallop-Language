// Chaque fichier importe lui-même ce qu'il utilise.
import boutique.article;

class Panier {
    let lignes: Ligne[] = [];

    method ajoute(article: Article, quantite: int) {
        lignes.push(Ligne { article: article, quantite: quantite });
    }

    method(string) facture() {
        var total = 0;
        let texte = lignes.map(l => "${l.quantite} x ${l.article.nom} : ${euros(prix(l))}");
        for (let l in lignes) { total += prix(l); }
        texte.push("Total : ${euros(total)}");
        return texte.join("\n");
    }
}

// « private » : ces déclarations ne servent que dans ce fichier.
private struct Ligne {
    article: Article;
    quantite: int;
}

private method(int) prix(l: Ligne) { return l.article.prix * l.quantite; }
