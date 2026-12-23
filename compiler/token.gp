// Les jetons : mots et symboles d'un programme Gallop.
import source;

enum Kind {
    End, Name, Integer, Decimal, Character,
    // Une chaîne "a${x}b" devient :
    // StringStart StringText(a) InsertStart Name(x) InsertEnd StringText(b) StringEnd
    StringStart, StringText, InsertStart, InsertEnd, StringEnd,
    Reserved,

    // Mots-clés
    Method, Constructor, Class, Struct, Enum, Match, Let, Var, Weak,
    If, Else, While, For, In, Return, Break, Continue,
    True, False, Null, This, Import, Private,
    IntType, FloatType, DoubleType, BoolType, CharType, StringType, VoidType,

    // Symboles
    Equal, NotEqual, LessEqual, GreaterEqual, Arrow, And, Or, PlusPlus, MinusMinus,
    PlusAssign, MinusAssign, StarAssign, SlashAssign, PercentAssign,
    LeftParen, RightParen, LeftBrace, RightBrace, LeftBracket, RightBracket,
    Comma, Semicolon, Colon, Dot, Question, Assign, Less, Greater,
    Plus, Minus, Star, Slash, Percent, Bang,
}

// Texte d'un mot-clé ou d'un symbole ; pour les autres jetons, ce qu'en disent les messages d'erreur.
method(string) kindName(kind: Kind) {
    return match (kind) {
        End => "fin du fichier";
        Name => "un nom";
        Integer, Decimal => "un nombre";
        Character => "un caractère";
        StringStart => "une chaîne";
        StringText, StringEnd => "la fin de la chaîne";
        InsertStart => "« \${ »";
        InsertEnd => "« } »";
        Reserved => "un mot réservé";

        Method => "« method »";
        Constructor => "« constructor »";
        Class => "« class »";
        Struct => "« struct »";
        Enum => "« enum »";
        Match => "« match »";
        Let => "« let »";
        Var => "« var »";
        Weak => "« weak »";
        If => "« if »";
        Else => "« else »";
        While => "« while »";
        For => "« for »";
        In => "« in »";
        Return => "« return »";
        Break => "« break »";
        Continue => "« continue »";
        True => "« true »";
        False => "« false »";
        Null => "« null »";
        This => "« this »";
        Import => "« import »";
        Private => "« private »";
        IntType => "« int »";
        FloatType => "« float »";
        DoubleType => "« double »";
        BoolType => "« bool »";
        CharType => "« char »";
        StringType => "« string »";
        VoidType => "« void »";

        Equal => "« == »";
        NotEqual => "« != »";
        LessEqual => "« <= »";
        GreaterEqual => "« >= »";
        Arrow => "« => »";
        And => "« && »";
        Or => "« || »";
        PlusPlus => "« ++ »";
        MinusMinus => "« -- »";
        PlusAssign => "« += »";
        MinusAssign => "« -= »";
        StarAssign => "« *= »";
        SlashAssign => "« /= »";
        PercentAssign => "« %= »";
        LeftParen => "« ( »";
        RightParen => "« ) »";
        LeftBrace => "« { »";
        RightBrace => "« } »";
        LeftBracket => "« [ »";
        RightBracket => "« ] »";
        Comma => "« , »";
        Semicolon => "« ; »";
        Colon => "« : »";
        Dot => "« . »";
        Question => "« ? »";
        Assign => "« = »";
        Less => "« < »";
        Greater => "« > »";
        Plus => "« + »";
        Minus => "« - »";
        Star => "« * »";
        Slash => "« / »";
        Percent => "« % »";
        Bang => "« ! »";
    };
}

method(Kind[string]) keywordTable() {
    let table: Kind[string] = [
        "method": Kind.Method, "constructor": Kind.Constructor, "class": Kind.Class,
        "struct": Kind.Struct, "enum": Kind.Enum, "match": Kind.Match,
        "let": Kind.Let, "var": Kind.Var, "weak": Kind.Weak,
        "if": Kind.If, "else": Kind.Else, "while": Kind.While, "for": Kind.For, "in": Kind.In,
        "return": Kind.Return, "break": Kind.Break, "continue": Kind.Continue,
        "true": Kind.True, "false": Kind.False, "null": Kind.Null, "this": Kind.This,
        "import": Kind.Import, "private": Kind.Private,
        "int": Kind.IntType, "float": Kind.FloatType, "double": Kind.DoubleType,
        "bool": Kind.BoolType, "char": Kind.CharType, "string": Kind.StringType, "void": Kind.VoidType
    ];
    // Prévus par la spécification (section 9), mais pas encore définis.
    let reserved = [
        "interface", "exception", "extends", "implements", "override", "abstract", "static", "public",
        "protected", "try", "catch", "finally", "throw"
    ];
    for (let word in reserved) { table[word] = Kind.Reserved; }
    return table;
}

method(Kind[string]) symbolTable() {
    return [
        "==": Kind.Equal, "!=": Kind.NotEqual, "<=": Kind.LessEqual, ">=": Kind.GreaterEqual,
        "=>": Kind.Arrow, "&&": Kind.And, "||": Kind.Or, "++": Kind.PlusPlus, "--": Kind.MinusMinus,
        "+=": Kind.PlusAssign, "-=": Kind.MinusAssign, "*=": Kind.StarAssign,
        "/=": Kind.SlashAssign, "%=": Kind.PercentAssign,
        "(": Kind.LeftParen, ")": Kind.RightParen, "{": Kind.LeftBrace, "}": Kind.RightBrace,
        "[": Kind.LeftBracket, "]": Kind.RightBracket, ",": Kind.Comma, ";": Kind.Semicolon,
        ":": Kind.Colon, ".": Kind.Dot, "?": Kind.Question, "=": Kind.Assign,
        "<": Kind.Less, ">": Kind.Greater, "+": Kind.Plus, "-": Kind.Minus, "*": Kind.Star,
        "/": Kind.Slash, "%": Kind.Percent, "!": Kind.Bang
    ];
}

class Token {
    let kind: Kind;
    let start: int;             // position du premier caractère
    let length: int;
    let text: string = "";      // nom, ou contenu d'une chaîne après échappements
    let integer: int = 0;       // valeur d'un entier, ou code d'un caractère
    let decimal: double = 0.0;

    method(Span) span() { return Span { start: start, length: length }; }
}
