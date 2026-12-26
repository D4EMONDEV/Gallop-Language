// « as » et les noms du JSON restent disponibles pour autre chose.
enum Format { Json, Xml }

struct Page { as: int; toJson: string; }

class Document {
    var titre: string;
    method(string) toJson() { return "<${titre}>"; }
    method(string) deuxFois() { return toJson() + toJson(); }
}

method main() {
    let as = 3;
    let parseJson = as + 1;
    println("${as} ${parseJson} ${Format.Json}");
    println(Document { titre: "a" }.deuxFois());
    println(Page { as: 1, toJson: "b" });
}
