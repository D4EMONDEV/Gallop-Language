<?php
function remplit(int $n, int $k): array {
    $m = [];
    for ($i = 0; $i < $n; $i++) {
        for ($j = 0; $j < $n; $j++) $m[$i][$j] = (float)(($i * $k + $j) % 10);
    }
    return $m;
}

function main(): void {
    $n = 500;
    $a = remplit($n, 3);
    $b = remplit($n, 7);
    $c = remplit($n, 0);
    for ($i = 0; $i < $n; $i++) {
        for ($j = 0; $j < $n; $j++) {
            $somme = 0.0;
            for ($k = 0; $k < $n; $k++) $somme += $a[$i][$k] * $b[$k][$j];
            $c[$i][$j] = $somme;
        }
    }
    $total = 0;
    for ($i = 0; $i < $n; $i++) $total += $c[$i][$i];
    echo (int)$total, "\n";
}

main();
