// Le nom des fichiers et des bibliothèques d'un bloc « extern ».
extern "<stdio.h>" { } //! Le nom du fichier s'écrit sans « < » ni « > ». Solution : écris « extern "stdio.h" ».
extern "outils.gp" { } //! « extern » annonce un fichier C, pas un fichier Gallop. Solution : utilise « import ».
extern "stdio" { } //! Je ne reconnais pas ce nom de bibliothèque. Solution : écris-le comme « libz.so.1 » ou « SDL3.dll », ou termine un fichier C par « .h » ou « .c ».
extern "a\"b.h" { } //! Ce nom contient un caractère que le C ne permet pas ici.
extern "a${1}.h" { } //! Il faut un simple texte ici. Solution : retire « ${...} ».
extern libz.so.1 { method f(); } //! Le nom d'un fichier s'écrit entre guillemets. Solution : écris « extern "libz.so.1" ».
extern stdio.h { } //! Le nom d'un fichier s'écrit entre guillemets. Solution : écris « extern "stdio.h" ».
extern "stdio.h" link { } //! Il manque le nom de la bibliothèque. Solution : écris « extern "zlib.h" link "z" { ... } ».
extern "stdio.h" link "-lz" { } //! « -l » est de trop. Solution : écris « link "z" ».
extern "stdio.h" link "z z", "" { } //! Je ne reconnais pas ce nom de bibliothèque. Solution : écris celui que tu donnerais à « -l », comme « z » pour libz.so. | Je ne reconnais pas ce nom de bibliothèque. Solution : écris celui que tu donnerais à « -l », comme « z » pour libz.so.
extern "stdio.h" link z { } //! Il manque le nom de la bibliothèque. Solution : écris « extern "zlib.h" link "z" { ... } ».
extern "stdio.h"; //! Il manque « { » après le nom du fichier C.
private extern "stdio.h" { } //! « private » ne se place pas devant un bloc « extern ». Solution : écris-le dans le bloc, devant chaque nom à cacher.
extern "absent.c" { } //! Je ne trouve pas le fichier « tests/erreurs/absent.c ».
method main() { }
