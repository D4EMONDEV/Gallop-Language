struct Q { x: int?; method avance() { x ??= 1; } method(int) lit() { return x ?? 0; } }
class R { var q: Q?; let q2: Q = Q { }; var t: int[3]?; }
method f(r: R) {
    r.q?.lit();
    r.q?.avance(); //! « avance » modifie la struct, mais « ?. » donne ici une copie. Solution : range-la dans une « var », change-la, puis remets-la à sa place.
    r.t?.sort(); //! « sort » modifie le tableau, mais « ?. » donne ici une copie. Solution : range-la dans une « var », change-la, puis remets-la à sa place.
    r.q2.avance(); //! « avance » modifie la struct, mais le champ « q2 » est déclaré avec « let ».
    (r.q ?? r.q2).avance(); //! « avance » modifie la struct, mais cette valeur est une copie, qui disparaît aussitôt. Solution : range-la d'abord dans une « var ».
    (r.q ?? r.q2).x = 3; //! On ne peut pas donner une valeur à ceci.
}
