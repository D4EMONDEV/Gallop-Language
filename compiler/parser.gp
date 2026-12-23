// Le parser : jetons -> arbre syntaxique (descente récursive).
import ast;
import source;
import token;

class Parser {
    let source: Source;
    let tokens: Token[];        // le dernier est toujours End
    let program: Program = Program { };
    let maxDepth: int = 400;    // imbrication maximale, protège la pile du compilateur
    var pos: int = 0;
    var depth: int = 0;
    // Après une erreur, plus rien n'est consommé ni signalé jusqu'à la resynchronisation,
    // pour éviter une cascade de messages sans intérêt.
    var panic: bool = false;
    var errorPos: int = -1;     // jeton de la dernière erreur : jamais deux messages au même endroit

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

    method(bool) reserved() {
        if (!at(Kind.Reserved)) { return false; }
        error(here(), "« ${current().text} » est réservé pour une future version de Gallop");
        return true;
    }

    method(bool) expect(kind: Kind, context: string) {
        if (panic) { return false; }
        if (accept(kind)) { return true; }
        if (reserved()) { return false; }
        var span = here();
        if (kind == Kind.Semicolon || at(Kind.End)) { // pointe juste après ce qui précède
            let before = previous().span();
            span = Span { start: before.start + before.length, length: 1 };
        }
        error(span, "${kindName(kind)} attendu ${context}");
        return false;
    }

    // `missing` : message si ce n'est pas du tout un nom.
    method(Name) expectName(missing: string) {
        let token = current();
        let unknown = Name { text: "?", span: token.span() };
        if (panic) { return unknown; }
        if (accept(Kind.Name)) { return Name { text: token.text, span: token.span() }; }
        if (reserved()) { return unknown; }
        if (token.text != "" && !at(Kind.StringText)) {
            error(token.span(), "« ${token.text} » est un mot-clé et ne peut pas servir de nom");
            if (peek(1) != Kind.Name) { advance(); } // pas une vraie déclaration
        } else {
            error(token.span(), missing);
        }
        return unknown;
    }

    method(bool) enter() {
        depth++;
        if (depth <= maxDepth) { return true; }
        error(here(), "code trop profondément imbriqué");
        return false;
    }

    method leave() { depth--; }

    // --- Types ---

    method(TypeRef) parseType() {
        let start = here();
        var type = TypeRef { span: start, shape: Shape.Named("?") };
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
            type = TypeRef { span: start, shape: Shape.Named(advance().text) };
        } else if (!reserved()) {
            error(start, "type attendu");
        }
        while (!panic) {
            var shape = type.shape;
            let isNullable = at(Kind.Question);
            if (isNullable) {
                if (type.isNullable) { error(here(), "ce type accepte déjà null : un seul « ? » suffit"); }
                advance();
            } else {
                if (!accept(Kind.LeftBracket)) { break; }
                shape = parseBrackets(type);
            }
            type = TypeRef { span: since(type.span), shape: shape, isNullable: isNullable };
        }
        if (at(Kind.Arrow)) { error(here(), "un type de fonction s'écrit avec des parenthèses : (int) => bool"); }
        return type;
    }

    method(TypeRef[]) parseTypeList() { // les types d'une parenthèse
        let types: TypeRef[] = [];
        advance();
        while (!at(Kind.RightParen) && !panic) {
            if (at(Kind.Name) && peek(1) == Kind.Colon) {
                error(here(), "les paramètres d'un type de fonction n'ont pas de nom : (int, string) => bool");
            }
            types.push(parseType());
            if (!accept(Kind.Comma)) { break; }
        }
        expect(Kind.RightParen, "pour fermer la parenthèse");
        return types;
    }

    method(Shape) parseBrackets(type: TypeRef) { // après « [ » : type[] ou valeur[clé]
        if (at(Kind.Integer)) {
            error(here(), "les tableaux de taille fixe n'existent pas encore ; écrivez « [] »");
        }
        if (at(Kind.RightBracket) || panic) {
            expect(Kind.RightBracket, "dans un type de tableau : type[]");
            return Shape.List(type);
        }
        var key = TypeRef { span: here(), shape: Shape.Named("?") };
        if (enter()) { key = parseType(); }
        leave();
        expect(Kind.RightBracket, "après le type des clés : valeur[clé]");
        return Shape.Map(type, key);
    }

    // --- Expressions ---

    method(Expr) parseExpr() {
        var result = Expr { span: here(), kind: ExprKind.Null };
        if (enter() && !panic) {
            if (at(Kind.If)) { result = parseIfValue(); }
            else if (atLambda()) { result = parseLambda(); }
            else { result = parseBinary(1); }
        }
        leave();
        return result;
    }

    method(Expr) parseString() {
        let start = advance().span();
        let parts: Expr[] = [];
        while (!panic) {
            let token = current();
            if (accept(Kind.StringText)) {
                parts.push(Expr { span: token.span(), kind: ExprKind.Text(token.text) });
            } else if (accept(Kind.InsertStart)) {
                if (at(Kind.InsertEnd)) {
                    error(join(token.span(), here()), "interpolation vide");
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
            match (parts[0].kind) {
                Text => kind = parts[0].kind;
                else => {}
            }
        }
        return Expr { span: since(start), kind: kind };
    }

    // Expressions séparées par des virgules, jusqu'à `end` non compris.
    method(Expr[]) parseList(end: Kind) {
        let list: Expr[] = [];
        while (!at(end) && !panic) {
            list.push(parseExpr());
            if (!accept(Kind.Comma)) { break; }
        }
        return list;
    }

    method(Expr[]) parseArgs() {
        expect(Kind.LeftParen, "avant les arguments");
        let args = parseList(Kind.RightParen);
        expect(Kind.RightParen, "après les arguments");
        return args;
    }

    method(Expr) parseObject(name: Name) {
        let fields: FieldValue[] = [];
        expect(Kind.LeftBrace, "");
        while (!at(Kind.RightBrace) && !panic) {
            let field = expectName("nom de champ attendu");
            expect(Kind.Colon, "après le nom du champ");
            fields.push(FieldValue { name: field, value: parseExpr() });
            if (!accept(Kind.Comma)) { break; }
        }
        expect(Kind.RightBrace, "ou « , » après la valeur du champ");
        return Expr { span: since(name.span), kind: ExprKind.Object(name, fields) };
    }

    // [a, b] est un tableau, [clé: valeur] un dictionnaire ; [] dépend du type attendu.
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
                if (token.integer < 0) { error(span, "entier trop grand pour le type int (64 bits)"); }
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
            StringStart => return parseString();
            Match => return Expr { span: span, kind: ExprKind.Match(parseMatch(true)) };
            LeftParen => {
                advance();
                let inner = parseExpr();
                expect(Kind.RightParen, "pour fermer la parenthèse");
                return Expr { span: since(span), kind: inner.kind }; // les parenthèses comprises
            }
            LeftBracket => return parseListOrMap();
            If => {
                error(span, "au milieu d'un calcul, un « if » se met entre parenthèses : 1 + (if (condition) 2 else 3)");
                panic = false; // l'intention est claire
                return parseIfValue();
            }
            Name => {
                advance();
                let name = Name { text: token.text, span: span };
                if (at(Kind.LeftBrace)) { return parseObject(name); }
                if (!at(Kind.LeftParen)) { return Expr { span: span, kind: ExprKind.Variable(token.text) }; }
                let args = parseArgs();
                return Expr { span: since(span), kind: ExprKind.Call(null, name, args) };
            }
            else => {}
        }
        if (isTypeWord(token.kind)) { // conversion : int(x)
            advance();
            expect(Kind.LeftParen, "après le type : une conversion s'écrit type(valeur)");
            let value = parseExpr();
            expect(Kind.RightParen, "après la valeur à convertir");
            return Expr { span: since(span), kind: ExprKind.Convert(Name { text: token.text, span: span }, value) };
        }
        if (!reserved()) { error(span, "expression attendue"); }
        return Expr { span: span, kind: ExprKind.Null };
    }

    method(Expr) parsePostfix() {
        var e = parsePrimary();
        while (!panic) {
            var kind = ExprKind.Null;
            if (accept(Kind.Dot)) {
                let name = expectName("nom attendu après « . »");
                kind = if (at(Kind.LeftParen)) ExprKind.Call(e, name, parseArgs()) else ExprKind.Field(e, name);
            } else if (accept(Kind.LeftBracket)) {
                kind = ExprKind.Index(e, parseExpr());
                expect(Kind.RightBracket, "après l'indice");
            } else if (at(Kind.LeftParen)) { // f(1)(2), actions[0](), action!()
                kind = ExprKind.Apply(e, parseArgs());
            } else if (accept(Kind.Bang)) {
                kind = ExprKind.Unwrap(e);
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
        if (token.kind != Kind.Minus && token.kind != Kind.Bang) { return parsePostfix(); }
        advance();
        if (token.kind == Kind.Minus && at(Kind.Integer)) {
            // -9223372036854775808 n'est valide qu'avec son signe ; sans lui, l'int déborde
            // justement sur cette valeur.
            let value = current().integer;
            if (value >= 0 || value == -9223372036854775808) {
                advance();
                return Expr { span: since(span), kind: ExprKind.Integer(-value) };
            }
        }
        let operand = if (enter()) parseUnary() else Expr { span: span, kind: ExprKind.Null };
        leave();
        let op = if (token.kind == Kind.Minus) Op.Negate else Op.Not;
        return Expr { span: join(span, operand.span), kind: ExprKind.Unary(op, operand) };
    }

    // Opérateurs au moins aussi prioritaires que `minimum`.
    method(Expr) parseBinary(minimum: int) {
        var left = parseUnary();
        while (!panic) {
            let op = binaryOp(current().kind);
            if (op == null || priority(op) < minimum) { break; }
            advance();
            let right = parseBinary(priority(op) + 1);
            left = Expr { span: join(left.span, right.span), kind: ExprKind.Binary(op, left, right) };
        }
        return left;
    }

    // nom: type ; le type est facultatif si `isTyped` est faux.
    method(Param) parseParam(isTyped: bool) {
        if (isTypeWord(current().kind) && peek(1) == Kind.Name) {
            error(here(), "un paramètre s'écrit « ${tokens[pos + 1].text}: ${current().text} »");
        }
        let name = expectName("nom de paramètre attendu");
        if (!isTyped && !at(Kind.Colon)) { return Param { name: name, type: null }; }
        expect(Kind.Colon, "après le nom du paramètre : nom: type");
        return Param { name: name, type: parseType() };
    }

    // Une fonction commence ici : x =>, (), (x), (x, ou (x:. Une parenthèse suivie d'un
    // nom seul n'en est une que si « => » vient après.
    method(bool) atLambda() {
        if (at(Kind.Name)) { return peek(1) == Kind.Arrow; }
        if (!at(Kind.LeftParen)) { return false; }
        if (peek(1) == Kind.RightParen) { return true; }
        if (isTypeWord(peek(1))) { return peek(2) == Kind.Name; } // (int x) : message utile
        if (peek(1) != Kind.Name) { return false; }
        return peek(2) == Kind.Colon || peek(2) == Kind.Comma || (peek(2) == Kind.RightParen && peek(3) == Kind.Arrow);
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
            let block = parseBlock();
            return Expr { span: since(start), kind: ExprKind.LambdaBlock(params, block) };
        }
        let body = parseExpr();
        match (current().kind) {
            Assign, PlusAssign, MinusAssign, StarAssign, SlashAssign, PercentAssign, PlusPlus, MinusMinus =>
                error(here(), "dans une fonction, une affectation s'écrit entre accolades : x => { ... }");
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
            error(here(), "ce « if » produit une valeur, sans accolades : if (condition) valeur else valeur");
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
        let name = expectName("nom de variable attendu");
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
            PlusPlus => { op = Op.Add; isStep = true; }
            MinusMinus => { op = Op.Subtract; isStep = true; }
            else => isAssign = false;
        }
        if (!isAssign || panic) { return Stmt { span: target.span, kind: StmtKind.Evaluate(target) }; }
        // i++ est une autre écriture de i += 1
        let sign = advance().span();
        let value = if (isStep) Expr { span: sign, kind: ExprKind.Integer(1) } else parseExpr();
        return Stmt { span: since(target.span), kind: StmtKind.Assign(target, op, value) };
    }

    method(Expr) parseCondition(keyword: string) {
        expect(Kind.LeftParen, "après « ${keyword} »");
        let condition = parseExpr();
        if (at(Kind.Assign)) { error(here(), "une comparaison s'écrit « == »"); }
        expect(Kind.RightParen, "après la condition");
        return condition;
    }

    method(Pattern) parsePattern() {
        let start = here();
        var kind = PatternKind.Null;
        if (at(Kind.Name)) {
            var owner: string? = null;
            var name = advance().text;
            if (accept(Kind.Dot)) { // Direction.Nord est accepté aussi
                owner = name;
                name = expectName("nom de cas attendu").text;
            }
            let bindings = if (accept(Kind.LeftParen)) parseBindings() else null;
            kind = PatternKind.Case(owner, name, bindings);
        } else if (at(Kind.If)) {
            error(start, "un motif est un cas ou une valeur ; une condition se teste après « => »");
        } else if (!accept(Kind.Null)) {
            kind = PatternKind.Value(parseUnary());
        }
        return Pattern { span: since(start), kind: kind };
    }

    method(Name[]) parseBindings() {
        let names: Name[] = [];
        while (!at(Kind.RightParen) && !panic) {
            names.push(expectName("nom attendu pour cette donnée du cas"));
            if (!accept(Kind.Comma)) { break; }
        }
        expect(Kind.RightParen, "après les noms donnés aux données du cas");
        return names;
    }

    // Comme instruction, chaque cas contient une instruction ; comme expression, une valeur.
    method(Choice) parseMatch(isValue: bool) {
        let start = advance().span();
        let choice = Choice { span: start, value: parseCondition("match") };
        if (!enter() || !expect(Kind.LeftBrace, "pour ouvrir le « match »")) {
            leave();
            return choice;
        }
        while (!at(Kind.RightBrace) && !at(Kind.End) && !panic) {
            let before = pos;
            choice.arms.push(parseArm(isValue));
            if (panic && !isValue) {
                resume();
                if (pos == before) { advance(); }
            }
        }
        if (panic) { skipBraces(); } // l'analyse reprendra après l'accolade fermante de ce match
        leave();
        expect(Kind.RightBrace, "pour fermer le « match »");
        return choice;
    }

    method(Arm) parseArm(isValue: bool) {
        let start = here();
        let patterns: Pattern[] = [];
        let isElse = accept(Kind.Else);
        if (!isElse) {
            patterns.push(parsePattern());
            while (!panic && accept(Kind.Comma)) { patterns.push(parsePattern()); }
        }
        expect(Kind.Arrow, "après le motif : motif => ...");
        var body: Stmt? = null;
        var value: Expr? = null;
        if (isValue) {
            if (at(Kind.LeftBrace)) {
                error(here(), "ce « match » produit une valeur : écrivez une expression après « => »");
            }
            value = parseExpr();
            expect(Kind.Semicolon, "après la valeur du cas");
        } else if (!panic) {
            body = parseStmt();
        }
        return Arm { span: start, isElse: isElse, patterns: patterns, body: body, value: value };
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
                let name = tokens[pos + offset].text;
                error(here(), "la variable d'un parcours se déclare avec « let » : for (let ${name} in ...)");
                panic = false; // l'intention est claire : la suite s'analyse normalement
            }
            if (isDeclared) { advance(); }
            let name = expectName("nom de variable attendu");
            let second = if (accept(Kind.Comma)) expectName("nom de variable attendu") else null;
            expect(Kind.In, "dans l'en-tête du parcours : for (let clé, valeur in dictionnaire)");
            let values = parseExpr();
            expect(Kind.RightParen, "après ce qu'il faut parcourir");
            return Stmt { span: start, kind: StmtKind.ForEach(name, second, values, parseBlock()) };
        }
        let first = if (at(Kind.Semicolon)) null else parseSimple();
        expect(Kind.Semicolon, "après l'initialisation : for (init; condition; pas)");
        let condition = if (at(Kind.Semicolon)) null else parseExpr();
        expect(Kind.Semicolon, "après la condition : for (init; condition; pas)");
        let step = if (at(Kind.RightParen)) null else parseSimple();
        expect(Kind.RightParen, "après l'en-tête du for");
        return Stmt { span: start, kind: StmtKind.For(first, condition, step, parseBlock()) };
    }

    method(Stmt) parseStmt() {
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
            Return => {
                advance();
                let value = if (at(Kind.Semicolon)) null else parseExpr();
                statement = Stmt { span: since(start), kind: StmtKind.Return(value) };
            }
            Break => advance();
            Continue => {
                advance();
                statement = Stmt { span: start, kind: StmtKind.Continue };
            }
            else => statement = parseSimple();
        }
        expect(Kind.Semicolon, "à la fin de l'instruction");
        return statement;
    }

    method(Block) parseBlock() {
        let block = Block { close: here() };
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
            error(here(), "« ${current().text} » dans le corps d'une méthode ; il manque sans doute « } » avant");
        } else {
            expect(Kind.RightBrace, "pour fermer le bloc");
        }
        return block;
    }

    // --- Reprise après une erreur ---

    method(bool) atDeclaration() {
        let kind = if (at(Kind.Private)) peek(1) else current().kind;
        return kind == Kind.Method || kind == Kind.Constructor || isTypeDecl(kind);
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
            RightParen, RightBracket, Comma, Dot, Semicolon => true;
            else => false;
        };
    }

    // Avance jusqu'à un endroit où l'analyse peut reprendre.
    method resume() {
        var open = 0;
        panic = false;
        while (!at(Kind.End) && !atDeclaration()) {
            let kind = current().kind;
            if (open == 0) {
                match (kind) {
                    RightBrace, Let, Var, While, For, Return, Break, Continue => return;
                    If, Match => { if (!needsValue(previous().kind)) { return; } }
                    else => {}
                }
            }
            advance();
            if (kind == Kind.LeftBrace) { open++; }
            if (kind == Kind.RightBrace) { open--; }
            if (open == 0 && (kind == Kind.Semicolon || (kind == Kind.RightBrace && !goesOn()))) { return; }
        }
    }

    // --- Déclarations ---

    // method(TYPE) nom(params) { ... }   ou   constructor(params) { ... }
    method(Method) parseMethod(owner: string, isPrivate: bool) {
        let keyword = advance();
        let isConstructor = keyword.kind == Kind.Constructor;
        var result = TypeRef { span: keyword.span(), shape: Shape.Named("void") };
        var name = Name { text: owner, span: keyword.span() };
        if (isConstructor) {
            if (at(Kind.Name)) { error(here(), "un constructeur n'a pas de nom : constructor(...) { ... }"); }
            expect(Kind.LeftParen, "après « constructor »");
        } else {
            if (accept(Kind.LeftParen)) {
                result = parseType();
                expect(Kind.RightParen, "après le type de retour");
            }
            name = expectName("nom de méthode attendu");
            expect(Kind.LeftParen, "après le nom de la méthode");
        }
        let params: Param[] = [];
        while (!at(Kind.RightParen) && !panic) {
            params.push(parseParam(true));
            if (!accept(Kind.Comma)) { break; }
        }
        expect(Kind.RightParen, "après les paramètres");
        return Method {
            name: name, isConstructor: isConstructor, isPrivate: isPrivate,
            result: result, params: params, body: parseBlock()
        };
    }

    method parseField(type: TypeDecl) {
        var binding = Binding.Var; // dans une struct, la mutabilité vient de la variable
        if (type.kind == DeclKind.Class) {
            let isWeak = accept(Kind.Weak);
            let isLet = accept(Kind.Let);
            if (!isLet && !accept(Kind.Var) && !reserved()) {
                error(here(), "« let », « var », « method » ou « constructor » attendu dans une classe");
            }
            binding = bindingOf(isWeak, !isLet);
        } else if (at(Kind.Let) || at(Kind.Var) || at(Kind.Weak)) {
            error(here(), "un champ de struct s'écrit « nom: type; », sans « ${current().text} »");
        }
        let name = expectName("nom de champ attendu");
        expect(Kind.Colon, "après le nom du champ : nom: type");
        let fieldType = parseType();
        let value = if (accept(Kind.Assign)) parseExpr() else null;
        expect(Kind.Semicolon, "après le champ");
        type.fields.push(Field { name: name, binding: binding, type: fieldType, value: value });
    }

    method(TypeDecl) parseClass(isPrivate: bool) { // ou struct
        let kind = if (advance().kind == Kind.Class) DeclKind.Class else DeclKind.Struct;
        let missing = if (kind == DeclKind.Class) "nom de classe attendu" else "nom de struct attendu";
        let type = TypeDecl { name: expectName(missing), kind: kind, isPrivate: isPrivate };
        let name = type.name.text;
        if (!expect(Kind.LeftBrace, "après le nom du type")) { return type; }
        while (!at(Kind.RightBrace) && !at(Kind.End) && !isTypeDecl(current().kind)) {
            let before = pos;
            if (at(Kind.Private)) {
                if (isTypeDecl(peek(1))) { break; } // « } » oubliée
                error(here(), "« private » cache une déclaration entière aux autres fichiers ; "
                    + "il n'existe pas encore pour les membres d'une classe");
                panic = false;
                advance();
            }
            if (at(Kind.Method) || at(Kind.Constructor)) {
                if (kind == DeclKind.Struct) {
                    if (at(Kind.Method)) {
                        error(here(), "les méthodes de struct ne font pas partie de Gallop 0.1");
                    } else {
                        error(here(), "une struct n'a pas de constructeur ; elle se crée avec ${name} { champ: valeur }");
                    }
                    panic = false;
                }
                let m = parseMethod(name, false);
                if (m.isConstructor) { type.constructors.push(m); } else { type.methods.push(m); }
            } else {
                parseField(type);
            }
            if (panic) {
                resume();
                if (pos == before) { advance(); }
            }
        }
        expect(Kind.RightBrace, "pour fermer « ${name} »");
        return type;
    }

    // enum Nom { Cas, Cas(donnée: type, ...), ... }
    method(TypeDecl) parseEnum(isPrivate: bool) {
        advance();
        let type = TypeDecl { name: expectName("nom d'enum attendu"), kind: DeclKind.Enum, isPrivate: isPrivate };
        expect(Kind.LeftBrace, "après le nom de l'enum");
        while (!at(Kind.RightBrace) && !panic) {
            let name = expectName("nom de cas attendu");
            let fields: Field[] = [];
            if (accept(Kind.LeftParen)) {
                if (at(Kind.RightParen)) {
                    error(here(), "un cas sans données s'écrit sans parenthèses : ${name.text}");
                }
                while (!at(Kind.RightParen) && !panic) {
                    let field = expectName("nom de donnée attendu");
                    expect(Kind.Colon, "après le nom de la donnée : nom: type");
                    fields.push(Field { name: field, binding: Binding.Let, type: parseType(), value: null });
                    if (!accept(Kind.Comma)) { break; }
                }
                expect(Kind.RightParen, "après les données du cas");
            }
            type.cases.push(EnumCase { name: name, fields: fields });
            if (!accept(Kind.Comma)) { break; }
        }
        expect(Kind.RightBrace, "ou « , » après un cas d'enum");
        return type;
    }

    // import outils.texte;
    method parseImport(isLate: bool) {
        let keyword = advance().span();
        if (isLate) { source.error(keyword, "les « import » se placent au début du fichier"); }
        if (at(Kind.StringStart)) {
            error(here(), "un fichier s'importe sans guillemets ni extension : import lexer;");
            return;
        }
        let start = here();
        let parts: string[] = [];
        while (parts.length == 0 || accept(Kind.Dot)) {
            let token = current(); // un fichier peut s'appeler match.gp : les mots-clés conviennent
            if (token.text == "" || token.kind == Kind.StringText) {
                error(token.span(), "nom de fichier attendu : import lexer;");
                return;
            }
            parts.push(advance().text);
        }
        let name = Name { text: parts.join("."), span: since(start) };
        if (at(Kind.Minus)) {
            error(here(), "le nom d'un fichier importé ne contient que des lettres, des chiffres et « _ »");
        }
        if (at(Kind.Slash)) { error(here(), "les dossiers se séparent par un point : import outils.texte;"); }
        expect(Kind.Semicolon, "après le nom du fichier importé");
        if (!panic && !isLate) { program.imports.push(name); }
    }

    method(Program) run() {
        var hasDecl = false;
        while (!at(Kind.End)) {
            if (at(Kind.Import)) {
                parseImport(hasDecl);
            } else {
                let isPrivate = accept(Kind.Private);
                if (!at(Kind.Import)) { hasDecl = true; }
                parseDeclaration(isPrivate);
            }
            if (panic) { // reprend à la prochaine déclaration
                while (!at(Kind.End) && !atDeclaration() && !at(Kind.Import) && !at(Kind.Private)) { advance(); }
                panic = false;
            }
        }
        return program;
    }

    method parseDeclaration(isPrivate: bool) {
        match (current().kind) {
            Method => program.methods.push(parseMethod("", isPrivate));
            Class, Struct => program.types.push(parseClass(isPrivate));
            Enum => program.types.push(parseEnum(isPrivate));
            else => {
                if (at(Kind.Constructor)) {
                    error(here(), "un constructeur se déclare à l'intérieur d'une classe");
                } else if (!reserved()) {
                    let place = if (isPrivate) "après « private »" else "ici";
                    error(here(), "« method », « class », « struct » ou « enum » attendu ${place}");
                }
                if (!at(Kind.Import)) { advance(); } // garantit la progression
            }
        }
    }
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
    return kind == Kind.Class || kind == Kind.Struct || kind == Kind.Enum;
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
        else => null;
    };
}

private method(int) priority(op: Op) {
    return match (op) {
        Or => 1;
        And => 2;
        Equal, NotEqual => 3;
        Less, LessEqual, Greater, GreaterEqual => 4;
        Add, Subtract => 5;
        Multiply, Divide, Modulo => 6;
        Negate, Not => 7;
    };
}
