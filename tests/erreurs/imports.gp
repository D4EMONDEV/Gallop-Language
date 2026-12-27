import imports.sous.outil;
import imports.sous.outil; //! « imports.sous.outil » est déjà importé
import imports; //! un fichier ne s'importe pas lui-même
import math; //! « math » fait déjà partie de Gallop : enlevez cette ligne, il n'y a rien à importer
import absent; //! fichier introuvable : «
import imports.sous.outil.gp; //! écrivez « import imports.sous.outil; », sans « .gp »
import imports.dossier; //! fichier introuvable : «
import imports.lexique;

method main() { println(deuxFois(2)); }
