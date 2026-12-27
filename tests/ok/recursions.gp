// Les appels récursifs que le compilateur change en boucles, ou recopie : la réponse ne doit jamais en dépendre.

class Noeud { let valeur: int; let gauche: Noeud?; let droite: Noeud?; }
class Maillon { var valeur: int; var suite: Maillon?; }
enum Calcul { Nombre(n: int), Somme(a: Calcul, b: Calcul), Fois(a: Calcul, b: Calcul), Oppose(a: Calcul) }
exception Impossible { valeur: int; }

method(int) fib(n: int) { return if (n < 2) n else fib(n - 1) + fib(n - 2); }
method(int) trib(n: int) { return if (n < 3) n else trib(n - 1) + trib(n - 2) + trib(n - 3); }
method(int) quatre(n: int) { if (n < 1) { return 1; } return quatre(n - 1) + quatre(n - 2) + 3 + quatre(n - 3) + quatre(n - 5); }
method(int) ackermann(m: int, n: int) { if (m == 0) { return n + 1; } if (n == 0) { return ackermann(m - 1, 1); } return ackermann(m - 1, ackermann(m, n - 1)); }
method(int) tak(x: int, y: int, z: int) { if (y >= x) { return z; } return tak(tak(x - 1, y, z), tak(y - 1, z, x), tak(z - 1, x, y)); }
method(int) hanoi(n: int, de: int, vers: int, par: int) { if (n == 0) { return 0; } return hanoi(n - 1, de, par, vers) + de * 10 + vers + hanoi(n - 1, par, vers, de); }
method(int) chemins(x: int, y: int) { if (x == 0 || y == 0) { return 1; } return chemins(x - 1, y) + chemins(x, y - 1); }
method(int) monnaie(reste: int, pieces: int[], k: int) {
    if (reste == 0) { return 1; }
    if (reste < 0 || k == pieces.length) { return 0; }
    return monnaie(reste - pieces[k], pieces, k) + monnaie(reste, pieces, k + 1);
}
method(int) mc91(n: int) { return if (n > 100) n - 10 else mc91(mc91(n + 11)); }

// Ce qu'il faut ajouter sert aussi quand il n'y a pas d'appel.
method(int) partout(n: int, a: int, b: int) { let v = a + b; let r = if (n > 0) partout(n - 1, b, a + n) else 0; return r + v; }
method(int) deuxFins(n: int, a: int) { let v = a + n; let r = if (n % 3 == 0) deuxFins(n - 1, a + 1) else if (n > 1) deuxFins(n - 2, a - 1) else 7; return v + r; }
method(int) melange(n: int, a: int) { let v = a * 3 + n; if (n <= 0) { return v; } let r = melange(n - 2, a) + v; return if (n % 2 == 0) r else melange(n - 3, r % 10) + v; }
// La réponse immédiate donne une autre valeur au paramètre recopié.
method(int) borne(n: int) { var x = n; if (x < 0) { x = 1000; return x; } return borne(x - 7) + x; }
method(int) borne2(n: int) { var x = n; if (x < 0) { x = 1000; return x + n; } x += borne2(x - 7); return x * 2; }
method(int) position(t: int[], de: int, a: int, x: int) { if (de >= a) { return -de - 1; } let m = (de + a) / 2; if (t[m] == x) { return m; } return if (t[m] < x) position(t, m + 1, a, x) else position(t, de, m, x); }
method(int) adresse(n: int, pas: int) { if (n == 0) { return pas * 8 + n; } return adresse(n - 1, pas + n) + adresse(n / 2, pas) + pas * 8; }

// La somme sert, ou change, entre l'appel et l'addition de son résultat ; et cette addition ne se fait pas toujours.
method(int) lue(n: int, a: int) { if (n <= 0) { return a; } var s = a * 3; let r = lue(n - 1, a + 1); let t = s * 2; s += r; return lue(n - 2, a) + s + t; }
method(int) relue(n: int) { if (n < 2) { return n; } var s = n; let r = relue(n - 1); let t = s ^ 5; s += r; return relue(n - 2) + (s ^ t); }
method(int) parfois(n: int, a: int) { if (n <= 0) { return a; } var s = a; let r = parfois(n - 1, a + 1); if (n % 2 == 0) { s += r; } return parfois(n - 2, a) + s; }
method(int) change(n: int) { if (n < 2) { return n; } var s = 1; let r = change(n - 1); s = n * 2; s += r; return change(n - 2) + s; }

// L'ordre des appels se voit : chacun écrit dans le même tableau.
method(int) trace(n: int, t: int[]) { if (n <= 0) { t.push(n); return 1; } t.push(n * 10); let a = trace(n - 1, t); t.push(n * 10 + 1); return a + trace(n - 2, t); }
method parcours(a: Noeud?, t: int[]) { if (a == null) { return; } parcours(a.gauche, t); t.push(a.valeur); parcours(a.droite, t); }
method permute(t: int[], k: int, vus: string[]) {
    if (k == t.length) { vus.push(t.map(x => "${x}").join("")); return; }
    for (let i in k..<t.length) { let x = t[k]; t[k] = t[i]; t[i] = x; permute(t, k + 1, vus); t[i] = t[k]; t[k] = x; }
}

// Entre nombres à virgule, l'ordre des additions change le résultat.
method(double) harmonique(n: int) { return if (n == 0) 0.0 else harmonique(n - 1) + 1.0 / n; }
method(double) fibr(x: double) { return if (x < 2.0) x * 0.1 else fibr(x - 1.0) + fibr(x - 2.0); }

method(bool) pair(n: int) { return if (n == 0) true else impair(n - 1); }
method(bool) impair(n: int) { return if (n == 0) false else pair(n - 1); }
method(string) lettres(n: int) { return if (n == 0) "" else lettres(n / 2) + (if (n % 2 == 0) "a" else "b"); }
method(int) refuse(n: int) { if (n == 13) { throw Impossible { valeur: n }; } return if (n <= 0) 1 else refuse(n - 1) + refuse(n - 2); }

method(Noeud?) arbre(n: int, v: int) { return if (n == 0) null else Noeud { valeur: v, gauche: arbre(n - 1, v * 2), droite: arbre(n - 1, v * 2 + 1) }; }
method(int) somme(a: Noeud?) { return if (a == null) 0 else a.valeur + somme(a.gauche) + somme(a.droite); }
method(int) hauteur(a: Noeud?) { return if (a == null) 0 else 1 + max(hauteur(a.gauche), hauteur(a.droite)); }
method(Maillon?) chaine(n: int) { return if (n == 0) null else Maillon { valeur: n, suite: chaine(n - 1) }; }
method(int) longueur(m: Maillon?) { return if (m == null) 0 else 1 + longueur(m.suite); }
method(Calcul) formule(n: int) {
    if (n <= 0) { return Calcul.Nombre(2 - n); }
    return if (n % 3 == 0) Calcul.Fois(formule(n - 1), Calcul.Oppose(formule(n - 3))) else Calcul.Somme(formule(n - 1), formule(n - 2));
}
method(int) valeur(c: Calcul) { return match (c) { Nombre(n) => n; Somme(a, b) => valeur(a) + valeur(b); Fois(a, b) => valeur(a) * valeur(b) % 1009; Oppose(a) => -valeur(a); }; }

// Une erreur arrive pendant que l'objet se remplit : sa place et ce qu'il contenait déjà sont rendus.
method(Noeud) fragile(n: int, faute: int) {
    if (n == faute) { throw Impossible { valeur: n }; }
    return Noeud { valeur: n, gauche: if (n > 0) fragile(n - 1, faute) else null, droite: if (n > 1) fragile(n - 2, faute) else null };
}
method(Maillon?) coupe(n: int) { return if (n < 0) null else Maillon { valeur: n, suite: coupe(n - 1) ?? return null }; }
class Suivi { let nom: string; let suite: Suivi?; destructor() { println("fin de ${nom}"); } }
method(Suivi?) suivi(n: int, faute: int) {
    if (n == faute) { throw Impossible { valeur: n }; }
    return if (n == 0) null else Suivi { nom: "s${n}", suite: suivi(n - 1, faute) };
}

method main() {
    println("${fib(20)} ${trib(16)} ${quatre(14)} ${ackermann(2, 9)} ${ackermann(3, 4)} ${tak(12, 8, 3)} ${hanoi(9, 1, 3, 2)}");
    println("${chemins(7, 8)} ${monnaie(100, [50, 25, 10, 5, 1].copy(), 0)} ${mc91(5)} ${mc91(150)}");
    for (let n in [0, 1, 2, 5, 12, 13, 2500]) { println("${n} : ${partout(n, 3, 4)} ${deuxFins(n, 5)} ${borne(n)} ${borne2(n % 100)} ${pair(n)}"); }
    println("${melange(20, 2)} ${melange(21, 3)} ${adresse(9, 2)}");
    for (let n in [1, 2, 5, 9, 14]) { println("${n} : ${lue(n, 2)} ${relue(n)} ${parfois(n, 2)} ${change(n)}"); }
    let t: int[] = []; for (let i in 0..<50) { t.push(i * 3); }
    println("${position(t, 0, 50, 72)} ${position(t, 0, 50, 73)} ${position(t, 0, 50, -1)} ${position(t, 0, 50, 999)}");
    let vus: int[] = []; let combien = trace(5, vus); println("${combien} ${vus}");
    let ordre: int[] = []; parcours(arbre(4, 1), ordre); println(ordre);
    let mots: string[] = []; permute([1, 2, 3, 4].copy(), 0, mots); println(mots.join(" "));
    println("${harmonique(3000)} ${fibr(15.5)} ${lettres(1000)}");
    for (let n in [12, 13, 20]) { try { println(refuse(n)); } catch (e: Impossible) { println("impossible : ${e.valeur}"); } }
    let a = arbre(10, 1); println("${somme(a)} ${hauteur(a)} ${longueur(chaine(20000))} ${valeur(formule(14))}");
    for (let faute in [-5, 0, 1, 4, 9]) { try { println(somme(fragile(9, faute))); } catch (e: Impossible) { println("impossible : ${e.valeur}"); } }
    println(coupe(6) == null);
    for (let faute in [-1, 2]) { try { let s = suivi(4, faute); println(s!.nom); } catch (e: Impossible) { println("impossible : ${e.valeur}"); } }
}
