import emporter.ailleurs;                      // un fichier d'un autre dossier

let NOM = "emporter.gp";
let TEXTE = inside("emporter.gp");              //! elle ne peut pas appeler « inside »

method main() {
    println(inside(NOM));                       //! « inside » attend un texte écrit entre guillemets
    println(inside("${NOM}"));                  //! sans ${...} : ce fichier est pris dès que l'on construit le programme
    println(inside(3));                         //! fichier de « inside » : « string » attendu, « int » reçu
    println(inside());                          //! « inside » attend 1 argument, 0 reçu : inside(fichier)
    println(inside(""));                        //! « inside » attend le chemin d'un fichier : inside("images/logo.png")
    println(inside("/etc/hosts"));              //! écrivez un chemin qui part du dossier de ce fichier .gp
    println(inside("../run.gp"));               //! « ../run.gp » est en dehors du projet
    println(inside("imports"));                 //! « imports » est un dossier ; « inside » prend un fichier à la fois
    println(inside("Emporter.gp"));             //! il s'appelle « emporter.gp », et les majuscules comptent
    println(inside("imports\\emporter.gp"));    //! séparez les dossiers par « / »
    println(inside("absent.png"));              //! /absent.png »
    ailleurs();
}
