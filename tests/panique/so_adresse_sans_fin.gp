// Pour trouver une fonction, « find » appelle cette fonction.
//! so_adresse_sans_fin.gp:4:41 « strlen » s'appelle elle-même trop de fois : il n'y a plus de place pour un appel de plus.
extern find { method(int64) strlen(text: string); }
method(int) find(name: string) { return strlen(name); }

method main() { println(strlen("a")); }
