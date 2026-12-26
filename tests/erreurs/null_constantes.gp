let A = "a"?.length; //! une constante est calculée avant de lancer le programme : elle ne peut pas utiliser « ?. »
let B = 3 ?? 4; //! une constante est calculée avant de lancer le programme : elle ne peut pas utiliser « ?? »
let C = "a"?.trim(); //! elle ne peut pas appeler « trim »
class D { static var e: int? = null ?? 3; } //! elle ne peut pas utiliser « ?? »
