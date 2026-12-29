let A = "a"?.length; //! Une constante ne peut pas utiliser « ?. ». Pourquoi : elle est calculée avant de lancer le programme.
let B = 3 ?? 4; //! Une constante ne peut pas utiliser « ?? ». Pourquoi : elle est calculée avant de lancer le programme.
let C = "a"?.trim(); //! Une constante ne peut pas appeler « trim ». Pourquoi : elle est calculée avant de lancer le programme.
class D { static var e: int? = null ?? 3; } //! La valeur de départ d'un « static var » ne peut pas utiliser « ?? ». Pourquoi : elle est calculée avant de lancer le programme.
