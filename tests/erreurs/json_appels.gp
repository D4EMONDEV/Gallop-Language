// Les appels de fromJson, de toJson et de parseJson.
struct Point { x: int; y: int; }

method main() {
    fromJson("{}");             //! Je n'arrive pas à deviner T. Solution : écris-le, comme dans « fromJson<int>(...) ».
    fromJson<Point>(3);         //! Aucune méthode « fromJson » n'accepte (int).
    toJson();                   //! Aucune méthode « toJson » n'accepte ().
    toJson(1, "x");             //! Pour l'argument « indent » de « toJson », j'attendais un « int », et tu donnes un « string ».
    parseJson(3);               //! Pour l'argument « text » de « parseJson », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    throw JsonError { };        //! Il manque une valeur pour : message.
}
