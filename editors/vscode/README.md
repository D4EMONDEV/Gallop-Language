# Gallop pour VS Code

Pour les fichiers `.gp` :

- les **couleurs**, et quelques morceaux de code tout prêts (`main`, `method`, `class`, `match`, `for`, `test`...) ;
- les **erreurs** soulignées pendant la frappe, les mêmes que `gallop check` ;
- le **survol** : le type d'un nom et le commentaire écrit au-dessus de sa déclaration ;
- les **corrections**, par l'ampoule ou Ctrl+. : l'import qui manque, un nom à préciser, les cas d'un `match`, les méthodes d'une interface, un import inutile à retirer ;
- la **définition** : Ctrl+clic ou F12, aussi dans un autre fichier ;
- les **utilisations** d'un nom dans tout le projet : Maj+F12 ;
- **renommer** partout : F2. Un fichier renommé ou déplacé dans l'explorateur reste importé ;
- la **complétion** : après un point, entre les accolades d'un objet ou d'un `match`, après `import`, et partout ailleurs. Un nom d'un autre
  fichier s'écrit avec son import ;
- les **paramètres** de la méthode que l'on appelle, et les **types** qui ne sont pas écrits, en gris dans le code (réglage `gallop.showTypes`) ;
- le **plan** du fichier, dans la barre latérale ou par Ctrl+Maj+O, et la **recherche** dans tout le projet, par Ctrl+T ;
- **▶ Lancer** au-dessus de `main` et **▶ Tester** au-dessus de chaque test, dans le terminal. ▶ Tester lance tous les
  tests du fichier et de ceux qu'il importe ;
- **Déboguer** : un clic dans la marge y met un point d'arrêt, puis « Déboguer », au-dessus de `main`, ou F5. Le programme s'arrête à cette ligne, on
  avance pas à pas (F10, F11), et chaque variable montre sa valeur, écrite en Gallop. Il s'arrête aussi là où une erreur que rien n'attrape est lancée.
  Sous Windows, cela n'existe pas encore ; tout le reste y marche.

L'extension lance `gallop lsp`, et `gallop debug` pour déboguer. Elle cherche `gallop` dans le `PATH`, puis dans `~/.local/bin` ; le réglage `gallop.path`
en désigne un autre. Tout se passe sur votre ordinateur.

L'installateur de Gallop l'ajoute s'il trouve VS Code. Depuis les sources :

```bash
make install install-vscode
```
