<?php
class Joueur {
    function __construct(public string $nom, public int $score) {}
}

function main(): void {
    $x = 42;
    $nombres = [];
    for ($i = 0; $i < 3000000; $i++) {
        $x = $x * 16807 % 2147483647;
        $nombres[] = $x;
    }
    sort($nombres);
    $joueurs = [];
    for ($i = 0; $i < 500000; $i++) {
        $x = $x * 16807 % 2147483647;
        $joueurs[] = new Joueur("j", $x % 100000);
    }
    usort($joueurs, fn($a, $b) => $a->score <=> $b->score);
    echo $nombres[0], " ", $nombres[1500000], " ", $joueurs[250000]->score, "\n";
}

main();
