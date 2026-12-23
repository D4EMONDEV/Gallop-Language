// Traduit les instructions en C.
import ast;
import c_lambdas;
import c_names;
import c_output;
import c_writer;
import type;
import typed;

class StatementWriter {
    let writer: Writer;

    method emit(line: string) { writer.emit(line); }
    method(string) typeOf(type: Type) { return writer.names.type(type); }
    method indent() { writer.out.indent(); }
    method unindent() { writer.out.unindent(); }

    // --- Blocs ---

    method(BlockScope) enter(isLoop: bool, label: int?) {
        let scope = BlockScope { outer: writer.scope, first: writer.locals.length, isLoop: isLoop, label: label };
        writer.scope = scope;
        return scope;
    }

    // `ends` : l'exécution n'arrive jamais à la fin du bloc.
    method leave(ends: bool) {
        let scope = writer.scope!;
        if (!ends) { writer.releaseLocals(scope.first, null); }
        while (writer.locals.length > scope.first) { writer.locals.pop(); }
        writer.scope = scope.outer;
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
            Nested(block) => {
                emit("{");
                writeBlock(block);
                emit("}");
            }
            If(condition, body, otherwise) => writeIf(condition, body, otherwise);
            While(condition, body) => writeLoop(s, null, condition, null, body);
            For(first, condition, step, body) => writeLoop(s, first, condition, step, body);
            ForEach(variable, second, values, body) => writeForEach(variable, second, values, body);
            Match(choice) => writeMatch(s, choice);
            Return(value) => writeReturn(value, mark);
            Break => writeJump(true);
            Continue => writeJump(false);
            Invalid => {}
        }
        writer.releaseTemps(mark);
    }

    // --- Variables ---

    method writeLet(x: Variable, value: Value) {
        let name = writer.names.variable(x);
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
        match (target.kind) {
            Index(base, index) => {
                if (isMap(base.type)) {
                    let map = writer.write(base, isSimple(index) && isSimple(value)).text;
                    let key = writer.write(index, isSimple(value)).text;
                    writer.storeInMap(base.type, map, key, writer.writeOwned(value));
                    return;
                }
            }
            else => {}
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
        let isFixed = match (value.kind) { Local(variable) => !variable.isVar; else => false; };
        if (isFixed) {
            emit("${typeOf(value.type)}${v} = ${writer.write(value, true).text};"); // rien ne peut la modifier
        } else {
            let text = writer.writeOwned(value); // gardée en vie : un cas peut modifier la variable
            emit("${typeOf(value.type)}${v} = ${text};");
            writer.track(v, value.type, false);
        }
        writer.releaseTemps(mark);
        let key = writer.writeMatchKey(value.type, v);
        for (var i = 0; i < choice.arms.length; i++) {
            writer.openArm(choice, i, v, key);
            writeArm(choice.arms[i].body!);
        }
        emit("}");
        leave(s.ends);
        unindent();
        emit("}");
    }

    // Le corps d'un cas, dont le bloc C est déjà ouvert.
    method writeArm(body: TypedStmt) {
        match (body.kind) {
            Nested(block) => { unindent(); writeBlock(block); }
            else => { write(body); unindent(); }
        }
    }

    // --- Boucles ---

    method writeLoop(s: TypedStmt, first: TypedStmt?, condition: Value?, step: TypedStmt?, body: TypedBlock) {
        emit("{");
        indent();
        enter(false, null); // la variable du for vit dans son propre bloc
        if (first != null) { write(first); }
        emit("while (1) {");
        indent();
        if (condition != null) {
            let text = writer.writeCondition(condition);
            if (text != "true") { emit("if (!${text}) break;"); }
        }
        let shared = if (first != null) sharedVariable(first) else null;
        var label: int? = null;
        if (step != null || shared != null) { label = writer.nextTemp; writer.nextTemp++; }
        emit("{");
        indent();
        let inner = enter(true, label);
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
        return match (s.kind) {
            Let(variable, _) => if (variable.isShared) variable else null;
            else => null;
        };
    }

    method writeForEach(x: Variable, second: Variable?, values: Value, body: TypedBlock) {
        let list = writer.newTemp();
        let i = writer.newTemp();
        let name = writer.names.variable(x);
        let type = values.type;
        emit("{");
        indent();
        enter(false, null);
        let mark = writer.temps.length;
        let text = writer.writeOwned(values); // gardé en vie pendant tout le parcours
        emit("${typeOf(type)}${list} = ${text};");
        writer.releaseTemps(mark);
        writer.locals.push(Tracked { name: list, type: type, isWalked: isMap(type) });
        emit("int64_t ${i} = 0;");
        if (isMap(type)) { emit("${list}->walkers++;"); }
        emit("while (${i} < ${list}->${if (isMap(type)) "used" else "len"}) {"); // le corps peut modifier le tableau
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
        } else if (isText(type)) {
            emit("uint32_t ${name} = gp_utf8_next(${list}->data, &${i});");
        } else {
            emit("${typeOf(x.type)}${name} = ((${typeOf(x.type)}*)${list}->data)[${i}++];");
        }
        writer.retain(x.type, name);
        writer.track(name, x.type, false);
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
        while (!scope.isLoop) { scope = scope.outer!; }
        writer.releaseLocals(scope.first, null);
        let label = scope.label;
        if (isBreak) { emit("break;"); }
        else if (label == null) { emit("continue;"); }
        else {
            scope.isLabelUsed = true;
            emit("goto next_${label};");
        }
    }

    method writeReturn(value: Value?, mark: int) {
        if (value == null) {
            writer.releaseLocals(0, null);
            emit(if (writer.inConstructor) "return self;" else "return;");
            return;
        }
        // Renvoyer une variable locale transmet sa référence sans toucher au compteur. Un paramètre, une donnée de motif
        // ou une variable d'une fonction englobante est emprunté.
        let name = match (value.kind) {
            Local(variable) => if (variable.isWeak || variable.isShared) null else writer.names.variable(variable);
            else => null;
        };
        let isMoved = name != null && writer.locals.any(l => l.name == name);
        var text = if (isMoved) writer.placeOf(value, false).text else writer.writeOwned(value);
        if (writer.temps.length > mark || writer.locals.length > (if (isMoved) 1 else 0)) {
            let t = writer.newTemp();
            emit("${typeOf(value.type)}${t} = ${text};");
            writer.releaseTemps(mark);
            writer.releaseLocals(0, if (isMoved) name else null);
            text = t;
        }
        emit("return ${text};");
    }
}
