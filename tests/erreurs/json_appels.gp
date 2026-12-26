// Les appels de fromJson, de toJson et de parseJson.
struct Point { x: int; y: int; }

method main() {
    fromJson("{}");             //! impossible de deviner T
    fromJson<Point>(3);         //! aucune surcharge de « fromJson »
    toJson();                   //! aucune surcharge de « toJson »
    toJson(1, "x");             //! argument « indent » de « toJson »
    parseJson(3);               //! argument « text » de « parseJson »
    throw JsonError { };        //! message
}
