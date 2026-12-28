<?php
$nombres = range(1, 1000000);
$total = 0;
for ($tour = 1; $tour <= 20; $tour++) {
    $petits = array_map(fn($x) => $x * $tour % 1000, $nombres);
    $gardes = array_filter($petits, fn($x) => $x % 3 == 0);
    $total += array_sum(array_map(fn($x) => $x + 1, $gardes));
}
echo $total, "\n";
