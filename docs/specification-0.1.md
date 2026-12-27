# GALLOP — Spécification du langage

> Voici le texte de départ de Gallop, gardé tel qu'il a été écrit le 22 décembre 2026. Tout ce qu'il annonce existe aujourd'hui, et ce qu'il laisse ouvert est tranché : voir
> [Depuis la spécification](decisions.md#depuis-la-spécification). Pour savoir ce que fait Gallop maintenant, c'est la [référence](decisions.md) qu'il faut lire.

**Version :** 0.1  
**Date :** 22 décembre 2026  
**Extension des fichiers :** `.gp`  
**Langage d'implémentation initial :** C

---

## 1. Présentation générale

Gallop est un langage de programmation compilé dont les objectifs principaux sont la performance, la simplicité syntaxique et la gestion automatique des ressources.

Gallop doit permettre de développer des applications classiques, des logiciels système, des moteurs de jeux vidéo et, à terme, des applications liées à l'intelligence artificielle.

Le langage sera initialement développé en C. Un objectif à long terme est de rendre Gallop capable de compiler son propre code (self-hosting).

### 1.1 Philosophie

Les principes fondamentaux de Gallop sont :

- Gestion automatique de la mémoire.
- Syntaxe explicite et cohérente.
- Typage statique.
- Programmation orientée méthodes.
- Compilation native.
- Contrôle des performances.
- Réduction des manipulations manuelles de mémoire.

---

## 2. Déclaration des méthodes

Gallop utilise le mot-clé `method` pour déclarer une méthode.

### 2.1 Syntaxe

La syntaxe générale est :

```gallop
method(TYPE) methodName(parameters) {
    // Instructions
}
```

Exemple :

```gallop
method(int) addition(a: int, b: int) {
    return a + b;
}
```

### 2.2 Type de retour

Le type de retour est indiqué immédiatement après `method`, entre parenthèses.

Exemples :

```gallop
method(int) getAge() {
    return 18;
}

method(string) getName() {
    return "Gallop";
}

method(bool) isAlive() {
    return true;
}
```

### 2.3 Méthodes sans retour

Une méthode ne retournant aucune valeur peut être déclarée sans préciser son type.

Les deux déclarations suivantes sont équivalentes :

```gallop
method(void) sayHello() {
    printf("Hello!");
}
```

```gallop
method sayHello() {
    printf("Hello!");
}
```

L'absence de type de retour équivaut donc à `void`.

### 2.4 Paramètres

Les paramètres utilisent la syntaxe :

```gallop
name: type
```

Exemple :

```gallop
method(int) multiply(a: int, b: int) {
    return a * b;
}
```

### 2.5 Surcharge des méthodes

Gallop autorise la surcharge des méthodes.

Plusieurs méthodes peuvent posséder le même nom si leurs signatures de paramètres sont différentes.

Exemple :

```gallop
method(int) addition(a: int, b: int) {
    return a + b;
}

method(float) addition(a: float, b: float) {
    return a + b;
}
```

Le compilateur détermine quelle méthode appeler en fonction des types et du nombre de paramètres.

Le type de retour seul ne permet pas de différencier deux surcharges.

---

## 3. Point d'entrée du programme

Tout programme exécutable Gallop possède un point d'entrée nommé `main`.

Exemple :

```gallop
method(void) main() {
    printf("Hello, Gallop!");
}
```

La déclaration suivante est également valide :

```gallop
method main() {
    printf("Hello, Gallop!");
}
```

`main` constitue le point de départ de l'exécution du programme.

---

## 4. Variables et types

Gallop prévoit deux déclarations de variables :

- `let` : variable immuable.
- `var` : variable mutable.

Exemple :

```gallop
let name = "Gallop";
var age = 18;

age = 19;
```

Le langage utilisera un système de typage statique avec inférence de types envisagée.

Les types primitifs prévus comprennent :

- `int`
- `float`
- `double`
- `bool`
- `string`
- `void`

La liste définitive des types numériques et leurs tailles reste à établir.

---

## 5. Interpolation des chaînes de caractères

Gallop utilise `${expression}` pour intégrer une expression dans une chaîne de caractères.

Exemple :

```gallop
method(int) addition(a: int, b: int) {
    return a + b;
}

method main() {
    printf("Resultat : ${addition(10, 5)}");
}
```

Le compilateur doit reconnaître et évaluer les expressions contenues dans `${...}`.

Cette syntaxe doit fonctionner avec les variables, les appels de méthodes et les expressions compatibles.

---

## 6. Classes (class)

Gallop prévoit un système de classes permettant de regrouper des propriétés et des méthodes.

Exemple envisagé :

```gallop
class Player {
    let name: string;
    var health: int;

    method takeDamage(amount: int) {
        health -= amount;
    }
}
```

Les classes seront des objets à identité propre.

Leur gestion mémoire reposera sur le système de références de Gallop.

Les constructeurs, destructeurs, règles de visibilité et mécanismes d'héritage restent à spécifier.

---

## 7. Structures (struct)

Gallop intégrera les structures avec le mot-clé `struct`.

Les structures serviront principalement à regrouper des données.

Exemple :

```gallop
struct Vector2 {
    x: float;
    y: float;
}
```

Utilisation envisagée :

```gallop
method main() {
    let position = Vector2 {
        x: 10.0,
        y: 20.0
    };

    printf("X: ${position.x}");
    printf("Y: ${position.y}");
}
```

### 7.1 Différence entre class et struct

La distinction proposée est :

- `class` : objet avec identité propre, manipulé par référence.
- `struct` : valeur contenant ses propres données, avec sémantique de copie.

Les structures ne nécessiteront donc pas systématiquement d'allocation dynamique.

Cette distinction est particulièrement importante pour les applications performantes, les moteurs de jeux vidéo et les logiciels système.

Les règles exactes de copie, d'affectation et de passage en paramètres restent à définir.

---

## 8. Gestion de la mémoire

Gallop utilisera principalement le **Reference Counting** pour la gestion automatique de la mémoire.

L'objectif est de supprimer autant que possible la nécessité de gérer manuellement les allocations et libérations mémoire.

Principes prévus :

- Comptage automatique des références.
- Incrémentation lors de la création de nouvelles références fortes.
- Décrémentation lorsque les références sont libérées.
- Libération automatique lorsque le compteur atteint zéro.
- Gestion automatique des références locales.
- Possibilité de références faibles (Weak References).

La gestion des références circulaires devra être prise en charge par un mécanisme à définir.

Le comportement mémoire des classes, structures, chaînes et collections devra être spécifié précisément.

---

## 9. Fonctionnalités prévues

Les fonctionnalités suivantes sont envisagées :

| Fonctionnalité | Mot-clé |
|---|---|
| Classes | `class` |
| Structures | `struct` |
| Interfaces | `interface` |
| Énumérations | `enum` |
| Exceptions | `exception` |
| Héritage | `extends` |
| Interfaces implémentées | `implements` |
| Méthodes redéfinies | `override` |
| Méthodes abstraites | `abstract` |
| Membres statiques | `static` |
| Visibilité | `public`, `private`, `protected` |
| Gestion des exceptions | `try`, `catch`, `finally`, `throw` |
| Correspondance de motifs | `match` |
| Importation de modules | `import` |

Ces fonctionnalités sont prévues pour la conception future et ne sont pas encore toutes officiellement spécifiées.

---

## 10. Compilation et développement

La première implémentation du compilateur Gallop sera écrite en C.

Les grandes étapes techniques envisagées sont :

1. Lexer : analyse lexicale du code source.
2. Parser : analyse syntaxique.
3. AST : construction de l'arbre syntaxique abstrait.
4. Type Checker : vérification des types.
5. Analyse sémantique.
6. Génération de code natif.
7. Runtime Gallop : gestion mémoire et fonctionnalités d'exécution.

L'architecture devra permettre de faire évoluer le compilateur sans devoir réécrire entièrement le langage.

---

## 11. Objectifs à long terme

Gallop vise notamment :

- La compilation native.
- L'autonomie de son compilateur (self-hosting).
- La création d'applications performantes.
- Le développement de moteurs et de jeux vidéo.
- La programmation système.
- Une éventuelle utilisation dans le développement d'un système d'exploitation.
- Des fonctionnalités adaptées aux workflows de développement assistés par intelligence artificielle.

---

**Fin de la spécification Gallop 0.1 — Document évolutif.**
