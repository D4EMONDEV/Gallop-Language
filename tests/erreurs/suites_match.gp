let DIX = 10;
method f(m: int, s: string, c: char, b: bool) {
    match (m) {
        1..5 => {}
        3 => {} //! ce cas est déjà traité plus haut
        4..8 => {} //! « 4 » est déjà traité plus haut
        9..7 => {} //! cette suite est vide : son début dépasse sa fin
        1..<1 => {} //! cette suite est vide
        m..9 => {} //! la borne d'un motif est connue d'avance : un nombre, un caractère ou une constante
        'a'..'b' => {} //! cette borne est de type « char », mais la valeur examinée est de type « int » | cette borne est de type « char »
        DIX..20 => {}
        20 => {} //! ce cas est déjà traité plus haut
        21, 21..23 => {} //! « 21 » est déjà traité plus haut
        -4..100 => {} //! « 1 » est déjà traité plus haut
        9223372036854775807 => {}
        500..9223372036854775807 => {} //! « 9223372036854775807 » est déjà traité plus haut
        absent..3 => {} //! « absent »
        else => {}
    }
    match (s) { "a".."b" => {} else => {} } //! une suite contient des « int » ou des « char », pas une valeur de type « string »
    match (b) { false..true => {} else => {} } //! une suite contient des « int » ou des « char », pas une valeur de type « bool »
    match (c) { 'a'..'f' => {} 'e'..'z' => {} else => {} } //! « 'e' » est déjà traité plus haut
    match (c) { 'a'..'z' => {} } //! « else »
}
