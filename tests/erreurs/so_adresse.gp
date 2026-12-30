// extern find { ... } : ce que doit être « find ».
import so_adresse.ailleurs;

extern absente { method a(); } //! Je ne connais pas de méthode « absente ». Pourquoi : c'est elle qui donne l'adresse de chaque fonction de ce bloc. Solution : écris-la, avec « method(int) absente(name: string) ».
extern cachee { method b(); } //! Je ne connais pas de méthode « cachee ». Pourquoi : ce nom est « private » dans so_adresse/ailleurs.gp.
extern plus_loin { method j(); } //! Je ne connais pas de méthode « plus_loin ». Pourquoi : ce nom vient de so_adresse/loin.gp. Solution : ajoute « import so_adresse.loin; ».
extern a_choisir { method c(); } //! « a_choisir » ne peut pas trouver les fonctions de ce bloc. Pourquoi : elle doit recevoir le nom de chacune, et renvoyer son adresse. Solution : écris « method(int) a_choisir(name: string) ».
extern texte { method d(); } //! « texte » ne peut pas trouver les fonctions de ce bloc. Pourquoi : elle doit recevoir le nom de chacune, et renvoyer son adresse. Solution : écris « method(int) texte(name: string) ».
extern moi { method(int64) moi(name: string); } //! « moi » ne peut pas donner sa propre adresse. Solution : annonce-la dans un autre bloc.
extern courte { method e(); } //! « courte » ne peut pas trouver les fonctions de ce bloc. Pourquoi : elle doit recevoir le nom de chacune, et renvoyer son adresse. Solution : écris « method(int64) courte(name: string); ».
extern println { method f(); } //! « println » fait partie de Gallop, et ne donne pas l'adresse d'une fonction. Solution : nomme une méthode à toi, qui la donne.
extern ici { method g(x: int64[]); } //! « ici » est déclaré dans so_adresse.gp et dans so_adresse/ailleurs.gp : je ne sais pas lequel choisir. Solution : renomme le tien, ou écris « ailleurs.ici » pour l'autre.
extern ailleurs.ici { method(int) h(); } //! Je ne connais pas la taille de ce nombre : la bibliothèque ne la dit pas. Solution : écris « int32 », le plus courant, « uint32 » s'il n'est jamais négatif, ou « int64 ».
extern ailleurs.la { method k(); }
extern ailleurs.rien { method l(); } //! Je ne connais pas de méthode « ailleurs.rien ». Pourquoi : so_adresse/ailleurs.gp ne déclare rien de ce nom.
extern "libc.so.6" { method(int32) courte(name: string); } //! « courte » n'existe pas dans « libc.so.6 ».

method(int) a_choisir<T>(name: string) { return 0; }
method(string) texte(name: string) { return name; }
method(int) ici(name: string) { return 0; }

method main() { a(); }
