// Le programme ne charge que les bibliothèques dont il se sert : celle qui manque ne l'empêche pas de démarrer.
extern "libgallop_absente.so.3" { method(int32) truc(n: int); } //! « libgallop_absente.so.3 » n'est pas installée sur cet ordinateur : je ne peux pas vérifier ses noms.
extern "libc.so.6" { method(int64) strlen(text: string); }

method jamais() { println(truc(1)); }

method main() { println(strlen("bonjour")); }
