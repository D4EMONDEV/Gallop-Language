# Mon site

Fait un site web à partir de simples textes, et le montre dans le navigateur pendant que vous écrivez. Écrit en [Gallop](../../README.md).

```bash
gallop run nouveau ~/voyage
gallop run voir ~/voyage
```

La première commande crée un petit site d'exemple. La seconde l'ouvre dans le navigateur : à chaque enregistrement, la page change toute seule.

| Commande | Effet |
|---|---|
| `gallop run nouveau ~/voyage` | crée un premier site dans ce dossier, qui doit être vide ou absent |
| `gallop run voir ~/voyage` | le montre pendant que l'on écrit ; Ctrl+C pour finir |
| `gallop run faire ~/voyage` | écrit le site fini dans `~/voyage/site`, prêt à être mis en ligne |
| `gallop run faire ~/voyage ~/public` | ou dans un autre dossier |
| `gallop run voir ../../docs` | montre la documentation de Gallop elle-même |
| `gallop build` | en fait un programme, `site`, que l'on peut copier où l'on veut : il emporte l'allure des pages et le site d'exemple |
| `gallop build --windows` | de même pour Windows : `site.exe` |

Rien ne quitte l'ordinateur : l'aperçu ne répond qu'à lui. Mettre le site en ligne, c'est copier le dossier fini chez un hébergeur.

## Le dossier

| Fichier | Rôle |
|---|---|
| `index.md` | la première page |
| `journal/index.md` | la première page d'un dossier |
| n'importe quel autre `.md` | une page : `rome.md` devient `rome.html` |
| `site.txt` | les réglages, tous facultatifs |
| `modele.html`, `style.css` | la mise en page et l'allure, pour remplacer celles [qui sont fournies](allure) : copiez l'un de ces fichiers, puis changez-le |
| tout le reste | copié tel quel : images, documents... Ce qui commence par un point est ignoré |

`site.txt` contient une ligne par réglage :

```
titre : Mon voyage
menu : index.md Accueil, journal/index.md Journal, rome.md
couleur : #2e62d6
```

- `menu` : les pages à montrer en haut, avec le nom à leur donner. Sans lui, ce sont celles du dossier et la première de chaque sous-dossier, dans l'ordre alphabétique.
- `logo` : une image du dossier, montrée à côté du nom du site et sur l'onglet du navigateur.
- `langue` : `fr`, sauf si l'on en écrit une autre.
- `dehors` : l'adresse en ligne du dossier, pour les liens vers des fichiers qui n'y sont pas, comme `../examples`.

## Une page

La page « Écrire une page » du site d'exemple montre tout ce que l'on peut écrire : titres, listes, tableaux, code, citations, images. C'est la même écriture que
les `.md` de GitHub.

Une page peut commencer par quelques lignes sur elle-même :

```
---
titre : Rome
date : 2026-12-26
résumé : trois jours à pied
---
```

- `[[pages]]`, seul sur sa ligne, donne la liste des autres pages du dossier, la plus récente d'abord. C'est ainsi que se fait un journal.
- Les liens s'écrivent vers les textes : `[Rome](rome.md)`, ou `[le deuxième jour](rome.md#jour-2)`. Un lien vers une page, une image ou un titre qui n'existe pas
  est signalé avec son fichier et sa ligne, en bas de l'aperçu et par `faire`.
- Le code Gallop, les commandes d'un terminal et les messages d'erreur de Gallop sont en couleurs.
- Dans `modele.html`, `{{titre}}`, `{{site}}`, `{{logo}}`, `{{icone}}`, `{{menu}}`, `{{contenu}}` et `{{sommaire}}` sont remplacés par ce qu'ils disent. Un nom inconnu est laissé tel quel.

`faire` ne remplace qu'un dossier qu'il a lui-même écrit : jamais vos autres fichiers. Le site est préparé à part, puis mis en place une fois complet.
