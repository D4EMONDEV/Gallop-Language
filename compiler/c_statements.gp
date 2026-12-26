// Traduit les instructions en C.
import ast;
import c_lambdas;
import c_names;
import c_output;
import c_writer;
import declarations;
import ownership;
import type;
import typed;

class StatementWriter {
    let writer: Writer;

    method emit(line: string) { writer.emit(line); }
    method(string) typeOf(type: Type) { return writer.names.type(type); }
    method indent() { writer.out.indent(); }
    method unindent() { writer.out.unindent(); }

    // --- Blocs ---

    method(BlockScope) enter(isLoop: bool, label: int?) { return writer.enter(isLoop, label); }
    method leave(ends: bool) { writer.leave(ends); }

    // Le bloc d'un « try », numéro `number`.
    method(Region) enterRegion(number: int, isLast: bool) {
        let region = Region { number: number, isLast: isLast, temps: writer.temps.length };
        writer.scope = BlockScope { outer: writer.scope, first: writer.locals.length, region: region };
        return region;
    }

    // Écrit les instructions et ferme le bloc ouvert par enter. Le code inaccessible n'est pas écrit.
    method(bool) writeAll(block: TypedBlock) {
        var ends = false;
        for (let s in block.statements) {
            write(s);
            if (s.ends) { ends = true; break; }
        }
        leave(ends);
        return ends;
    }

    // Renvoie true si la fin est inaccessible.
    method(bool) writeBlock(block: TypedBlock) {
        indent();
        enter(false, null);
        let ends = writeAll(block);
        unindent();
        return ends;
    }

    method write(s: TypedStmt) {
        let mark = writer.temps.length;
        if (writer.isDebug) {
            writer.out.lines.push("#line ${writer.lineOf(s.span)} ${quotedC(writer.here.path)}");
        }
        match (s.kind) {
            Let(variable, value) => writeLet(variable, value!);
            Assign(target, op, value) => writeAssign(s, target, op, value);
            Evaluate(value) => writer.write(value, true);
            Super(target, args) => writeSuper(target, args);
            Nested(block) => {
                emit("{");
                writeBlock(block);
                emit("}");
            }
            If(condition, body, otherwise) => writeIf(condition, body, otherwise);
            While(condition, body) => writeLoop(s, null, condition, null, body);
            For(first, condition, step, body) => writeLoop(s, first, condition, step, body);
            ForEach(variable, second, values, body) => writeForEach(variable, second, values, body);
            ForRange(variable, range, body) => writeForRange(variable, range, body);
            Match(choice) => writeMatch(s, choice);
            Return(value) => writeReturn(value, mark);
            Throw(value) => writeThrow(s, value, mark);
            Try(body, handlers, last) => writeTry(s, body, handlers, last);
            Break => writeJump(true);
            Continue => writeJump(false);
            Invalid => {}
        }
        writer.releaseTemps(mark);
    }

    // --- Variables ---

    method writeLet(x: Variable, value: Value) {
        let name = writer.names.variable(x);
        if (!x.isVar && writer.isLasting(value)) {
            emit("${typeOf(x.type)}${name} = ${writer.write(value, true).text};");
            return;
        }
        let text = if (x.isWeak) writer.writeWeak(value) else writer.writeOwned(value);
        if (!x.isShared) {
            emit("${typeOf(x.type)}${name} = ${text};");
            writer.track(name, x.type, x.isWeak);
            return;
        }
        Lambdas { writer: writer }.declareBox(x);
        writeNewBox(x, name);
        emit("${name}->value = ${text};");
        writer.locals.push(Tracked { name: name, type: x.type, isBox: true });
    }

    method writeNewBox(x: Variable, name: string) {
        let box = "gp_box_${x.number}";
        emit("${box} *${name} = gp_alloc(sizeof(${box}), &${box}_type);");
    }

    // Chaque tour d'un for a sa propre variable : une fonction créée pendant un tour garde celle de ce tour. Sans effet
    // visible si aucune fonction n'a été gardée.
    method writeFreshBox(x: Variable) {
        let name = writer.names.variable(x);
        let t = writer.newTemp();
        emit("if (${name}->head.rc > 1) {");
        indent();
        writeNewBox(x, t);
        emit("${t}->value = ${name}->value;");
        if (x.isWeak) { emit("gp_weak_retain(${t}->value);"); } else { writer.retain(x.type, "${t}->value"); }
        emit("gp_release(${name});");
        emit("${name} = ${t};");
        unindent();
        emit("}");
    }

    method writeAssign(s: TypedStmt, target: Value, op: Op?, value: Value) {
        if (op != null && op == Op.Otherwise) { writeFill(target, value); return; }
        if (target.kind is Index(base, index) && isMap(base.type)) {
            let map = writer.write(base, isSimple(index) && isSimple(value)).text;
            let key = writer.write(index, isSimple(value)).text;
            writer.storeInMap(base.type, map, key, writer.writeOwned(value));
            return;
        }
        // Ordre : l'objet cible, puis la valeur, puis la lecture-modification-écriture.
        let type = target.type;
        let place = writer.placeOf(target, !isSimple(value));
        let isWeak = isWeakPlace(target);
        if (op != null) {
            let text = writer.write(value, true).text;
            check(place);
            if (isText(type)) {
                emit("gp_string_append${if (isChar(value.type)) "_char" else ""}(&${place.text}, ${text});");
            } else {
                emit("${place.text} = ${writer.writeArithmetic(op, type, place.text, text, s.span)};");
            }
            return;
        }
        store(place, type, isWeak, value);
    }

    // cible ??= valeur : la cible est évaluée une fois, et la valeur seulement si elle contient null.
    method writeFill(target: Value, value: Value) {
        if (target.kind is Index(base, index) && isMap(base.type)) {
            let type = base.type;
            let map = writer.write(base, false).text;
            let key = writer.write(index, false).text;
            let i = writer.findInMap(type, map, key);
            let isFilled = if (isNullable(elementOf(type))) isPresent(writer.valueAt(type, map, i), elementOf(type))
                else "true";
            emit("if (${i} < 0 || !${isFilled}) {");
            indent();
            let inner = writer.temps.length;
            writer.storeInMap(type, map, key, writer.writeOwned(value));
            writer.releaseTemps(inner);
            unindent();
            emit("}");
            return;
        }
        let place = writer.placeOf(target, true);
        let isWeak = isWeakPlace(target);
        check(place);
        var current = place.text;
        if (isWeak) { // l'objet a pu disparaître
            current = writer.newTemp();
            emit("${typeOf(target.type)}${current} = gp_weak_load(${place.text});");
            writer.own(target.type, current);
        }
        emit("if (!${isPresent(current, target.type)}) {");
        indent();
        let inner = writer.temps.length;
        store(place, target.type, isWeak, value);
        writer.releaseTemps(inner);
        unindent();
        emit("}");
    }

    method(string) isPresent(value: string, type: Type) { return if (isValueOptional(type)) "${value}.has" else value; }

    // Range cette valeur à la place de l'ancienne.
    method store(place: Place, type: Type, isWeak: bool, value: Value) {
        if (!isWeak && !hasRefs(type)) {
            let text = writer.write(value, true).text;
            check(place);
            emit("${place.text} = ${text};");
            return;
        }
        let text = if (isWeak) writer.writeWeak(value) else writer.writeOwned(value);
        // L'ancienne valeur est relâchée en dernier : elle peut contenir la nouvelle.
        let old = writer.newTemp();
        check(place);
        emit("${typeOf(type)}${old} = ${place.text};");
        emit("${place.text} = ${text};");
        writer.release(type, old, isWeak);
    }

    method check(place: Place) {
        let check = place.check;
        if (check != null) { emit(check); }
    }

    // --- Choix ---

    method writeIf(condition: Value, body: TypedBlock, otherwise: TypedStmt?) {
        let tests = testsOf(condition);
        if (tests.length > 0) {
            let writeOther = () => {
                write(otherwise!);
                return false;
            };
            let writeBody = () => {
                enter(false, null);
                return writeAll(body);
            };
            writer.writeNamed(tests, writeBody, if (otherwise != null) writeOther else null);
            return;
        }
        emit("if (${writer.writeCondition(condition)}) {");
        writeBlock(body);
        if (otherwise != null) {
            emit("} else {");
            indent();
            write(otherwise);
            unindent();
        }
        emit("}");
    }

    method writeMatch(s: TypedStmt, choice: TypedChoice) {
        let value = choice.value;
        let v = writer.newTemp();
        emit("{");
        indent();
        enter(false, null);
        let mark = writer.temps.length;
        if (writer.isLasting(value)) {
            emit("${typeOf(value.type)}${v} = ${writer.write(value, true).text};"); // rien ne peut la modifier
        } else {
            let text = writer.writeOwned(value); // gardée en vie : un cas peut modifier la variable
            emit("${typeOf(value.type)}${v} = ${text};");
            writer.track(v, value.type, false);
        }
        writer.releaseTemps(mark);
        let key = writer.writeMatchKey(value.type, v);
        for (let i, arm in choice.arms) {
            writer.openArm(choice, i, v, key);
            writeArm(arm.body!);
        }
        emit("}");
        leave(s.ends);
        unindent();
        emit("}");
    }

    // Le corps d'un cas, dont le bloc C est déjà ouvert.
    method writeArm(body: TypedStmt) {
        if (body.kind is Nested(block)) { unindent(); writeBlock(block); } else { write(body); unindent(); }
    }

    // --- Boucles ---

    method writeLoop(s: TypedStmt, first: TypedStmt?, condition: Value?, step: TypedStmt?, body: TypedBlock) {
        emit("{");
        indent();
        enter(false, null); // la variable du for vit dans son propre bloc
        if (first != null) { write(first); }
        emit("while (1) {");
        indent();
        let tests = if (condition != null) testsOf(condition) else [];
        if (condition != null && tests.length == 0) {
            let text = writer.writeCondition(condition);
            if (text != "true") { emit("if (!${text}) break;"); }
        }
        let shared = if (first != null) sharedVariable(first) else null;
        var label: int? = null;
        if (step != null || shared != null) { label = writer.nextTemp; writer.nextTemp++; }
        emit("{");
        indent();
        let inner = enter(true, label);
        writer.writeGuards(tests, () => writeJump(true));
        writeAll(body);
        unindent();
        emit("}");
        if (inner.isLabelUsed && label != null) { emit("next_${label}:;"); }
        if (shared != null) { writeFreshBox(shared); }
        if (step != null) { write(step); }
        unindent();
        emit("}");
        leave(s.ends);
        unindent();
        emit("}");
    }

    // La variable que déclare cette instruction, si une fonction x => ... la partage.
    method(Variable?) sharedVariable(s: TypedStmt) {
        return if (s.kind is Let(variable, _) && variable.isShared) variable else null;
    }

    // Les tours sont comptés d'avance : la dernière valeur peut être le plus grand des entiers.
    method writeForRange(x: Variable, range: TypedRange, body: TypedBlock) {
        let step = range.step;
        emit("{");
        indent();
        enter(false, null);
        let i = writer.writeCount(range.first);
        let last = writer.writeCount(range.last);
        let gap = if (step != null) writer.writeCount(step) else "1";
        let left = writer.newTemp();
        emit("uint64_t ${left};");
        let where = if (step != null) writer.where(step.span) else "NULL";
        emit("if (gp_range(${i}, ${last}, ${gap}, ${range.isExclusive}, &${left}, ${where})) do {");
        indent();
        enter(true, null);
        let name = writer.names.variable(x);
        emit("${typeOf(x.type)}${name} = ${i};");
        emit("${i} += ${gap};");
        if (isChar(x.type)) { emit("if (${name} >= 0xD800 && ${name} < 0xE000) continue;"); } // pas des caractères
        writeAll(body);
        unindent();
        emit("} while (${left}-- > 0);");
        leave(false);
        unindent();
        emit("}");
    }

    // Deux variables : la clé et la valeur d'un dictionnaire, sinon l'indice et l'élément.
    method writeForEach(x: Variable, second: Variable?, values: Value, body: TypedBlock) {
        var list = writer.newTemp();
        let i = writer.newTemp();
        let name = writer.names.variable(x);
        let type = values.type;
        emit("{");
        indent();
        enter(false, null);
        let mark = writer.temps.length;
        let size = sizeOf(type);
        // Un tableau de taille fixe se parcourt sur une copie, inutile si rien ne peut le modifier.
        let isFixed = size != null
            && match (values.kind) { Local(variable) => !variable.isVar; Constant => true; else => false; };
        if (isFixed) {
            list = writer.write(values, true).text;
        } else {
            let text = writer.writeOwned(values); // gardé en vie pendant tout le parcours
            emit("${typeOf(type)}${list} = ${text};");
            writer.releaseTemps(mark);
            writer.locals.push(Tracked { name: list, type: type, isWalked: isMap(type) });
        }
        emit("int64_t ${i} = ${if (isMap(type)) "${list}->first" else "0"};");
        // L'indice dans une chaîne se compte en caractères, et non en octets.
        let count = if (second != null && isText(type)) writer.newTemp() else i;
        if (count != i) { emit("int64_t ${count} = 0;"); }
        if (isMap(type)) { emit("${list}->walkers++;"); }
        let end = if (size != null) "${size}" else "${list}->${if (isMap(type)) "used" else "len"}";
        emit("while (${i} < ${end}) {"); // le corps peut modifier le tableau
        indent();
        enter(true, null);
        if (isMap(type)) {
            emit("if (!${list}->hashes[${i}]) { ${i}++; continue; }"); // entrée supprimée
            emit("${typeOf(x.type)}${name} = ${writer.keyAt(type, list, i)};");
            if (second != null) {
                let value = writer.names.variable(second);
                emit("${typeOf(second.type)}${value} = ${writer.valueAt(type, list, i)};");
                writer.retain(second.type, value);
                writer.track(value, second.type, false);
            }
            emit("${i}++;");
            writer.retain(x.type, name);
            writer.track(name, x.type, false);
        } else {
            let item = second ?? x;
            let element = writer.names.variable(item);
            if (second != null) { emit("int64_t ${name} = ${if (count != i) "${count}++" else i};"); }
            if (isText(type)) { emit("uint32_t ${element} = gp_utf8_next(${list}->data, &${i});"); }
            else if (size != null) { emit("${typeOf(item.type)}${element} = ${list}.v[${i}++];"); }
            else { emit("${typeOf(item.type)}${element} = ((${typeOf(item.type)}*)${list}->data)[${i}++];"); }
            writer.retain(item.type, element);
            writer.track(element, item.type, false);
        }
        writeAll(body);
        unindent();
        emit("}");
        leave(false);
        unindent();
        emit("}");
    }

    // --- Sauts ---

    method writeJump(isBreak: bool) {
        var scope = writer.scope!;
        while (!scope.isLoop && !isLast(scope)) { scope = scope.outer!; }
        writer.releaseLocals(scope.first, null);
        let region = scope.region;
        if (region != null) {
            if (isBreak) { region.hasBreak = true; } else { region.hasContinue = true; }
            emit("exit_${region.number} = ${if (isBreak) 2 else 3};");
            emit("goto ${region.label()};");
            return;
        }
        let label = scope.label;
        if (isBreak) { emit("break;"); }
        else if (label == null) { emit("continue;"); }
        else {
            scope.isLabelUsed = true;
            emit("goto next_${label};");
        }
    }

    method writeReturn(value: Value?, mark: int) {
        if (value == null) { writeLeave(null, null); return; }
        // Renvoyer une variable locale transmet sa référence sans toucher au compteur. Un paramètre, une donnée de motif
        // ou une variable d'une fonction englobante est emprunté.
        let name = match (value.kind) {
            Local(variable) => if (variable.isWeak || variable.isShared) null else writer.names.variable(variable);
            else => null;
        };
        let first = closest()?.first ?? 0;
        let isMoved = name != null && writer.locals.slice(first).any(l => l.name == name);
        var text = if (isMoved) writer.placeOf(value, false).text else writer.writeOwned(value);
        if (writer.temps.length > mark || writer.locals.length > first + (if (isMoved) 1 else 0)) {
            let t = writer.newTemp();
            emit("${typeOf(value.type)}${t} = ${text};");
            writer.releaseTemps(mark);
            text = t;
        }
        writeLeave(text, if (isMoved) name else null);
    }

    // Le bloc le plus proche dont on ne sort que par son « finally ».
    method(BlockScope?) closest() {
        var scope = writer.scope;
        while (scope != null && !isLast(scope)) { scope = scope.outer; }
        return scope;
    }

    method(bool) isLast(scope: BlockScope) { return scope.region?.isLast ?? false; }

    // Quitte la fonction, qui renvoie `text`. `moved` : la variable dont la référence est transmise à l'appelant.
    method writeLeave(text: string?, moved: string?) {
        let scope = closest();
        let region = scope?.region;
        if (scope != null && region != null) {
            if (text != null) { emit("result_${region.number} = ${text};"); }
            writer.releaseLocals(scope.first, moved);
            region.hasReturn = true;
            emit("exit_${region.number} = 1;");
            emit("goto ${region.label()};");
            return;
        }
        writer.releaseLocals(0, moved);
        writer.become();
        emit(if (text != null) "return ${text};" else if (writer.isPart) "return NULL;"
            else if (writer.inConstructor) "return self;" else "return;");
    }

    // La classe parente remplit d'abord sa part de l'objet. Si le reste échoue, `done` dit que celle-ci est complète.
    method writeSuper(target: MethodSymbol, args: Value[]) {
        let owner = writer.owner!;
        let source = sourceOf(target);
        var texts = writer.view("self", owner, source.owner!);
        for (let a in args) { texts += ", " + writer.write(a, false).text; }
        emit("done = ${writer.names.bodyOf(source)}(${texts});");
        writer.checkThrown(target.risk);
        let parent = "&${writer.names.symbol(owner.parent!)}_type";
        emit("done = ${parent};");
        if (target.isReceived()) { emit("gp_become(self, ${parent});"); } // `source` n'en a fait qu'un objet de sa propre classe
    }

    // --- Erreurs ---

    method writeThrow(s: TypedStmt, value: Value, mark: int) {
        let known = if (value.kind is Local(variable)) writer.caught.find(c => c.variable == variable)?.error else null;
        if (known != null) { // elle garde la ligne où elle a été lancée d'abord
            emit("gp_retain(${known});");
            emit("gp_thrown = ${known};");
        } else if (isAnyException(value.type)) {
            let text = writer.writeOwned(value);
            emit("gp_thrown = ${text};");
        } else {
            let name = writer.names.error(value.type);
            let text = writer.writeOwned(value);
            let t = writer.newTemp();
            emit("${name} *${t} = gp_alloc(sizeof(${name}), &${name}_type);");
            emit("${t}->base.where = ${if (writer.here.isLibrary) "gp_site" else writer.where(s.span)};");
            emit("${t}->value = ${text};");
            emit("gp_thrown = &${t}->base;");
        }
        writer.escape(null);
        while (writer.temps.length > mark) { writer.temps.pop(); } // déjà relâchés
    }

    // Une erreur, un « return » ou un saut passe d'une étape à la suivante :
    //     { corps }  catch_1: les « catch »  finally_1: le « finally », puis ce qu'il a interrompu
    method writeTry(s: TypedStmt, body: TypedBlock, handlers: TypedHandler[], last: TypedBlock?) {
        let number = writer.nextTemp;
        writer.nextTemp++;
        emit("{");
        indent();
        enter(false, null);
        if (last != null) {
            writeProtected(number, body, handlers, last);
        } else {
            writeHandled(number, body, handlers);
        }
        leave(s.ends);
        unindent();
        emit("}");
    }

    method writeProtected(number: int, body: TypedBlock, handlers: TypedHandler[], last: TypedBlock) {
        let type = writer.result;
        let result = "result_${number}";
        let error = "error_${number}";
        let hasResult = type != null && !writer.inConstructor;
        emit("int exit_${number} = 0;"); // 1 : return ; 2 : break ; 3 : continue
        if (type != null && hasResult) {
            emit("${typeOf(type)}${result} = {0};");
            writer.track(result, type, false);
        }
        let region = enterRegion(number, true);
        writeHandled(number, body, handlers);
        leave(true);
        emit("${region.label()}:;");
        if (region.isThrown) { // mise de côté pendant le « finally »
            emit("gp_error *${error} = gp_thrown;");
            emit("gp_thrown = NULL;");
            writer.track(error, writer.anyException, false);
        }
        emit("{");
        let ends = writeBlock(last);
        emit("}");
        if (ends) { return; }
        if (region.isThrown) {
            emit("if (${error}) {");
            indent();
            emit("gp_thrown = ${error};");
            writer.escape(error);
            unindent();
            emit("}");
            writer.locals.pop();
        }
        let exits = [region.hasReturn, region.hasBreak, region.hasContinue];
        for (let i, isUsed in exits) {
            if (!isUsed) { continue; }
            emit("if (exit_${number} == ${i + 1}) {");
            indent();
            if (i > 0) { writeJump(i == 1); }
            else if (hasResult) { writeLeave(result, result); }
            else { writeLeave(null, null); }
            unindent();
            emit("}");
        }
    }

    // Le corps, puis les « catch », dont le premier qui convient est exécuté.
    method writeHandled(number: int, body: TypedBlock, handlers: TypedHandler[]) {
        if (handlers.length == 0) {
            emit("{");
            writeBlock(body);
            emit("}");
            return;
        }
        let region = enterRegion(number, false);
        emit("{");
        let ends = writeBlock(body);
        emit("}");
        leave(true);
        if (!region.isThrown) { return; } // rien à attraper
        let error = "caught_${number}";
        if (!ends) { emit("goto after_${number};"); }
        emit("${region.label()}:;");
        emit("gp_error *${error} = gp_thrown;");
        var hasAll = false;
        for (let i, h in handlers) {
            let type = h.variable.type;
            let isAny = isAnyException(type);
            hasAll = isAny && !writer.hasTasks; // rien n'attrape l'arrêt d'une tâche : voir gp_try_stop
            let test = if (hasAll) "" else if (isAny) "if (${error} != &gp_stopped) "
                else "if (${error}->head.type == &${writer.names.error(type)}_type) ";
            emit("${if (i > 0) "} else " else ""}${test}{");
            indent();
            enter(false, null);
            emit("gp_thrown = NULL;");
            writer.track(error, writer.anyException, false);
            let value = if (isAny) error else "((${writer.names.error(type)} *)${error})->value";
            emit("${typeOf(type)}${writer.names.variable(h.variable)} = ${value};"); // empruntée à l'erreur
            writer.caught.push(Caught { variable: h.variable, error: error });
            writeAll(h.body);
            writer.caught.pop();
            unindent();
            if (hasAll) { break; }
        }
        if (!hasAll) {
            emit("} else {");
            indent();
            writer.escape(null);
            unindent();
        }
        emit("}");
        emit("after_${number}:;");
    }
}
