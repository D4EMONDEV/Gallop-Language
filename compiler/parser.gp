// Le parser : jetons -> arbre syntaxique (descente récursive).
import ast;
import habits;
import shared;
import source;
import token;

private let MAX_DEPTH = 400;    // imbrication maximale, protège la pile du compilateur
// Les fichiers du compilateur et de son installateur qui parlent eux-mêmes au système.
private let TALKS_TO_MACHINE = ["compiler/tracer.gp", "compiler/system.gp", "installer/windows/system.gp"];

class Parser {
    let source: Source;
    let tokens: Token[];        // le dernier est toujours End
    let program: Program = Program { };
    let isLibrary: bool = false;    // ce que le langage fournit, dont les blocs « extern » nomment le moteur
    var pos: int = 0;
    var depth: int = 0;
    // Après une erreur, plus rien n'est consommé ni signalé jusqu'à la resynchronisation,
    // pour éviter une cascade de messages sans intérêt.
    var hostEnd: int = -1;      // où s'arrête le type devant le nom d'une méthode : voir parseHost
    var panic: bool = false;
    var inTest: bool = false;   // dans test "..." { ... }, et non dans une méthode
    private var isGiving: bool = false;     // dans le bloc d'un cas qui donne sa valeur avec « give »
    private var hasGiven: bool = false;     // un « give » a été lu depuis le début du dernier bloc { ... } de « ?? »
    private var inner: Block[] = [];        // ces blocs, dans les expressions de l'instruction que l'on lit
    var header: Extern? = null; // dans extern "..." { ... } : ce bloc
    var errorPos: int = -1;     // jeton de la dernière erreur : jamais deux messages au même endroit
    private var hasLoose: bool = false;     // des lignes sont en dehors de toute méthode : on l'a déjà dit
    private var hasCommas: bool = false;    // des virgules séparent les cas de ce « match », ou les champs de cette struct : on l'a déjà dit

    // --- Jetons ---

    method(Token) current() { return tokens[pos]; }
    method(Token) previous() {
        return tokens[if (pos == 0) 0 else pos - 1];
    }
    method(Span) here() { return current().span(); }
    method(bool) at(kind: Kind) { return current().kind == kind; }

    // Sorte du jeton situé plus loin, ou End après la fin.
    method(Kind) peek(offset: int) {
        return if (pos + offset < tokens.length) tokens[pos + offset].kind else Kind.End;
    }

    method(Token) advance() {
        let token = current();
        if (token.kind != Kind.End) { pos++; }
        return token;
    }

    method(bool) accept(kind: Kind) {
        if (!at(kind)) { return false; }
        advance();
        return true;
    }

    // Du début donné jusqu'au dernier jeton lu.
    method(Span) since(start: Span) { return join(start, previous().span()); }

    method error(span: Span, message: string) {
        if (!panic && pos != errorPos) { source.error(span, message); }
        panic = true;
        errorPos = pos;
    }

    // De même, quand ce que l'on voulait écrire est clair : l'analyse continue comme si c'était fait.
    private method correct(span: Span, message: string) {
        error(span, message);
        panic = false;
    }

    // Ce qui est écrit là, s'il tient en peu de place ; sinon, `other`.
    private method(string) written(span: Span, other: string) {
        let text = source.text.substring(span.start, span.end());
        return if (text.length > 30 || text.contains("\n")) other else text;
    }

    method(bool) expect(kind: Kind, context: string) {
        if (panic) { return false; }
        if (accept(kind)) { return true; }
        if (pos != errorPos && isChange()) {
            error(here(), "${kindName(current().kind)} change une variable, et ne donne pas de valeur.\nSolution : écris-le sur sa propre ligne, avant ou après celle-ci.");
            return false;
        }
        var span = here();
        if (kind == Kind.Semicolon || at(Kind.End)) { // pointe juste après ce qui précède
            let before = previous().span();
            span = Span { start: before.start + before.length, length: 1 };
        }
        error(span, missing(kindName(kind), context));
        return false;
    }

    private method(bool) isChange() {
        return match (current().kind) {
            PlusPlus, MinusMinus, PlusAssign, MinusAssign, StarAssign, SlashAssign, PercentAssign, OtherwiseAssign => true;
            else => false;
        };
    }

    // Comme expect, pour ce qui ferme ce que `open` a ouvert : si l'on ne le trouve pas, on montre où.
    private method expectEnd(open: Span, context: string) {
        let isNew = !panic && pos != errorPos;
        if (!expect(Kind.RightBrace, context) && isNew) { source.note(open, "Ouvert ici"); }
    }

    // `problem` : message si ce n'est pas du tout un nom.
    method(Name) expectName(problem: string) {
        let token = current();
        let unknown = Name { text: MISSING_NAME, span: token.span() };
        if (panic) { return unknown; }
        if (accept(Kind.Name)) { return Name { text: token.text, span: token.span() }; }
        if (token.text != "" && !at(Kind.StringText)) {
            error(token.span(), "« ${token.text} » est un mot de Gallop : il ne peut pas servir de nom.\nSolution : choisis un autre nom.");
            if (peek(1) != Kind.Name) { advance(); } // pas une vraie déclaration
        } else {
            error(token.span(), problem);
        }
        return unknown;
    }

    method(bool) enter() {
        depth++;
        if (depth <= MAX_DEPTH) { return true; }
        error(here(), "Il y a trop de blocs les uns dans les autres.\nSolution : range une partie de ce code dans une méthode.");
        return false;
    }

    method leave() { depth--; }

    // --- Types ---

    method(TypeRef) parseType() {
        let start = here();
        var type = TypeRef { span: start, shape: Shape.Named(MISSING_NAME, []) };
        if (panic) { return type; }
        if (at(Kind.LeftParen)) {
            if (!enter()) {
                leave();
                return type;
            }
            let params = parseTypeList();
            let isGroup = params.length == 1 && !at(Kind.Arrow); // ((int) => bool)[]
            if (!isGroup) {
                expect(Kind.Arrow, "dans un type de fonction : (int) => bool");
                let result = parseType(); // (int) => bool? renvoie un bool? : le « ? » y est lu
                leave();
                return TypeRef { span: since(start), shape: Shape.Function(params, result) };
            }
            leave();
            type = TypeRef { span: since(start), shape: params[0].shape, isNullable: params[0].isNullable };
        } else if (isTypeWord(current().kind) || at(Kind.Name)) {
            let isName = at(Kind.Name);
            if (peek(1) == Kind.To) {
                if (current().kind != Kind.IntType && current().kind != Kind.CharType) {
                    error(here(), "Une suite va d'un int à un autre, ou d'un char à un autre.\nSolution : écris « int.. » ou « char.. ».");
                }
                program.ranges++;
            }
            let rangeName = if (!isName && peek(1) == Kind.To) parseRangeName().text else null;
            var name = rangeName ?? advance().text;
            while (isName && pos != hostEnd && at(Kind.Dot) && peek(1) == Kind.Name) { // cartes.Point : celui du fichier importé
                advance();
                name += "." + advance().text;
            }
            if (!isName && at(Kind.Less)) { error(here(), "« ${name} » n'attend aucun type entre « < » et « > »."); }
            let args: TypeRef[] = if (isName && at(Kind.Less)) parseTypeArgs() else [];
            type = TypeRef { span: since(start), shape: Shape.Named(name, args) };
        } else if (accept(Kind.LeftBracket)) {      // [string: int]
            let first = parseType();
            let second = if (accept(Kind.Colon)) parseType() else null;
            if (accept(Kind.RightBracket)) {
                let element = written(first.span, "type");
                correct(since(start), if (second == null) "Dans un type, les crochets viennent après.\nSolution : écris « ${element}[] »."
                    else "Un dictionnaire s'écrit avec le type de ses valeurs devant, et celui de ses clés entre crochets.\nSolution : écris « ${written(second.span, "valeur")}[${element}] ».");
                type = TypeRef { span: since(start), shape: if (second == null) Shape.List(first) else Shape.Map(second, first) };
            } else { error(start, "Il manque un type ici."); }
        } else {
            error(start, "Il manque un type ici.");
        }
        while (!panic) {
            var shape = type.shape;
            let isDouble = at(Kind.Otherwise); // int??
            let isNullable = isDouble || at(Kind.Question);
            if (isNullable) {
                if (isDouble || type.isNullable) { error(here(), "Ce type accepte déjà null.\nSolution : un seul « ? » suffit."); }
                advance();
            } else {
                if (!accept(Kind.LeftBracket)) { break; }
                shape = parseBrackets(type);
            }
            type = TypeRef { span: since(type.span), shape: shape, isNullable: isNullable };
        }
        if (at(Kind.Arrow)) { error(here(), "Il manque des parenthèses à ce type de fonction.\nSolution : écris « (int) => bool »."); }
        return type;
    }

    method(TypeRef[]) parseTypeList() { // les types d'une parenthèse
        let types: TypeRef[] = [];
        advance();
        while (!at(Kind.RightParen) && !panic) {
            if (at(Kind.Name) && peek(1) == Kind.Colon) {
                error(here(), "Les paramètres d'un type de fonction n'ont pas de nom.\nSolution : écris « (int, string) => bool ».");
            }
            types.push(parseType());
            if (!accept(Kind.Comma)) { break; }
        }
        expect(Kind.RightParen, "pour fermer la parenthèse");
        return types;
    }

    // <int, string[]> : les types choisis, après le nom de ce qui les attend.
    method(TypeRef[]) parseTypeArgs() {
        let args: TypeRef[] = [];
        advance();
        while (!panic) {
            if (enter()) { args.push(parseType()); }
            leave();
            if (!accept(Kind.Comma)) { break; }
        }
        if (at(Kind.GreaterEqual)) { error(here(), "« >= » se lit ici comme « plus grand ou égal ».\nSolution : mets une espace entre « > » et « = »."); }
        else { expect(Kind.Greater, "après les types choisis : Pile<int>"); }
        return args;
    }

    // <T, U> : les noms des types que l'on choisira plus tard, dans une déclaration.
    method(Name[]) parseTypeParams() {
        let params: Name[] = [];
        if (panic || !at(Kind.Less)) { return params; }
        advance();
        while (!panic) {
            if (isTypeWord(current().kind)) {
                error(here(), "« ${current().text} » est déjà un type.\nPourquoi : entre « < » et « > », tu inventes un nom pour un type que l'on choisira plus tard.\nSolution : écris « <T> ».");
                return params;
            }
            params.push(expectName("Il manque le nom du type que l'on choisira plus tard.\nSolution : écris « <T> »."));
            if (!panic && (at(Kind.Colon) || at(Kind.Implements))) {
                error(here(), "« ${params.pop().text} » n'a rien à annoncer.\nPourquoi : je vérifie ce que tu en fais pour chaque type choisi.\nSolution : écris « <T> » tout court.");
                return params;
            }
            if (!accept(Kind.Comma)) { break; }
        }
        expect(Kind.Greater, "après les noms de types : <T>");
        return params;
    }

    // int.., le type d'une suite. Ce nom est aussi celui d'une struct de runtime/ranges.gp.
    private method(Name) parseRangeName() {
        let start = here();
        let word = advance().text;
        advance();
        return Name { text: word + "..", span: since(start) };
    }

    // Dans une expression, « < » ouvre-t-il une liste de types ? a < b reste une comparaison : une telle liste se ferme par
    // « > », et ce qui la suit ne peut pas être une valeur, sauf entre parenthèses.
    method(bool) atTypeArgs() {
        let end = skipTypeArgs(0, 0);
        return end > 0 && match (peek(end)) {
            LeftParen, LeftBrace, Dot, RightParen, RightBracket, RightBrace, Comma, Semicolon => true;
            else => false;
        };
    }

    // Les deux suivantes donnent la place du jeton qui suit une liste de types, ou un type ; -1 si ce n'en est pas une.
    method(int) skipTypeArgs(offset: int, level: int) {
        if (peek(offset) != Kind.Less) { return -1; }
        var i = offset;
        while (true) {
            i = skipType(i + 1, level + 1);
            if (i < 0) { return -1; }
            if (peek(i) == Kind.Greater) { return i + 1; }
            if (peek(i) != Kind.Comma) { return -1; }
        }
    }

    method(int) skipType(offset: int, level: int) {
        var i = offset;
        if (level > 40) { return -1; }
        if (peek(i) == Kind.LeftParen) { // (int) => bool
            while (peek(i) != Kind.RightParen) {
                if (peek(i + 1) == Kind.RightParen) { i++; break; }
                i = skipType(i + 1, level + 1);
                if (i < 0 || peek(i) != Kind.Comma && peek(i) != Kind.RightParen) { return -1; }
            }
            i++;
            if (peek(i) == Kind.Arrow) { return skipType(i + 1, level + 1); }
        } else if (isTypeWord(peek(i))) {
            i++;
            if (peek(i) == Kind.To) { i++; }        // int..
        } else if (peek(i) == Kind.Name) {
            var words = tokens[pos + i].text;
            i++;
            while (peek(i) == Kind.Dot && peek(i + 1) == Kind.Name && program.startsImport(words)) { // cartes.Point
                words += "." + tokens[pos + i + 1].text;
                i += 2;
            }
            if (peek(i) == Kind.Less) { i = skipTypeArgs(i, level); }
            if (i < 0) { return -1; }
        } else {
            return -1;
        }
        while (true) {
            if (peek(i) == Kind.Question) {
                i++;
            } else if (peek(i) != Kind.LeftBracket) {
                return i;
            } else if (peek(i + 1) == Kind.RightBracket) {
                i += 2;
            } else if (peek(i + 1) == Kind.Integer) {
                if (peek(i + 2) != Kind.RightBracket) { return -1; }
                i += 3;
            } else {
                i = skipType(i + 1, level + 1);
                while (i > 0 && peek(i) == Kind.Dot) { i += 2; }    // int[Grille.COTE]
                if (i < 0 || peek(i) != Kind.RightBracket) { return -1; }
                i++;
            }
        }
    }

    method(Shape) parseBrackets(type: TypeRef) { // après « [ » : type[], type[taille] ou valeur[clé]
        if (atSize(0)) { return parseSizes(type); }
        if (at(Kind.RightBracket) || panic) {
            expect(Kind.RightBracket, "dans un type de tableau : type[]");
            return Shape.List(type);
        }
        var key = TypeRef { span: here(), shape: Shape.Named(MISSING_NAME, []) };
        if (enter()) { key = parseType(); }
        leave();
        refuseCalculation();
        expect(Kind.RightBracket, "après le type des clés : valeur[clé]");
        return Shape.Map(type, key);
    }

    // Un nombre, ou un nom seul entre les crochets : N, Grille.N ou cartes.Grille.N.
    method(bool) atSize(offset: int) {
        if (peek(offset) != Kind.Name) { return peek(offset) == Kind.Integer; }
        var i = offset + 1;
        while (peek(i) == Kind.Dot && peek(i + 1) == Kind.Name) { i += 2; }
        return peek(i) == Kind.RightBracket;
    }

    method refuseCalculation() { // int[N * 2], int[NOMS[0].length]
        if (at(Kind.Dot) || operator() != null) {
            error(here(), "Une taille est un nombre ou une constante, pas un calcul.\nSolution : donne un nom à ce calcul avec « let TAILLE = ...; ».");
        }
    }

    // int[3][4] : trois fois int[4]. Les tailles sont dans l'ordre des indices.
    method(Shape) parseSizes(type: TypeRef) {
        let items: Bracket[] = [];
        while (!panic && (items.length == 0 || at(Kind.LeftBracket) && atSize(1))) {
            if (items.length > 0) { advance(); }
            let start = here();
            var token = advance();
            let isName = token.kind == Kind.Name;
            var owner: string? = null;
            while (isName && at(Kind.Dot) && (owner == null || program.startsImport(owner))) { // Grille.N, cartes.Grille.N
                advance();
                owner = if (owner == null) token.text else "${owner}.${token.text}";
                token = advance();
            }
            if (!isName) {
                if (token.integer == 0) { error(token.span(), "Un tableau de taille fixe a au moins une case."); }
                if (token.integer < 0) { error(token.span(), NUMBER_TOO_BIG); }
            }
            let span = since(start);
            refuseCalculation();
            expect(Kind.RightBracket, "après la taille : type[taille]");
            items.push(Bracket {
                span: span, size: if (isName) null else token.integer, owner: owner,
                name: if (isName) token.text else null
            });
        }
        if (items.any(b => b.name != null)) { return Shape.Brackets(type, items); }
        var element = type;
        while (items.length > 1) {
            element = TypeRef { span: since(type.span), shape: Shape.Fixed(element, items.pop().size!) };
        }
        return Shape.Fixed(element, items[0].size!);
    }

    // --- Expressions ---

    method(bool) atRange() { return at(Kind.To) || at(Kind.Until); }

    // Une suite entière, dont on a lu le début.
    private method(Expr) parseSteps(first: Expr) {
        let range = parseRange(first, true);
        program.ranges++;
        return Expr { span: range.span, kind: ExprKind.Range(range) };
    }

    // La fin d'une suite dont on a lu le début, et son pas s'il peut y en avoir un.
    method(Range) parseRange(first: Expr, hasStep: bool) {
        let isExclusive = advance().kind == Kind.Until;
        if (at(Kind.Dot) || at(Kind.Assign)) {
            error(here(), "Je ne sais pas où cette suite s'arrête.\nSolution : écris « 1..10 » pour aller jusqu'à 10, ou « 0..<10 » pour t'arrêter juste avant.");
        }
        let last = if (hasStep) parseEnd() else parseUnary();
        var step: Expr? = null;
        if (hasStep && at(Kind.Name) && current().text == "by") { // « by » reste un nom comme un autre ailleurs
            advance();
            step = parseEnd();
        }
        if (hasStep && atRange()) { error(here(), "Une suite n'a qu'un début et une fin.\nSolution : pour avancer de plus de 1, écris « 1..9 by 2 »."); }
        return Range { span: since(first.span), first: first, last: last, isExclusive: isExclusive, step: step };
    }

    // La fin ou le pas d'une suite : 0..n ?? 5 se lit 0..(n ?? 5), car une suite n'est pas null.
    private method(Expr) parseEnd() {
        if (at(Kind.If)) { return parseIfValue(); }
        let end = parseBinary(priority(Op.Otherwise) + 1);
        if (operator() != Op.Otherwise) { return end; }
        skipOperator();
        let other = parseOtherwise();
        return Expr { span: join(end.span, other.span), kind: ExprKind.Binary(Op.Otherwise, end, other) };
    }

    // Ce que l'on parcourt, ou ce que l'on donne à random(1..6) et à t.pushAll(1..6) : une suite écrite là n'est rangée dans aucune valeur.
    method(Expr) parseDraw() {
        let drawn = parseExpr();
        if (drawn.kind is Range) { program.ranges--; }
        return drawn;
    }

    method(Expr) parseExpr() {
        var result = Expr { span: here(), kind: ExprKind.Null };
        if (enter() && !panic) {
            if (at(Kind.If)) { result = parseIfValue(); }
            else if (atLambda()) { result = parseLambda(); }
            else { result = parseBinary(1); }
            if (at(Kind.Question) && !panic) { result = parseChoice(result); }
        }
        leave();
        return result;
    }

    // n > 2 ? a : b
    private method(Expr) parseChoice(condition: Expr) {
        let sign = advance().span();
        let first = parseExpr();
        if (panic || !accept(Kind.Colon)) {
            error(sign, "Je ne comprends pas ce « ? ».\nSolution : pour choisir entre deux valeurs, écris « if (condition) a else b ».");
            return condition;
        }
        let second = parseExpr();
        correct(sign, "« ? » et « : » ne choisissent pas entre deux valeurs.\nSolution : écris « if (${written(condition.span, "condition")}) ${written(first.span, "a")} else ${written(second.span, "b")} ».");
        return Expr { span: since(condition.span), kind: ExprKind.If(condition, first, second) };
    }

    method(Expr) parseString() {
        let start = advance().span();
        let parts: Expr[] = [];
        while (!panic) {
            let token = current();
            if (accept(Kind.StringText)) {
                if (token.text == "") { continue; }     // dans un texte entre """, il ne restait que le décalage
                parts.push(Expr { span: token.span(), kind: ExprKind.Text(token.text) });
            } else if (accept(Kind.InsertStart)) {
                if (at(Kind.InsertEnd)) {
                    error(join(token.span(), here()), "Il n'y a rien entre « \${ » et « } ».\nSolution : mets-y une valeur, ou retire-les.");
                    break;
                }
                parts.push(parseExpr());
                expect(Kind.InsertEnd, "pour fermer l'interpolation");
            } else {
                expect(Kind.StringEnd, "");
                break;
            }
        }
        // Une chaîne sans interpolation est un simple littéral.
        var kind = if (parts.length == 0) ExprKind.Text("") else ExprKind.Insert(parts);
        if (parts.length == 1) {
            if (parts[0].kind is Text) { kind = parts[0].kind; }
        }
        return Expr { span: since(start), kind: kind };
    }

    // Expressions séparées par des virgules, jusqu'à `end` non compris.
    method(Expr[]) parseList(end: Kind) { return parseList(end, () => parseExpr()); }

    method(Expr[]) parseList(end: Kind, parseItem: () => Expr) {
        let list: Expr[] = [];
        while (!at(end) && !panic) {
            if (end == Kind.RightParen && at(Kind.Name) && peek(1) == Kind.Colon) {
                correct(here(), "Les valeurs se donnent dans l'ordre, sans dire leur nom.\nSolution : retire « ${current().text}: ».");
                advance();
                advance();
            }
            list.push(parseItem());
            if (!accept(Kind.Comma)) { break; }
        }
        return list;
    }

    method(Expr[]) parseArgs() { return parseArgs(() => parseExpr()); }

    method(Expr[]) parseArgs(parseItem: () => Expr) {
        expect(Kind.LeftParen, "avant les arguments");
        let args = parseList(Kind.RightParen, parseItem);
        expect(Kind.RightParen, "après les arguments");
        return args;
    }

    // Le « ; » après un cas ou un champ. Avec des virgules partout, un seul message suffit.
    private method endItem(what: string, context: string) {
        if (at(Kind.Comma) && !panic) {
            if (!hasCommas) { correct(here(), "${what} se termine par « ; ».\nSolution : remplace cette virgule par « ; »."); }
            hasCommas = true;
            advance();
        } else if (!hasCommas || !at(Kind.RightBrace)) { expect(Kind.Semicolon, context); }
    }

    method(Expr) parseObject(name: Name) {
        let fields = parseFieldValues();
        return Expr { span: since(name.span), kind: ExprKind.Object(name, fields) };
    }

    method(FieldValue[]) parseFieldValues() {
        let fields: FieldValue[] = [];
        expect(Kind.LeftBrace, "");
        while (!at(Kind.RightBrace) && !panic) {
            let field = expectName("Il manque le nom d'un champ.");
            expect(Kind.Colon, "après le nom du champ");
            fields.push(FieldValue { name: field, value: parseExpr() });
            if (!accept(Kind.Comma)) { break; }
        }
        expect(Kind.RightBrace, "ou « , » après la valeur du champ");
        return fields;
    }

    // [a, b] est un tableau, [valeur; taille] aussi, [clé: valeur] un dictionnaire ; [] dépend du type attendu.
    method(Expr) parseListOrMap() {
        let start = advance().span();
        let first: Expr[] = [];
        let values: Expr[] = [];
        var isMap = false;
        while (!at(Kind.RightBracket) && !panic) {
            first.push(parseExpr());
            if (first.length == 1) { isMap = accept(Kind.Colon); }
            else if (isMap) { expect(Kind.Colon, "après la clé : [clé: valeur, ...]"); }
            if (isMap) { values.push(parseExpr()); }
            else if (first.length == 1 && accept(Kind.Semicolon)) {
                let count = parseExpr();
                expect(Kind.RightBracket, "après la taille : [valeur; taille]");
                return Expr { span: since(start), kind: ExprKind.Repeat(first[0], count) };
            }
            if (!accept(Kind.Comma)) { break; }
        }
        if (isMap) {
            expect(Kind.RightBracket, "ou « , » après une valeur du dictionnaire");
            return Expr { span: since(start), kind: ExprKind.Map(first, values) };
        }
        expect(Kind.RightBracket, "ou « , » après un élément du tableau");
        return Expr { span: since(start), kind: ExprKind.List(first) };
    }

    method(Expr) parsePrimary() {
        let token = current();
        let span = token.span();
        match (token.kind) {
            Integer => {
                advance();
                if (token.integer < 0) { error(span, NUMBER_TOO_BIG); }
                return Expr { span: span, kind: ExprKind.Integer(token.integer) };
            }
            Decimal => {
                advance();
                return Expr { span: span, kind: ExprKind.Decimal(token.decimal) };
            }
            Character => {
                advance();
                return Expr { span: span, kind: ExprKind.Character(token.integer) };
            }
            True, False => {
                advance();
                return Expr { span: span, kind: ExprKind.Boolean(token.kind == Kind.True) };
            }
            Null => {
                advance();
                return Expr { span: span, kind: ExprKind.Null };
            }
            This => {
                advance();
                return Expr { span: span, kind: ExprKind.This };
            }
            Super => {
                advance();
                if (!at(Kind.LeftParen)) { return Expr { span: span, kind: ExprKind.Super }; }
                let args = parseArgs();
                return Expr { span: since(span), kind: ExprKind.Call(null, Name { text: "super", span: span }, args) };
            }
            StringStart => return parseString();
            Match => {
                let choice = parseMatch(true);
                return Expr { span: since(span), kind: ExprKind.Match(choice) };
            }
            LeftParen => {
                advance();
                if (isTypeWord(current().kind) && peek(1) == Kind.RightParen) {     // (int) 3.5
                    let type = advance();
                    advance();
                    correct(since(span), "Pour convertir une valeur, les parenthèses vont autour d'elle, pas du type.\nSolution : écris « ${type.text}(valeur) ».");
                    let value = parseUnary();
                    return Expr { span: since(span), kind: ExprKind.Convert(Name { text: type.text, span: type.span() }, value) };
                }
                let inner = parseExpr();
                expect(Kind.RightParen, "pour fermer la parenthèse");
                return Expr { span: since(span), kind: inner.kind }; // les parenthèses comprises
            }
            LeftBracket => return parseListOrMap();
            If => {
                error(span, "Au milieu d'un calcul, un « if » se met entre parenthèses.\nSolution : écris « 1 + (if (condition) 2 else 3) ».");
                panic = false; // l'intention est claire
                return parseIfValue();
            }
            LeftBrace => {
                if (peek(1) is StringStart or Integer or Character or RightBrace || peek(1) == Kind.Name && peek(2) == Kind.Colon) {
                    error(span, "Un tableau et un dictionnaire s'écrivent entre crochets.\nSolution : écris « [1, 2] », ou « [\"Zoé\": 12] » pour un dictionnaire.");
                }
            }
            PlusPlus, MinusMinus => error(span, "${kindName(token.kind)} se met après la variable, et sur sa propre ligne.\nSolution : écris « i${written(span, "")}; ».");
            Name => {
                advance();
                let isBeforeName = at(Kind.Name) && !atJoint();
                if (isBeforeName && token.text == "new") {
                    correct(span, "« new » est de trop : le nom de la classe suffit.\nSolution : écris « ${current().text}${if (peek(1) == Kind.LeftBrace) " { ... }" else "(...)"} ».");
                    return parsePrimary();
                }
                if (isBeforeName && token.text == "lambda") { error(span, "Une fonction courte s'écrit avec « => ».\nSolution : écris « ${current().text} => ... »."); }
                if (at(Kind.StringStart) && token.text == "f" && tokens[pos].start == token.start + 1) {
                    correct(span, "« f » est de trop devant un texte.\nSolution : retire-le : « \${...} » suffit pour y mettre une valeur.");
                    return parseString();
                }
                let types = if (at(Kind.Less) && atTypeArgs()) parseTypeArgs() else null;
                let name = Name { text: token.text, span: span, types: types };
                if (at(Kind.LeftBrace)) { return parseObject(name); }
                if (types != null && !at(Kind.LeftParen)) { return Expr { span: since(span), kind: ExprKind.Generic(name) }; }
                if (!at(Kind.LeftParen)) { return Expr { span: span, kind: ExprKind.Variable(token.text) }; }
                let args = if (takesRange(name.text)) parseArgs(() => parseDraw()) else parseArgs();
                return Expr { span: since(span), kind: ExprKind.Call(null, name, args) };
            }
            Destructor => {
                parseDestructorCall();
                return Expr { span: span, kind: ExprKind.Null };
            }
            else => {}
        }
        if (isTypeWord(token.kind)) { // conversion : int(x)
            if (isLibrary && peek(1) == Kind.To) { return parseObject(parseRangeName()); }
            advance();
            expect(Kind.LeftParen, "après le type : type(valeur)");
            let value = parseExpr();
            expect(Kind.RightParen, "après la valeur à convertir");
            return Expr { span: since(span), kind: ExprKind.Convert(Name { text: token.text, span: span }, value) };
        }
        if (at(Kind.Let)) {
            error(span, MISPLACED_LET);
            panic = false; // l'intention est claire
            return parseNamed();
        }
        match (current().kind) {
            Return, Throw, Break, Continue =>
                error(span, "« ${current().text} » ne donne pas de valeur.\nSolution : écris-le seul, ou après « ?? » pour t'en aller si une valeur est null.");
            else => {}
        }
        error(span, "Il manque une valeur ici.");
        return Expr { span: span, kind: ExprKind.Null };
    }

    // Le nom qui suit un point, avec les types d'un appel comme carte.change<int>(...).
    method(Name) parseMemberName(missing: string) {
        let name = expectName(missing);
        if (panic || !at(Kind.Less) || !atTypeArgs()) { return name; }
        return Name { text: name.text, span: name.span, types: parseTypeArgs() };
    }

    method(Expr) parsePostfix() {
        var e = parsePrimary();
        while (!panic) {
            var kind = ExprKind.Null;
            if (accept(Kind.Dot)) {
                if (at(Kind.Destructor)) {
                    parseDestructorCall();
                    break;
                }
                let name = parseMemberName("Il manque un nom après « . ».");
                let from = if (at(Kind.LeftBrace)) wordsOf(e) else null;
                if (from != null && program.hasImport(from)) { // cartes.Point { x: 1 }
                    e = parseObject(Name { text: "${from}.${name.text}", span: since(e.span), types: name.types });
                    continue;
                }
                let isFilled = name.text != "random" && takesRange(name.text);
                kind = if (!at(Kind.LeftParen)) ExprKind.Field(e, name)
                    else ExprKind.Call(e, name, if (isFilled) parseArgs(() => parseDraw()) else parseArgs());
            } else if (accept(Kind.QuestionDot)) {
                let name = parseMemberName("Il manque un nom après « ?. ».");
                kind = ExprKind.Access(e, name, if (at(Kind.LeftParen)) parseArgs() else null);
            } else if (accept(Kind.LeftBracket)) {
                kind = ExprKind.Index(e, parseExpr());
                expect(Kind.RightBracket, "après l'indice");
            } else if (at(Kind.LeftParen)) { // f(1)(2), actions[0](), action!()
                kind = ExprKind.Apply(e, parseArgs());
            } else if (accept(Kind.Bang)) {
                kind = ExprKind.Unwrap(e);
            } else if (at(Kind.Name) && current().text == "with" && peek(1) == Kind.LeftBrace) { // ailleurs, « with » est un nom
                advance();
                kind = ExprKind.With(e, parseFieldValues());
            } else {
                break;
            }
            e = Expr { span: since(e.span), kind: kind };
        }
        return e;
    }

    method(Expr) parseUnary() {
        let token = current();
        let span = token.span();
        let isNot = atWord("not") && peek(1) is Name or True or False or This;
        if (isNot) { correct(span, "« not » s'écrit « ! ».\nSolution : écris « !${tokens[pos + 1].text} »."); }
        let op = match (token.kind) { Minus => Op.Negate; Bang => Op.Not; Tilde => Op.BitNot; else => if (isNot) Op.Not else null; };
        if (op == null) { return parsePostfix(); }
        advance();
        if (token.kind == Kind.Minus && at(Kind.Integer) && peek(1) != Kind.Dot) {
            // -9223372036854775808 n'est valide qu'avec son signe ; sans lui, l'int déborde
            // justement sur cette valeur.
            let value = current().integer;
            if (value >= 0 || value == -9223372036854775808) {
                advance();
                return Expr { span: since(span), kind: ExprKind.Integer(if (value < 0) value else -value) };
            }
        }
        let operand = if (enter()) parseUnary() else Expr { span: span, kind: ExprKind.Null };
        leave();
        return Expr { span: join(span, operand.span), kind: ExprKind.Unary(op, operand) };
    }

    // L'opérateur qui commence ici ; null s'il n'y en a pas. Le lexer ne réunit jamais deux « > », qui ferment aussi des types :
    // Pile<Pile<int>>. Ici, deux ou trois « > » collés font « >> » ou « >>> ».
    method(Op?) operator() {
        let count = shiftLength();
        if (count == 0) { return binaryOp(current().kind); }
        if (peek(count - 1) == Kind.GreaterEqual) { return null; }      // a >>= 2 : une affectation
        return if (count == 2) Op.ShiftRight else Op.ShiftRightZero;
    }

    // Le nombre de jetons de « >> », « >>> », « >>= » ou « >>>= » ; 0 si aucun ne commence ici.
    method(int) shiftLength() {
        if (!at(Kind.Greater)) { return 0; }
        var count = 1;
        while (count < 3 && peek(count - 1) == Kind.Greater && isGlued(count)) { count++; }
        return if (count == 1) 0 else count;
    }

    // Le jeton suivant, à cette distance, est-il un « > » ou un « >= » collé au précédent ?
    private method(bool) isGlued(offset: int) {
        if (peek(offset) != Kind.Greater && peek(offset) != Kind.GreaterEqual) { return false; }
        return tokens[pos + offset].start == tokens[pos + offset - 1].start + 1;
    }

    method skipOperator() { for (let i in 0..<max(shiftLength(), 1)) { advance(); } }

    // Opérateurs au moins aussi prioritaires que `minimum`.
    method(Expr) parseBinary(minimum: int) { return parseBinary(parseUnary(), minimum); }

    // `first` : le début, déjà lu.
    method(Expr) parseBinary(first: Expr, minimum: int) {
        var left = first;
        while (!panic) {
            if (atIs() && priority(Op.Equal) >= minimum) {
                advance();
                left = parseIs(left);
                continue;
            }
            if (atRange() && priority(Op.Otherwise) >= minimum) {      // a ?? 0..9 se lit a ?? (0..9), et x + 1..n se lit (x + 1)..n
                left = parseSteps(left);
                continue;
            }
            if (at(Kind.In) && priority(Op.Equal) >= minimum) {         // 1 in t
                let sign = advance().span();
                let list = parseBinary(priority(Op.Equal) + 1);
                correct(sign, "« in » ne sert qu'à parcourir, dans un « for ».\nSolution : écris « ${written(list.span, "t")}.contains(${written(left.span, "valeur")}) ».");
                left = Expr { span: join(left.span, list.span), kind: ExprKind.Call(list, Name { text: "contains", span: sign }, [left]) };
                continue;
            }
            let op = operator() ?? spokenOperator();
            if (op == null || priority(op) < minimum) { break; }
            let sign = here();
            skipOperator();
            if (op == Op.Multiply && at(Kind.Star)) {
                advance();
                correct(since(sign), "« ** » n'existe pas.\nSolution : écris « pow(${written(left.span, "a")}, ${written(here(), "b")}) ».");
            } else if (op is Equal or NotEqual && at(Kind.Assign)) {
                advance();
                correct(since(sign), "Deux signes suffisent.\nSolution : écris « ${opText(op)} ».");
            } else if (op == Op.Less && at(Kind.Greater)) {
                advance();
                correct(since(sign), "« <> » n'existe pas.\nSolution : écris « != ».");
            }
            let right = if (op == Op.Otherwise) parseOtherwise() else parseBinary(priority(op) + 1);
            left = Expr { span: join(left.span, right.span), kind: ExprKind.Binary(op, left, right) };
        }
        return left;
    }

    // « and » et « or » : aucun nom ne peut venir juste après une valeur.
    private method(Op?) spokenOperator() {
        if (!atWord("and") && !atWord("or") || !(startsPattern(peek(1)) || peek(1) is LeftParen or Bang or This)) { return null; }
        let op = if (atWord("and")) Op.And else Op.Or;
        correct(here(), "« ${current().text} » s'écrit « ${opText(op)} ».\nSolution : écris « a ${opText(op)} b ».");
        return op;
    }

    // « is », après une valeur et devant un motif ; ailleurs, c'est un nom comme un autre.
    method(bool) atIs() {
        return atWord("is") && (startsPattern(peek(1)) || peek(1) is LeftParen or Bang);
    }

    // De même pour « or », après un motif et devant un autre.
    private method(bool) atOr() { return atWord("or") && startsPattern(peek(1)); }

    // Un mot qui prolonge la valeur d'avant : dans « new is Vide » ou « 1..new by 2 », « new » est donc une variable.
    private method(bool) atJoint() { return atIs() || atWord("by") || atWord("and") || atWord("or") || atWord("with") && peek(1) == Kind.LeftBrace; }

    private method(bool) startsPattern(kind: Kind) {
        return match (kind) { Name, Integer, Decimal, Character, StringStart, True, False, Null, Minus => true; else => false; };
    }

    // valeur is Rond(r) : le motif est celui d'un « match ».
    method(Expr) parseIs(value: Expr) {
        let isNot = at(Kind.Bang) || atWord("not") && peek(1) == Kind.Name;
        if (isNot) {
            error(here(), "« is not » n'existe pas.\nSolution : pour le contraire de « is », écris « !(x is Vide) ».");
            return value;
        }
        let pattern = if (at(Kind.LeftParen)) null else parsePattern();
        if (pattern == null) {
            error(here(), "« is » est suivi d'un cas, sans parenthèses.\nSolution : pour plusieurs cas, écris « x is Rond or Carre ».");
            return value;
        }
        if (!atOr()) { return Expr { span: join(value.span, pattern.span), kind: ExprKind.Is(value, pattern) }; }
        let patterns = [pattern];
        while (!panic && atOr()) {
            advance();
            patterns.push(parsePattern());
        }
        let whole = Pattern { span: join(pattern.span, patterns.last().span), kind: PatternKind.OneOf(patterns) };
        return Expr { span: join(value.span, whole.span), kind: ExprKind.Is(value, whole) };
    }

    // a ?? b ?? c se lit a ?? (b ?? c) : on essaie chaque valeur, de gauche à droite.
    method(Expr) parseOtherwise() {
        match (current().kind) { Return, Throw, Break, Continue => return parseLeave(); LeftBrace => return parseInstead(); else => {} }
        let right = if (enter()) parseBinary(priority(Op.Otherwise)) else Expr { span: here(), kind: ExprKind.Null };
        leave();
        return right;
    }

    // valeur ?? return null : si la valeur est null, on s'en va au lieu de lui en donner une autre.
    method(Expr) parseLeave() {
        let word = current();
        let exit = parseExit();
        match (word.kind) {
            Break, Continue => {
                if (let op = operator() && priority(op) >= priority(Op.Otherwise)) {
                    error(here(), "« ${word.text} » ne se calcule pas.\nSolution : ajoute des parenthèses, « (a ?? ${word.text}) ${opText(op)} b ».");
                }
            }
            else => {}
        }
        return Expr { span: exit.span, kind: ExprKind.Leave(exit) };
    }

    // valeur ?? { ... } : ce que l'on fait si la valeur est null, avant de s'en aller, ou d'en donner une autre avec « give ».
    private method(Expr) parseInstead() {
        let start = here();
        let wasGiven = hasGiven;
        hasGiven = false;
        let body = if (enter()) parseGiving(start) else Stmt { span: start, kind: StmtKind.Break };
        leave();
        let isGiven = hasGiven;
        hasGiven = wasGiven;
        let span = since(start);
        if (!isGiven) { return Expr { span: span, kind: ExprKind.Leave(body) }; }
        let arm = Arm { span: start, isElse: true, patterns: [], body: body, value: null };
        return Expr { span: span, kind: ExprKind.Match(Choice {
            span: start, value: Expr { span: start, kind: ExprKind.Boolean(true) }, isValue: true, isBlock: true, arms: [arm]
        }) };
    }

    // return valeur, throw erreur, break ou continue, sans ce qui les termine.
    method(Stmt) parseExit() {
        let start = here();
        let word = advance().kind;
        let isAlone = match (current().kind) { Semicolon, RightParen, RightBracket, RightBrace, Comma => true; else => false; };
        if (word == Kind.Return) {
            let value = if (isAlone) null else parseExpr();
            return Stmt { span: since(start), kind: StmtKind.Return(value) };
        }
        if (word == Kind.Throw) {
            if (isAlone) { error(here(), "« throw » attend l'erreur à lancer.\nSolution : pour relancer celle que tu viens d'attraper, écris « throw e; »."); }
            let value = parseExpr();
            return Stmt { span: since(start), kind: StmtKind.Throw(value) };
        }
        return Stmt { span: start, kind: if (word == Kind.Break) StmtKind.Break else StmtKind.Continue };
    }

    // nom: type ; le type est facultatif si `isTyped` est faux.
    method(Param) parseParam(isTyped: bool) {
        if (isTypeWord(current().kind) && peek(1) == Kind.Name) {
            error(here(), "Le nom d'un paramètre vient avant son type.\nSolution : écris « ${tokens[pos + 1].text}: ${current().text} ».");
        }
        let name = expectName("Il manque le nom d'un paramètre.");
        if (!isTyped && !at(Kind.Colon)) { return Param { name: name, type: null }; }
        expect(Kind.Colon, "après le nom du paramètre : nom: type");
        let type = parseType();
        if (at(Kind.Assign) && !panic) {
            correct(here(), "Un paramètre n'a pas de valeur choisie d'avance.\nSolution : écris une seconde méthode du même nom, sans « ${name.text} », qui appelle celle-ci.");
            advance();
            parseExpr();
        }
        return Param { name: name, type: type };
    }

    // Une fonction commence ici : x =>, (), (x), (x, ou (x:. Une parenthèse suivie d'un
    // nom seul n'en est une que si « => » vient après.
    method(bool) atLambda() {
        if (at(Kind.Name)) { return peek(1) == Kind.Arrow; }
        if (!at(Kind.LeftParen)) { return false; }
        if (peek(1) == Kind.RightParen) { return true; }
        if (isTypeWord(peek(1))) { return peek(2) == Kind.Name; } // (int x) : message utile
        if (peek(1) != Kind.Name) { return false; }
        return peek(2) is Colon or Comma || (peek(2) == Kind.RightParen && peek(3) == Kind.Arrow);
    }

    method(Expr) parseLambda() { // x => expression, (x: int, y: int) => { ... }
        let start = here();
        let params: Param[] = [];
        if (accept(Kind.LeftParen)) {
            while (!at(Kind.RightParen) && !panic) {
                params.push(parseParam(false));
                if (!accept(Kind.Comma)) { break; }
            }
            expect(Kind.RightParen, "après les paramètres");
        } else {
            params.push(parseParam(false));
        }
        expect(Kind.Arrow, "après les paramètres d'une fonction");
        if (at(Kind.LeftBrace)) {
            let outer = isGiving;
            isGiving = false;
            let block = parseBlock();
            isGiving = outer;
            return Expr { span: since(start), kind: ExprKind.LambdaBlock(params, block) };
        }
        let body = parseExpr();
        match (current().kind) {
            Assign, PlusAssign, MinusAssign, StarAssign, SlashAssign, PercentAssign, OtherwiseAssign, PlusPlus, MinusMinus,
            AmpAssign, PipeAssign, CaretAssign, ShiftLeftAssign, Greater =>     // « > » : le début de « >>= »
                error(here(), "Dans une fonction courte, on ne peut pas changer une variable.\nSolution : ajoute des accolades, « x => { ... } ».");
            else => {}
        }
        return Expr { span: since(start), kind: ExprKind.Lambda(params, body) };
    }

    // if (condition) valeur else valeur ; « else if » vient de la deuxième valeur.
    method(Expr) parseIfValue() {
        let start = advance().span();
        let condition = parseCondition("if");
        let first = parseBranch();
        expect(Kind.Else, "après la première valeur : if (condition) valeur else valeur");
        let second = parseBranch();
        return Expr { span: since(start), kind: ExprKind.If(condition, first, second) };
    }

    method(Expr) parseBranch() {
        if (at(Kind.LeftBrace)) {
            error(here(), "Ce « if » donne une valeur : il s'écrit sans accolades.\nSolution : écris « if (condition) valeur else valeur ».");
        }
        return parseExpr();
    }

    // --- Instructions ---

    method(Stmt) parseLet() {
        let start = here();
        let isWeak = accept(Kind.Weak);
        let isVar = accept(Kind.Var);
        if (!isVar && !accept(Kind.Let)) { expect(Kind.Var, "après « weak »"); }
        let binding = bindingOf(isWeak, isVar);
        let name = expectName("Il manque le nom de la variable.");
        let type = if (accept(Kind.Colon)) parseType() else null;
        let value = if (accept(Kind.Assign)) parseExpr() else null;
        return Stmt { span: since(start), kind: StmtKind.Let(name, binding, type, value) };
    }

    // Déclaration, affectation ou appel, sans le « ; » final.
    method(Stmt) parseSimple() {
        if (at(Kind.Let) || at(Kind.Var) || at(Kind.Weak)) { return parseLet(); }
        let target = parseExpr();
        var op: Op? = null;
        var isAssign = true;
        var isStep = false;
        match (current().kind) {
            Assign => {}
            PlusAssign => op = Op.Add;
            MinusAssign => op = Op.Subtract;
            StarAssign => op = Op.Multiply;
            SlashAssign => op = Op.Divide;
            PercentAssign => op = Op.Modulo;
            OtherwiseAssign => op = Op.Otherwise;
            AmpAssign => op = Op.BitAnd;
            PipeAssign => op = Op.BitOr;
            CaretAssign => op = Op.BitXor;
            ShiftLeftAssign => op = Op.ShiftLeft;
            Greater => op = if (shiftLength() == 2) Op.ShiftRight else Op.ShiftRightZero;   // « >>= » ou « >>>= »
            PlusPlus => { op = Op.Add; isStep = true; }
            MinusMinus => { op = Op.Subtract; isStep = true; }
            else => isAssign = false;
        }
        if (!isAssign || panic) { return Stmt { span: target.span, kind: StmtKind.Evaluate(target) }; }
        // i++ est une autre écriture de i += 1
        let sign = here();
        skipOperator();
        let value = if (isStep) Expr { span: sign, kind: ExprKind.Integer(1) } else parseExpr();
        return Stmt { span: since(target.span), kind: StmtKind.Assign(target, op, value) };
    }

    method(Expr) parseCondition(keyword: string) {
        expect(Kind.LeftParen, "après « ${keyword} » : ${keyword} (${if (keyword == "match") "valeur" else "condition"}) { ... }");
        let condition = parseTests();
        if (at(Kind.Assign)) { error(here(), "« = » donne une valeur, il ne compare pas.\nSolution : pour comparer, écris « == »."); }
        if (at(Kind.Comma) && condition.kind is Is) { error(here(), "Après « is », les cas ne se séparent pas par une virgule.\nSolution : écris « c is 'a' or 'b' »."); }
        expect(Kind.RightParen, "après la condition");
        return condition;
    }

    // Une condition. Ses tests, réunis par « && », peuvent nommer des valeurs : let p = trouve(nom) && p.age > 18
    method(Expr) parseTests() {
        if (at(Kind.If) || atLambda()) { return parseExpr(); }
        var hasNames = false;
        let parseTest = () => {
            let isNamed = at(Kind.Let) || at(Kind.Var);
            hasNames = hasNames || isNamed;
            return if (isNamed) parseNamed() else parseBinary(priority(Op.And) + 1);
        };
        var result = Expr { span: here(), kind: ExprKind.Null };
        if (enter()) {
            result = parseTest();
            while (!panic && accept(Kind.And)) {
                let next = parseTest();
                result = Expr { span: join(result.span, next.span), kind: ExprKind.Binary(Op.And, result, next) };
            }
            if (hasNames && at(Kind.Or)) {
                error(here(), "Avec « || », je ne saurais pas si la valeur nommée par « let » existe.\nSolution : écris deux « if ».");
            }
            if (!panic) { result = parseBinary(result, 1); }
            if (at(Kind.Question) && !panic) { result = parseChoice(result); }
        }
        leave();
        return result;
    }

    // let x = valeur, dans une condition
    method(Expr) parseNamed() {
        let start = here();
        if (at(Kind.Var)) {
            error(start, "Il manque « let » devant le nom de cette valeur.\nSolution : écris « if (let x = valeur) ».");
            panic = false; // l'intention est claire
        }
        advance();
        let name = expectName("Il manque le nom de la variable après « let ».");
        if (at(Kind.Colon)) { error(here(), "Le type ne s'écrit pas ici : c'est celui de la valeur, sans son « ? »."); }
        expect(Kind.Assign, "après le nom : if (let ${name.text} = valeur)");
        let value = parseBinary(priority(Op.And) + 1);
        return Expr { span: since(start), kind: ExprKind.Let(name, value) };
    }

    // Le début d'une suite, d'abord lu comme un motif ordinaire.
    method(Expr) boundOf(kind: PatternKind, span: Span) {
        match (kind) {
            Value(value) => return value;
            Case(owner, name, bindings, _) => {
                if (bindings != null) { refuseBound(span); }
                let short = Span { start: span.end() - name.length, length: name.length };
                let base = if (owner != null) Expr { span: span, kind: ExprKind.Variable(owner) } else null;
                return Expr {
                    span: span,
                    kind: if (base != null) ExprKind.Field(base, Name { text: name, span: short }) else ExprKind.Variable(name)
                };
            }
            else => {
                refuseBound(span);
                return Expr { span: span, kind: ExprKind.Null };
            }
        }
    }

    method refuseBound(span: Span) { error(span, "Une suite commence par un nombre, un caractère ou une constante."); }

    method(Pattern) parsePattern() {
        let start = here();
        var kind = PatternKind.Null;
        if (at(Kind.Name)) {
            var owner: string? = null;
            var name = advance().text;
            var types = if (at(Kind.Less)) parseTypeArgs() else null;
            while (accept(Kind.Dot)) { // Direction.Nord est accepté aussi, et cartes.Direction.Nord
                owner = if (owner == null) name else "${owner}.${name}";
                name = expectName("Il manque le nom d'un cas.").text;
                if (types == null && at(Kind.Less)) { types = parseTypeArgs(); }
            }
            let bindings = if (accept(Kind.LeftParen)) parseBindings() else null;
            kind = PatternKind.Case(owner, name, bindings, types);
        } else if (at(Kind.If)) {
            error(start, "Ici, il faut un cas ou une valeur, pas une condition.\nSolution : teste ta condition après « => ».");
        } else if (!accept(Kind.Null)) {
            kind = PatternKind.Value(parseUnary());
        }
        if (atRange()) { kind = PatternKind.Range(parseRange(boundOf(kind, since(start)), false)); }
        return Pattern { span: since(start), kind: kind };
    }

    method(Name[]) parseBindings() {
        let names: Name[] = [];
        while (!at(Kind.RightParen) && !panic) {
            names.push(expectName("Il manque un nom pour cette donnée du cas."));
            if (!accept(Kind.Comma)) { break; }
        }
        expect(Kind.RightParen, "après les noms donnés aux données du cas");
        return names;
    }

    // Comme instruction, chaque cas contient une instruction ; comme expression, une valeur.
    method(Choice) parseMatch(isValue: bool) {
        let start = advance().span();
        let choice = Choice { span: start, value: parseCondition("match"), isValue: isValue };
        let open = here();
        if (!enter() || !expect(Kind.LeftBrace, "pour ouvrir le « match »")) {
            leave();
            return choice;
        }
        let hadCommas = hasCommas;
        hasCommas = false;
        while (!at(Kind.RightBrace) && !at(Kind.End) && !panic) {
            let before = pos;
            choice.arms.push(parseArm(isValue));
            if (panic && !isValue) {
                resume();
                if (pos == before) { advance(); }
            }
        }
        hasCommas = hadCommas;
        if (panic) { skipBraces(); } // l'analyse reprendra après l'accolade fermante de ce match
        leave();
        expectEnd(open, "pour fermer le « match »");
        return choice;
    }

    method(Arm) parseArm(isValue: bool) {
        let start = here();
        let patterns: Pattern[] = [];
        if (atWord("case") && startsPattern(peek(1))) {
            correct(start, "« case » est de trop : un cas commence par sa valeur.\nSolution : écris « 1 => ...; ».");
            advance();
        }
        var isElse = accept(Kind.Else);
        if (!isElse && (atWord("_") || atWord("default")) && peek(1) is Arrow or Colon) {
            correct(here(), "Tous les autres cas se disent « else ».\nSolution : écris « else => ...; ».");
            advance();
            isElse = true;
        }
        if (!isElse) {
            patterns.push(parsePattern());
            while (!panic && accept(Kind.Comma)) { patterns.push(parsePattern()); }
            if (!panic && atOr()) { error(here(), "Dans un « match », les cas se séparent par une virgule.\nSolution : écris « Nord, Sud => ... »."); }
        }
        if (at(Kind.Colon) && !panic && pos == errorPos + 1 + patterns.length) {
            advance();                      // « case 1: », déjà signalé
        } else if (at(Kind.Colon) && !panic) {
            correct(here(), "Un cas et ce qu'il fait sont séparés par « => ».\nSolution : écris « 1 => ...; ».");
            advance();
        } else { expect(Kind.Arrow, "après le motif : motif => ..."); }
        var body: Stmt? = null;
        var value: Expr? = null;
        if (isValue) {
            if (at(Kind.LeftBrace)) {
                let wasGiven = hasGiven;
                body = parseGiving(start);
                hasGiven = wasGiven;
            }
            else {
                match (current().kind) {
                    Return, Throw, Break, Continue => {
                        error(here(), "Ce « match » donne une valeur, et ce cas n'en donne pas.\nSolution : pour t'en aller dans ce cas, écris "
                            + "« => { ${current().text}${if (at(Kind.Return) || at(Kind.Throw)) " ..." else ""}; } ».");
                        panic = false;
                        parseExit();
                        expect(Kind.Semicolon, "après la valeur du cas");
                        return Arm { span: start, isElse: isElse, patterns: patterns, body: null, value: Expr { span: start, kind: ExprKind.Null } };
                    }
                    else => {
                        if (atGive()) {
                            error(here(), "Sans accolades, la valeur du cas s'écrit seule.\nSolution : retire « give ».");
                            panic = false;
                            advance();
                        }
                    }
                }
                value = parseExpr();
                endItem("Chaque cas d'un « match »", "après la valeur du cas");
            }
        } else if (!panic) {
            body = parseStmt();
        }
        if (at(Kind.Semicolon) && !panic && previous().kind == Kind.RightBrace) {
            error(here(), "Le bloc d'un cas se termine par « } ».\nSolution : retire ce « ; ».");
            panic = false;
            advance();
        }
        return Arm { span: start, isElse: isElse, patterns: patterns, body: body, value: value };
    }

    // Le bloc d'un cas qui donne sa valeur avec « give ».
    private method(Stmt) parseGiving(start: Span) {
        let outer = isGiving;
        isGiving = true;
        let block = parseBlock();
        isGiving = outer;
        inner.push(block);
        return Stmt { span: start, kind: StmtKind.Nested(block) };
    }

    // « give » reste un nom comme un autre, sauf devant une valeur. Hors d'un tel bloc, give(3) appelle une méthode.
    private method(bool) atGive() {
        if (!atWord("give")) { return false; }
        return match (peek(1)) {
            Name, Integer, Decimal, Character, StringStart, True, False, Null, This, Super, If, Match, Bang, Tilde => true;
            LeftParen, LeftBracket, Minus, Semicolon => isGiving;
            else => false;
        };
    }

    method(Stmt) parseIf() {
        let start = advance().span();
        let condition = parseCondition("if");
        let body = parseBlock();
        var otherwise: Stmt? = null;
        // Dans un match, « else => » est le cas suivant, pas la suite de ce if.
        if (at(Kind.Else) && peek(1) != Kind.Arrow) {
            advance();
            if (at(Kind.If)) {
                if (enter()) { otherwise = parseIf(); }
                leave();
            } else {
                let span = here();
                otherwise = Stmt { span: span, kind: StmtKind.Nested(parseBlock()) };
            }
        }
        return Stmt { span: start, kind: StmtKind.If(condition, body, otherwise) };
    }

    method(Stmt) parseFor() {
        let start = advance().span();
        expect(Kind.LeftParen, "après « for »");
        let isDeclared = at(Kind.Let) || at(Kind.Var);
        let offset = if (isDeclared) 1 else 0;
        let isForEach = peek(offset + 1) == Kind.In || (isDeclared && peek(offset + 1) == Kind.Comma);
        if (peek(offset) == Kind.Name && isForEach) {
            if (!at(Kind.Let)) {
                let isPair = peek(offset + 1) == Kind.Comma && peek(offset + 2) == Kind.Name;
                let names = tokens[pos + offset].text + (if (isPair) ", " + tokens[pos + offset + 2].text else "");
                error(here(), "${if (isDeclared) "La variable d'un parcours se déclare avec « let », pas avec « var »" else "Il manque « let » devant la variable du parcours"}.\n"
                    + "Solution : écris « for (let ${names} in ...) ».");
                panic = false; // l'intention est claire : la suite s'analyse normalement
            }
            if (isDeclared) { advance(); }
            let name = expectName("Il manque le nom de la variable.");
            let second = if (accept(Kind.Comma)) expectName("Il manque le nom de la seconde variable.") else null;
            expect(Kind.In, "dans l'en-tête du parcours : for (let clé, valeur in dictionnaire)");
            let values = parseDraw();
            expect(Kind.RightParen, "après ce qu'il faut parcourir");
            if (values.kind is Range(range)) {
                if (second != null) { error(second.span, "Une suite se parcourt avec une seule variable."); }
                return Stmt { span: start, kind: StmtKind.ForRange(name, range, parseBlock()) };
            }
            return Stmt { span: start, kind: StmtKind.ForEach(name, second, values, parseBlock()) };
        }
        let isTyped = atTypedName();        // for (int i = 0; ...)
        let first = if (at(Kind.Semicolon)) null else if (isTyped) parseTyped(true) else parseSimple();
        if (!isTyped) { expect(Kind.Semicolon, "après l'initialisation : for (init; condition; pas)"); }
        let condition = if (at(Kind.Semicolon)) null else parseExpr();
        expect(Kind.Semicolon, "après la condition : for (init; condition; pas)");
        let step = if (at(Kind.RightParen)) null else parseSimple();
        expect(Kind.RightParen, "après l'en-tête du for");
        return Stmt { span: start, kind: StmtKind.For(first, condition, step, parseBlock()) };
    }

    method(Stmt) parseStmt() {
        let outer = inner;
        inner = [];
        let statement = parseOne();
        statement.inner = inner;
        inner = outer;
        return statement;
    }

    private method(Stmt) parseOne() {
        let start = here();
        var statement = Stmt { span: start, kind: StmtKind.Break };
        match (current().kind) {
            If => return parseIf();
            For => return parseFor();
            Match => return Stmt { span: start, kind: StmtKind.Match(parseMatch(false)) };
            While => {
                advance();
                let condition = parseCondition("while");
                return Stmt { span: start, kind: StmtKind.While(condition, parseBlock()) };
            }
            LeftBrace => return Stmt { span: start, kind: StmtKind.Nested(parseBlock()) };
            Return, Throw, Break, Continue => statement = parseExit();
            Try => return parseTry();
            Catch, Finally => error(start, "Il n'y a pas de « try » avant ce « ${current().text} ».\nSolution : écris d'abord « try { ... } ».");
            Else => error(start, "Il n'y a pas de « if » avant ce « else ».\nSolution : écris d'abord « if (condition) { ... } ».");
            else => {
                if (atGive()) {
                    advance();
                    if (at(Kind.Semicolon)) { error(here(), "« give » attend une valeur.\nSolution : écris « give x; »."); }
                    hasGiven = true;
                    statement = Stmt { span: start, kind: StmtKind.Give(parseExpr()) };
                }
                else if (at(Kind.Name) && isBadStart()) { return parseHabit(); }
                else if (atTypedName()) { return parseTyped(false); }
                else { statement = parseSimple(); }
            }
        }
        if (isGiving && at(Kind.RightBrace) && !panic && statement.kind is Evaluate) {
            error(here(), "Cette valeur ne sert à rien toute seule.\nSolution : pour que le cas la donne, écris « give valeur; ».");
            panic = false;
            return statement;
        }
        expect(Kind.Semicolon, "à la fin de l'instruction");
        return statement;
    }

    // elif (...), switch (...) : ces mots seraient des noms de méthodes comme les autres, s'il n'y avait pas ce qui les suit.
    private method(bool) isBadStart() {
        let word = current().text;
        if (isMethodWord(word)) { return peek(1) == Kind.Name; }
        if (statementHabit(word) == null) { return false; }
        return match (word) {
            "do", "loop", "repeat", "except", "rescue" => peek(1) is LeftBrace or Colon;
            "pass" => peek(1) == Kind.Semicolon;
            "raise", "using", "defer", "case", "when" => peek(1) is Name or StringStart or Integer;
            else => {                       // le bloc qui suit la parenthèse
                if (peek(1) != Kind.LeftParen) { give peek(1) is Name or Integer; }
                var i = 2;
                var open = 1;
                while (open > 0 && !(peek(i) is End or Semicolon)) {
                    if (peek(i) == Kind.LeftParen) { open++; }
                    if (peek(i) == Kind.RightParen) { open--; }
                    i++;
                }
                give peek(i) == Kind.LeftBrace;
            }
        };
    }

    private method(Stmt) parseHabit() {
        let start = here();
        let word = current().text;
        if (isMethodWord(word)) {
            error(start, "Une méthode ne se déclare pas à l'intérieur d'une autre.\nSolution : sors-la de celle-ci, et écris « method ${tokens[pos + 1].text}(...) { ... } ».");
            return Stmt { span: start, kind: StmtKind.Break };
        }
        error(start, "« ${word} » n'existe pas.\nSolution : ${statementHabit(word)!}.");
        if (word is "elif" or "elsif" or "elseif" or "elseIf" && peek(1) == Kind.LeftParen) {
            panic = false;
            return parseIf();
        }
        if (peek(1) == Kind.LeftBrace) {        // do { ... } while (...);
            panic = false;
            advance();
            let block = parseBlock();
            if (word == "do" && accept(Kind.While)) { parseCondition("while"); accept(Kind.Semicolon); }
            return Stmt { span: start, kind: StmtKind.Nested(block) };
        }
        return Stmt { span: start, kind: StmtKind.Break };
    }

    // int n = 3; ou const n = 3; : un type, ou un mot que l'on prend pour un, puis un nom.
    private method(bool) atTypedName() {
        let end = skipType(0, 0);
        return end > 0 && peek(end) == Kind.Name && peek(end + 1) is Assign or Semicolon or Colon;
    }

    private method(Stmt) parseTyped(isCounter: bool) {
        let start = here();
        let word = current().text;
        let end = skipType(0, 0);
        let name = tokens[pos + end].text;
        let isLet = isLetWord(word) && end == 1;
        let type = if (isLet) "" else ": " + written(join(start, tokens[pos + end - 1].span()), "type");
        let value = if (peek(end + 1) == Kind.Assign) " = ..." else "";
        correct(join(start, tokens[pos + end - 1].span()), if (isCounter) "Une variable qui change commence par « var ».\nSolution : écris « var ${name}${value}; », ou plus simplement « for (let ${name} in 0..<10) { ... } »."
            else "Une variable commence par « let », ou par « var » si elle change ensuite.\nSolution : écris « ${if (value == "") "var" else "let"} ${name}${if (value == "") type else ""}${value}; ».");
        for (let _ in 1..end) { advance(); }
        let named = expectName("Il manque le nom de la variable.");
        let typeRef = if (accept(Kind.Colon)) parseType() else null;
        let given = if (accept(Kind.Assign)) parseExpr() else null;
        let statement = Stmt { span: since(start), kind: StmtKind.Let(named, bindingOf(false, true), typeRef, given) };
        expect(Kind.Semicolon, "à la fin de l'instruction");
        return statement;
    }

    // try { ... } catch (e: SoldeInsuffisant) { ... } catch (e) { ... } finally { ... }
    method(Stmt) parseTry() {
        let start = advance().span();
        let body = parseBlock();
        let handlers: Handler[] = [];
        while (!panic && at(Kind.Catch)) { handlers.push(parseHandler()); }
        let last = if (!panic && accept(Kind.Finally)) parseBlock() else null;
        if (last != null && (at(Kind.Catch) || at(Kind.Finally))) {
            error(here(), "« finally » s'écrit une seule fois, après tous les « catch ».");
        } else if (handlers.length == 0 && last == null) {
            error(start, "Ce « try » n'a pas de suite.\nSolution : ajoute « catch (e) { ... } » ou « finally { ... } » après lui.");
        }
        return Stmt { span: start, kind: StmtKind.Try(body, handlers, last) };
    }

    method(Handler) parseHandler() {
        let start = advance().span();
        if (at(Kind.LeftBrace)) {
            error(here(), "Il manque un nom pour l'erreur attrapée.\nSolution : écris « catch (e) { ... } ».");
            panic = false; // l'intention est claire : la suite s'analyse normalement
            return Handler { span: start, name: Name { text: MISSING_NAME, span: start }, type: null, body: parseBlock() };
        }
        expect(Kind.LeftParen, "après « catch » : catch (e) { ... }");
        let name = expectName("Il manque un nom pour l'erreur attrapée.\nSolution : écris « catch (e) { ... } ».");
        if (!panic && at(Kind.Name)) {
            error(here(), "Le type se place après le nom.\nSolution : écris « catch (${current().text}: ${name.text}) ».");
        }
        let type = if (accept(Kind.Colon)) parseType() else null;
        expect(Kind.RightParen, "après l'erreur attrapée");
        return Handler { span: start, name: name, type: type, body: parseBlock() };
    }

    method(Block) parseBlock() {
        let block = Block { close: here() };
        let open = here();
        if (panic || !expect(Kind.LeftBrace, "pour ouvrir le bloc")) { return block; }
        if (enter()) {
            while (!at(Kind.RightBrace) && !at(Kind.End) && !atDeclaration()) {
                let before = pos;
                block.statements.push(parseStmt());
                if (panic) {
                    resume();
                    if (pos == before) { advance(); } // garantit la progression
                }
            }
        }
        leave();
        block.close = here();
        if (atDeclaration()) {
            error(here(), "« ${current().text} » n'a rien à faire dans ${if (inTest) "un test" else "une méthode"}.\nSolution : il manque sans "
                + "doute « } » un peu plus haut.");
        } else {
            expectEnd(open, "pour fermer le bloc");
        }
        return block;
    }

    // --- Reprise après une erreur ---

    method(bool) atVisibility() { return at(Kind.Private) || at(Kind.Protected) || at(Kind.Public); }

    // Ce que précèdent « private », « protected », « public », « abstract » et « override ».
    method(Kind) declared() {
        var next = if (atVisibility()) 1 else 0;
        while (peek(next) is Override or Abstract) { next++; }
        return peek(next);
    }

    method(bool) atMember() {
        return match (declared()) { Method, Constructor, Destructor, Static => true; else => false; };
    }
    method(bool) atDeclaration() {
        return atMember() && !atDestructorCall() || isTypeDecl(declared()) || atTest() || atExtern();
    }

    // « test » reste un nom comme un autre, sauf devant un texte.
    method(bool) atTest() { return atTestName() && peek(1) == Kind.StringStart; }
    method(bool) atTestName() { return atWord("test"); }

    // Il en va de même pour « extern » et « link ».
    method(bool) atExtern() { return atWord("extern") && (peek(1) == Kind.StringStart || peek(1) == Kind.Name && peek(2) is LeftBrace or Dot); }
    method(bool) atWord(word: string) { return at(Kind.Name) && current().text == word; }

    // Un destructeur serait suivi d'un bloc.
    method(bool) atDestructorCall() {
        return at(Kind.Destructor) && peek(1) == Kind.LeftParen && peek(2) == Kind.RightParen && peek(3) == Kind.Semicolon;
    }

    // Avance jusqu'après l'accolade qui ferme celle déjà ouverte.
    method skipBraces() {
        var open = 1;
        while (open > 0 && !at(Kind.End) && !atDeclaration()) {
            if (at(Kind.LeftBrace)) { open++; }
            if (at(Kind.RightBrace)) { open--; }
            advance();
        }
    }

    // Après une accolade fermante, l'instruction fautive n'est pas finie : } else { ... }, }); ou };
    method(bool) goesOn() {
        return match (current().kind) {
            Else => peek(1) != Kind.Arrow; // sinon, cas suivant d'un match
            Catch, Finally => true;
            RightParen, RightBracket, Comma, Dot, Semicolon => true;
            else => false;
        };
    }

    // Avance jusqu'à un endroit où l'analyse peut reprendre.
    method resume() {
        var open = 0;
        var brackets = 0;   // le « ; » de [valeur; taille] ne termine pas l'instruction
        panic = false;
        while (!at(Kind.End) && !atDeclaration()) {
            let kind = current().kind;
            if (open == 0) {
                match (kind) {
                    RightBrace, Let, Var, While, For, Return, Break, Continue, Throw, Try => return;
                    If, Match => { if (!needsValue(previous().kind)) { return; } }
                    else => {}
                }
            }
            advance();
            if (kind == Kind.LeftBrace) { open++; }
            if (kind == Kind.RightBrace) { open--; }
            if (open == 0 && kind == Kind.LeftBracket) { brackets++; }
            if (open == 0 && kind == Kind.RightBracket && brackets > 0) { brackets--; }
            if (open == 0 && (kind == Kind.Semicolon && brackets == 0 || (kind == Kind.RightBrace && !goesOn()))) { return; }
        }
    }

    // --- Déclarations ---

    // method(TYPE) nom(params) { ... }   ou   constructor(params) { ... }
    method(Method) parseMethod(owner: string, words: Words, isInInterface: bool) {
        let isPrivate = words.visibility == Visibility.Private;
        let keyword = advance();
        let isConstructor = keyword.kind == Kind.Constructor;
        var result = TypeRef { span: keyword.span(), shape: Shape.Named("void", []) };
        var name = Name { text: owner, span: keyword.span() };
        var typeParams: Name[] = [];
        var host: TypeRef? = null;
        if (isConstructor) {
            if (at(Kind.Name)) { error(here(), "Un constructeur n'a pas de nom.\nSolution : écris « constructor(...) { ... } »."); }
            expect(Kind.LeftParen, "après « constructor »");
        } else {
            if (at(Kind.Less)) {
                error(here(), "Les types à choisir se placent après le nom de la méthode.\nSolution : écris « method(T) nom<T>(...) ».");
            }
            if (accept(Kind.LeftParen)) {
                result = parseType();
                expect(Kind.RightParen, "après le type de retour");
            }
            host = parseHost(owner);
            name = expectName("Il manque le nom de la méthode.");
            typeParams = parseTypeParams();
            expect(Kind.LeftParen, "après le nom de la méthode");
        }
        let params = parseParams();
        if (!isConstructor && !panic && (at(Kind.Colon) || at(Kind.Minus) && peek(1) == Kind.Greater)) {        // f(x: int): int
            let sign = here();
            if (advance().kind == Kind.Minus) { advance(); }
            result = parseType();
            correct(since(sign), "Le type de ce que donne une méthode s'écrit juste après « method ».\nSolution : écris « method(${written(result.span, "type")}) ${name.text}(...) ».");
        }
        let isShort = at(Kind.Arrow) && !panic;
        if (isShort) {
            error(here(), "Une méthode a toujours des accolades.\nSolution : écris « { return ...; } ».");
            while (!at(Kind.End) && !atDeclaration() && !at(Kind.Semicolon)) { advance(); }
            panic = !at(Kind.Semicolon);
        }
        let isForeign = header != null;
        let isForgotten = words.isInAbstract && !words.isAbstract && !isConstructor && !isShort && at(Kind.Semicolon) && !panic;
        let hasBody = !isInInterface && !words.isAbstract && !isForgotten && !isForeign && !isShort || at(Kind.LeftBrace);
        if (isShort) {
            expect(Kind.Semicolon, "après la valeur");
        } else if (isForeign && hasBody && !panic) {
            error(name.span, "« ${name.text} » est écrite en C : elle n'a pas de corps ici.\nSolution : termine par « ; », ou ferme avant le bloc "
                + "« extern ».");
            panic = false;
        } else if (isForeign) {
            expect(Kind.Semicolon, "après une fonction du C");
        } else if (words.isAbstract && hasBody && !panic) {
            error(name.span, "« ${name.text} » est « abstract » : elle n'a pas de corps.\nPourquoi : ce sont les classes qui héritent de « ${owner} » qui "
                + "l'écrivent.\nSolution : termine par « ; », ou retire « abstract ».");
            panic = false;
        } else if (words.isAbstract) {
            expect(Kind.Semicolon, "après une méthode « abstract »");
        } else if (isForgotten) {
            error(name.span, "« ${name.text} » n'a pas de corps.\nSolution : écris-le, ou demande-le aux classes qui héritent de « ${owner} » "
                + "avec « abstract method ».");
            panic = false;
            advance();
        } else if (!hasBody) {
            expect(Kind.Semicolon, "après une méthode d'interface, ou « { » pour lui donner un corps");
            if (isPrivate && !panic) {
                error(name.span, "« ${name.text} » est « private » : aucune classe ne pourrait l'écrire.\nSolution : donne-lui un corps ici.");
            }
        }
        return Method {
            header: header, host: host, name: name, typeParams: typeParams, isConstructor: isConstructor, isPrivate: isPrivate,
            isProtected: words.visibility == Visibility.Protected, isStatic: words.isStatic, isAbstract: words.isAbstract,
            isOverride: words.isOverride, result: result, params: params, body: if (hasBody) parseBlock() else if (isShort) Block { close: here() } else null
        };
    }

    // DateTime, dans method(string) DateTime.nomDuMois() ; null si cette méthode ne s'ajoute à aucun type.
    method(TypeRef?) parseHost(owner: string) {
        let start = here();
        let end = skipType(0, 0);
        if (end < 0 || peek(end) != Kind.Dot && peek(end) != Kind.QuestionDot) { return null; }
        hostEnd = pos + end;
        let type = parseType();
        hostEnd = -1;
        if (panic) { return null; }
        if (at(Kind.QuestionDot)) {
            error(here(), "Une méthode s'ajoute à un type avec « . ».\nSolution : écris « . » ici, et garde « ?. » pour l'appeler sur une valeur qui peut être "
                + "null.");
            panic = false;
        }
        advance();
        if (header == null && owner == "") { return type; }
        error(since(start), if (owner == "") "Une fonction du C ne s'ajoute pas à un type."
            else "Cette méthode s'ajoute à un autre type : elle ne s'écrit pas dans « ${owner} ».\nSolution : déplace-la en dehors.");
        panic = false;
        return null;
    }

    // test "ce qu'il vérifie" { ... }
    method(Method) parseTest() {
        let start = advance().span();
        let text = parseString();
        let title = if (text.kind is Text(value)) value else null;
        if (title == null) { error(text.span, "Le nom d'un test est un simple texte.\nSolution : retire « \${...} »."); }
        else if (title.trim() == "") { error(text.span, "Ce test n'a pas de nom.\nSolution : dis ce qu'il vérifie, « ${TEST_USAGE} »."); }
        else if (title.contains("\n")) { error(text.span, "Le nom d'un test tient sur une seule ligne."); }
        if (at(Kind.LeftBrace)) { panic = false; }
        inTest = true;
        let body = parseBlock();
        inTest = false;
        return Method {
            name: Name { text: title ?? MISSING_NAME, span: text.span }, isConstructor: false, isPrivate: false, isStatic: false,
            isOverride: false, result: TypeRef { span: start, shape: Shape.Named("void", []) }, params: [], body: body,
            isTest: true
        };
    }

    // La suite de « ( ».
    method(Param[]) parseParams() {
        let params: Param[] = [];
        while (!at(Kind.RightParen) && !panic) {
            params.push(parseParam(true));
            if (!accept(Kind.Comma)) { break; }
        }
        expect(Kind.RightParen, "après les paramètres");
        return params;
    }

    // destructor();   dans une méthode, ce que rien ne permet.
    method parseDestructorCall() {
        error(here(), "Un destructeur ne s'appelle pas : il se lance tout seul, quand l'objet disparaît.");
        advance();
    }

    // destructor() { ... }
    method parseDestructor(type: TypeDecl, visibility: Visibility) {
        let keyword = advance().span();
        if (type.kind != DeclKind.Class) {
            error(keyword, match (type.kind) {
                Struct, Exception => "Une ${kindText(type.kind)} n'a pas de destructeur.\nPourquoi : elle est copiée, et chaque copie le "
                    + "lancerait.\nSolution : utilise une classe.";
                Enum => "Un enum n'a pas de destructeur.\nSolution : range dans un cas un objet qui a le sien.";
                else => "Une interface n'a pas de destructeur : chaque classe écrit le sien.";
            });
        } else if (type.cleanup != null) {
            error(keyword, "« ${type.name.text} » a déjà un destructeur.");
        } else if (visibility != Visibility.Public) {
            error(keyword, "Un destructeur n'est pas « ${wordOf(visibility)} ».\nPourquoi : personne ne l'appelle, il se lance tout seul.\nSolution : retire « ${wordOf(visibility)} ».");
        }
        panic = false;
        if (at(Kind.Name)) { error(here(), "Un destructeur n'a pas de nom.\nSolution : écris « destructor() { ... } »."); }
        expect(Kind.LeftParen, "après « destructor »");
        let params = parseParams();
        if (params.length > 0) {
            error(params[0].name.span, "Un destructeur n'a pas de paramètres.\nPourquoi : personne ne l'appelle, il se lance tout seul.");
            panic = false;
        }
        if (type.kind == DeclKind.Interface && accept(Kind.Semicolon)) { return; } // déjà signalé
        type.cleanup = Method {
            name: Name { text: "destructor", span: keyword }, isConstructor: false, isPrivate: false, isStatic: false,
            isOverride: false, result: TypeRef { span: keyword, shape: Shape.Named("void", []) }, params: [],
            body: parseBlock()
        };
    }

    // « private », « protected » ou « public », devant un membre. « public » ne change rien : il dit ce qui vaut déjà sans lui.
    method(Visibility) parseVisibility(kind: DeclKind) {
        if (at(Kind.Protected) && kind != DeclKind.Class) {
            error(here(), "« protected » ne sert que dans une classe, pour celles qui en héritent.\nSolution : retire-le.");
            panic = false;
        }
        if (!atVisibility()) { return Visibility.Public; }
        let visibility = match (advance().kind) {
            Private => Visibility.Private;
            Protected => Visibility.Protected;
            else => Visibility.Public;
        };
        if (atVisibility()) {
            error(here(), "Un seul de ces mots suffit.\nSolution : garde « private » pour la classe seule, « protected » pour elle et celles qui en "
                + "héritent, ou « public » pour tout le monde.");
            panic = false;
            advance();
        }
        return visibility;
    }

    // Ces mots se placent avant celui que l'on vient de lire.
    method checkOrder() {
        if (!atVisibility()) { return; }
        error(here(), "Ces mots ne sont pas dans le bon ordre.\nSolution : écris « ${current().text} » avant « ${previous().text} ».");
        panic = false;
        advance();
    }

    // abstract method nom();
    method(bool) parseAbstract(type: TypeDecl, visibility: Visibility) {
        if (!at(Kind.Abstract)) { return false; }
        let word = here();
        advance();
        checkOrder();
        let isMethod = at(Kind.Method);
        let reason = if (type.kind == DeclKind.Interface) "« abstract » est de trop.\nPourquoi : une classe écrit toujours les méthodes sans "
            + "corps d'une interface."
            else if (type.kind != DeclKind.Class) "« abstract » ne sert que dans une classe, pour celles qui en héritent."
            else if (at(Kind.Override)) ABSTRACT_OVERRIDE
            else if (at(Kind.Static)) STATIC_ABSTRACT
            else if (!isMethod) "« abstract » se place devant « method », ou devant « class »."
            else if (!type.isAbstract) "« ${type.name.text} » n'est pas « abstract » : elle ne peut rien demander aux classes qui en héritent.\nSolution : écris "
            + "« abstract class ${type.name.text} »."
            else if (visibility == Visibility.Private) "Cette méthode est « private » : aucune classe ne pourrait l'écrire.\nSolution : "
            + "utilise « protected »."
            else null;
        if (reason != null) {
            error(word, reason);
            panic = false;
        }
        if (!accept(Kind.Static)) { accept(Kind.Override); }
        return at(Kind.Method) && type.kind == DeclKind.Class;
    }

    // override method nom() { ... }
    method(bool) parseOverride(isInClass: bool) {
        if (!at(Kind.Override)) { return false; }
        if (!isInClass) {
            error(here(), "« override » ne sert que dans une classe.\nPourquoi : il remplace une méthode de la classe parente ou d'une "
                + "interface.");
            panic = false;
        }
        advance();
        checkOrder();
        if (at(Kind.Abstract)) {
            error(here(), ABSTRACT_OVERRIDE);
        } else if (isInClass && !at(Kind.Method) && !at(Kind.Static)) { // « static » : voir parseMember
            error(here(), "Il manque « method » après « override ».");
            if (at(Kind.Constructor) || atLet()) { panic = false; } // l'intention est claire
        }
        return isInClass;
    }

    method parseField(type: TypeDecl, visibility: Visibility) {
        var binding = Binding.Var; // dans une struct, la mutabilité vient de la variable
        if (type.kind == DeclKind.Class) {
            let isWeak = accept(Kind.Weak);
            let isLet = accept(Kind.Let);
            if (!isLet && atTypedName()) {
                let end = skipType(0, 0);
                let type = written(join(here(), tokens[pos + end - 1].span()), "type");
                error(here(), "Un champ commence par « var », ou par « let » s'il ne change pas.\nSolution : écris « var ${tokens[pos + end].text}: ${type}${if (peek(end + 1) == Kind.Assign) " = ..." else ""}; ».");
            } else if (!isLet && !accept(Kind.Var)) {
                error(here(), "Je ne comprends pas ce que tu déclares dans cette classe.\nSolution : commence par « let », « var », « method », « constructor » ou « destructor ».");
            }
            binding = bindingOf(isWeak, !isLet);
        } else if (isLibrary && accept(Kind.Let)) {     // une suite ne change pas : voir runtime/ranges.gp
            binding = Binding.Let;
        } else if (at(Kind.Let) || at(Kind.Var) || at(Kind.Weak)) {
            error(here(), "Un champ d${if (type.kind == DeclKind.Struct) "e struct" else "'exception"} s'écrit sans « ${current().text} ».\n"
                + "Solution : écris « nom: type; ».");
        }
        if (atTypedName()) {
            let end = skipType(0, 0);
            error(here(), "Le nom d'un champ vient avant son type.\nSolution : écris « ${tokens[pos + end].text}: ${written(join(here(), tokens[pos + end - 1].span()), "type")}; ».");
        }
        let name = expectName("Il manque le nom d'un champ.");
        expect(Kind.Colon, "après le nom du champ : nom: type");
        let fieldType = parseType();
        let json = parseJsonName(name);
        let value = if (accept(Kind.Assign)) parseExpr() else null;
        if (value != null && atWord("as")) {
            error(here(), "« as » se place juste après le type.\nSolution : écris « ${name.text}: type as \"nom\" = valeur; ».");
            panic = false;
            parseJsonName(name);
        }
        endItem("Chaque champ", "après le champ");
        type.fields.push(Field {
            name: name, isPrivate: visibility == Visibility.Private, isProtected: visibility == Visibility.Protected,
            binding: binding, type: fieldType, json: json, value: value
        });
    }

    // as "first-name", après le type d'un champ ; null s'il n'y en a pas.
    method(Name?) parseJsonName(field: Name) {
        if (panic || !atWord("as")) { return null; }
        advance();
        return parsePlainText("Il manque des guillemets au nom de ce champ en JSON.\nSolution : écris « ${field.text}: type as \"nom\" ».");
    }

    method(TypeDecl) parseClass(isPrivate: bool, isAbstract: bool) { // ou struct, ou interface, ou exception
        let word = advance().kind;
        let kind = if (word == Kind.Class) DeclKind.Class else if (word == Kind.Struct) DeclKind.Struct
            else if (word == Kind.Interface) DeclKind.Interface
            else DeclKind.Exception;
        let missing = if (kind == DeclKind.Class) "Il manque le nom de la classe."
            else if (kind == DeclKind.Struct) "Il manque le nom de la struct."
            else if (kind == DeclKind.Interface) "Il manque le nom de l'interface."
            else "Il manque le nom de l'exception.";
        let type = TypeDecl {
            name: if (isLibrary && peek(1) == Kind.To) parseRangeName() else expectName(missing), params: parseTypeParams(), kind: kind, isPrivate: isPrivate, isAbstract: isAbstract
        };
        parseParent(type);
        parseInterfaces(type);
        if (!panic && at(Kind.Extends)) {
            error(here(), "Ces mots ne sont pas dans le bon ordre.\nSolution : écris « extends » avant « implements ».");
            panic = false;
            parseParent(type);
        }
        if (expect(Kind.LeftBrace, "après le nom du type")) { parseMembers(type); }
        return type;
    }

    // class Chien extends Animal
    method parseParent(type: TypeDecl) {
        if (panic || !at(Kind.Extends)) { return; }
        if (type.kind != DeclKind.Class) {
            error(here(), match (type.kind) {
                Struct => "Une struct n'hérite d'aucune autre.\nPourquoi : elle est copiée d'une variable à l'autre.\nSolution : utilise une classe.";
                Enum => "Un enum n'hérite d'aucun autre.\nPourquoi : « match » doit connaître tous ses cas.";
                Exception => "Une exception n'hérite d'aucune autre.\nSolution : pour les attraper toutes, écris « catch (e) ».";
                else => "Une interface n'en prolonge pas une autre.\nSolution : une classe peut en implémenter plusieurs.";
            });
            panic = false;
        }
        advance();
        let parent = parseTypeName("Il manque le nom de la classe parente.");
        if (type.kind == DeclKind.Class && parent.text != MISSING_NAME) { type.parent = parent; }
        if (panic || !at(Kind.Comma)) { return; }
        error(here(), "Une classe n'hérite que d'une seule autre.\nSolution : pour en faire plus, elle peut implémenter plusieurs interfaces.");
        panic = false;
        while (!panic && accept(Kind.Comma)) { parseTypeName("Il manque le nom d'une classe."); }
    }

    // Animal, ou Pile<int>
    method(Name) parseTypeName(missing: string) {
        var name = expectName(missing);
        while (!panic && at(Kind.Dot) && peek(1) == Kind.Name) { // cartes.Animal
            advance();
            name = Name { text: "${name.text}.${advance().text}", span: since(name.span) };
        }
        return if (!panic && at(Kind.Less)) Name { text: name.text, span: name.span, types: parseTypeArgs() } else name;
    }

    // class Chien implements Animal, Machine
    method parseInterfaces(type: TypeDecl) {
        if (panic || !at(Kind.Implements)) { return; }
        if (type.kind != DeclKind.Class) {
            error(here(), "Seule une classe peut implémenter une interface.");
            panic = false;
        }
        advance();
        while (!panic) {
            type.interfaces.push(parseTypeName("Il manque le nom d'une interface."));
            if (!accept(Kind.Comma)) { break; }
        }
    }

    // Les champs, méthodes et constructeurs d'un type, jusqu'à son accolade fermante.
    method parseMembers(type: TypeDecl) {
        hasCommas = false;
        while (!at(Kind.RightBrace) && !at(Kind.End) && !isTypeDecl(declared())) { // sinon, « } » oubliée
            let before = pos;
            let visibility = parseVisibility(type.kind);
            if (at(Kind.Static)) { parseStatic(type, visibility); } else { parseMember(type, visibility); }
            if (panic) {
                resume();
                if (pos == before) { advance(); }
            }
        }
        expect(Kind.RightBrace, "pour fermer « ${type.name.text} »");
    }

    method parseMember(type: TypeDecl, visibility: Visibility) {
        let kind = type.kind;
        let name = type.name.text;
        let isAbstract = parseAbstract(type, visibility);
        let isOverride = parseOverride(kind == DeclKind.Class);
        if (atTest()) {
            error(here(), "Un test s'écrit en dehors des types.\nSolution : il manque peut-être « } » un peu plus haut.");
            panic = false;
            parseTest();
        } else if (isOverride && at(Kind.Static)) {
            refuseOverride(previous().span());
            parseStatic(type, visibility);
        } else if (at(Kind.Method) || at(Kind.Constructor)) {
            let isConstructor = at(Kind.Constructor);
            if (kind != DeclKind.Class && isConstructor) {
                error(here(), match (kind) {
                    Struct, Exception => "Une ${kindText(kind)} n'a pas de constructeur.\nSolution : pour la créer, écris « ${name} { champ: "
                        + "valeur } ».";
                    Enum => "Un enum n'a pas de constructeur.\nSolution : une de ses valeurs s'écrit « ${name}.Cas ».";
                    else => "Une interface n'a pas de constructeur : ce sont les classes qui créent des objets.";
                });
                panic = false;
            }
            let words = Words {
                visibility: visibility, isOverride: isOverride, isAbstract: isAbstract, isInAbstract: type.isAbstract
            };
            let m = parseMethod(name, words, kind == DeclKind.Interface && !isConstructor);
            if (m.isConstructor) { type.constructors.push(m); } else { type.methods.push(m); }
        } else if (at(Kind.Destructor)) {
            parseDestructor(type, visibility);
        } else if (kind == DeclKind.Enum) {
            error(here(), "Il manque « method ».\nSolution : si c'est un cas de l'enum, place-le avant les méthodes.");
        } else if (kind == DeclKind.Interface) {
            error(here(), "Une interface ne contient que des méthodes.\nSolution : commence par « method ».");
            if (atLet()) { // lit ce champ, pour ne signaler que lui
                panic = false;
                parseField(TypeDecl { name: type.name, kind: DeclKind.Class, isPrivate: false }, Visibility.Public);
            }
        } else {
            parseField(type, visibility);
        }
    }

    // Ce que « static » précède : un champ ou une méthode qui appartient au type, pas à chacun de ses objets.
    method parseStatic(type: TypeDecl, visibility: Visibility) {
        let word = advance().span();
        if (type.kind == DeclKind.Interface) {
            error(word, "Une interface n'a rien de « static ».\nSolution : écris-le dans une classe, une struct ou un enum.");
            panic = false; // lit la suite, pour ne signaler que lui
        }
        checkOrder();
        if (at(Kind.Override)) { refuseOverride(advance().span()); }
        let isAbstract = at(Kind.Abstract);
        if (isAbstract) {
            error(advance().span(), STATIC_ABSTRACT);
            panic = false; // lit la suite, pour ne signaler que lui
        }
        if (at(Kind.Method)) {
            let words = Words { visibility: visibility, isStatic: true, isAbstract: isAbstract };
            type.methods.push(parseMethod(type.name.text, words, false));
        } else if (atLet()) {
            type.statics.push(parseStaticField(visibility));
        } else if (at(Kind.Constructor) || at(Kind.Destructor)) {
            if (type.kind == DeclKind.Class) {
                error(word, "« static » est de trop.\nPourquoi : un ${if (at(Kind.Constructor)) "con" else "de"}structeur s'occupe "
                    + "toujours d'un objet.");
                panic = false;
            }
            parseMember(type, visibility);
        } else {
            error(here(), "Il manque « let », « var » ou « method » après « static ».");
        }
    }

    method refuseOverride(at: Span) {
        error(at, "Une méthode « static » ne remplace pas celle d'un autre type.\nPourquoi : elle n'appartient à aucun objet.\nSolution : retire « static » ou « override ».");
        panic = false;
    }

    // static let NOM = valeur;   ou   static var nom: TYPE = valeur;
    method(Constant) parseStaticField(visibility: Visibility) {
        let isWeak = accept(Kind.Weak);
        let isLet = accept(Kind.Let);
        if (!isLet && !accept(Kind.Var)) { error(here(), "Il manque « var » après « weak »."); }
        let name = expectName("Il manque le nom d'un champ.");
        let type = if (accept(Kind.Colon)) parseType() else null;
        var value = Expr { span: name.span, kind: ExprKind.Null };
        if (!at(Kind.Semicolon) || isLet || type == null || !type.isNullable) { // comme pour les autres champs, T? vaut null
            let word = if (isLet) "let" else "var";
            if (at(Kind.Semicolon)) {
                error(here(), "Un champ « static » reçoit sa valeur tout de suite.\nSolution : écris « static ${word} ${name.text}${if (isLet) "" else ": type"} "
                    + "= ...; ».");
            } else if (type == null && !isLet) {
                error(here(), "Il manque le type de ce champ « var ».\nSolution : écris « static var ${name.text}: type = ...; ».");
                panic = false;
            }
            expect(Kind.Assign, "après le nom du champ");
            value = parseExpr();
        }
        expect(Kind.Semicolon, "après la valeur du champ");
        return Constant {
            name: name, isPrivate: visibility == Visibility.Private, isProtected: visibility == Visibility.Protected,
            binding: bindingOf(isWeak, !isLet), type: type, value: value
        };
    }

    // enum Nom { Cas, Cas(donnée: type, ...), ... méthodes }
    method(TypeDecl) parseEnum(isPrivate: bool) {
        advance();
        let type = TypeDecl {
            name: expectName("Il manque le nom de l'enum."), params: parseTypeParams(), kind: DeclKind.Enum, isPrivate: isPrivate
        };
        parseParent(type);
        parseInterfaces(type);
        if (!expect(Kind.LeftBrace, "après le nom de l'enum")) { return type; }
        while (!at(Kind.RightBrace) && !atMember() && !panic) {
            if ((at(Kind.Private) || at(Kind.Public)) && peek(1) == Kind.Name) {
                error(here(), if (at(Kind.Public)) "« public » est de trop : tous les cas d'un enum le sont déjà."
                    else "Un cas d'enum ne peut pas être « private ».\nPourquoi : « match » doit pouvoir les traiter tous.");
                panic = false;
                advance();
            }
            let name = expectName("Il manque le nom d'un cas.");
            let fields: Field[] = [];
            if (accept(Kind.LeftParen)) {
                if (at(Kind.RightParen)) {
                    error(here(), "Un cas sans données s'écrit sans parenthèses.\nSolution : écris « ${name.text} ».");
                }
                while (!at(Kind.RightParen) && !panic) {
                    let end = if (peek(1) == Kind.Colon) -1 else skipType(0, 0);
                    if (end > 0 && peek(end) is Comma or RightParen or Name) {      // Rond(double), Rond(double rayon)
                        let type = written(join(here(), tokens[pos + end - 1].span()), "type");
                        let isNamed = peek(end) == Kind.Name;
                        correct(here(), if (isNamed) "Le nom d'une donnée vient avant son type.\nSolution : écris « ${tokens[pos + end].text}: ${type} »."
                            else "Il manque le nom de cette donnée.\nSolution : écris par exemple « ${name.text}(valeur: ${type}) ».");
                        parseType();
                        if (isNamed) { advance(); }
                        if (!accept(Kind.Comma)) { break; }
                        continue;
                    }
                    let field = expectName("Il manque le nom d'une donnée.");
                    expect(Kind.Colon, "après le nom de la donnée : nom: type");
                    let fieldType = parseType();
                    fields.push(Field {
                        name: field, isPrivate: false, binding: Binding.Let, type: fieldType, json: parseJsonName(field), value: null
                    });
                    if (!accept(Kind.Comma)) { break; }
                }
                expect(Kind.RightParen, "après les données du cas");
            }
            type.cases.push(EnumCase { name: name, fields: fields });
            if (!accept(Kind.Comma)) { break; }
        }
        if (!atMember()) {
            if (at(Kind.Semicolon)) {
                // enum Vue { Pres; Loin; } : entre deux cas, il en faut un autre ; après le dernier, rien.
                error(here(), if (peek(1) == Kind.Name) "Les cas d'un enum ne se séparent pas par « ; ».\nSolution : écris « , » entre deux cas."
                    else "Il n'y a pas de « ; » après les cas d'un enum.\nSolution : retire-le.");
            }
            else if (expect(Kind.RightBrace, "ou « , » après un cas d'enum")) { return type; }
            while (!at(Kind.End) && !at(Kind.RightBrace) && !atDeclaration()) { advance(); } // passe le reste des cas
            if (accept(Kind.RightBrace) || !atMember()) { return type; }
            panic = false;
        }
        parseMembers(type);
        return type;
    }

    // --- Fichiers C ---

    // extern "zlib.h" link "z" { ... }, ou extern find { ... }
    method parseExtern() {
        advance();
        let isFound = at(Kind.Name);
        let found = Extern { file: if (isFound) parseFinder() else parseFileName(), isFound: isFound };
        while (!isFound && atWord("or")) { parseOther(found); }
        while (atWord("link") || found.libraries.length > 0 && at(Kind.Comma)) {
            if (found.isShared() && !panic) {
                error(here(), "« link » est de trop : ce bloc nomme déjà la bibliothèque.");
                panic = false;
            }
            advance();
            found.libraries.push(parseLibrary());
        }
        program.externs.push(found);
        if (!expect(Kind.LeftBrace, "après le nom du fichier C")) { return; }
        header = found;
        while (!at(Kind.RightBrace) && !at(Kind.End) && !atTest() && !atExtern()) {
            let before = pos;
            let isPrivate = accept(Kind.Private);
            if (!isPrivate) { accept(Kind.Public); }
            parseForeign(isPrivate);
            if (panic) {
                resume();
                if (pos == before) { advance(); }
            }
        }
        header = null;
        expect(Kind.RightBrace, "pour fermer le bloc « extern »");
    }

    // extern "libSDL3.so.0" or "SDL3.dll" : la même bibliothèque, telle que la nomme Windows.
    private method parseOther(block: Extern) {
        advance();
        let first = block.file;
        let name = parseFileName();
        let isKnown = first.text != MISSING_NAME && name.text != MISSING_NAME && !panic;
        let problem = if (!isKnown || !isSharedName(first.text) && !first.text.endsWith(".h") && !first.text.endsWith(".c")) null
            else if (!isSharedName(first.text)) "« or » donne le nom d'une bibliothèque sous un autre système, et « ${first.text} » est un fichier C.\nSolution : nomme la bibliothèque elle-même, comme « libz.so.1 »."
            else if (block.other != null) "Une bibliothèque a deux noms au plus : un pour Linux, et un pour Windows."
            else if (name.text.endsWith(".h") || name.text.endsWith(".c")) "« ${name.text} » est un fichier C, et il faut ici une bibliothèque.\nSolution : écris son nom sous Windows, comme « SDL3.dll »."
            else if (isSharedName(name.text) && isDll(first.text) == isDll(name.text)) (if (isDll(name.text)) "Ces deux noms sont ceux d'une bibliothèque de Windows.\nSolution : gardes-en un, et écris l'autre pour Linux, comme « libSDL3.so.0 »."
                else "Ces deux noms sont ceux d'une bibliothèque de Linux.\nSolution : gardes-en un, et écris l'autre pour Windows, comme « SDL3.dll ».")
            else null;
        if (problem != null) { error(name.span, problem); panic = false; } else { block.other = name; }
    }

    // La méthode qui trouve les fonctions d'un bloc, comme find ou outils.find. Un nom de fichier sans ses guillemets lui ressemble.
    method(Name) parseFinder() {
        let start = here().start;
        let name = parseTypeName("");
        if (!name.text.contains(".") || !(name.text.split('.').last() is "h" or "c" or "so" or "dll")) { return name; }
        while (!at(Kind.LeftBrace) && !at(Kind.End)) { advance(); }
        let file = source.text.substring(start, here().start).trim();
        error(name.span, "Le nom d'un fichier s'écrit entre guillemets.\nSolution : écris « extern \"${file}\" ».");
        panic = false;
        return Name { text: MISSING_NAME, span: name.span };
    }

    // Un texte sans ${...} ; null après un message.
    method(Name?) parsePlainText(missing: string) {
        if (panic) { return null; }
        if (!at(Kind.StringStart)) { error(here(), missing); return null; }
        let text = parseString();
        let value = if (text.kind is Text(value)) value else null;
        if (value == null) {
            error(text.span, "Il faut un simple texte ici.\nSolution : retire « \${...} ».");
            panic = false;
        }
        return Name { text: value ?? MISSING_NAME, span: text.span };
    }

    method(Name) parseFileName() {
        let name = parsePlainText("Il manque le nom du fichier.\nSolution : écris « ${EXTERN_USAGE} ».") ?? return Name { text: MISSING_NAME, span: here() };
        let text = name.text;
        if (text == MISSING_NAME || isLibrary || text == "machine" && TALKS_TO_MACHINE.any(f => source.path.endsWith(f))) { return name; }
        if (text.startsWith("<")) {
            error(name.span, "Le nom du fichier s'écrit sans « < » ni « > ».\nSolution : écris « extern \"${text.replace("<", "").replace(">", "")}\" ».");
        } else if (text.endsWith(".gp")) {
            error(name.span, "« extern » annonce un fichier C, pas un fichier Gallop.\nSolution : utilise « import ».");
        } else if (isSharedName(text)) {
            if (!text.contains("/")) { return name; }
            error(name.span, "Une bibliothèque se nomme sans son dossier : c'est le système qui la cherche.");
        } else if (!text.endsWith(".h") && !text.endsWith(".c")) {
            error(name.span, "Je ne reconnais pas ce nom de bibliothèque.\nSolution : écris-le comme « libz.so.1 » ou « SDL3.dll », ou termine un fichier C par « .h » ou « .c ».");
        } else if (text.contains("\"") || text.contains("\\") || text.contains("\n")) {
            error(name.span, "Ce nom contient un caractère que le C ne permet pas ici.");
        } else { return name; }
        panic = false; // lit la suite, pour ne signaler que lui
        return name;
    }

    method(Name) parseLibrary() {
        let name = parsePlainText("Il manque le nom de la bibliothèque.\nSolution : écris « ${EXTERN_USAGE} ».") ?? return Name { text: MISSING_NAME, span: here() };
        let text = name.text;
        if (text == MISSING_NAME) { return name; }
        if (text.startsWith("-l") && text.length > 2) {
            error(name.span, "« -l » est de trop.\nSolution : écris « link \"${text.substring(2)}\" ».");
        } else if (text.startsWith("-") || !isLibraryName(text)) {
            error(name.span, "Je ne reconnais pas ce nom de bibliothèque.\nSolution : écris celui que tu donnerais à « -l », comme « z » pour libz.so.");
        }
        panic = false;
        return name;
    }

    // Une déclaration d'un bloc « extern ».
    method parseForeign(isPrivate: bool) {
        match (current().kind) {
            Method => {
                let visibility = if (isPrivate) Visibility.Private else Visibility.Public;
                program.methods.push(parseMethod("", Words { visibility: visibility }, false));
            }
            Let => parseForeignConstant(isPrivate);
            Class => parseForeignClass(isPrivate);
            Struct => parseForeignStruct(isPrivate);
            Var, Weak => refuseForeign(if (header!.isShared()) "Gallop ne change pas une variable d'une bibliothèque.\nSolution : lis-la avec « let »."
                else "Une variable du C se lit avec « let ».\nSolution : pour la changer, écris une fonction dans un fichier .c.");
            Enum => refuseForeign("Un enum du C est une suite de nombres.\nSolution : écris " + (if (header!.isShared())
                "« let NOM = 0; » pour chacun, en dehors de ce bloc, et « int32 » pour son type."
                else "« let NOM: int; » pour chacun, et « int » pour son type."));
            else => refuseForeign("Je ne comprends pas ce que tu annonces dans ce bloc « extern ».\nSolution : commence par « method », « let », « class » ou « struct ».");
        }
    }

    // Signale cette déclaration, et passe à la suivante.
    method refuseForeign(message: string) {
        error(here(), message);
        skipForeign(0);
    }

    // Avance jusqu'après son « ; » ou son accolade fermante. `open` : les accolades déjà ouvertes.
    method skipForeign(open: int) {
        var left = open;
        panic = false;
        while (!at(Kind.End) && (left > 0 || !at(Kind.RightBrace))) {
            let kind = advance().kind;
            if (kind == Kind.LeftBrace) { left++; }
            if (kind == Kind.RightBrace) { left--; }
            if (left == 0 && kind is RightBrace or Semicolon) { return; }
        }
    }

    // let Z_BEST_SPEED: int;
    method parseForeignConstant(isPrivate: bool) {
        advance();
        let name = expectName("Il manque le nom de la constante.");
        let isShared = header!.isShared();
        if (isShared && at(Kind.Assign)) {
            error(name.span, whyNoConstants(name.text));
            skipForeign(0);
            return;
        }
        expect(Kind.Colon, "après le nom de la constante, dont le type s'écrit toujours : let ${name.text}: ${if (isShared) "int32" else "int"};");
        let type = parseType();
        if (!panic && at(Kind.Assign)) {
            error(here(), if (isShared) whyNoConstants(name.text) else "La valeur de « ${name.text} » vient du C.\nSolution : écris « let ${name.text}: type; ».");
            panic = false;
            advance();
            parseExpr();
        }
        expect(Kind.Semicolon, "après une constante du C");
        program.constants.push(Constant {
            header: header, name: name, isPrivate: isPrivate, binding: Binding.Let, type: type,
            value: Expr { span: name.span, kind: ExprKind.Null }
        });
    }

    // class SDL_Window;
    method parseForeignClass(isPrivate: bool) {
        advance();
        let name = expectName("Il manque le nom de la classe.");
        program.types.push(TypeDecl { header: header, name: name, kind: DeclKind.Foreign, isPrivate: isPrivate });
        if (panic || !at(Kind.LeftBrace)) { expect(Kind.Semicolon, "après un type du C"); return; }
        error(here(), "Je ne connais que l'adresse d'un objet du C, pas ce qu'il contient.\nSolution : écris « class ${name.text}; ».");
        skipForeign(0);
    }

    // struct SDL_FRect { x: float; y: float; }
    method parseForeignStruct(isPrivate: bool) {
        advance();
        let type = TypeDecl {
            header: header, name: expectName("Il manque le nom de la struct."), kind: DeclKind.Struct, isPrivate: isPrivate
        };
        program.types.push(type);
        if (!expect(Kind.LeftBrace, "après le nom de la struct, puis ses champs")) { return; }
        while (!at(Kind.RightBrace) && !at(Kind.End) && !panic) {
            if (at(Kind.Name)) { parseField(type, Visibility.Public); }
            else {
                error(here(), "Une struct du C n'a que des champs, comme « x: float; ».");
                skipForeign(1);
                return;
            }
        }
        expect(Kind.RightBrace, "pour fermer « ${type.name.text} »");
    }

    // import outils.texte;
    method parseImport(isLate: bool) {
        let keyword = advance().span();
        if (isLate) { source.error(keyword, "Les « import » se placent tout en haut du fichier."); }
        if (at(Kind.StringStart)) {
            error(here(), "Un fichier s'importe sans guillemets ni « .gp ».\nSolution : écris « import lexer; ».");
            return;
        }
        let start = here();
        let parts: string[] = [];
        while (parts.length == 0 || accept(Kind.Dot)) {
            let token = current(); // un fichier peut s'appeler match.gp : les mots-clés conviennent
            if (token.text == "" || token.kind == Kind.StringText) {
                error(token.span(), "Il manque le nom du fichier.\nSolution : écris « import lexer; ».");
                return;
            }
            parts.push(advance().text);
        }
        let name = Name { text: parts.join("."), span: since(start) };
        if (at(Kind.Minus)) {
            error(here(), "Le nom d'un fichier importé ne contient que des lettres, des chiffres et « _ ».");
        }
        if (at(Kind.Slash)) { error(here(), "Les dossiers se séparent par un point.\nSolution : écris « import outils.texte; »."); }
        expect(Kind.Semicolon, "après le nom du fichier importé");
        if (!panic && !isLate) { program.imports.push(name); }
    }

    method(Program) run() {
        var hasDecl = false;
        while (!at(Kind.End)) {
            var isConstant = false;
            if (at(Kind.Import)) {
                parseImport(hasDecl);
            } else {
                let word = if (at(Kind.Private) || at(Kind.Public)) advance().text else null;
                if (!at(Kind.Import)) { hasDecl = true; }
                isConstant = atLet();
                parseDeclaration(word);
            }
            if (panic) { // reprend à la prochaine déclaration
                while (!at(Kind.End) && !atDeclaration() && !at(Kind.Import) && !at(Kind.Private) && !at(Kind.Public)) {
                    // Ailleurs, un « let » vient sans doute d'une méthode refermée trop tôt.
                    if (isConstant && atLet()) { break; }
                    advance();
                }
                panic = false;
            }
        }
        return program;
    }

    method(bool) atLet() { return at(Kind.Let) || at(Kind.Var) || at(Kind.Weak); }

    // let NOM = valeur;   ou   let NOM: TYPE = valeur;
    method(Constant) parseConstant(isPrivate: bool) {
        let word = current();
        if (word.kind != Kind.Let) {
            error(here(), "Une « ${word.text} » se déclare dans une méthode.\nSolution : en dehors, « let » déclare une constante.");
            panic = false; // l'intention est claire : la suite s'analyse normalement
        }
        advance();
        if (word.kind == Kind.Weak && atLet()) { advance(); }
        let name = expectName("Il manque le nom de la constante.");
        let type = if (accept(Kind.Colon)) parseType() else null;
        if (at(Kind.Semicolon)) { error(here(), "Une constante a toujours une valeur.\nSolution : écris « let ${name.text} = ...; »."); }
        expect(Kind.Assign, "après le nom de la constante");
        let value = parseExpr();
        expect(Kind.Semicolon, "après la valeur de la constante");
        return Constant { name: name, isPrivate: isPrivate, binding: Binding.Let, type: type, value: value };
    }

    // `word` : le « private » ou « public » que l'on vient de lire.
    // Une déclaration écrite autrement, ou une instruction en dehors de toute méthode. false si cela ne ressemble à rien de tel.
    private method(bool) refuseHabit() {
        let first = current();
        let next = tokens[min(pos + 1, tokens.length - 1)].text;
        if (at(Kind.Name) && isMethodWord(first.text) && peek(1) == Kind.Name) {
            error(here(), "Une méthode commence par « method ».\nSolution : écris « method ${next}(...) { ... } », ou « method(TYPE) ${next}(...) { ... } » si elle donne une valeur.");
        } else if (at(Kind.Name) && isLetWord(first.text) && peek(1) == Kind.Name) {
            error(here(), "Une constante commence par « let ».\nSolution : écris « let ${next} = ...; ».");
        } else if (at(Kind.Name) && first.text is "using" or "include" or "require" or "from" or "use" or "package" && peek(1) is Name or StringStart) {
            error(here(), "Pour se servir d'un autre fichier, on l'importe.\nSolution : écris « import nom; », sans « .gp ».");
        } else {
            let end = skipType(0, 0);
            let name = if (end > 0 && peek(end) == Kind.Name) tokens[pos + end].text else "";
            let type = if (name == "") "" else written(join(here(), tokens[pos + end - 1].span()), "TYPE");
            if (name != "" && peek(end + 1) == Kind.LeftParen) {
                error(here(), "Une méthode commence par « method ».\nSolution : écris « method${if (type is "void" or "Void") "" else "(${type})"} ${name}(...) { ... } ».");
            } else if (name != "" && peek(end + 1) is Assign or Semicolon) {
                error(here(), "Une constante commence par « let ».\nSolution : écris « let ${name} = ...; ».");
            } else if (at(Kind.Name) && peek(1) is LeftParen or Dot or Assign or PlusPlus or LeftBracket || current().kind is If or For or While or Match or Return or Try) {
                if (!hasLoose) { error(here(), "Cette ligne est en dehors de toute méthode : rien ne la lancerait.\nSolution : écris-la dans « method main() { ... } »."); }
                hasLoose = true;
            } else { return false; }
        }
        skipDeclaration();
        panic = false;
        return true;
    }

    // Jusqu'à la fin de cette déclaration mal écrite : son « ; », ou l'accolade qui ferme son bloc.
    private method skipDeclaration() {
        var open = 0;
        advance();
        while (!at(Kind.End) && !(open == 0 && atDeclaration())) {
            let kind = current().kind;
            if (kind == Kind.LeftBrace) { open++; }
            if (kind == Kind.RightBrace) { open--; }
            advance();
            if (open < 0 || open == 0 && kind is Semicolon or RightBrace) { return; }
        }
    }

    method parseDeclaration(word: string?) {
        let isPrivate = (word ?? "") == "private";
        if (word != null && (at(Kind.Private) || at(Kind.Public))) {
            error(here(), "Un seul de ces mots suffit.\nSolution : garde « private » pour ce fichier seul, ou « public » pour les autres aussi.");
            panic = false;
            advance();
        }
        if (at(Kind.Static)) {
            error(here(), "« static » ne sert que dans un type.\nPourquoi : ici, rien n'appartient à un objet.\nSolution : retire-le.");
            panic = false;
            advance();
        }
        if (at(Kind.Protected)) {
            error(here(), "« protected » ne sert que dans une classe, pour celles qui en héritent.\nSolution : pour cacher un nom aux autres fichiers, écris "
                + "« private ».");
            panic = false;
            advance();
        }
        let isAbstract = at(Kind.Abstract);
        if (isAbstract) {
            advance();
            checkOrder();
            if (!at(Kind.Class)) {
                error(here(), "Il manque « class » après « abstract ».");
                panic = !atDeclaration();
            }
        }
        parseOverride(false);
        if (atExtern()) {
            if (word != null) {
                error(previous().span(), if (isPrivate) "« private » ne se place pas devant un bloc « extern ».\nSolution : écris-le dans le bloc, devant chaque nom à cacher."
                    else "« public » est de trop devant un bloc « extern » : les autres fichiers voient déjà ses noms.");
                panic = false;
            }
            parseExtern();
            return;
        }
        if (atTest()) {
            if (word != null) {
                error(previous().span(), "« ${word} » est de trop devant un test : rien ne peut l'appeler.");
                panic = false;
            }
            program.tests.push(parseTest());
            return;
        }
        match (current().kind) {
            Method => {
                let m = parseMethod("", Words { visibility: if (isPrivate) Visibility.Private else Visibility.Public }, false);
                if (m.host != null) { program.added.push(m); } else { program.methods.push(m); }
            }
            Class, Struct, Interface, Exception => program.types.push(parseClass(isPrivate, isAbstract));
            Enum => program.types.push(parseEnum(isPrivate));
            Let, Var, Weak => program.constants.push(parseConstant(isPrivate));
            else => {
                if (at(Kind.Constructor) || at(Kind.Destructor)) {
                    error(here(), "Un ${if (at(Kind.Constructor)) "con" else "de"}structeur s'écrit à l'intérieur d'une classe.");
                } else if (atTestName()) {
                    error(here(), "Je ne comprends pas ce test.\nSolution : écris « ${TEST_USAGE} ».");
                } else if (atWord("extern")) {
                    error(here(), "Je ne comprends pas ce bloc « extern ».\nSolution : écris « ${EXTERN_USAGE} ».");
                } else if (at(Kind.RightBrace)) {
                    error(here(), "Cette accolade est de trop : elle ne ferme rien.\nSolution : retire-la, ou retire celle qui a fermé trop tôt un peu plus haut.");
                } else if (word == null && refuseHabit()) {
                    return;
                } else {
                    error(here(), if (word != null) "Je ne comprends pas ce que tu déclares après « ${word} ».\nSolution : continue par « let », « method », « class », « struct », « enum », « interface » ou « exception »."
                        else "Je ne comprends pas ce que tu déclares ici.\nSolution : commence par « let », « method », « class », « struct », « enum », « interface », « exception » ou « test ».");
                }
                if (!at(Kind.Import)) { advance(); } // garantit la progression
            }
        }
    }
}

// Le message quand il manque ce symbole. `context` dit où, puis au besoin comment écrire le tout : « après les noms de types : <T> ».
private method(string) missing(symbol: string, context: string) {
    let cut = context.indexOf(" : ") ?? return "Il manque ${symbol} ${context}.";
    return "Il manque ${symbol} ${context.substring(0, cut)}.\nSolution : écris « ${context.substring(cut + 3)} ».";
}

private let EXTERN_USAGE = "extern \"zlib.h\" link \"z\" { ... }";

private method(bool) isLibraryName(text: string) {
    for (let c in text) {
        let isKnown = match (c) { 'a'..'z', 'A'..'Z', '0'..'9', '_', '-', '.', '+' => true; else => false; };
        if (!isKnown) { return false; }
    }
    return text != "";
}

// Les mots écrits devant une méthode.
private let STATIC_ABSTRACT = "Une méthode « static » ne peut pas être « abstract ».\nPourquoi : elle n'appartient à aucun objet.";

private let ABSTRACT_OVERRIDE = "« abstract » demande une méthode, et « override » en remplace une.\nSolution : garde un seul des deux.";

private struct Words {
    visibility: Visibility = Visibility.Public;
    isStatic: bool = false;
    isAbstract: bool = false;
    isOverride: bool = false;
    isInAbstract: bool = false; // dans une classe « abstract »
}

private method(string) wordOf(visibility: Visibility) {
    return match (visibility) { Public => ""; Protected => "protected"; Private => "private"; };
}

private method(bool) isTypeWord(kind: Kind) {
    return match (kind) {
        IntType, FloatType, DoubleType, BoolType, CharType, StringType, VoidType => true;
        else => false;
    };
}

private method(Binding) bindingOf(isWeak: bool, isVar: bool) {
    return if (isWeak) (if (isVar) Binding.WeakVar else Binding.WeakLet)
        else if (isVar) Binding.Var
        else Binding.Let;
}

private method(bool) isTypeDecl(kind: Kind) {
    return match (kind) { Class, Struct, Enum, Interface, Exception => true; else => false; };
}

// Une valeur est attendue après ce jeton : un « if » ou un « match » n'y est pas une instruction.
private method(bool) needsValue(kind: Kind) {
    return match (kind) {
        Else, Assign, LeftParen, LeftBracket, Comma, Colon => true;
        else => binaryOp(kind) != null;
    };
}

private method(Op?) binaryOp(kind: Kind) {
    return match (kind) {
        Or => Op.Or;
        And => Op.And;
        Equal => Op.Equal;
        NotEqual => Op.NotEqual;
        Less => Op.Less;
        LessEqual => Op.LessEqual;
        Greater => Op.Greater;
        GreaterEqual => Op.GreaterEqual;
        Plus => Op.Add;
        Minus => Op.Subtract;
        Star => Op.Multiply;
        Slash => Op.Divide;
        Percent => Op.Modulo;
        Otherwise => Op.Otherwise;
        Amp => Op.BitAnd;
        Pipe => Op.BitOr;
        Caret => Op.BitXor;
        ShiftLeft => Op.ShiftLeft;
        else => null;
    };
}

private method(int) priority(op: Op) {
    return match (op) {
        Or => 1;
        And => 2;
        Equal, NotEqual => 3;
        Less, LessEqual, Greater, GreaterEqual => 4;
        Otherwise => 5;         // a ?? 0 > 3 se lit (a ?? 0) > 3
        BitOr => 6;             // droits & LIRE == 0 se lit (droits & LIRE) == 0
        BitXor => 7;
        BitAnd => 8;
        ShiftLeft, ShiftRight, ShiftRightZero => 9;
        Add, Subtract => 10;
        Multiply, Divide, Modulo => 11;
        Negate, Not, BitNot => 12;
    };
}
