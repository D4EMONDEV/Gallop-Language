<?php
function main(string $chemin): void {
    $total = 0;
    $longs = 0;
    $f = fopen($chemin, "r");
    while (($ligne = fgets($f)) !== false) {
        $bouts = explode(";", $ligne);
        $total += (int)$bouts[1];
        if (iconv_strlen($bouts[0], "UTF-8") > 8) $longs++;
    }
    fclose($f);
    echo "$total $longs\n";
}

main($argv[1]);
