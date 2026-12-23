// Affiche les jetons d'un fichier, pour « gallop tokens ».
import display;
import source;
import token;

private method(string) describe(token: Token) {
    return match (token.kind) {
        Name => "nom ${token.text}";
        Reserved => "réservé ${token.text}";
        Integer => "entier ${token.integer}";
        Decimal => "décimal ${token.decimal}";
        Character => "caractère ${token.integer}";
        StringStart => "début de chaîne";
        StringText => "texte ${quoted(token.text)}";
        StringEnd => "fin de chaîne";
        else => kindName(token.kind);
    };
}

method showTokens(source: Source, tokens: Token[]) {
    let places = Places(source.text);
    for (let token in tokens) { println("${places.of(token.span())} ${describe(token)}"); }
}
