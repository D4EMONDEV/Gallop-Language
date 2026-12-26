// Traduit les expressions de l'arbre typé en C.
//
// Le C ne garantit pas l'ordre d'évaluation des arguments ; Gallop, si : de gauche à droite. Tout appel ou lecture de
// champ est donc rangé dans une variable temporaire, et ce qui reste (variables, constantes, calculs purs) est du C
// sans effet de bord, représenté par une simple chaîne.
//
// Comptage de références : une valeur est soit « possédée » (on détient une référence, à relâcher ou à transmettre),
// soit « empruntée » (quelqu'un d'autre la garde en vie).
//   - Lire une variable locale emprunte : rien ne peut la modifier au milieu d'une instruction, sauf une méthode de
//     struct ou une fonction x => ... qui la partage. Les paramètres sont eux aussi empruntés à l'appelant.
//   - Lire un champ d'objet retient la valeur, car un appel pourrait modifier ce champ, sauf si la lecture est
//     « transitoire », c'est-à-dire consommée immédiatement, avant toute autre opération.
//     Un champ « let » d'un objet qu'une variable « let » garde en vie est emprunté, lui aussi : voir isLasting.
//   - Un appel ou une création renvoie une valeur possédée.
// Les temporaires possédés sont relâchés à la fin de l'instruction, sauf s'ils ont été transmis (affectés, renvoyés,
// rangés dans un champ).
import ast;
import c_builtins;
import c_externs;
import c_lambdas;
import c_names;
import c_output;
import conversions;
import declarations;
import display;
import source;
import type;
import typed;

// Une valeur traduite.
struct Code {
    text: string;
    isOwned: bool = false;  // enregistrée dans `temps`
}

// Un nom C à relâcher plus tard.
struct Tracked {
    name: string;
    type: Type;
    isWeak: bool = false;
    isWalked: bool = false; // dictionnaire en cours de parcours
    isBox: bool = false;    // boîte d'une variable partagée
    cleanup: string = "";    // ce qu'il faut écrire à la place, si ce n'est pas une valeur du programme
}

// Un bloc en cours d'écriture.
class BlockScope {
    let outer: BlockScope?;
    let first: int;                 // premier élément de `locals` appartenant à ce bloc
    let isLoop: bool = false;
    let label: int? = null;         // où mène « continue » ; null si celui du C suffit
    var isLabelUsed: bool = false;
    let region: Region? = null;     // le bloc d'un « try »
}

// Un bloc d'où une erreur ne sort pas directement : elle va aux « catch », ou au « finally » (isLast). Dans ce dernier
// cas, « return », « break » et « continue » y passent aussi, et sont repris ensuite.
class Region {
    let number: int;
    let isLast: bool;
    let temps: int;                 // temporaires qui existaient déjà
    var isThrown: bool = false;     // une erreur peut y arriver
    var hasReturn: bool = false;
    var hasBreak: bool = false;
    var hasContinue: bool = false;

    method(string) label() { return "${if (isLast) "finally" else "catch"}_${number}"; }
}

// Une erreur attrapée, et l'objet C qui la transporte.
struct Caught {
    variable: Variable;
    error: string;
}

// Une variable, un champ ou un élément.
struct Place {
    text: string;
    isStable: bool = false;         // rien ne peut le modifier avant la fin de l'instruction
    // Vérification d'indice à écrire juste avant l'accès. Elle ne peut pas être faite plus tôt : dans t[i] = f(),
    // f peut raccourcir le tableau.
    check: string?;
}

struct SourceFile {
    path: string;
    text: string;
    places: Places;
    isLibrary: bool;                        // fourni par le langage
}

class Writer {
    let isDebug: bool;                      // écrit des #line pour déboguer directement le fichier .gp
    let classes: TypeSymbol[];
    let names: Names = Names { };
    let literals: Output = Output { };      // chaînes constantes
    let constants: Output = Output { };     // tableaux constants, qui peuvent en contenir
    let lambdaTypes: Output = Output { };   // fonctions x => ..., rencontrées en écrivant les méthodes
    let lambdaBodies: Output = Output { };
    let callbacks: Callback[] = [];         // les fonctions données au C
    let infos: string[] = [];               // leurs gp_type et ceux des boîtes, pour --leak-check
    var here: SourceFile;                   // fichier d'où vient ce qu'on écrit
    var out: Output = Output { };
    var nextTemp: int = 0;
    var temps: Tracked[] = [];              // temporaires possédés de l'instruction en cours
    var locals: Tracked[] = [];             // variables à relâcher en sortie de bloc
    var buffers: string[] = [];             // textes en construction, à libérer dès qu'ils sont recopiés
    var scope: BlockScope? = null;
    var caught: Caught[] = [];              // celles des « catch » où l'on est
    var result: Type? = null;               // ce que renvoie la fonction C en cours ; null si c'est « void »
    let hasThrow: bool;                     // le programme lance des erreurs
    let hasTasks: bool;                     // et des tâches : voir c_copy.gp
    let anyException: Type;
    let texts: Risk;                        // de n'importe quel « toString » : voir c_risks.gp
    let applied: Risk;                      // de n'importe quelle fonction rangée dans une valeur
    var inConstructor: bool = false;
    var isPart: bool = false;               // ce constructeur ne remplit que la part de sa classe : voir gp_become
    var owner: TypeSymbol? = null;          // type dont on écrit une méthode
    var self: Type? = null;                 // celui de « self » : le même, ou celui auquel cette méthode s'ajoute
    var isChanging: bool = false;           // « self » est l'adresse de la struct que la méthode modifie, pas sa copie

    method emit(line: string) { out.write(line); }

    // Les classes dont un objet peut être une valeur de ce type. Il n'est d'une classe « abstract » que pendant sa
    // construction, une fois rempli par le constructeur de celle-ci.
    method(TypeSymbol[]) classesOf(s: TypeSymbol) {
        if (s.isClass() && !s.isInFamily()) { return [s]; }
        return classes.filter(c => c.isKindOf(s) && (!c.decl.isAbstract || c.constructors.length > 0));
    }

    // L'objet `text`, de type `from`, vu comme un `to`.
    method(string) view(text: string, from: TypeSymbol, to: TypeSymbol) {
        return if (from == to) text else "((${names.type(to.type).trim()})${text})";
    }

    // L'objet en construction est complet.
    method become() {
        if (inConstructor && isPart) { emit("gp_become(self, &${names.symbol(owner!)}_type);"); }
    }

    // La fonction C à appeler pour cette méthode d'un objet de type `from`.
    method(string) chosen(target: MethodSymbol, from: TypeSymbol) {
        if (target.decl.isPrivate) { return names.bodyOf(target); }
        if (!from.isClass() || target.decl.isAbstract) { return names.function(target); }
        // La classe est connue : il n'y a de choix à faire que si une autre, qui en hérite, remplace la méthode.
        let isReplaced = from.hasHeirs && classes.any(c => c.isKindOf(from) && implementationOf(c, target) != target);
        return if (isReplaced) names.function(target) else names.bodyOf(target);
    }

    method(string) newTemp() {
        nextTemp++;
        return "t${nextTemp - 1}";
    }

    method(int) lineOf(span: Span) { return here.places.row(span) + 1; }

    // Position « fichier:ligne » pour les erreurs d'exécution.
    method(string) where(span: Span) { return quotedC("${here.path}:${lineOf(span)}"); }

    // --- Blocs ---

    method(BlockScope) enter(isLoop: bool, label: int?) {
        let block = BlockScope { outer: scope, first: locals.length, isLoop: isLoop, label: label };
        scope = block;
        return block;
    }

    // `ends` : l'exécution n'arrive jamais à la fin du bloc.
    method leave(ends: bool) {
        let block = scope!;
        if (!ends) { releaseLocals(block.first, null); }
        while (locals.length > block.first) { locals.pop(); }
        scope = block.outer;
    }

    // --- Références ---

    method retain(type: Type, value: string) {
        if (!hasRefs(type)) { return; }
        let base = underlying(type);
        let text = if (isValueOptional(type)) "(${value}).value" else value;
        emit(match (base.shape) {
            Struct => "${names.symbol(base.symbol!)}_retain(${text});";
            Fixed => "${names.fixed(base)}_retain(${text});";
            else => "gp_retain(${text});";
        });
    }

    method release(type: Type, value: string) {
        if (!hasRefs(type)) { return; }
        let base = underlying(type);
        let text = if (isValueOptional(type)) "(${value}).value" else value;
        emit(match (base.shape) {
            Struct => "${names.symbol(base.symbol!)}_release(${text});";
            Fixed => "${names.fixed(base)}_release(${text});";
            else => "gp_release(${text});";
        });
    }

    method release(type: Type, value: string, isWeak: bool) {
        if (isWeak) { emit("gp_weak_release(${value});"); } else { release(type, value); }
    }

    // Le temporaire `name` détient une référence.
    method(Code) own(type: Type, name: string) {
        if (!hasRefs(type)) { return Code { text: name }; }
        temps.push(Tracked { name: name, type: type });
        return Code { text: name, isOwned: true };
    }

    method releaseTemps(mark: int) {
        while (temps.length > mark) { release(temps.pop()); }
    }

    method release(t: Tracked) {
        if (t.cleanup != "") { emit(t.cleanup); return; }
        if (t.isWalked) { emit("${t.name}->walkers--;"); }
        if (t.isBox) { emit("gp_release(${t.name});"); } else { release(t.type, t.name, t.isWeak); }
    }

    // `name` détient une référence que personne ne relâchera, sauf si une erreur survient d'ici à l'appel de disown.
    method hold(type: Type, name: string, isWeak: bool) {
        if (hasRefs(type)) { temps.push(Tracked { name: name, type: type, isWeak: isWeak }); }
    }

    method disown(name: string) {
        for (let i in temps.length - 1..0 by -1) {
            if (temps[i].name == name) { temps.removeAt(i); return; }
        }
    }

    // Écrit v et transmet la propriété du résultat à l'appelant.
    method(string) writeOwned(v: Value) {
        let code = write(v, false);
        if (code.isOwned) { disown(code.text); } else { retain(v.type, code.text); }
        return code.text;
    }

    // De même pour plusieurs valeurs : une erreur dans l'une d'elles relâche celles qui la précèdent.
    method(string[]) writeAllOwned(values: Value[]) {
        let texts: string[] = [];
        for (let v in values) {
            let text = writeOwned(v);
            hold(v.type, text, false);
            texts.push(text);
        }
        for (let i, v in values) { if (hasRefs(v.type)) { disown(texts[i]); } }
        return texts;
    }

    // La même chose pour une référence faible.
    method(string) writeWeak(v: Value) {
        let text = write(v, false).text;
        emit("gp_weak_retain(${text});");
        return text;
    }

    method track(name: string, type: Type, isWeak: bool) {
        if (hasRefs(type)) { locals.push(Tracked { name: name, type: type, isWeak: isWeak }); }
    }

    method releaseLocals(first: int, except: string?) {
        for (let i in locals.length - 1..first by -1) {
            let l = locals[i];
            if (except != null && l.name == except) { continue; }
            release(l);
        }
    }

    // --- Erreurs ---

    // À écrire après un appel : s'il a lancé une erreur, on s'en va.
    method checkThrown(risk: Risk) {
        if (!risk.isReal) { return; }
        emit("if (gp_is_thrown) {");
        out.indent();
        escape(null);
        out.unindent();
        emit("}");
    }

    // Une erreur est en cours : relâche ce que cette fonction garde, sauf `except`, jusqu'au « try » le plus proche, et y va.
    method escape(except: string?) {
        for (let i in buffers.length - 1..0 by -1) { emit("free(${buffers[i]}.data);"); }
        var s = scope;
        while (s != null && s.region == null) { s = s.outer; }
        let region = s?.region;
        for (let i in temps.length - 1..region?.temps ?? 0 by -1) { release(temps[i]); }
        if (s != null && region != null) {
            releaseLocals(s.first, except);
            region.isThrown = true;
            emit("goto ${region.label()};");
            return;
        }
        releaseLocals(0, except);
        let type = result;
        if (isPart) { emit("return ${if (owner!.needsSuper()) "done" else "NULL"};"); return; }
        if (inConstructor) { emit("gp_abandon(self);"); }
        emit(if (type != null) "return (${names.type(type).trim()}){0};" else if (inConstructor) "return NULL;" else "return;");
    }

    // --- Emplacements : variables, champs et éléments ---

    // `hold` : l'objet qui contient le champ doit rester en vie pendant que d'autres expressions sont évaluées
    // (cible d'une affectation).
    method(Place) placeOf(v: Value, hold: bool) {
        match (v.kind) {
            Local(variable) => {
                // Variable T? dont la vérification a prouvé qu'elle n'est pas null : on accède au T.
                let isNarrowed = isValueOptional(variable.type) && v.type != variable.type;
                let isShared = variable.isShared;
                return Place {
                    text: names.variable(variable) + (if (isShared) "->value" else "") + (if (isNarrowed) ".value" else ""),
                    isStable: !isShared && !variable.isChanged
                };
            }
            This => return Place { text: if (isChanging) "(*self)" else "self", isStable: !isChanging };
            Static(symbol) => return Place { text: nameOf(symbol) }; // tout appel peut le modifier
            Index(base, index) => {
                let size = sizeOf(base.type);
                if (size != null) { return placeInFixed(v, base, index, size, hold); }
                let list = write(base, !hold && isSimple(index)).text;
                let i = write(index, !hold).text;
                return Place {
                    text: "((${names.type(v.type)}*)${list}->data)[${i}]",
                    check: "gp_check_index(${i}, ${list}, ${where(v.span)});"
                };
            }
            Field(base, field) => {
                let name = names.field(field);
                if (isClass(base.type)) {
                    let object = if (isThis(base)) "self" else write(base, !hold).text; // l'objet n'est peut-être pas complet
                    return Place { text: "${view(object, base.type.symbol!, field.owner!)}->${name}" };
                }
                if (isPlace(base)) {
                    let inner = placeOf(base, hold);
                    return Place { text: "${inner.text}.${name}", isStable: inner.isStable, check: inner.check };
                }
                return Place { text: "${write(base, false).text}.${name}", isStable: true };
            }
            else => return Place { text: write(v, false).text, isStable: true };
        }
    }

    // L'élément d'un tableau de taille fixe, rangé là où l'est le tableau.
    method(Place) placeInFixed(v: Value, base: Value, index: Value, size: int, hold: bool) {
        let isKnown = constantOf(index) != null; // et déjà vérifié
        let inner = if (isPlace(base)) placeOf(base, hold || !isSimple(index))
            else Place { text: write(base, false).text, isStable: true };
        let i = write(index, !hold).text;
        let before = inner.check;
        let check = if (isKnown) null else "gp_check_bounds(${i}, ${size}, ${where(v.span)});";
        return Place {
            text: "${inner.text}.v[${i}]",
            isStable: isKnown && inner.isStable,
            check: if (before != null && check != null) before + " " + check else check ?? before
        };
    }

    method(Code) load(v: Value, isTransient: bool) {
        let place = placeOf(v, false);
        let check = place.check;
        if (check != null) { emit(check); }
        if (isWeakPlace(v)) {
            let t = newTemp();
            emit("${names.type(v.type)}${t} = gp_weak_load(${place.text});");
            return own(v.type, t);
        }
        if (place.isStable || isTransient) { return Code { text: place.text }; }
        let t = newTemp();
        emit("${names.type(v.type)}${t} = ${place.text};");
        if (isLasting(v)) { return Code { text: t }; }
        retain(v.type, t);
        return own(v.type, t);
    }

    // Une valeur que quelqu'un d'autre garde, et que rien ne remplace tant que la variable « let » qui y mène existe : c'est
    // inutile de la retenir une fois de plus. Un champ « let » ne change plus dès que son objet est complet ; un
    // champ « weak » est toujours « var ».
    method(bool) isLasting(v: Value) {
        return match (v.kind) {
            Local(variable) => !variable.isVar && !variable.isTaken;
            This => !inConstructor && !isChanging;
            Field(base, field) => (!isClass(base.type) || !field.isVar()) && isLasting(base);
            Unwrap(value) => isLasting(value);
            Convert(value) => isLasting(value);
            Adapt(value) => isLasting(value);
            else => false;
        };
    }

    // --- Expressions ---

    // `isTransient` : l'appelant consomme la valeur avant d'exécuter quoi que ce soit d'autre ; un champ peut alors
    // être lu sans retenir de référence.
    method(Code) write(v: Value, isTransient: bool) {
        return match (v.kind) {
            Integer(value) => Code { text: intText(value) };
            Decimal(value) => Code { text: decimalText(value, v.type) };
            Boolean(value) => Code { text: "${value}" };
            Character(code) => Code { text: "${code}u" };
            Text(value) => Code { text: writeLiteral(value) };
            Null => Code { text: names.nothing(v.type) };
            This => if (isChanging) load(v, isTransient) else writeThis();
            Super => writeThis();
            Insert(parts) => writeInsert(parts, v.type);
            Constant(symbol) => Code { text: writeConstant(symbol) };
            Local(variable) => if (variable.isTaken) Code { text: names.variable(variable), isOwned: hasRefs(v.type) }
                else load(v, isTransient);
            Field, Static => load(v, isTransient);
            Length(base) => writeLength(base);
            Access(known, value, result) => writeAccess(v.type, known, value, result);
            Call(receiver, target, args) => writeCall(v, receiver, target, args);
            Builtin(receiver, name, args) => Builtins { writer: this }.write(v, receiver, name, args);
            Random(range) => Builtins { writer: this }.writeRandom(v, range);
            Apply(callee, args) => writeApply(v, callee, args);
            List(elements) => writeList(v.type, elements);
            Repeat(value, count) => writeRepeat(v, value, count);
            Map(keys, values) => writeMap(v.type, keys, values);
            Index(base, index) => writeIndex(v, base, index, isTransient);
            Object(symbol, fields) => writeObject(symbol, fields);
            With(base, fields, last) => writeWith(base, fields, last);
            Let => Code { text: "" };   // seulement dans une condition : voir writeTests
            Is(value, pattern) => writeIs(value, pattern);
            Case(which, args) => writeCase(v.type, which, args);
            Match(choice) => writeMatch(v.type, choice);
            If(condition, values) => writeIf(v.type, condition, values);
            Otherwise(known, value, values) => writeOtherwise(v.type, known, value, values);
            Lambda(lambda) => Lambdas { writer: this }.write(v, lambda);
            Unary(op, operand) => Code { text: "(${opText(op)}${write(operand, isTransient).text})" };
            Binary(op, left, right) => writeBinary(v, op, left, right, isTransient);
            Unwrap(operand) => writeUnwrap(v, operand, isTransient);
            Convert(value) => writeConversion(v, value, isTransient);
            Adapt(value) => writeConversion(v, value, isTransient);
            Invalid => Code { text: "" };
        };
    }

    method(Code) writeThis() {
        become();
        return Code { text: "self" };
    }

    // Range un nombre, ou le code d'un caractère, dans une variable C.
    method(string) writeCount(v: Value) {
        let mark = temps.length;
        let text = write(v, true).text;
        let t = newTemp();
        emit("int64_t ${t} = ${text};");
        releaseTemps(mark);
        return t;
    }

    // Évalue une condition et relâche aussitôt ses temporaires.
    method(string) writeCondition(v: Value) {
        let mark = temps.length;
        let text = write(v, true).text;
        if (temps.length == mark) { return text; }
        let t = newTemp();
        emit("bool ${t} = ${text};");
        releaseTemps(mark);
        return t;
    }

    method(string) writeLiteral(text: string) {
        let name = "gp_literal_${newTemp().substring(1)}";
        literals.write("static gp_string ${name} = {{GP_IMMORTAL, GP_WEAK, &gp_type_string}, ${byteLength(text)}, ${text.length}, "
            + "0, ${quotedC(text)}};");
        return "(&${name})";
    }

    // Un texte ou un tableau constant n'existe qu'une fois, et ses références ne sont jamais libérées. Les autres constantes
    // s'écrivent comme leur valeur.
    method(string) writeConstant(c: ConstantSymbol) {
        let known = c.code;
        if (known != null) { return known; }
        var text = writeStatic(c.value!);
        if (sizeOf(c.type) != null) {
            let name = names.constant(c);
            constants.write("static ${names.type(c.type)}${name} = ${text};");
            text = name;
        }
        c.code = text;
        return text;
    }

    method(string) writeStatic(v: Value) {
        return if (v.kind is List(elements)) "{{${elements.map(e => writeStatic(e)).join(", ")}}}" else write(v, true).text;
    }

    // La variable C qui contient un champ « static var ».
    method(string) nameOf(c: ConstantSymbol) {
        let known = c.code;
        if (known != null) { return known; }
        let name = names.constant(c);
        c.code = name;
        return name;
    }

    method(string) writeArithmetic(op: Op, type: Type, a: string, b: string, at: Span) {
        if (isInt(type) && (op == Op.Divide || op == Op.Modulo)) {
            let t = newTemp();
            emit("int64_t ${t} = ${if (op == Op.Divide) "gp_div" else "gp_mod"}(${a}, ${b}, ${where(at)});");
            return t;
        }
        if (isShift(op)) { return writeShift(op, a, b, at); }
        return "(${a} ${opText(op)} ${b})";
    }

    // En C, un décalage de 64 bits ou plus, ou d'un nombre négatif, n'a pas de sens : gp_shift_* s'en occupe, sauf si le nombre est
    // écrit dans le programme.
    private method(string) writeShift(op: Op, a: string, b: string, at: Span) {
        let count = b.replaceFirst("LL", "").toInt();        // 5LL
        if (count != null && count >= 0 && count < 64) {
            return if (op == Op.ShiftRight) "(${a} >> ${b})" else "((int64_t)((uint64_t)${a} ${if (op == Op.ShiftLeft) "<<" else ">>"} ${b}))";
        }
        let t = newTemp();
        let name = if (op == Op.ShiftLeft) "left" else if (op == Op.ShiftRight) "right" else "zero";
        emit("int64_t ${t} = gp_shift_${name}(${a}, ${b}, ${where(at)});");
        return t;
    }

    method(string) writePart(v: Value, isTransient: bool) {
        let constant = if (v.kind is Text(value)) value else null;
        if (constant != null) { return "gp_part_text(${quotedC(constant)}, ${byteLength(constant)})"; }
        let symbol = v.type.symbol;
        if (symbol != null && hasText(symbol)) { return "gp_part_string(${writeText(v).text})"; }
        if (!hasContent(v.type)) { return "${names.part(v.type)}(${write(v, isTransient).text})"; }
        let t = newTemp();
        let value = write(v, isTransient && !runsText(v.type, [])).text;
        emit("gp_text ${t} = {0};");
        emit("${names.show(v.type)}(&${t}, ${value});");
        buffers.push(t);
        if (runsText(v.type, [])) { checkThrown(texts); }
        return "gp_part_text(${t}.data, ${t}.len)";
    }

    // Le texte de cette valeur, s'il est connu d'avance.
    private method(string?) knownText(v: Value) {
        return match (v.kind) {
            Text(value) => value;
            Character(code) => "${char(code)}";
            Constant(symbol) => if (let value = symbol.value) knownText(value) else null;
            else => null;
        };
    }

    // Le C compare alors les octets sur place, sans appeler de fonction.
    private method(string) compareKnown(text: string, known: string) {
        return "gp_string_is(${text}, ${quotedC(known)}, ${byteLength(known)})";
    }

    // Colle ensemble les textes connus d'avance qui se suivent.
    private method(Value[]) joined(parts: Value[], type: Type) {
        let found: Value[] = [];
        var known: string? = null;
        for (let part in parts) {
            let text = knownText(part);
            if (text == null) {
                if (known != null) { found.push(Value { span: part.span, type: type, kind: ValueKind.Text(known) }); }
                known = null;
                found.push(part);
            } else { known = (known ?? "") + text; }
        }
        if (known != null) { found.push(Value { span: parts[0].span, type: type, kind: ValueKind.Text(known) }); }
        return found;
    }

    method(Code) writeInsert(given: Value[], type: Type) {
        let parts = joined(given, type);
        if (parts.length == 1 && let text = knownText(parts[0])) { return Code { text: writeLiteral(text) }; }
        let symbol = parts[0].type.symbol;
        if (parts.length == 1 && symbol != null && hasText(symbol)) { return writeText(parts[0]); }
        let texts: string[] = [];
        let first = buffers.length;
        for (let i, part in parts) { // transitoire : plus rien ne sera exécuté après cette lecture
            texts.push(writePart(part, parts.slice(i + 1).all(p => isSimple(p) && !runsText(p.type, []))));
        }
        let t = newTemp();
        emit("gp_string *${t} = gp_interp(${parts.length}, (gp_part[]){${texts.join(", ")}});");
        while (buffers.length > first) { emit("free(${buffers.pop()}.data);"); }
        return own(type, t);
    }

    // Le texte que « toString » donne à cette valeur.
    method(Code) writeText(v: Value) {
        let t = newTemp();
        let value = write(v, false).text;
        emit("gp_string *${t} = ${textCall(v.type, value)};");
        checkThrown(textMethod(v.type.symbol!)!.risk);
        temps.push(Tracked { name: t, type: textMethod(v.type.symbol!)!.result });
        return Code { text: t, isOwned: true };
    }

    // L'appel de « toString » pour cette valeur d'une struct, d'un enum, d'une classe ou d'une interface.
    method(string) textCall(type: Type, value: string) {
        let symbol = type.symbol!;
        let m = textMethod(symbol)!;
        return "${chosen(m, symbol)}(${view(value, symbol, m.owner!)})";
    }

    method(Code) writeLength(base: Value) {
        let size = sizeOf(base.type);
        if (size != null) { // connue d'avance ; mais la base peut être un appel, ou un élément à vérifier
            write(base, true);
            return Code { text: "${size}" };
        }
        let t = newTemp();
        let text = write(base, true).text;
        emit("int64_t ${t} = ${if (isText(base.type)) "gp_string_length(${text})" else "${text}->len"};");
        return Code { text: t };
    }

    method(Code) writeLogical(op: Op, left: Value, right: Value, isTransient: bool) {
        let a = write(left, isTransient).text;
        // Essaie d'abord d'écrire « a && b » ; si b a besoin d'instructions, elles ne doivent s'exécuter que selon la
        // valeur de a : on passe alors par un if.
        let start = out.lines.length;
        let t = newTemp();
        emit("bool ${t} = ${a};");
        emit("if (${if (op == Op.And) "" else "!"}${t}) {");
        let inner = out.lines.length;
        let mark = temps.length;
        out.indent();
        let b = write(right, isTransient).text;
        if (out.lines.length == inner) {
            out.unindent();
            out.shorten(start);
            return Code { text: "(${a} ${opText(op)} ${b})" };
        }
        emit("${t} = ${b};");
        releaseTemps(mark);
        out.unindent();
        emit("}");
        return Code { text: t };
    }

    method(Code) writeBinary(v: Value, op: Op, left: Value, right: Value, isTransient: bool) {
        if (op == Op.And || op == Op.Or) { return writeLogical(op, left, right, isTransient); }
        if (isNull(left) || isNull(right)) {
            let tested = if (isNull(left)) right else left;
            let text = write(tested, isTransient).text;
            if (isValueOptional(tested.type)) { return Code { text: "(${if (op == Op.Equal) "!" else ""}${text}.has)" }; }
            if (!isNullable(tested.type)) { return Code { text: "${op == Op.NotEqual}" }; } // déjà testée
            return Code { text: "(${text} ${opText(op)} NULL)" };
        }
        if ((op == Op.Equal || op == Op.NotEqual) && isNullable(left.type) && !isObject(underlying(left.type))) {
            return writeNullableTest(op, left, right, isTransient);
        }
        if (isText(left.type) && isText(right.type) && (op == Op.Equal || op == Op.NotEqual) && let known = knownText(right)) {
            return Code { text: "${if (op == Op.NotEqual) "!" else ""}${compareKnown(write(left, isTransient).text, known)}" };
        }
        // Le contenu d'un tableau peut changer dès l'instruction suivante : il est comparé tout de suite.
        let isNow = hasContent(left.type);
        // Tout autre calcul est rendu sous forme d'expression C, évaluée là où l'appelant la place : ses opérandes ne sont
        // transitoires que si le résultat l'est aussi.
        let a = write(left, (isTransient || isNow) && isSimple(right)).text;
        let b = write(right, isTransient || isNow).text;
        if (!isNow && !isText(left.type) || op != Op.Equal && op != Op.NotEqual) {
            return Code { text: writeArithmetic(op, left.type, a, b, v.span) };
        }
        let test = "${if (op == Op.NotEqual) "!" else ""}${names.equal(left.type, a, b)}";
        if (!isNow) { return Code { text: test }; }
        let t = newTemp();
        emit("bool ${t} = ${test};");
        return Code { text: t };
    }

    // Compare deux valeurs du même type T?. Celle qui n'était qu'un T se compare directement au contenu de l'autre. Le C lit deux fois une
    // valeur T?, mais elle est alors déjà calculée : elle n'est plus qu'une variable ou une place.
    method(Code) writeNullableTest(op: Op, left: Value, right: Value, isTransient: bool) {
        let type = left.type;
        let base = underlying(type);
        let isNow = hasContent(base);       // comme ci-dessus, le contenu est comparé tout de suite
        let first = contentOrSelf(left);
        let second = contentOrSelf(right);
        let a = write(first, (isTransient || isNow) && isSimple(second)).text;
        let known = if (isText(base) && !isNullable(second.type)) knownText(second) else null;
        let b = if (known == null) write(second, isTransient || isNow).text else "";
        let present = (text: string) => if (isValueOptional(type)) "${text}.has" else text;
        let content = (v: Value, text: string) => if (isNullable(v.type) && isValueOptional(type)) text + ".value" else text;
        let x = content(first, a);
        let y = content(second, b);
        let test = if (known != null) "(${present(a)} && ${compareKnown(x, known)})"
            else if (!isNullable(second.type)) "(${present(a)} && ${names.equal(base, x, y)})"
            else if (!isNullable(first.type)) "(${present(b)} && ${names.equal(base, x, y)})"
            else names.equal(type, a, b);
        let text = "${if (op == Op.NotEqual) "!" else ""}${test}";
        if (!isNow) { return Code { text: text }; }
        let t = newTemp();
        emit("bool ${t} = ${text};");
        return Code { text: t };
    }

    // --- Tableaux et dictionnaires ---

    method(Code) writeList(type: Type, elements: Value[]) {
        let values = writeAllOwned(elements);
        let t = newTemp();
        let element = names.type(elementOf(type));
        if (sizeOf(type) != null) {
            emit("${names.type(type)}${t} = {{${values.join(", ")}}};");
            return own(type, t);
        }
        emit("gp_array *${t} = gp_array_new(&${names.list(type)}_type, ${values.length}, sizeof(${element}));");
        for (let i, value in values) { emit("((${element}*)${t}->data)[${i}] = ${value};"); }
        return own(type, t);
    }

    method(Code) writeRepeat(v: Value, value: Value, count: Value) {
        let element = names.type(elementOf(v.type));
        let t = newTemp();
        let i = newTemp();
        let isInPlace = sizeOf(v.type) != null;
        let isCleared = hasThrow && hasRefs(v.type) && hasRefs(elementOf(v.type));
        var end = "";
        if (isInPlace) {
            end = "${sizeOf(v.type)!}";
            emit("${names.type(v.type)}${t}${if (isCleared) " = {0}" else ""};");
        } else {
            end = newTemp();
            emit("int64_t ${end} = ${write(count, true).text};");
            emit("gp_check_size(${end}, ${where(count.span)});");
            emit("gp_array *${t} = gp_array_new(&${names.list(v.type)}_type, ${end}, sizeof(${element}));");
            // Une erreur peut interrompre le remplissage : les cases qui restent sont vides.
            if (isCleared) { emit("if (${end}) memset(${t}->data, 0, (size_t)${end} * sizeof(${element}));"); }
        }
        let list = own(v.type, t);
        let place = if (isInPlace) "${t}.v[${i}]" else "((${element}*)${t}->data)[${i}]";
        emit("for (int64_t ${i} = 0; ${i} < ${end}; ${i}++) {");
        out.indent();
        writeResult(place, value);
        out.unindent();
        emit("}");
        return list;
    }

    method(Code) writeMap(type: Type, keys: Value[], values: Value[]) {
        let t = newTemp();
        emit("gp_map *${t} = gp_map_new(&${names.map(type)}_type);");
        if (isComposite(keyOf(type))) { emit("${t}->key_size = sizeof(${names.type(keyOf(type))});"); }
        let map = own(type, t);
        for (let i, item in keys) {
            let key = write(item, false).text;
            storeInMap(type, t, key, writeOwned(values[i]));
        }
        return map;
    }

    method(string) keyAt(type: Type, map: string, i: string) {
        let key = keyOf(type);
        if (isComposite(key)) { return "((${names.type(key)}*)${map}->keys)[${i}]"; }
        if (isObject(key)) { return "${map}->keys[${i}].o"; }
        return if (isText(key)) "${map}->keys[${i}].s" else "(${names.type(key)})${map}->keys[${i}].i";
    }

    method(string) valueAt(type: Type, map: string, i: string) {
        return "((${names.type(elementOf(type))}*)${map}->values)[${i}]";
    }

    method(string) findInMap(type: Type, map: string, key: string) {
        let i = newTemp();
        emit("int64_t ${i} = ${names.keyFunction(keyOf(type), "find")}(${map}, ${key});");
        return i;
    }

    // Range la valeur, dont la référence est transmise au dictionnaire.
    method storeInMap(type: Type, map: string, key: string, value: string) {
        let element = elementOf(type);
        let i = newTemp();
        let place = valueAt(type, map, i);
        emit("int64_t ${i} = ${names.keyFunction(keyOf(type), "slot")}(${map}, ${key}, sizeof(${names.type(element)}));");
        if (!hasRefs(element)) {
            emit("${place} = ${value};");
            return;
        }
        let old = newTemp(); // à zéro pour une nouvelle clé
        emit("${names.type(element)}${old} = ${place};");
        emit("${place} = ${value};");
        release(element, old);
    }

    method(Code) writeIndex(v: Value, base: Value, index: Value, isTransient: bool) {
        if (isMap(base.type)) { return writeMapIndex(v.type, base, index, isTransient); }
        if (!isText(base.type)) { return load(v, isTransient); }
        let text = write(base, isSimple(index)).text;
        let i = write(index, true).text;
        let t = newTemp();
        emit("uint32_t ${t} = gp_string_at(${text}, ${i}, ${where(v.span)});");
        return Code { text: t };
    }

    method(Code) writeMapIndex(type: Type, base: Value, index: Value, isTransient: bool) {
        let map = write(base, isSimple(index)).text;
        let key = write(index, true).text;
        let i = findInMap(base.type, map, key);
        let t = newTemp();
        let value = optionalOf(type, elementOf(base.type), valueAt(base.type, map, i));
        emit("${names.type(type)}${t} = ${names.nothing(type)};");
        emit("if (${i} >= 0) ${t} = ${value};");
        if (isTransient) { return Code { text: t }; }
        retain(type, t);
        return own(type, t);
    }

    // Une valeur de type `from`, vue comme un `type`, qui est from ou from?.
    method(string) optionalOf(type: Type, from: Type, value: string) {
        let isWrapped = type != from && isValueOptional(type);
        return if (isWrapped) "(${names.optional(underlying(type))}){true, ${value}}" else value;
    }

    // --- Appels ---

    method(Code) writeCall(v: Value, receiver: Value?, target: MethodSymbol, args: Value[]) {
        if (receiver != null && target.changedAt != null) { return writeChange(v, receiver, target, args); }
        let texts: string[] = [];
        var function = names.function(target);
        if (receiver != null && target.host != null) {
            texts.push(write(receiver, false).text);
        } else if (receiver != null) {
            let from = underlying(receiver.type).symbol!;
            let text = write(receiver, false).text;
            texts.push(view(text, if (isSuper(receiver)) owner! else from, target.owner!));
            function = if (isSuper(receiver)) names.bodyOf(target) else chosen(target, from);
        }
        for (let i, a in args) {
            let isGiven = target.decl.header != null && isFunction(target.params[i]);
            texts.push(if (isGiven) giveFunction(bareOf(a), target.params[i]) else write(a, false).text);
        }
        // Une erreur lancée par ce que le langage fournit montre la ligne du programme qui s'en sert.
        let isRisky = target.module.isLibrary && (target.risk.isReal || hasTasks) || hasTasks && target.params.any(p => holdsAddress(p));
        if (isRisky && !here.isLibrary) { emit("gp_site = ${where(v.span)};"); }
        return finishCall(v.type, "${function}(${texts.join(", ")})", target.risk);
    }

    // Une fonction donnée au C, qui en reçoit l'adresse : voir c_externs.gp.
    method(string) giveFunction(v: Value, type: Type) {
        let l = lambdaOf(v);
        if (l == null) { return "NULL"; }
        write(v, false);
        callbacks.push(Callback { code: names.lambda(l) + "_code", type: underlying(type), where: where(v.span) });
        lambdaTypes.write("static gp_c_function gp_callback_${callbacks.length}(void);");
        return "gp_callback_${callbacks.length}()";
    }

    // Appelle une méthode qui modifie une struct, là où celle-ci est rangée.
    method(Code) writeChange(v: Value, receiver: Value, target: MethodSymbol, args: Value[]) {
        let place = placeOf(receiver, true);
        let others = args.map(a => ", " + write(a, false).text).join("");
        var result = Code { text: "" };
        change(receiver.type, place, text => {
            result = finishCall(v.type, "${names.function(target)}(&${text}${others})", Risk { });
        });
        checkThrown(target.risk); // après avoir rangé la struct : ce qui est modifié le reste
        return result;
    }

    // Écrit une action qui modifie la valeur rangée à cet endroit, et reçoit son nom C. Un élément de tableau fait
    // exception : l'action pourrait agrandir le tableau, et donc le déplacer. Elle reçoit une copie, qui remplace
    // ensuite l'élément.
    method change(type: Type, place: Place, action: (string) => void) {
        let check = place.check;
        if (check == null) {
            action(place.text);
            return;
        }
        let copy = newTemp();
        emit(check);
        emit("${names.type(type)}${copy} = ${place.text};");
        retain(type, copy);
        hold(type, copy, false);
        action(copy);
        disown(copy);
        let old = newTemp();
        emit(check);
        emit("${names.type(type)}${old} = ${place.text};");
        emit("${place.text} = ${copy};");
        release(type, old);
    }

    // Écrit l'appel, et range son résultat s'il en a un.
    method(Code) finishCall(type: Type, call: string, risk: Risk) {
        if (isVoid(type)) {
            emit("${call};");
            checkThrown(risk);
            return Code { text: "" };
        }
        let t = newTemp();
        emit("${names.type(type)}${t} = ${call};");
        checkThrown(risk);
        return own(type, t);
    }

    method(Code) writeApply(v: Value, callee: Value, args: Value[]) {
        let function = write(callee, false).text;
        let texts = [function];
        let types = ["gp_func *"];
        let params = paramsOf(callee.type);
        for (let i, arg in args) {
            texts.push(write(arg, false).text);
            types.push(names.type(params[i]));
        }
        let result = elementOf(callee.type);
        return finishCall(result, "((${names.type(result)}(*)(${types.join(", ")}))${function}->code)(${texts.join(", ")})", applied);
    }

    // --- Objets et enums ---

    // Évalue la valeur par défaut d'un champ, prête à y être rangée.
    method(string) writeDefault(owner: TypeSymbol, field: FieldSymbol) {
        let t = newTemp();
        emit("${names.type(field.type)}${t} = ${names.symbol(field.owner!)}_default_${field.index}();");
        checkThrown(field.risk);
        if (field.isWeak()) { // l'objet par défaut n'a pas d'autre propriétaire
            emit("gp_weak_retain(${t});");
            emit("gp_release(${t});");
        }
        return t;
    }

    method(Code) writeObject(symbol: TypeSymbol, given: GivenField[]) {
        let values: string[int] = []; // évaluées dans l'ordre où elles sont écrites
        for (let g in given) {
            let field = g.field!;
            let value = if (field.isWeak()) writeWeak(g.value) else writeOwned(g.value);
            hold(field.type, value, field.isWeak());
            values[field.index] = value;
        }
        for (let f in symbol.fields) {
            if (values.contains(f.index)) { continue; }
            if (f.decl.value == null) { continue; }
            let value = writeDefault(symbol, f);
            hold(f.type, value, f.isWeak());
            values[f.index] = value;
        }
        for (let f in symbol.fields) {
            // Un champ laissé à null n'a rien retenu : « NULL » est peut-être retenu par une valeur plus grande, qui n'est pas finie.
            if (!values.contains(f.index)) { values[f.index] = names.nothing(f.type); } else if (hasRefs(f.type)) { disown(values[f.index]!); }
        }
        let t = newTemp();
        let type = names.symbol(symbol);
        if (symbol.isClass()) {
            emit("${type} *${t} = gp_alloc(sizeof(${type}), &${type}_type);");
            for (let f in symbol.fields) { emit("${view(t, symbol, f.owner!)}->${names.field(f)} = ${values[f.index]!};"); }
        } else {
            let fields = symbol.fields.map(f => ".${names.field(f)} = ${values[f.index]!}");
            emit("${type} ${t} = {${if (fields.length > 0) fields.join(", ") else "0"}};");
        }
        return own(symbol.type, t);
    }

    // objet with { champ: valeur } : la copie est faite d'abord, puis chaque valeur y prend sa place.
    method(Code) writeWith(base: Value, given: GivenField[], last: MethodSymbol?) {
        let type = base.type;
        let symbol = type.symbol!;
        let isObject = symbol.isClass();
        var source = if (isObject) write(base, true).text else writeOwned(base);
        if (isObject) { // la classe de l'objet n'est peut-être pas celle que l'on connaît ici
            source = if (symbol.hasHeirs) "((gp_obj *)${source})->type->twin(${source})" else "${names.symbol(symbol)}_twin(${source})";
        }
        let t = newTemp();
        emit("${names.type(type)}${t} = ${source};");
        hold(type, t, false);
        for (let g in given) {
            let field = g.field!;
            let isWeak = field.isWeak();
            let place = if (isObject) "${view(t, symbol, field.owner!)}->${names.field(field)}" else "${t}.${names.field(field)}";
            let value = if (isWeak) writeWeak(g.value) else writeOwned(g.value);
            if (isWeak || hasRefs(field.type)) { release(field.type, place, isWeak); }
            emit("${place} = ${value};");
        }
        disown(t);
        if (last != null) { emit("${t} = ${names.function(last)}(${t});"); }
        return own(type, t);
    }

    method(Code) writeCase(type: Type, which: CaseSymbol, args: Value[]) {
        if (!hasRefs(type)) { return Code { text: "${which.index}" }; }
        let name = names.symbol(type.symbol!);
        if (args.length == 0) { return Code { text: "(&${name}_case_${which.index})" }; }
        let values = writeAllOwned(args);
        let t = newTemp();
        emit("${name} *${t} = gp_alloc(sizeof(${name}), &${name}_type);");
        emit("${t}->tag = ${which.index};");
        for (let i, value in values) {
            emit("${t}->u.c${which.index}.${names.field(which.fields[i])} = ${value};");
        }
        return own(type, t);
    }

    // --- Choix ---

    // Prépare les tests sur la valeur `value` : le tag d'un enum, ou le numéro de la classe d'un objet, est lu une seule
    // fois, -1 représentant null. Renvoie le nom C sur lequel portent les tests.
    method(string) writeMatchKey(type: Type, value: string) {
        let base = underlying(type);
        if (!isEnum(base) && !isObject(base)) { return value; }
        let t = newTemp();
        let isOptional = isValueOptional(type);
        let tag = if (isInterface(base)) "${value}->type->number"
            else if (isClass(base)) "((gp_obj *)${value})->type->number"
            else if (hasRefs(base)) "${value}->tag" else if (isOptional) "(int32_t)${value}.value" else value;
        if (!isNullable(type)) { emit("int32_t ${t} = ${tag};"); }
        else { emit("int32_t ${t} = ${value}${if (isOptional) ".has" else ""} ? ${tag} : -1;"); }
        return t;
    }

    method(string) writePattern(p: TypedPattern, type: Type, key: string) {
        let base = underlying(type);
        let isOptional = isValueOptional(type);
        let has = key + (if (isOptional) ".has" else "");
        return match (p.kind) {
            Null => if (isEnum(base) || isObject(base)) "${key} == -1" else "!${has}";
            Type(symbol, _) => writeClassTest(symbol, key);
            Case(which, _) => "${key} == ${which.index}";
            Range(first, last) => writeRangePattern(first, last, key + (if (isOptional) ".value" else ""),
                if (isNullable(type)) has else null);
            Value(value) => writeValuePattern(value, key + (if (isOptional) ".value" else ""),
                if (isNullable(type)) has else null);
            Invalid => "";
        };
    }

    method(string) writeClassTest(symbol: TypeSymbol, key: string) {
        let tests = classesOf(symbol).map(c => "${key} == ${c.number}");
        return if (tests.length > 0) tests.join(" || ") else "false";
    }

    // Le code d'un caractère n'a pas de signe en C : il est d'abord converti.
    method(string) writeRangePattern(first: int, last: int, key: string, has: string?) {
        let test = "((int64_t)${key} >= ${intText(first)} && (int64_t)${key} <= ${intText(last)})";
        return if (has != null) "(${has} && ${test})" else test;
    }

    // `has` : ce qui dit que la valeur n'est pas null, si elle peut l'être.
    method(string) writeValuePattern(value: Value, key: string, has: string?) {
        let known = knownText(value);
        if (known != null && isText(value.type)) {
            let test = compareKnown(key, known);
            return if (has != null) "(${has} && ${test})" else test;
        }
        let reader = readerOf(value);
        let text = if (reader != null) names.function(reader) + "()" else write(value, true).text;
        let test = if (isText(value.type)) "gp_string_eq(${key}, ${text})" else "${key} == ${text}";
        return if (has != null) "(${has} && ${test})" else test;
    }

    // Ouvre le bloc C du cas i. La vérification a montré que tout est traité : le dernier n'a donc pas besoin de test.
    // Les données nommées sont empruntées à la valeur examinée.
    method openArm(choice: TypedChoice, i: int, value: string, key: string) {
        let arm = choice.arms[i];
        if (i == choice.arms.length - 1) {
            emit(if (i > 0) "} else {" else "{");
        } else {
            let tests = arm.patterns.map(p => writePattern(p, choice.value.type, key));
            emit("${if (i > 0) "} else " else ""}if (${tests.join(" || ")}) {");
        }
        out.indent();
        for (let p in arm.patterns) { nameParts(p, value); }
    }

    // Déclare ce que nomme ce motif, qui a reconnu `value`.
    private method nameParts(p: TypedPattern, value: string) {
        match (p.kind) {
            Type(_, name) => {
                let variable = name?.variable;
                if (variable == null) { return; }
                let type = names.type(variable.type);
                emit("${type}${names.variable(variable)} = (${type.trim()})${value};");
            }
            Case(which, bindings) => {
                for (let i, binding in bindings) {
                    let variable = binding.variable;
                    if (variable == null) { continue; }
                    emit("${names.type(variable.type)}${names.variable(variable)} = ${value}->u.c${which.index}.${names.field(which.fields[i])};");
                }
            }
            else => {}
        }
    }

    // valeur is motif, sans rien nommer.
    method(Code) writeIs(value: Value, pattern: TypedPattern) {
        let from = value.type;
        let text = write(value, true).text;
        let t = newTemp();
        emit("${names.type(from)}${t} = ${text};");
        let test = writePattern(pattern, from, writeMatchKey(from, t));
        if (!isText(underlying(from))) { return Code { text: "(${test})" }; }
        let found = newTemp();      // le texte ne vivra peut-être pas jusqu'à l'usage de ce test
        emit("bool ${found} = ${test};");
        return Code { text: found };
    }

    method(Code) writeMatch(type: Type, choice: TypedChoice) {
        let from = choice.value.type;
        let value = newTemp();
        let result = newTemp();
        let text = write(choice.value, false).text;
        emit("${names.type(from)}${value} = ${text};");
        let key = writeMatchKey(from, value);
        emit("${names.type(type)}${result};");
        for (let i in 0..<choice.arms.length) {
            openArm(choice, i, value, key);
            writeResult(result, choice.values[i]);
            out.unindent();
        }
        emit("}");
        return own(type, result);
    }

    // Un « if » dont la condition nomme des valeurs. Chaque test ouvre son bloc C ; à la fin de ce bloc, donc avant le
    // « else », les noms disparaissent. `first` et `second` écrivent les deux branches, et disent si l'on n'arrive jamais à leur fin.
    method writeNamed(tests: Value[], first: () => bool, second: (() => bool)?) {
        let isDirect = tests.length == 1 && !isHeld(tests[0]) || second == null;
        let isDone = newTemp();
        if (!isDirect) { emit("bool ${isDone} = false;"); }
        writeTests(tests, 0, () => {
            if (!isDirect) { emit("${isDone} = true;"); }
            return first();
        });
        if (second == null) { emit("}"); return; }
        if (isDirect) { emit("} else {"); } else { emit("}"); emit("if (!${isDone}) {"); }
        out.indent();
        second();
        out.unindent();
        emit("}");
    }

    // Ce test « is » nomme-t-il des parties d'une valeur qu'il faut donc garder en vie ? Son bloc C en contient alors un second.
    private method(bool) isHeld(test: Value) {
        return test.kind is Is(value, pattern) && givesNames(pattern) && !isLasting(value);
    }

    // Écrit `body` là où tous ces tests sont vrais, à partir du numéro i. Le premier bloc reste à fermer.
    private method(bool) writeTests(tests: Value[], i: int, body: () => bool) {
        if (i == tests.length) { return body(); }
        enter(false, null);
        let isHeld = isHeld(tests[i]);
        if (isHeld) {
            emit("{");
            out.indent();
        }
        writeTest(tests[i]);
        let ends = writeTests(tests, i + 1, body);
        if (i + 1 < tests.length) { emit("}"); }
        if (isHeld) {
            out.unindent();
            emit("}");
        }
        leave(!isHeld && ends && i + 1 == tests.length);
        out.unindent();
        return false;
    }

    // Ouvre le bloc C où ce test est vrai, et y déclare ce qu'il nomme.
    private method writeTest(test: Value) {
        match (test.kind) {
            Let(variable, value) => {
                let t = writeTested(value);
                openKnown(variable, value.type, t);
                trackTested(variable, value);
                return;
            }
            Is(value, pattern) => {
                if (givesNames(pattern)) {
                    let t = writeExamined(value);
                    emit("if (${writePattern(pattern, value.type, writeMatchKey(value.type, t))}) {");
                    out.indent();
                    nameParts(pattern, t);
                    return;
                }
            }
            else => {}
        }
        emit("if (${writeCondition(test)}) {");
        out.indent();
    }

    // Les mêmes tests au début d'un tour de « while » : le premier qui est faux arrête la boucle, dont le bloc C est ouvert.
    method writeGuards(tests: Value[], stop: () => void) {
        let guard = (condition: string) => {
            emit("if (!${condition}) {");
            out.indent();
            stop();
            out.unindent();
            emit("}");
        };
        for (let test in tests) {
            match (test.kind) {
                Let(variable, value) => {
                    let t = writeTested(value);
                    let isOptional = isValueOptional(value.type);
                    guard(t + (if (isOptional) ".has" else ""));
                    emit("${names.type(variable.type)}${names.variable(variable)} = ${t}${if (isOptional) ".value" else ""};");
                    trackTested(variable, value);
                    continue;
                }
                Is(value, pattern) => {
                    if (givesNames(pattern)) {
                        let t = writeExamined(value);
                        guard("(${writePattern(pattern, value.type, writeMatchKey(value.type, t))})");
                        nameParts(pattern, t);
                        continue;
                    }
                }
                else => {}
            }
            guard(writeCondition(test));
        }
    }

    // Range la valeur T? que nomme un test.
    private method(string) writeTested(value: Value) {
        let mark = temps.length;
        let text = if (isLasting(value)) write(value, true).text else writeOwned(value);
        let t = keep(value.type, text);
        releaseTemps(mark);
        return t;
    }

    // Range la valeur dont un test nomme les parties. Elles lui sont empruntées : elle vit aussi longtemps qu'elles.
    private method(string) writeExamined(value: Value) {
        let t = writeTested(value);
        if (!isLasting(value)) { track(t, value.type, false); }
        return t;
    }

    private method trackTested(variable: Variable, value: Value) {
        if (!isLasting(value)) { track(names.variable(variable), variable.type, false); }
    }

    method(Code) writeIf(type: Type, condition: Value, values: Value[]) {
        let result = newTemp();
        let tests = testsOf(condition);
        if (tests.length > 0) {
            emit("${names.type(type)}${result};");
            let choose = (v: Value) => {
                writeResult(result, v);
                return false;
            };
            writeNamed(tests, () => choose(values[0]), () => choose(values[1]));
            return own(type, result);
        }
        let test = writeCondition(condition);
        emit("${names.type(type)}${result};");
        emit("if (${test}) {");
        out.indent();
        writeResult(result, values[0]);
        out.unindent();
        emit("} else {");
        out.indent();
        writeResult(result, values[1]);
        out.unindent();
        emit("}");
        return own(type, result);
    }

    // objet?.nom : l'objet est évalué une seule fois, et le reste seulement s'il n'est pas null.
    method(Code) writeAccess(type: Type, known: Variable, value: Value, result: Value) {
        let object = write(value, false).text;
        let t = newTemp();
        if (!isVoid(type)) { emit("${names.type(type)}${t} = ${names.nothing(type)};"); }
        openKnown(known, value.type, keep(value.type, object));
        if (isVoid(type)) {
            let mark = temps.length;
            write(result, true);
            releaseTemps(mark);
        } else {
            writeResult(t, result);
        }
        out.unindent();
        emit("}");
        return if (isVoid(type)) Code { text: "" } else own(type, t);
    }

    // valeur ?? autre : la référence que détient la valeur passe au résultat.
    method(Code) writeOtherwise(type: Type, known: Variable, value: Value, values: Value[]) {
        let object = writeOwned(value);
        let result = newTemp();
        emit("${names.type(type)}${result};");
        openKnown(known, value.type, keep(value.type, object));
        own(known.type, names.variable(known));
        writeResult(result, values[0]);
        out.unindent();
        emit("} else {");
        out.indent();
        writeResult(result, values[1]);
        out.unindent();
        emit("}");
        return own(type, result);
    }

    private method(string) keep(type: Type, text: string) {
        let t = newTemp();
        emit("${names.type(type)}${t} = ${text};");
        return t;
    }

    // Ouvre le bloc C où la valeur T? rangée dans t n'est pas null.
    method openKnown(known: Variable, type: Type, t: string) {
        let isOptional = isValueOptional(type);
        emit("if (${t}${if (isOptional) ".has" else ""}) {");
        out.indent();
        emit("${names.type(known.type)}${names.variable(known)} = ${t}${if (isOptional) ".value" else ""};");
    }

    method writeResult(result: string, v: Value) {
        let mark = temps.length;
        let text = writeOwned(v);
        emit("${result} = ${text};");
        releaseTemps(mark);
    }

    // --- Conversions ---

    method(Code) writeConversion(v: Value, value: Value, isTransient: bool) {
        let to = v.type;
        let from = value.type;
        let code = write(value, isTransient);
        if (isValueOptional(to)) { return moveTo(to, code, "((${names.optional(underlying(to))}){true, ${code.text}})"); }
        if (isObject(underlying(to)) && underlying(to) != underlying(from)) { // le même objet, vu à travers un autre type
            return moveTo(to, code, "((${names.type(to).trim()})${code.text})");
        }
        if (isNullable(to) || to == from) { return code; } // même représentation
        if (isChar(to)) {
            let t = newTemp();
            emit("uint32_t ${t} = gp_to_char(${code.text}, ${where(v.span)});");
            return Code { text: t };
        }
        if (isChar(from)) { return Code { text: "((int64_t)${code.text})" }; }
        if (isInt(to)) { return Code { text: "gp_to_int(${code.text})" }; }
        return Code { text: "((${names.type(to).trim()})${code.text})" };
    }

    // `text` : la même valeur que `code`, sous une autre forme. Elle garde ce que `code` possède, sans le retenir deux fois.
    method(Code) moveTo(type: Type, code: Code, text: string) {
        if (!code.isOwned) { return Code { text: text }; }
        disown(code.text);
        let t = newTemp();
        emit("${names.type(type)}${t} = ${text};");
        return own(type, t);
    }

    method(Code) writeUnwrap(v: Value, operand: Value, isTransient: bool) {
        let code = write(operand, isTransient);
        let type = operand.type;
        if (!isNullable(type)) { return code; } // la vérification l'avait déjà prouvé
        var text = code.text;
        if (!code.isOwned && !isAlone(operand)) { // champ lu de façon transitoire
            text = newTemp();
            emit("${names.type(type)}${text} = ${code.text};");
        }
        let isOptional = isValueOptional(type);
        emit("if (!${text}${if (isOptional) ".has" else ""}) gp_panic(${where(v.span)}, "
            + "\"valeur null utilisée avec « ! »\");");
        return if (isOptional) moveTo(underlying(type), code, text + ".value") else Code { text: text, isOwned: code.isOwned };
    }
}

// Évaluer cette expression ne peut exécuter aucun code du programme, ni rien modifier : ce qui est lu avant elle reste valable.
method(bool) isSimple(v: Value) {
    if (isAlone(v)) { return true; }
    return match (v.kind) {
        Field(base, field) => !field.isWeak() && isSimple(base);
        Length(base) => isSimple(base);
        Index(base, index) => isSimple(base) && isSimple(index);
        Unary(_, operand) => isSimple(operand);
        Binary(_, left, right) => isSimple(left) && isSimple(right);
        Convert(value) => isSimple(value);
        else => false;
    };
}

// Le T que contient cette valeur T?, si c'est tout ce qu'elle fait ; sinon, elle-même.
private method(Value) contentOrSelf(v: Value) {
    return if (v.kind is Adapt(inner) && inner.type == underlying(v.type)) inner else v;
}

// Une constante ou une variable : la lire deux fois donne deux fois la même chose.
private method(bool) isAlone(v: Value) {
    return match (v.kind) {
        Integer, Decimal, Boolean, Character, Text, Null, This, Super, Constant => true;
        Local(variable) => !variable.isWeak;
        Static(symbol) => !symbol.isWeak();
        Case(_, args) => args.length == 0;
        else => false;
    };
}

private method(bool) isPlace(v: Value) {
    return match (v.kind) { Local, This, Field, Index, Static => true; else => false; };
}

method(bool) isWeakPlace(v: Value) {
    return match (v.kind) {
        Local(variable) => variable.isWeak;
        Field(_, field) => field.isWeak();
        Static(symbol) => symbol.isWeak();
        else => false;
    };
}

private method(Type[]) paramsOf(type: Type) { return if (type.shape is Function(params, _)) params else []; }
