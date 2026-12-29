import emporter.ailleurs;                      // un fichier d'un autre dossier

let NOM = "emporter.gp";
let TEXTE = inside("emporter.gp");              //! Une constante ne peut pas appeler « inside ». Pourquoi : elle est calculée avant de lancer le programme.

method main() {
    println(inside(NOM));                       //! « inside » attend un texte écrit entre guillemets, sans « ${...} ». Pourquoi : je prends ce fichier dès que je construis le programme.
    println(inside("${NOM}"));                  //! « inside » attend un texte écrit entre guillemets, sans « ${...} ». Pourquoi : je prends ce fichier dès que je construis le programme.
    println(inside(3));                         //! Pour le fichier de « inside », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    println(inside());                          //! « inside » attend 1 argument, et tu n'en donnes pas. Solution : écris « inside(fichier) ».
    println(inside(""));                        //! « inside » attend le chemin d'un fichier. Solution : écris « inside("images/logo.png") ».
    println(inside("/etc/hosts"));              //! « /etc/hosts » n'existe peut-être que sur cet ordinateur. Solution : écris un chemin qui part du dossier de ce fichier .gp.
    println(inside("../run.gp"));               //! « ../run.gp » est en dehors du projet : ailleurs, le programme ne se construirait pas. Solution : copie ce fichier dans son dossier.
    println(inside("imports"));                 //! « imports » est un dossier, et « inside » prend un fichier à la fois.
    println(inside("Emporter.gp"));             //! Je ne trouve pas le fichier « tests/erreurs/Emporter.gp ». Pourquoi : il s'appelle « emporter.gp », et les majuscules comptent. Solution : écris « inside("emporter.gp") ».
    println(inside("imports\\emporter.gp"));    //! Je ne trouve pas le fichier « tests/erreurs/imports\emporter.gp ». Solution : sépare les dossiers par « / ».
    println(inside("absent.png"));              //! Je ne trouve pas le fichier « tests/erreurs/absent.png ».
    ailleurs();
}
