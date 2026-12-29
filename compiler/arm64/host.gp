// La machine où tourne cette commande « gallop » : c'est pour elle que sont les programmes, sauf demande contraire. Un fichier du même nom prend la place
// de celui-ci dans gallop.exe, compiler/windows/, et dans la commande pour ARM64, compiler/arm64/.
import target;

method(Target) host() { return Target.LinuxArm; }
