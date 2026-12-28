<?php
class Noeud {
    function __construct(public ?Noeud $gauche, public ?Noeud $droite) {}
}

function arbre(int $hauteur): Noeud {
    if ($hauteur == 0) return new Noeud(null, null);
    return new Noeud(arbre($hauteur - 1), arbre($hauteur - 1));
}

function compte(Noeud $n): int {
    $total = 1;
    if ($n->gauche) $total += compte($n->gauche);
    if ($n->droite) $total += compte($n->droite);
    return $total;
}

$total = 0;
for ($i = 0; $i < 40; $i++) $total += compte(arbre(17));
echo $total, "\n";
