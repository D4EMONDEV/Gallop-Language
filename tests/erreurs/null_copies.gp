struct Q { x: int?; method avance() { x ??= 1; } method(int) lit() { return x ?? 0; } }
class R { var q: Q?; let q2: Q = Q { }; var t: int[3]?; }
method f(r: R) {
    r.q?.lit();
    r.q?.avance(); //! « avance » modifie la struct, mais « ?. » donne ici une copie ; rangez-la dans une « var »
    r.t?.sort(); //! « sort » modifie le tableau, mais « ?. » donne ici une copie
    r.q2.avance(); //! mais le champ « q2 » est déclaré avec « let »
    (r.q ?? r.q2).avance(); //! mais cette valeur est une copie temporaire
    (r.q ?? r.q2).x = 3; //! on ne peut pas affecter une valeur à cette expression
}
