method ailleurs() {
    println(inside("ailleurs.gp") == "");
    println(inside("emporter.gp"));             //! Je ne trouve pas le fichier « tests/erreurs/emporter/emporter.gp ». Pourquoi : le chemin part du dossier de ce fichier .gp. Solution : écris « ../emporter.gp ».
    println(inside("../../run.gp"));            //! « ../../run.gp » est en dehors du projet : ailleurs, le programme ne se construirait pas. Solution : copie ce fichier dans son dossier.
}
