// Les constantes : let TAILLE = 16; en dehors des méthodes, ou static let TAILLE = 16; dans un type.
// Leur valeur est calculée ici, avant de lancer le programme. Elle peut donc donner la taille d'un tableau ou servir de
// motif, et l'ordre des déclarations ne compte pas. Il en va de même de la valeur de départ d'un « static var ».
import ast;
import checker;
import conversions;
import declarations;
import externs;
import frame;
import shared;
import source;
import type;
import typed;

class Constants {
    let checker: Checker;
    var isVar: bool = false;    // la valeur calculée est celle d'un « static var »

    method error(span: Span, message: string) { checker.error(span, message); }
    method(Value) literal(v: Value, kind: ValueKind) { return newValue(v.span, v.type, kind); }

    // La constante, utilisée à cet endroit.
    method(Value) read(c: ConstantSymbol, span: Span) {
        if (c.visit == Visit.Started) {
            error(span, "« ${c.name()} » se calcule à partir d'elle-même.");
            c.module.source.note(c.decl.name.span, "Déclarée ici");
            return checker.invalid(span);
        }
        Constants { checker: checker }.evaluate(c);
        let reader = c.reader;
        if (reader != null) { return newValue(span, c.type, ValueKind.Call(null, reader, [])); }
        return if (c.type == checker.types.error) checker.invalid(span) // déjà signalé
            else newValue(span, c.type, ValueKind.Constant(c));
    }

    // let Z_BEST_SPEED: int; dans un bloc « extern » : la lire, c'est appeler une fonction C qui la renvoie.
    method declareForeign(c: ConstantSymbol) {
        let program = checker.program;
        let written = c.decl.type!;
        let here = program.here;
        program.here = program.scopes[c.module.rank];
        let block = c.decl.header!;
        program.block = block;
        let type = program.resolve(written, false);
        program.block = null;
        program.checkExported(block, c.decl.name, Exported.Variable);
        if (type != checker.types.error && program.checkPassed(block, written, type, Way.Result)) {
            c.type = type;
            c.reader = MethodSymbol {
                decl: Method {
                    header: c.decl.header, isValue: true, name: c.decl.name, isConstructor: false, isPrivate: c.decl.isPrivate, isStatic: false,
                    isOverride: false, result: written, params: [], body: null
                },
                module: c.module, owner: null, result: type
            };
        }
        program.here = here;
        c.visit = Visit.Done;
    }

    method evaluate(c: ConstantSymbol) {
        if (c.visit == Visit.Done) { return; }
        if (c.decl.header != null) { declareForeign(c); return; }
        c.visit = Visit.Started;
        isVar = c.isVar();
        let program = checker.program;
        let here = program.here;
        let home = program.home;
        let guest = program.guest;
        program.here = program.scopes[c.module.rank];
        program.home = c.owner;
        program.guest = null;
        let report = c.module.source.report;
        let errors = report.found;
        let v = check(c.decl);
        if (v != null && report.found == errors) {
            let value = if (isVar) start(v) else compute(v);
            if (value != null) {
                c.value = value;
                c.type = value.type;
            } else if (v.type != checker.types.error && report.found == errors) {
                error(v.span, "Je ne peux pas calculer cette valeur avant de lancer le programme.\nSolution : donne-la dans une méthode.");
            }
        }
        program.here = here;
        program.home = home;
        program.guest = guest;
        c.visit = Visit.Done;
    }

    // --- Ce qui est permis ---

    // La valeur écrite, une fois vérifiée ; null après un message.
    method(Value?) check(decl: Constant) {
        let types = checker.types;
        let written = decl.type;
        let type = if (written != null) checker.program.resolve(written, false) else null;
        if (type != null && type == types.error) { return null; }
        if (isVar && type != null) { checker.program.checkWeak(decl.name.span, decl.binding, type); }
        else if (written != null && type != null && !checkType(type, written.span)) { return null; }
        if (!isKnown(decl.value)) { return null; }
        checker.flow.enter(null, false, []);
        let report = checker.program.here.module.source.report;
        let errors = report.found;
        var v = checker.checkValue(decl.value);
        let what = if (isVar) "le champ" else "la constante";
        if (type != null) { return if (checker.coerceOrError(v, type, "${what} « ${decl.name.text} »")) v else null; }
        // Une ligne d'une autre constante, ou l'un de deux tableaux : la longueur ne se voit pas dans ce qui est écrit.
        if ((v.kind is Index or If) && isList(v.type)) {
            if (report.found > errors) { return null; }
            v = moved(compute(v), v.span) ?? return null;
        }
        let empty = emptyIn([v]);
        if (empty != null) {
            error(empty.span, "Un tableau constant contient au moins une valeur.\nPourquoi : sa taille ne change jamais.");
            return null;
        }
        let counted = countedType([v], v.type, true);
        if (counted != v.type) {
            let found = WrittenType { type: counted, span: v.span, source: checker.program.here.module.source };
            if (!checker.program.checkSize(found) || !checker.coerceOrError(v, counted, "la constante « ${decl.name.text} »")) { return null; }
        }
        return if (checkType(v.type, v.span)) v else null;
    }

    // Une constante peut-elle être de ce type ?
    method(bool) checkType(type: Type, at: Span) {
        var inner = type;
        while (sizeOf(inner) != null || inner != type && isList(inner)) { inner = elementOf(inner); }
        if (isNullable(inner)) {
            error(at, "Une constante a toujours une valeur : son type ne peut pas être « ${typeName(type)} ».");
            return false;
        }
        match (inner.shape) {
            Error, Int, Float, Double, Bool, Char, String, Enum => return true;
            Struct => {
                if (isRange(inner)) {
                    if (inner == type) { return true; }
                    error(at, "Une constante est une seule suite, pas un tableau de suites.");
                    return false;
                }
                error(at, notConstant(inner));
            }
            List => error(at, "« ${typeName(inner)} » est un tableau extensible, et une constante a une taille fixe.\nSolution : écris "
                + "« ${typeName(elementOf(inner))}[3] », ou retire le type, et je compterai${changeHint()}.");
            else => error(at, notConstant(inner));
        }
        return false;
    }

    private method(string) notConstant(type: Type) {
        return "Une constante ne contient pas de « ${typeName(type)} ».\nPourquoi : c'est un nombre, un texte, un char, un bool, une suite, un cas d'enum sans données ou un "
            + "tableau de taille fixe de ces valeurs${changeHint()}.";
    }

    // Fin de message pour ce qu'un « static var » pourrait contenir.
    method(string) changeHint() {
        return if (checker.program.home != null) " ; un « static var » peut en contenir" else "";
    }

    // Ce que l'on calcule, au début d'un message.
    method(string) subject() {
        return if (isVar) "la valeur de départ d'un « static var »" else "une constante";
    }

    // Un tableau écrit sans son type, comme [[1, 2], [3, 4]], est de taille fixe : ici, int[2][2]. `type` est celui qu'il aurait ailleurs,
    // int[][]. Les lignes de [[1], [2, 3]] n'ont pas la même longueur : elles restent des int[], et l'ensemble est un int[][2].
    // `rows` : toutes les valeurs écrites à cette profondeur.
    private method(Type) countedType(rows: Value[], type: Type, isWhole: bool) {
        if (!isList(type)) { return type; }
        let sizes = rows.map(v => writtenSize(v));
        let first = sizes[0] ?? 0;
        let inside = countedType(contentsOf(rows), elementOf(type), false);
        let isCounted = first > 0 && (isWhole || sizes.all(n => n == first));
        return if (isCounted) checker.types.fixed(inside, first) else checker.types.list(inside);
    }

    private method(int?) writtenSize(v: Value) {
        return match (v.kind) {
            List(elements) => elements.length;
            Repeat(_, count) => constantOf(count);
            If(_, values) => if (writtenSize(values[0]) == writtenSize(values[1])) writtenSize(values[0]) else null;
            else => null;
        };
    }

    // Les valeurs écrites dans ces tableaux.
    private method(Value[]) contentsOf(rows: Value[]) {
        return rows.map(v => match (v.kind) {
            List(elements) => elements;
            Repeat(value, _) => [value];
            If(_, values) => contentsOf(values);
            else => [];
        }).flatten();
    }

    // Un tableau sans valeurs, si tous ceux de cette profondeur sont ainsi : le type de [] ou de [[], []] ne se devine pas.
    private method(Value?) emptyIn(rows: Value[]) {
        let arrays = rows.filter(v => writtenSize(v) != null);
        if (arrays.length == 0) { return null; }
        return if (arrays.all(v => writtenSize(v) == 0)) arrays[0] else emptyIn(contentsOf(arrays));
    }

    // Refuse ce qui n'existe que pendant l'exécution. À demander avant d'analyser l'expression : les méthodes et les
    // données des enums ne sont pas encore déclarées.
    method(bool) isKnown(written: Expr) {
        let e = checker.named(written);
        match (e.kind) {
            Integer, Decimal, Boolean, Character, Text, This, Super => return true;
            Null => {
                if (isVar) { return true; }
                error(e.span, "Une constante a toujours une valeur, jamais null.");
            }
            Insert(parts) => return areKnown(parts);
            Variable(name) => {
                let program = checker.program;
                let own = program.seenStatic(name);
                if (own != null) { return isKnownMember(own, Name { text: name, span: e.span }); }
                let constant = program.here.findConstant(name);
                if (constant != null && constant.decl.header != null) {
                    error(e.span, whyForeign(name, subject()));
                    return false;
                }
                if (constant != null) { return true; }
                if (program.methodsNamed(name).length == 0 && !isBuiltinName(name) && !isLent(name) && mathParams(name) == null) { return true; }
                refuseMethod(name, e.span);
            }
            Field(base, name) => {
                let owner = checker.typeNamed(base) ?? return isKnown(base);
                if (owner.decl.hasStatic(name.text)) { return isKnownMember(owner, name); }
                let which = owner.decl.cases.find(c => c.name.text == name.text);
                if (which == null || which.fields.length == 0) { return true; }
                refuseData(name);
            }
            Access(base, name, args) => {
                if (args != null) { refuse(name.span, "appeler « ${name.text} »"); } else { refuse(e.span, "utiliser « ?. »"); }
            }
            Call(receiver, name, _) => {
                let owner = if (receiver != null) checker.typeNamed(receiver) else null;
                if (owner != null && owner.findCase(name.text) != null) { refuseData(name); }
                else if (receiver == null && checker.program.here.findType(name.text) != null) { refuseObject(name); }
                else { refuse(name.span, "appeler « ${name.text} »"); }
            }
            Object(name, _) => refuseObject(name);
            Generic(name) => refuseObject(name);
            With => refuse(e.span, "copier un objet ou une struct");
            Let => refuse(e.span, "tester si une valeur est null");
            Is => refuse(e.span, "utiliser « is »");
            Leave => refuse(e.span, "s'en aller");
            Apply => refuse(e.span, "appeler de fonction");
            Lambda, LambdaBlock => error(e.span, "${capital(subject())} ne contient pas de fonction.\nSolution : écris une méthode.");
            Map(keys, values) => {
                if (isVar) { return areKnown(keys) && areKnown(values); }
                refuse(e.span, "contenir de dictionnaire, qui peut changer${changeHint()}");
            }
            Match => refuse(e.span, "utiliser « match »", "\nSolution : écris « if (condition) a else b ».");
            List(elements) => return areKnown(elements);
            Repeat(value, count) => return areKnown([value, count]);
            Index(base, index) => return areKnown([base, index]);
            If(condition, first, second) => return areKnown([condition, first, second]);
            Unary(_, operand) => return isKnown(operand);
            Binary(op, left, right) => {
                if (op != Op.Otherwise) { return areKnown([left, right]); }
                refuse(e.span, "utiliser « ?? »");
            }
            Unwrap(operand) => return isKnown(operand);
            Convert(_, value) => return isKnown(value);
            Range(range) => return areKnown([range.first, range.last]) && (range.step == null || isKnown(range.step!));
        }
        return false;
    }

    method(bool) areKnown(list: Expr[]) { return list.all(e => isKnown(e)); }

    // Un membre « static » : seules les constantes sont connues d'avance.
    method(bool) isKnownMember(owner: TypeSymbol, name: Name) {
        let field = owner.findStatic(name.text) ?? { refuseMethod(name.text, name.span); return false; };
        if (field.isVar()) { refuse(name.span, "utiliser « ${name.text} », qui peut changer"); }
        return !field.isVar();
    }

    method refuse(span: Span, what: string) { refuse(span, what, ""); }

    method refuse(span: Span, what: string, solution: string) {
        error(span, "${capital(subject())} ne peut pas ${what}.\nPourquoi : elle est calculée avant de lancer le programme.${solution}");
    }

    method refuseMethod(name: string, span: Span) {
        error(span, "« ${name} » est une méthode, et ${subject()} ne contient pas de fonction.");
    }

    method refuseObject(name: Name) {
        error(name.span, "${capital(subject())} ne contient ni objet ni struct, pas même « ${name.text} »."
            + (if (isVar) "\nSolution : pars de null, avec le type « ${name.text}? »." else ""));
    }

    method refuseData(name: Name) {
        error(name.span, "« ${name.text} » transporte des données, et ${subject()} ne contient qu'un cas sans données.");
    }

    // --- Calcul ---

    // La valeur de cette expression : un littéral, un cas d'enum ou une liste de ces valeurs. null si elle est
    // incorrecte. Les calculs donnent exactement ce qu'ils donneraient pendant l'exécution.
    method(Value?) compute(v: Value) {
        match (v.kind) {
            Integer, Boolean, Character, Text => return v;
            Decimal(value) => return decimal(v, value);
            Constant(symbol) => return moved(symbol.value, v.span);
            Case(_, args) => {
                v.guess = null;     // la constante en connaît désormais les types
                return if (args.length == 0) v else null;
            }
            Insert(parts) => {
                let texts: string[] = [];
                for (let p in parts) {
                    let part = compute(p) ?? return null;
                    let symbol = contentOf(part.type).symbol;
                    if (symbol != null && hasText(symbol)) {
                        refuse(p.span, "appeler « toString » de « ${symbol.name()} »");
                        return null;
                    }
                    texts.push(textOf(part));
                }
                return literal(v, ValueKind.Text(texts.join("")));
            }
            Length(base) => {
                let whole = compute(base);
                return if (whole == null) null else literal(v, ValueKind.Integer(lengthOf(whole)));
            }
            List(elements) => {
                let values: Value[] = [];
                for (let e in elements) {
                    let value = compute(e) ?? return null;
                    values.push(value);
                }
                return literal(v, ValueKind.List(values));
            }
            Repeat(value, count) => return repeat(v, compute(value), compute(count));
            Index(base, index) => return elementAt(v, compute(base), compute(index));
            If(condition, values) => {
                let test = compute(condition);
                return if (test == null) null else compute(values[if (isTrue(test)) 0 else 1]);
            }
            Unary(op, operand) => return unary(v, op, compute(operand));
            Binary(op, left, right) => {
                let a = compute(left) ?? return null;
                if (op is And or Or) { // le second opérande n'est calculé que s'il compte
                    return if (isTrue(a) == (op == Op.And)) compute(right) else a;
                }
                return binary(v, op, a, compute(right));
            }
            Convert(value) => return convert(v, compute(value));
            Adapt(value) => return convert(v, compute(value));
            Builtin(_, name, args) => {     // une suite : son début, sa fin et son pas sont connus, et elle se calcule là où elle sert
                if (name != NEW_RANGE) { return null; }
                let values: Value[] = [];
                for (let a in args) {
                    let value = if (a.kind is Builtin) a else compute(a);
                    values.push(value ?? return null);
                }
                return literal(v, ValueKind.Builtin(null, name, values));
            }
            else => return null;
        }
    }

    // La valeur de départ d'un « static var ». Les tableaux et les dictionnaires y restent tels qu'ils sont écrits :
    // chacun est créé quand le programme commence.
    method(Value?) start(v: Value) {
        match (v.kind) {
            Null => return v;
            List(elements) => {
                let values = startAll(elements);
                return if (values == null) null else literal(v, ValueKind.List(values));
            }
            Map(keys, values) => {
                let first = startAll(keys);
                let second = startAll(values);
                return if (first == null || second == null) null else literal(v, ValueKind.Map(first, second));
            }
            Repeat(value, count) => {
                let content = start(value);
                let size = compute(count);
                if (content == null || size == null) { return null; }
                if (rankOf(size) < 0) {
                    error(count.span, "La taille d'un tableau ne peut pas être négative.");
                    return null;
                }
                return literal(v, ValueKind.Repeat(content, size));
            }
            If(condition, values) => {
                let test = compute(condition);
                return if (test == null) null else start(values[if (isTrue(test)) 0 else 1]);
            }
            Adapt(value) => {
                if (!isNullable(v.type)) { return compute(v); }
                let content = start(value);
                return if (content == null) null else literal(v, ValueKind.Adapt(content));
            }
            else => return compute(v);
        }
    }

    method(Value[]?) startAll(list: Value[]) {
        let values: Value[] = [];
        for (let v in list) {
            let value = start(v) ?? return null;
            values.push(value);
        }
        return values;
    }

    // La même valeur, comme si elle était écrite à cet endroit : une position n'a de sens que dans son fichier.
    method(Value?) moved(v: Value?, span: Span) {
        if (v == null) { return null; }
        let kind = if (v.kind is List(elements)) ValueKind.List(elements.map(e => moved(e, span)!)) else v.kind;
        return newValue(span, v.type, kind);
    }

    // Un float est arrondi comme il le serait en mémoire.
    method(Value) decimal(v: Value, value: double) {
        let isSingle = v.type == checker.types.floatType;
        return literal(v, ValueKind.Decimal(if (isSingle) double(float(value)) else value));
    }

    method(Value?) repeat(v: Value, value: Value?, count: Value?) {
        if (value == null || count == null) { return null; }
        let size = rankOf(count);
        if (size < 0 || size > MAX_CELLS) {
            error(count.span, if (size < 0) "La taille d'un tableau ne peut pas être négative."
                else "Un tableau constant contient au plus ${MAX_CELLS} valeurs.");
            return null;
        }
        let values: Value[] = [];
        while (values.length < size) { values.push(value); }
        return literal(v, ValueKind.List(values));
    }

    method(Value?) elementAt(v: Value, base: Value?, index: Value?) {
        if (base == null || index == null) { return null; }
        let i = rankOf(index);
        let length = lengthOf(base);
        if (i < 0 || i >= length) {
            error(index.span, "La place ${i} n'existe pas : il y a ${length} élément${plural(length)}, de 0 à ${length - 1}.");
            return null;
        }
        return match (base.kind) {
            List(elements) => elements[i];
            Text(text) => literal(v, ValueKind.Character(int(text[i])));
            else => null;
        };
    }

    method(Value?) unary(v: Value, op: Op, operand: Value?) {
        if (operand == null) { return null; }
        return match (operand.kind) {
            Integer(value) => {
                if (op != Op.BitNot && goesTooFar(Op.Subtract, 0, value)) { error(v.span, whyTooFar(op, 0, value)); give null; }
                give literal(v, ValueKind.Integer(if (op == Op.BitNot) ~value else -value));
            }
            Decimal(value) => decimal(v, -value);
            Boolean(value) => literal(v, ValueKind.Boolean(!value));
            else => null;
        };
    }

    method(Value?) binary(v: Value, op: Op, left: Value, second: Value?) {
        if (second == null) { return null; }
        let right: Value = second;
        match (left.kind) {
            Decimal(a) => {
                return if (right.kind is Decimal(b)) decimals(v, op, a, b) else null;
            }
            Text(a) => {
                return if (right.kind is Text(b)) literal(v, ValueKind.Boolean((a == b) == (op == Op.Equal))) else null;
            }
            List => return literal(v, ValueKind.Boolean(areEqual(left, right) == (op == Op.Equal)));
            else => {}
        }
        let a = rankOf(left);
        let b = rankOf(right);
        let number = calculate(op, a, b);
        if (number != null) {
            let isBool = left.kind is Boolean;     // true ^ false
            return literal(v, if (isBool) ValueKind.Boolean(number == 1) else ValueKind.Integer(number));
        }
        if (goesTooFar(op, a, b)) {
            if (checker.program.here.module.isLibrary) { return literal(v, ValueKind.Integer(match (op) { Add => wrap(a + b); Subtract => wrap(a - b); else => wrap(a * b); })); }
            error(v.span, whyTooFar(op, a, b));
            return null;
        }
        if (op is Divide or Modulo) {
            error(v.span, "On ne peut pas diviser par zéro.\nPourquoi : ${if (op == Op.Divide) "une division par 0 n'a pas de résultat" else "le reste d'une division par 0 n'existe pas"}.");
            return null;
        }
        if (isShift(op)) {
            error(v.span, negativeShift(op, b));
            return null;
        }
        return literal(v, ValueKind.Boolean(match (op) {
            Equal => a == b;
            NotEqual => a != b;
            Less => a < b;
            LessEqual => a <= b;
            Greater => a > b;
            else => a >= b;
        }));
    }

    method(Value) decimals(v: Value, op: Op, a: double, b: double) {
        return match (op) {
            Add => decimal(v, a + b);
            Subtract => decimal(v, a - b);
            Multiply => decimal(v, a * b);
            Divide => decimal(v, a / b);
            Modulo => decimal(v, a % b);
            Equal => literal(v, ValueKind.Boolean(a == b));
            NotEqual => literal(v, ValueKind.Boolean(a != b));
            Less => literal(v, ValueKind.Boolean(a < b));
            LessEqual => literal(v, ValueKind.Boolean(a <= b));
            Greater => literal(v, ValueKind.Boolean(a > b));
            else => literal(v, ValueKind.Boolean(a >= b));
        };
    }

    method(Value?) convert(v: Value, value: Value?) {
        if (value == null) { return null; }
        if (isInt(v.type)) {
            return literal(v, ValueKind.Integer(if (value.kind is Decimal(x)) int(x) else rankOf(value)));
        }
        if (isChar(v.type)) {
            let code = rankOf(value);
            if (code >= 0 && code <= 0x10FFFF && (code < 0xD800 || code >= 0xE000)) {
                return literal(v, ValueKind.Character(code));
            }
            error(v.span, "${code} n'est pas le numéro d'un caractère Unicode.");
            return null;
        }
        if (!isNumeric(v.type)) { return value; }
        let isSingle = v.type == checker.types.floatType;
        return match (value.kind) {
            Decimal(x) => decimal(v, x);
            Integer(x) => literal(v, ValueKind.Decimal(if (isSingle) double(float(x)) else double(x)));
            else => null;
        };
    }

    // Le texte de cette valeur dans "${...}".
    method(string) textOf(v: Value) {
        return match (v.kind) {
            Integer(value) => "${value}";
            Decimal(value) => if (v.type == checker.types.floatType) "${float(value)}" else "${value}";
            Boolean(value) => "${value}";
            Character(code) => "${char(code)}";
            Text(value) => value;
            Case(which, _) => which.name.text;
            List(elements) => "[" + elements.map(e => innerText(e)).join(", ") + "]";
            else => "";
        };
    }

    // Dans un tableau, un texte garde ses guillemets, comme le font gp_text_string et gp_text_char.
    method(string) innerText(v: Value) {
        return match (v.kind) {
            Character(code) => "'${escaped("${char(code)}", '\'')}'";
            Text(value) => "\"${escaped(value, '"')}\"";
            else => textOf(v);
        };
    }
}

// Le type des éléments les plus simples d'une grille ; ce type lui-même si ce n'est pas un tableau.
private method(Type) contentOf(type: Type) { return if (sizeOf(type) != null) contentOf(elementOf(type)) else type; }

private method(string) escaped(text: string, quote: char) {
    let parts: string[] = [];
    for (let i, c in text) {
        let isInsert = quote == '"' && c == '$' && i + 1 < text.length && text[i + 1] == '{';
        parts.push(match (c) {
            '\n' => "\\n";
            '\t' => "\\t";
            '\r' => "\\r";
            '\0' => "\\0";
            else => if (c == quote || c == '\\' || isInsert) "\\${c}"
                else if (c < ' ' || c == '\u{7F}') "\\u{${int(c).toHex().toUpper()}}" else "${c}";
        });
    }
    return parts.join("");
}

private method(bool) isTrue(v: Value) { return v.kind is Boolean(value) && value; }

private method(int) lengthOf(v: Value) {
    return match (v.kind) { Text(value) => value.length; List(elements) => elements.length; else => 0; };
}

// Deux tableaux, ou deux de leurs éléments.
private method(bool) areEqual(left: Value, right: Value) {
    match (left.kind) {
        List(a) => {
            let b = if (right.kind is List(elements)) elements else [];
            if (a.length != b.length) { return false; }
            for (let i, x in a) { if (!areEqual(x, b[i])) { return false; } }
            return true;
        }
        Decimal(a) => return right.kind is Decimal(b) && a == b;
        Text(a) => return right.kind is Text(b) && a == b;
        else => return rankOf(left) == rankOf(right);
    }
}

// Le nombre qui représente une valeur simple : son code pour un char, son rang pour un cas d'enum.
private method(int) rankOf(v: Value) {
    return match (v.kind) {
        Integer(value) => value;
        Character(code) => code;
        Boolean(value) => if (value) 1 else 0;
        Case(which, _) => which.index;
        else => 0;
    };
}

test "écrit un texte comme dans un programme" {
    check(escaped("a\"b'", '"') == "a\\\"b'");
    check(escaped("a\"b'", '\'') == "a\"b\\'");
    check(escaped("\\\n\0", '"') == "\\\\\\n\\0");
    check(escaped("5 \$ \${x}", '"') == "5 \$ \\\${x}");    // seul « \${ » a un sens dans un texte
    check(escaped("\u{1B}\u{7F}\u{1}", '"') == "\\u{1B}\\u{7F}\\u{1}");
}
