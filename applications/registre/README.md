# Le registre des paquets

Le site où sont les paquets de Gallop : `gallop add maths` y prend maths, `gallop publish 1.0.0` y envoie une version, et chacun peut y lire la présentation d'un paquet dans son
navigateur. Écrit en [Gallop](../../README.md).

Pour l'essayer sur votre ordinateur :

```bash
gallop run cle Zoé          # donne une clé à Zoé
gallop run servir           # http://localhost:8420
```

Dans un autre terminal, `export GALLOP_REGISTRY=http://localhost:8420` fait parler `gallop` à ce registre-là.

| Fichier | Rôle |
|---|---|
| [main.gp](main.gp) | les commandes |
| [magasin.gp](magasin.gp) | ce qu'il garde : une base SQLite, et les archives à côté |
| [reponses.gp](reponses.gp) | ce qu'il répond à chaque demande |
| [pages.gp](pages.gp), [allure](allure) | les pages pour un navigateur |
| [serveur](serveur) | de quoi l'installer sur un serveur Debian |

Ce qu'est un paquet, son nom, ses fichiers permis, est écrit dans [compiler/archive.gp](../../compiler/archive.gp), que la commande `gallop` utilise aussi. Les adresses de l'API sont au début
de [compiler/registry.gp](../../compiler/registry.gp).

## L'installer sur un serveur

Il faut un serveur Debian ou Ubuntu, où vous pouvez vous servir de `sudo`, et une adresse qui y mène. Les ports 80 et 443 doivent être ouverts.

**1. Depuis votre ordinateur**, dans ce dossier. Le programme est construit, testé, puis déposé dans `~/registre` ; rien d'autre ne change sur le serveur. Votre clé SSH reste chez vous.

```bash
sh serveur/envoie.sh -i ~/.ssh/ma_cle moi@mon-serveur
```

Si l'envoi ne finit pas, votre clé attend son mot de passe, dans une fenêtre de votre bureau. `-o IdentityAgent=none`, juste après `envoie.sh`, le demande dans le terminal.

**2. Sur le serveur** :

```bash
sudo sh ~/registre/installe.sh paquets.exemple.fr
```

Ce script installe Nginx, Certbot et SQLite s'ils manquent, crée le compte `gallop-registre`, qui n'a accès à rien d'autre, et démarre le registre. Il donne ensuite deux commandes : la première
demande un certificat à Let's Encrypt, la seconde relance le script, qui passe alors en `https`. Le certificat se renouvelle tout seul.

**3. Une clé pour vous**, à donner à `gallop login` sur votre ordinateur :

```bash
sudo registre cle Zoé
```

Pour une mise à jour, recommencez les étapes 1 et 2, sans l'adresse. Si la nouvelle version ne démarre pas, le script remet l'ancienne.

## S'en occuper

Sur le serveur :

| Commande | Effet |
|---|---|
| `sudo registre cle Zoé` | donne une clé à Zoé ; la précédente ne marche plus |
| `sudo registre fermer Zoé` | Zoé ne peut plus publier ; ses paquets restent |
| `sudo registre personnes`, `sudo registre paquets` | ce que contient le registre |
| `sudo registre masquer maths 1.0.0` | ne propose plus cette version, sans gêner ceux qui s'en servent ; `montrer` fait l'inverse |
| `sudo registre retirer maths 1.0.0` | efface ses fichiers pour toujours, par exemple si un secret s'y trouve ; à éviter sinon |
| `sudo registre donner maths Max` | maths appartient maintenant à Max |
| `sudo registre verifier` | compare chaque archive à son empreinte |
| `systemctl status gallop-registre`, `journalctl -u gallop-registre` | comment il va, et ce qu'il a fait |

Chaque nuit, une copie va dans `/var/backups/gallop-registre`, avec un mois de bases. Elle est sur le même disque : gardez-en une ailleurs de temps en temps, depuis votre ordinateur.

```bash
rsync -a -e "ssh -i ~/.ssh/ma_cle" moi@mon-serveur:/var/backups/gallop-registre/ ~/sauvegarde-registre/
```

Pour tout remettre sur un serveur neuf, installez-y le registre et déposez cette copie dans `~/sauvegarde-registre`. Puis remplacez le dossier entier, sans mélanger l'ancien et le nouveau :

```bash
sudo systemctl stop gallop-registre
sudo mv /var/lib/gallop-registre /var/lib/gallop-registre.vide
sudo cp -r ~/sauvegarde-registre /var/lib/gallop-registre
sudo chown -R gallop-registre:gallop-registre /var/lib/gallop-registre
sudo chmod 700 /var/lib/gallop-registre
sudo systemctl start gallop-registre
sudo registre verifier
```

## Changer d'adresse

L'adresse que connaît `gallop` est écrite une seule fois, au début de [compiler/registry.gp](../../compiler/registry.gp). Les projets ne la contiennent pas : ils n'ont rien à changer.

1. Faites mener la nouvelle adresse au serveur, puis donnez les deux au script, la nouvelle d'abord : `sudo sh ~/registre/installe.sh nouvelle.exemple.fr ancienne.exemple.fr`.
2. Relancez la commande `certbot` avec un `-d` pour chacune, puis le script.
3. Changez `PLACE` dans `registry.gp` et les liens de `docs/`, et publiez une nouvelle version de Gallop.

Gardez l'ancienne adresse aussi longtemps que possible : les versions de Gallop déjà installées ne connaissent qu'elle.
