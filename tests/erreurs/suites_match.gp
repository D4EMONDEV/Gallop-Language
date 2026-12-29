let DIX = 10;
method f(m: int, s: string, c: char, b: bool) {
    match (m) {
        1..5 => {}
        3 => {} //! Ce cas est déjà traité plus haut.
        4..8 => {} //! « 4 » est déjà traité plus haut.
        9..7 => {} //! Cette suite ne contient rien : son début dépasse sa fin.
        1..<1 => {} //! Cette suite ne contient rien : son début dépasse sa fin.
        m..9 => {} //! Cette borne doit être connue d'avance. Solution : utilise un nombre, un caractère ou une constante.
        'a'..'b' => {} //! Cette borne est de type « char », mais la valeur examinée est de type « int ». | Cette borne est de type « char », mais la valeur examinée est de type « int ».
        DIX..20 => {}
        20 => {} //! Ce cas est déjà traité plus haut.
        21, 21..23 => {} //! « 21 » est déjà traité plus haut.
        -4..100 => {} //! « 1 » est déjà traité plus haut.
        9223372036854775807 => {}
        500..9223372036854775807 => {} //! « 9223372036854775807 » est déjà traité plus haut.
        absent..3 => {} //! Je ne connais pas le nom « absent ».
        else => {}
    }
    match (s) { "a".."b" => {} else => {} } //! Une suite contient des « int » ou des « char », et tu examines un « string ».
    match (b) { false..true => {} else => {} } //! Une suite contient des « int » ou des « char », et tu examines un « bool ».
    match (c) { 'a'..'f' => {} 'e'..'z' => {} else => {} } //! « 'e' » est déjà traité plus haut.
    match (c) { 'a'..'z' => {} } //! Un « match » sur un « char » doit se terminer par « else ».
}
