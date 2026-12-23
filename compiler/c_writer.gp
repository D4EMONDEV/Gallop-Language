// Traduit les expressions de l'arbre typé en C.
//
// Le C ne garantit pas l'ordre d'évaluation des arguments ; Gallop, si : de gauche à droite. Tout appel ou lecture de
// champ est donc rangé dans une variable temporaire, et ce qui reste (variables, constantes, calculs purs) est du C
// sans effet de bord, représenté par une simple chaîne.
//
// Comptage de références : une valeur est soit « possédée » (on détient une référence, à relâcher ou à transmettre),
// soit « empruntée » (quelqu'un d'autre la garde en vie).
//   - Lire une variable locale emprunte : rien ne peut la modifier au milieu d'une instruction. Les paramètres sont eux
//     aussi empruntés à l'appelant.
//   - Lire un champ d'objet retient la valeur, car un appel pourrait modifier ce champ, sauf si la lecture est
//     « transitoire », c'est-à-dire consommée immédiatement, avant toute autre opération.
//   - Un appel ou une création renvoie une valeur possédée.
// Les temporaires possédés sont relâchés à la fin de l'instruction, sauf s'ils ont été transmis (affectés, renvoyés,
// rangés dans un champ).
import ast;
import c_builtins;
import c_lambdas;
import c_names;
import c_output;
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
}

// Un bloc en cours d'écriture.
class BlockScope {
    let outer: BlockScope?;
    let first: int;                 // premier élément de `locals` appartenant à ce bloc
    let isLoop: bool = false;
    let label: int? = null;         // où mène « continue » ; null si celui du C suffit
    var isLabelUsed: bool = false;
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
    places: Places;
}

class Writer {
    let isDebug: bool;                      // écrit des #line pour déboguer directement le fichier .gp
    let names: Names = Names { };
    let literals: Output = Output { };      // chaînes constantes
    let lambdaTypes: Output = Output { };   // fonctions x => ..., rencontrées en écrivant les méthodes
    let lambdaBodies: Output = Output { };
    let infos: string[] = [];               // leurs gp_type et ceux des boîtes, pour --leak-check
    var here: SourceFile;                   // fichier d'où vient ce qu'on écrit
    var out: Output = Output { };
    var nextTemp: int = 0;
    var temps: Tracked[] = [];              // temporaires possédés de l'instruction en cours
    var locals: Tracked[] = [];             // variables à relâcher en sortie de bloc
    var scope: BlockScope? = null;
    var inConstructor: bool = false;
    var owner: TypeSymbol? = null;          // type de « self »

    method emit(line: string) { out.write(line); }

    method(string) newTemp() {
        nextTemp++;
        return "t${nextTemp - 1}";
    }

    method(int) lineOf(span: Span) { return here.places.row(span) + 1; }

    // Position « fichier:ligne » pour les erreurs d'exécution.
    method(string) where(span: Span) { return quotedC("${here.path}:${lineOf(span)}"); }

    // --- Références ---

    method retain(type: Type, value: string) {
        if (!hasRefs(type)) { return; }
        let base = underlying(type);
        let text = if (isValueOptional(type)) "(${value}).value" else value;
        emit(match (base.shape) {
            Struct => "${names.symbol(base.symbol!)}_retain(${text});";
            else => "gp_retain(${text});";
        });
    }

    method release(type: Type, value: string) {
        if (!hasRefs(type)) { return; }
        let base = underlying(type);
        let text = if (isValueOptional(type)) "(${value}).value" else value;
        emit(match (base.shape) {
            Struct => "${names.symbol(base.symbol!)}_release(${text});";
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
        while (temps.length > mark) {
            let t = temps.pop();
            release(t.type, t.name);
        }
    }

    method disown(name: string) {
        for (var i = temps.length - 1; i >= 0; i--) {
            if (temps[i].name == name) { temps.removeAt(i); return; }
        }
    }

    // Écrit v et transmet la propriété du résultat à l'appelant.
    method(string) writeOwned(v: Value) {
        let code = write(v, false);
        if (code.isOwned) { disown(code.text); } else { retain(v.type, code.text); }
        return code.text;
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
        for (var i = locals.length - 1; i >= first; i--) {
            let l = locals[i];
            if (except != null && l.name == except) { continue; }
            if (l.isWalked) { emit("${l.name}->walkers--;"); }
            if (l.isBox) { emit("gp_release(${l.name});"); } else { release(l.type, l.name, l.isWeak); }
        }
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
                    isStable: !isShared
                };
            }
            Index(base, index) => {
                let list = write(base, !hold && isSimple(index)).text;
                let i = write(index, !hold).text;
                return Place {
                    text: "((${names.type(v.type)}*)${list}->data)[${i}]",
                    check: "gp_check_index(${i}, ${list}, ${where(v.span)});"
                };
            }
            Field(base, field) => {
                let name = names.field(field);
                if (isClass(base.type)) { return Place { text: "${write(base, !hold).text}->${name}" }; }
                if (isPlace(base)) {
                    let inner = placeOf(base, hold);
                    return Place { text: "${inner.text}.${name}", isStable: inner.isStable, check: inner.check };
                }
                return Place { text: "${write(base, false).text}.${name}", isStable: true };
            }
            else => return Place { text: write(v, false).text, isStable: true };
        }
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
        retain(v.type, t);
        return own(v.type, t);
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
            This => Code { text: "self" };
            Insert(parts) => writeInsert(parts, v.type);
            Local, Field => load(v, isTransient);
            Length(base) => writeLength(base);
            Call(receiver, target, args) => writeCall(v, receiver, target, args);
            Builtin(receiver, name, args) => Builtins { writer: this }.write(v, receiver, name, args);
            Apply(callee, args) => writeApply(v, callee, args);
            List(elements) => writeList(v.type, elements);
            Map(keys, values) => writeMap(v.type, keys, values);
            Index(base, index) => writeIndex(v, base, index, isTransient);
            Object(symbol, fields) => writeObject(symbol, fields);
            Case(which, args) => writeCase(v.type, which, args);
            Match(choice) => writeMatch(v.type, choice);
            If(condition, values) => writeIf(v.type, condition, values);
            Lambda(lambda) => Lambdas { writer: this }.write(v, lambda);
            Unary(op, operand) => Code { text: "(${opText(op)}${write(operand, isTransient).text})" };
            Binary(op, left, right) => writeBinary(v, op, left, right, isTransient);
            Unwrap(operand) => writeUnwrap(v, operand, isTransient);
            Convert(value) => writeConversion(v, value, isTransient);
            Adapt(value) => writeConversion(v, value, isTransient);
            Invalid => Code { text: "" };
        };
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
        literals.write("static gp_string ${name} = {{GP_IMMORTAL, 1, &gp_type_string}, ${byteLength(text)}, ${text.length}, "
            + "0, 0, ${quotedC(text)}};");
        return "(&${name})";
    }

    method(string) writeArithmetic(op: Op, type: Type, a: string, b: string, at: Span) {
        if (isInt(type) && (op == Op.Divide || op == Op.Modulo)) {
            let t = newTemp();
            emit("int64_t ${t} = ${if (op == Op.Divide) "gp_div" else "gp_mod"}(${a}, ${b}, ${where(at)});");
            return t;
        }
        return "(${a} ${opText(op)} ${b})";
    }

    method(string) writePart(v: Value, isTransient: bool) {
        let constant = match (v.kind) { Text(value) => value; else => null; };
        if (constant != null) { return "gp_part_text(${quotedC(constant)}, ${byteLength(constant)})"; }
        let kind = match (v.type.shape) {
            Enum => names.symbol(v.type.symbol!) + "_part";
            Char => "gp_part_char";
            Int => "gp_part_int";
            Float => "gp_part_float";
            Double => "gp_part_double";
            Bool => "gp_part_bool";
            else => "gp_part_string";
        };
        return "${kind}(${write(v, isTransient).text})";
    }

    method(Code) writeInsert(parts: Value[], type: Type) {
        let texts: string[] = [];
        for (var i = 0; i < parts.length; i++) { // transitoire : plus rien ne sera exécuté après cette lecture
            texts.push(writePart(parts[i], parts.slice(i + 1).all(p => isSimple(p))));
        }
        let t = newTemp();
        emit("gp_string *${t} = gp_interp(${parts.length}, (gp_part[]){${texts.join(", ")}});");
        return own(type, t);
    }

    method(Code) writeLength(base: Value) {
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
        // Un calcul est rendu sous forme d'expression C, évaluée là où l'appelant la place : ses opérandes ne sont
        // transitoires que si le résultat l'est aussi.
        let a = write(left, isTransient && isSimple(right)).text;
        let b = write(right, isTransient).text;
        if (isText(left.type)) { return Code { text: "${if (op == Op.NotEqual) "!" else ""}gp_string_eq(${a}, ${b})" }; }
        return Code { text: writeArithmetic(op, left.type, a, b, v.span) };
    }

    // --- Tableaux et dictionnaires ---

    method(Code) writeList(type: Type, elements: Value[]) {
        let values = elements.map(e => writeOwned(e));
        let t = newTemp();
        let element = names.type(elementOf(type));
        emit("gp_array *${t} = gp_array_new(&${names.list(type)}_type, ${values.length}, sizeof(${element}));");
        for (var i = 0; i < values.length; i++) { emit("((${element}*)${t}->data)[${i}] = ${values[i]};"); }
        return own(type, t);
    }

    method(Code) writeMap(type: Type, keys: Value[], values: Value[]) {
        let t = newTemp();
        emit("gp_map *${t} = gp_map_new(&${names.map(type)}_type);");
        let map = own(type, t);
        for (var i = 0; i < keys.length; i++) {
            let key = write(keys[i], false).text;
            storeInMap(type, t, key, writeOwned(values[i]));
        }
        return map;
    }

    // Suffixe des fonctions du runtime : une clé est soit une chaîne, soit un entier.
    method(string) mapKind(type: Type) { return if (isText(keyOf(type))) "text" else "int"; }

    method(string) keyAt(type: Type, map: string, i: string) {
        let key = keyOf(type);
        return if (isText(key)) "${map}->keys[${i}].s" else "(${names.type(key)})${map}->keys[${i}].i";
    }

    method(string) valueAt(type: Type, map: string, i: string) {
        return "((${names.type(elementOf(type))}*)${map}->values)[${i}]";
    }

    method(string) findInMap(type: Type, map: string, key: string) {
        let i = newTemp();
        emit("int64_t ${i} = gp_map_find_${mapKind(type)}(${map}, ${key});");
        return i;
    }

    // Range la valeur, dont la référence est transmise au dictionnaire.
    method storeInMap(type: Type, map: string, key: string, value: string) {
        let element = elementOf(type);
        let i = newTemp();
        let place = valueAt(type, map, i);
        emit("int64_t ${i} = gp_map_slot_${mapKind(type)}(${map}, ${key}, sizeof(${names.type(element)}));");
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
        let texts: string[] = [];
        if (receiver != null) { texts.push(write(receiver, false).text); }
        for (let a in args) { texts.push(write(a, false).text); }
        return finishCall(v.type, "${names.function(target)}(${texts.join(", ")})");
    }

    // Écrit l'appel, et range son résultat s'il en a un.
    method(Code) finishCall(type: Type, call: string) {
        if (isVoid(type)) {
            emit("${call};");
            return Code { text: "" };
        }
        let t = newTemp();
        emit("${names.type(type)}${t} = ${call};");
        return own(type, t);
    }

    method(Code) writeApply(v: Value, callee: Value, args: Value[]) {
        let function = write(callee, false).text;
        let texts = [function];
        let types = ["gp_func *"];
        let params = paramsOf(callee.type);
        for (var i = 0; i < args.length; i++) {
            texts.push(write(args[i], false).text);
            types.push(names.type(params[i]));
        }
        let result = elementOf(callee.type);
        return finishCall(result, "((${names.type(result)}(*)(${types.join(", ")}))${function}->code)(${texts.join(", ")})");
    }

    // --- Objets et enums ---

    // Évalue la valeur par défaut d'un champ, prête à y être rangée.
    method(string) writeDefault(owner: TypeSymbol, field: FieldSymbol) {
        let t = newTemp();
        emit("${names.type(field.type)}${t} = ${names.symbol(owner)}_default_${field.index}();");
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
            values[field.index] = if (field.isWeak()) writeWeak(g.value) else writeOwned(g.value);
        }
        for (let f in symbol.fields) {
            if (values.contains(f.index)) { continue; }
            values[f.index] = if (f.decl.value != null) writeDefault(symbol, f) else names.nothing(f.type);
        }
        let t = newTemp();
        let type = names.symbol(symbol);
        if (symbol.isClass()) {
            emit("${type} *${t} = gp_alloc(sizeof(${type}), &${type}_type);");
            for (let f in symbol.fields) { emit("${t}->${names.field(f)} = ${values[f.index]!};"); }
        } else {
            let fields = symbol.fields.map(f => ".${names.field(f)} = ${values[f.index]!}");
            emit("${type} ${t} = {${if (fields.length > 0) fields.join(", ") else "0"}};");
        }
        return own(symbol.type, t);
    }

    method(Code) writeCase(type: Type, which: CaseSymbol, args: Value[]) {
        if (!hasRefs(type)) { return Code { text: "${which.index}" }; }
        let name = names.symbol(type.symbol!);
        if (args.length == 0) { return Code { text: "(&${name}_case_${which.index})" }; }
        let values = args.map(a => writeOwned(a));
        let t = newTemp();
        emit("${name} *${t} = gp_alloc(sizeof(${name}), &${name}_type);");
        emit("${t}->tag = ${which.index};");
        for (var i = 0; i < values.length; i++) {
            emit("${t}->u.c${which.index}.${names.field(which.fields[i])} = ${values[i]};");
        }
        return own(type, t);
    }

    // --- Choix ---

    // Prépare les tests sur la valeur `value` : pour un enum, son tag est lu une fois, -1 représentant null. Renvoie le
    // nom C sur lequel portent les tests.
    method(string) writeMatchKey(type: Type, value: string) {
        let base = underlying(type);
        if (!isEnum(base)) { return value; }
        let t = newTemp();
        let isOptional = isValueOptional(type);
        let tag = if (hasRefs(base)) "${value}->tag" else if (isOptional) "(int32_t)${value}.value" else value;
        if (!isNullable(type)) { emit("int32_t ${t} = ${tag};"); }
        else { emit("int32_t ${t} = ${value}${if (isOptional) ".has" else ""} ? ${tag} : -1;"); }
        return t;
    }

    method(string) writePattern(p: TypedPattern, type: Type, key: string) {
        let base = underlying(type);
        let isOptional = isValueOptional(type);
        let has = key + (if (isOptional) ".has" else "");
        return match (p.kind) {
            Null => if (isEnum(base)) "${key} == -1" else "!${has}";
            Case(which, _) => "${key} == ${which.index}";
            Value(value) => writeValuePattern(value, key + (if (isOptional) ".value" else ""),
                if (isNullable(type)) has else null);
            Invalid => "";
        };
    }

    // `has` : ce qui dit que la valeur n'est pas null, si elle peut l'être.
    method(string) writeValuePattern(value: Value, key: string, has: string?) {
        let text = write(value, true).text;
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
        for (let p in arm.patterns) {
            match (p.kind) {
                Case(which, bindings) => {
                    for (var k = 0; k < bindings.length; k++) {
                        let variable = bindings[k].variable;
                        if (variable == null) { continue; }
                        emit("${names.type(variable.type)}${names.variable(variable)} = ${value}->u.c${which.index}."
                            + "${names.field(which.fields[k])};");
                    }
                }
                else => {}
            }
        }
    }

    method(Code) writeMatch(type: Type, choice: TypedChoice) {
        let from = choice.value.type;
        let value = newTemp();
        let result = newTemp();
        let text = write(choice.value, false).text;
        emit("${names.type(from)}${value} = ${text};");
        let key = writeMatchKey(from, value);
        emit("${names.type(type)}${result};");
        for (var i = 0; i < choice.arms.length; i++) {
            openArm(choice, i, value, key);
            writeResult(result, choice.values[i]);
            out.unindent();
        }
        emit("}");
        return own(type, result);
    }

    method(Code) writeIf(type: Type, condition: Value, values: Value[]) {
        let result = newTemp();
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
        if (isValueOptional(to)) { return Code { text: "((${names.optional(underlying(to))}){true, ${code.text}})" }; }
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

    method(Code) writeUnwrap(v: Value, operand: Value, isTransient: bool) {
        let code = write(operand, isTransient);
        let type = operand.type;
        if (!isNullable(type)) { return code; } // la vérification l'avait déjà prouvé
        var text = code.text;
        if (!code.isOwned && !isSimple(operand)) { // champ lu de façon transitoire
            text = newTemp();
            emit("${names.type(type)}${text} = ${code.text};");
        }
        let isOptional = isValueOptional(type);
        emit("if (!${text}${if (isOptional) ".has" else ""}) gp_panic(${where(v.span)}, "
            + "\"valeur null utilisée avec « ! »\");");
        // La valeur est empruntée au T?, qui reste en vie jusqu'à la fin de l'instruction.
        return if (isOptional) Code { text: text + ".value" } else Code { text: text, isOwned: code.isOwned };
    }
}

// Évaluer cette expression ne peut exécuter aucun code du programme.
method(bool) isSimple(v: Value) {
    return match (v.kind) {
        Integer, Decimal, Boolean, Character, Text, Null, This => true;
        Local(variable) => !variable.isWeak;
        Case(_, args) => args.length == 0;
        else => false;
    };
}

private method(bool) isNull(v: Value) { return match (v.kind) { Null => true; else => false; }; }

private method(bool) isPlace(v: Value) { return match (v.kind) { Local, Field, Index => true; else => false; }; }

method(bool) isWeakPlace(v: Value) {
    return match (v.kind) {
        Local(variable) => variable.isWeak;
        Field(_, field) => field.isWeak();
        else => false;
    };
}

// Le type des éléments d'un tableau, des valeurs d'un dictionnaire, ou de ce que renvoie une fonction.
method(Type) elementOf(type: Type) {
    return match (type.shape) {
        List(element) => element;
        Map(value, _) => value;
        Function(_, result) => result;
        else => type;
    };
}

method(Type) keyOf(type: Type) { return match (type.shape) { Map(_, key) => key; else => type; }; }

private method(Type[]) paramsOf(type: Type) { return match (type.shape) { Function(params, _) => params; else => []; }; }
