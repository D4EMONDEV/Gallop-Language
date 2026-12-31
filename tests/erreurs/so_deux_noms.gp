// Le nom d'une bibliothèque sous chaque système.
extern "libz.so.1" or "zlib1.dll" { method(string) zlibVersion(); }
extern "libz.so.1" or "libm.so.6" { } //! Ces deux noms sont ceux d'une bibliothèque de Linux. Solution : gardes-en un, et écris l'autre pour Windows, comme « SDL3.dll ».
extern "SDL3.dll" or "SDL2.dll" { } //! Ces deux noms sont ceux d'une bibliothèque de Windows. Solution : gardes-en un, et écris l'autre pour Linux, comme « libSDL3.so.0 ».
extern "libz.so.1" or "z.dll" or "zlib1.dll" { } //! Une bibliothèque a deux noms au plus : un pour Linux, et un pour Windows.
extern "math.h" or "m.dll" { } //! « or » donne le nom d'une bibliothèque sous un autre système, et « math.h » est un fichier C. Solution : nomme la bibliothèque elle-même, comme « libz.so.1 ».
extern "libz.so.1" or "zlib.h" { } //! « zlib.h » est un fichier C, et il faut ici une bibliothèque. Solution : écris son nom sous Windows, comme « SDL3.dll ».
extern "libz.so.1" or "zlib1" { } //! Je ne reconnais pas ce nom de bibliothèque. Solution : écris-le comme « libz.so.1 » ou « SDL3.dll », ou termine un fichier C par « .h » ou « .c ».
extern "libz.so.1" or { } //! Il manque le nom du fichier. Solution : écris « extern "zlib.h" link "z" { ... } ».
method main() { println(zlibVersion()); }
