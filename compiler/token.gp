// Les jetons : mots et symboles d'un programme Gallop.
import source;

enum Kind {
    End, Name, Integer, Decimal, Character,
    // Une chaîne "a${x}b" devient :
    // StringStart StringText(a) InsertStart Name(x) InsertEnd StringText(b) StringEnd
    StringStart, StringText, InsertStart, InsertEnd, StringEnd,

    // Mots-clés
    Method, Constructor, Destructor, Class, Struct, Enum, Interface, Implements, Match, Let, Var, Weak,
    If, Else, While, For, In, Return, Break, Continue, Exception, Try, Catch, Finally, Throw,
    Extends, Super, Abstract, Protected,
    True, False, Null, This, Import, Private, Public, Static, Override,
    IntType, FloatType, DoubleType, BoolType, CharType, StringType, VoidType,

    // Symboles
    Equal, NotEqual, LessEqual, GreaterEqual, Arrow, And, Or, PlusPlus, MinusMinus,
    PlusAssign, MinusAssign, StarAssign, SlashAssign, PercentAssign,
    AmpAssign, PipeAssign, CaretAssign, ShiftLeft, ShiftLeftAssign,     // « >> » : voir le parser
    Otherwise, OtherwiseAssign, QuestionDot, To, Until,
    LeftParen, RightParen, LeftBrace, RightBrace, LeftBracket, RightBracket,
    Comma, Semicolon, Colon, Dot, Question, Assign, Less, Greater,
    Plus, Minus, Star, Slash, Percent, Bang,
    Amp, Pipe, Caret, Tilde,
}

let NUMBER_TOO_BIG = "Ce nombre est trop grand pour un « int ».";

// Texte d'un mot-clé ou d'un symbole ; pour les autres jetons, ce qu'en disent les messages d'erreur.
method(string) kindName(kind: Kind) {
    return match (kind) {
        End => "fin du fichier";
        Name => "un nom";
        Integer, Decimal => "un nombre";
        Character => "un caractère";
        StringStart => "un texte";
        StringText, StringEnd => "la fin du texte";
        InsertStart => "« \${ »";
        InsertEnd => "« } »";

        Method => "« method »";
        Constructor => "« constructor »";
        Destructor => "« destructor »";
        Class => "« class »";
        Struct => "« struct »";
        Enum => "« enum »";
        Interface => "« interface »";
        Implements => "« implements »";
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
        Exception => "« exception »";
        Try => "« try »";
        Catch => "« catch »";
        Finally => "« finally »";
        Throw => "« throw »";
        Extends => "« extends »";
        Super => "« super »";
        Abstract => "« abstract »";
        Protected => "« protected »";
        True => "« true »";
        False => "« false »";
        Null => "« null »";
        This => "« this »";
        Import => "« import »";
        Private => "« private »";
        Public => "« public »";
        Static => "« static »";
        Override => "« override »";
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
        AmpAssign => "« &= »";
        PipeAssign => "« |= »";
        CaretAssign => "« ^= »";
        ShiftLeft => "« << »";
        ShiftLeftAssign => "« <<= »";
        Otherwise => "« ?? »";
        OtherwiseAssign => "« ??= »";
        QuestionDot => "« ?. »";
        To => "« .. »";
        Until => "« ..< »";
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
        Amp => "« & »";
        Pipe => "« | »";
        Caret => "« ^ »";
        Tilde => "« ~ »";
    };
}

method(Kind[string]) keywordTable() {
    return [
        "method": Kind.Method, "constructor": Kind.Constructor, "destructor": Kind.Destructor,
        "class": Kind.Class,
        "struct": Kind.Struct, "enum": Kind.Enum, "match": Kind.Match,
        "interface": Kind.Interface, "implements": Kind.Implements,
        "extends": Kind.Extends, "super": Kind.Super, "abstract": Kind.Abstract, "protected": Kind.Protected,
        "let": Kind.Let, "var": Kind.Var, "weak": Kind.Weak,
        "if": Kind.If, "else": Kind.Else, "while": Kind.While, "for": Kind.For, "in": Kind.In,
        "return": Kind.Return, "break": Kind.Break, "continue": Kind.Continue,
        "exception": Kind.Exception, "try": Kind.Try, "catch": Kind.Catch, "finally": Kind.Finally, "throw": Kind.Throw,
        "true": Kind.True, "false": Kind.False, "null": Kind.Null, "this": Kind.This,
        "import": Kind.Import, "private": Kind.Private, "public": Kind.Public, "static": Kind.Static,
        "override": Kind.Override,
        "int": Kind.IntType, "float": Kind.FloatType, "double": Kind.DoubleType,
        "bool": Kind.BoolType, "char": Kind.CharType, "string": Kind.StringType, "void": Kind.VoidType
    ];
}

method(Kind[string]) symbolTable() {
    return [
        "==": Kind.Equal, "!=": Kind.NotEqual, "<=": Kind.LessEqual, ">=": Kind.GreaterEqual,
        "=>": Kind.Arrow, "&&": Kind.And, "||": Kind.Or, "++": Kind.PlusPlus, "--": Kind.MinusMinus,
        "+=": Kind.PlusAssign, "-=": Kind.MinusAssign, "*=": Kind.StarAssign,
        "/=": Kind.SlashAssign, "%=": Kind.PercentAssign,
        "&=": Kind.AmpAssign, "|=": Kind.PipeAssign, "^=": Kind.CaretAssign, "<<": Kind.ShiftLeft,
        "??": Kind.Otherwise, "?.": Kind.QuestionDot, "..": Kind.To, // et « ??= », « ..< », « <<= » : voir le lexer
        "(": Kind.LeftParen, ")": Kind.RightParen, "{": Kind.LeftBrace, "}": Kind.RightBrace,
        "[": Kind.LeftBracket, "]": Kind.RightBracket, ",": Kind.Comma, ";": Kind.Semicolon,
        ":": Kind.Colon, ".": Kind.Dot, "?": Kind.Question, "=": Kind.Assign,
        "<": Kind.Less, ">": Kind.Greater, "+": Kind.Plus, "-": Kind.Minus, "*": Kind.Star,
        "/": Kind.Slash, "%": Kind.Percent, "!": Kind.Bang,
        "&": Kind.Amp, "|": Kind.Pipe, "^": Kind.Caret, "~": Kind.Tilde
    ];
}

class Token {
    let kind: Kind;
    let start: int;             // position du premier caractère
    let length: int;
    var text: string = "";      // nom, ou contenu d'une chaîne après échappements
    let integer: int = 0;       // valeur d'un entier, ou code d'un caractère
    let decimal: double = 0.0;

    method(Span) span() { return Span { start: start, length: length }; }
}

// Ici commence int.. ou char.., le type d'une suite, et non 1..9.
method(bool) isRangeType(tokens: Token[], i: int) {
    return (tokens[i].kind is IntType or CharType) && tokens[i + 1].kind == Kind.To;
}

test "chaque mot-clé et chaque symbole a son nom" {
    for (let word, kind in keywordTable()) { check(kindName(kind) == "« ${word} »"); }
    for (let symbol, kind in symbolTable()) { check(kindName(kind) == "« ${symbol} »"); }
}

test "deux symboles n'ont jamais la même sorte" {
    let seen: string[Kind] = [];
    for (let symbol, kind in symbolTable()) {
        check(seen[kind] == null);
        seen[kind] = symbol;
    }
}
