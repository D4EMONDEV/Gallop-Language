method ailleurs() {
    println(inside("ailleurs.gp") == "");
    println(inside("emporter.gp"));             //! le chemin part du dossier de ce fichier .gp : écrivez « ../emporter.gp »
    println(inside("../../run.gp"));            //! « ../../run.gp » est en dehors du projet
}
