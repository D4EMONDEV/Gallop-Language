<?php
function main(): void {
    $noms = ["cheval", "âne", "poney", "zèbre", "mule", "galop", "trot", "pas"];
    $texte = "";
    $x = 42;
    for ($i = 0; $i < 2000000; $i++) {
        $x = $x * 16807 % 2147483647;
        $texte .= $noms[$x % 8] . ($x % 500) . " ";
    }
    $compte = [];
    foreach (explode(" ", trim($texte)) as $mot) $compte[$mot] = ($compte[$mot] ?? 0) + 1;
    $grand = str_replace("CHEVAL", "Cheval", mb_strtoupper($texte));
    echo mb_strlen($texte), " ", count($compte), " ", $compte["poney7"] ?? 0, " ", count(explode("Cheval", $grand)), "\n";
}

main();
