// Le nom des fichiers et des bibliothèques d'un bloc « extern ».
extern "<stdio.h>" { } //! le nom du fichier s'écrit seul : extern "stdio.h"
extern "outils.gp" { } //! « extern » annonce un fichier C ; un fichier Gallop s'utilise avec « import »
extern "stdio" { } //! une bibliothèque se nomme comme « libz.so.1 », et un fichier C se termine par « .h » ou « .c »
extern "a\"b.h" { } //! ce nom contient un caractère que le C ne permet pas ici
extern "a${1}.h" { } //! un simple texte est attendu ici, sans ${...}
extern stdio.h { } //! un bloc « extern » s'écrit extern "zlib.h" link "z" { ... }
extern "stdio.h" link { } //! nom de bibliothèque attendu : extern "zlib.h" link "z" { ... }
extern "stdio.h" link "-lz" { } //! « -l » est de trop : link "z"
extern "stdio.h" link "z z", "" { } //! le nom d'une bibliothèque est celui que l'on donne à « -l », comme « z » pour libz.so | le nom d'une bibliothèque est celui que l'on donne à « -l », comme « z » pour libz.so
extern "stdio.h" link z { } //! nom de bibliothèque attendu : extern "zlib.h" link "z" { ... }
extern "stdio.h"; //! « { » attendu après le nom du fichier C
private extern "stdio.h" { } //! « private » se place dans le bloc, devant chaque nom à cacher
extern "absent.c" { } //! tests/erreurs/absent.c »
method main() { }
