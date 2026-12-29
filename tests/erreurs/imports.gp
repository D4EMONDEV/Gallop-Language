import imports.sous.outil;
import imports.sous.outil; //! « imports.sous.outil » est déjà importé plus haut.
import imports; //! Un fichier ne s'importe pas lui-même. Solution : retire cette ligne.
import math; //! Je ne trouve pas le fichier « tests/erreurs/math.gp ». Pourquoi : « math » fait déjà partie de Gallop. Solution : retire cette ligne, il n'y a rien à importer.
import absent; //! Je ne trouve pas le fichier « tests/erreurs/absent.gp ».
import imports.sous.outil.gp; //! Je ne trouve pas le fichier « tests/erreurs/imports/sous/outil/gp.gp ». Solution : écris « import imports.sous.outil; », sans « .gp ».
import imports.dossier; //! Je ne trouve pas le fichier « tests/erreurs/imports/dossier.gp ».
import imports.lexique;

method main() { println(deuxFois(2)); }
