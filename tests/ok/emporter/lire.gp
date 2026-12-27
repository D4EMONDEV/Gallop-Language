// Les chemins partent du dossier de ce fichier-ci, et non de celui qui l'importe.
method(int[]) brut() { return readBytes(inside("images/brut.bin"))!; }
method(string) note() { return inside("note.txt"); }
