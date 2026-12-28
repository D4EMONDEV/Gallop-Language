<?php
function main(): void {
    $n = 20000000;
    $premier = array_fill(0, $n + 1, true);
    $compte = 0;
    for ($i = 2; $i <= $n; $i++) {
        if ($premier[$i]) {
            $compte++;
            for ($j = $i * $i; $j <= $n; $j += $i) $premier[$j] = false;
        }
    }
    echo $compte, "\n";
}

main();
