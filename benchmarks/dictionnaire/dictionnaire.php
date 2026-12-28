<?php
function main(): void {
    $vus = [];
    $x = 42;
    for ($i = 0; $i < 5000000; $i++) {
        $x = $x * 16807 % 2147483647;
        $cle = $x % 1000003;
        $vus[$cle] = ($vus[$cle] ?? 0) + 1;
    }
    $total = 0;
    foreach ($vus as $cle => $n) $total += $cle * $n % 7;
    echo count($vus), " ", $total, "\n";
}

main();
