// Traduit les appels des méthodes intégrées en C : affichage, fichiers et système, tableaux, dictionnaires et chaînes.
import c_names;
import c_writer;
import declarations;
import type;
import typed;

class Builtins {
    let writer: Writer;

    method emit(line: string) { writer.emit(line); }
    method(string) newTemp() { return writer.newTemp(); }
    method(string) typeOf(type: Type) { return writer.names.type(type); }
    method(string) text(v: Value, isTransient: bool) { return writer.write(v, isTransient).text; }
    method(Code) nothing() { return Code { text: "" }; }

    method(Code) write(v: Value, receiver: Value?, name: string, args: Value[]) {
        if (receiver == null) { return writeGlobal(v, name, args); }
        if (isText(receiver.type)) { return writeText(v, receiver, name, args); }
        return if (isMap(receiver.type)) writeMap(v, receiver, name, args) else writeList(v, receiver, name, args);
    }

    // --- Affichage, saisie, fichiers et système ---

    method(Code) writeGlobal(v: Value, name: string, args: Value[]) {
        if (name == "readLine") {
            if (args.length > 0) { emit("gp_print(${text(args[0], true)});"); }
            let t = newTemp();
            emit("gp_string *${t} = gp_read_line();");
            return writer.own(v.type, t);
        }
        if (isPrintName(name)) {
            let print = match (name) {
                "println" => "gp_println";
                "printf" => "gp_print";
                "eprintln" => "gp_eprintln";
                else => "gp_eprint";
            };
            emit("${print}(${if (args.length > 0) text(args[0], true) else "NULL"});");
            return nothing();
        }
        let first = if (args.length > 0) text(args[0], args.length == 1 || isSimple(args[1])) else "";
        let t = newTemp();
        let content = if (args.length > 1) text(args[1], true) else "";
        let call = match (name) {
            "readFile" => "gp_read_file(${first})";
            "readLines" => "gp_read_lines(${first}, &${writer.names.list(underlying(v.type))}_type)";
            "fileExists" => "gp_file_exists(${first})";
            "deleteFile" => "gp_delete(${first}, unlink)";
            "deleteFolder" => "gp_delete(${first}, rmdir)";
            "createTempFolder" => "gp_create_temp_folder()";
            "getEnv" => "gp_get_env(${first})";
            "runProgram" => "gp_run_program(${first}, ${content})";
            else => "gp_write_file(${first}, ${content}, \"${if (name == "appendFile") "ab" else "wb"}\")";
        };
        emit("${typeOf(v.type)}${t} = ${call};");
        return writer.own(v.type, t);
    }

    // --- Chaînes ---

    method(Code) writeText(v: Value, receiver: Value, name: string, args: Value[]) {
        let s = text(receiver, args.all(a => isSimple(a)));
        let a = args.map(a => text(a, false));
        let call = match (name) {
            "substring" => "substring(${s}, ${a[0]}, ${if (a.length > 1) a[1] else "gp_string_length(${s})"}, "
                + "${writer.where(v.span)})";
            "split" => "split(${s}, ${a[0]}, &${writer.names.list(v.type)}_type, ${writer.where(v.span)})";
            "indexOf" => "index_of(${s}, ${a[0]})";
            "contains" => "contains(${s}, ${a[0]})";
            "startsWith" => "starts_with(${s}, ${a[0]})";
            "endsWith" => "ends_with(${s}, ${a[0]})";
            "trim" => "trim(${s})";
            "toInt" => "to_int(${s})";
            else => "to_double(${s})";
        };
        let t = newTemp();
        emit("${typeOf(v.type)}${t} = gp_string_${call};");
        return writer.own(v.type, t);
    }

    // --- Dictionnaires ---

    method(Code) writeMap(v: Value, receiver: Value, name: string, args: Value[]) {
        let type = receiver.type;
        let map = text(receiver, args.all(a => isSimple(a)));
        let t = newTemp();
        let a = args.map(a => text(a, false));
        match (name) {
            "contains" => return Code { text: "(${writer.findInMap(type, map, a[0])} >= 0)" };
            "get" => {
                let i = writer.findInMap(type, map, a[0]);
                emit("${typeOf(v.type)}${t} = ${a[1]};");
                emit("if (${i} >= 0) ${t} = ${writer.valueAt(type, map, i)};");
                writer.retain(v.type, t);
                return writer.own(v.type, t);
            }
            "remove" => return writeRemove(type, map, a[0]);
            "keys", "values" => return writeEntries(v.type, type, map, t, name == "keys");
            else => {
                emit("gp_map *${t} = ${writer.names.map(v.type)}_copy(${map});");
                return writer.own(v.type, t);
            }
        }
    }

    method(Code) writeRemove(type: Type, map: string, searched: string) {
        let i = writer.findInMap(type, map, searched);
        emit("if (${i} >= 0) {");
        writer.out.indent();
        emit("${map}->hashes[${i}] = 0;");
        emit("${map}->len--;");
        // Copiées d'abord : relâcher une valeur peut libérer d'autres objets.
        let key = newTemp();
        let value = newTemp();
        emit("${typeOf(keyOf(type))}${key} = ${writer.keyAt(type, map, i)};");
        emit("${typeOf(elementOf(type))}${value} = ${writer.valueAt(type, map, i)};");
        writer.release(keyOf(type), key);
        writer.release(elementOf(type), value);
        writer.out.unindent();
        emit("}");
        return Code { text: "(${i} >= 0)" };
    }

    // Range les clés ou les valeurs du dictionnaire dans le nouveau tableau `list`.
    method(Code) writeEntries(result: Type, type: Type, map: string, list: string, isKeys: bool) {
        let element = elementOf(result);
        let n = newTemp();
        let i = newTemp();
        let x = newTemp();
        emit("gp_array *${list} = gp_array_new(&${writer.names.list(result)}_type, ${map}->len, "
            + "sizeof(${typeOf(element)}));");
        emit("for (int64_t ${i} = 0, ${n} = 0; ${i} < ${map}->used; ${i}++) {");
        writer.out.indent();
        emit("if (!${map}->hashes[${i}]) continue;");
        emit("${typeOf(element)}${x} = ${if (isKeys) writer.keyAt(type, map, i) else writer.valueAt(type, map, i)};");
        writer.retain(element, x);
        emit("((${typeOf(element)}*)${list}->data)[${n}++] = ${x};");
        writer.out.unindent();
        emit("}");
        return writer.own(result, list);
    }

    // --- Tableaux ---

    method(Code) writeList(v: Value, receiver: Value, name: string, args: Value[]) {
        let element = elementOf(receiver.type);
        let type = typeOf(element);
        match (name) {
            "insert", "removeAt", "slice" => return writeEdit(v, receiver, name, args);
            "indexOf", "contains" => return writeSearch(receiver, args[0], name == "contains");
            "sort" => return writeSort(receiver);
            "reverse" => {
                emit("gp_array_reverse(${text(receiver, true)}, sizeof(${type}));");
                return nothing();
            }
            "join" => {
                let list = text(receiver, isSimple(args[0]));
                let separator = text(args[0], true);
                let t = newTemp();
                emit("gp_string *${t} = gp_array_join(${list}, ${separator});");
                return writer.own(v.type, t);
            }
            "push" => {
                let list = text(receiver, isSimple(args[0]));
                append(list, type, writer.writeOwned(args[0]));
                return nothing();
            }
            "pop" => { // la référence du tableau passe à l'appelant
                let t = newTemp();
                let list = text(receiver, true);
                emit("gp_check_pop(${list}, ${writer.where(v.span)});");
                emit("${typeOf(v.type)}${t} = ((${type}*)${list}->data)[--${list}->len];");
                return writer.own(v.type, t);
            }
            "copy" => {
                let t = newTemp();
                let list = text(receiver, true);
                emit("gp_array *${t} = ${writer.names.list(v.type)}_copy(${list});");
                return writer.own(v.type, t);
            }
            else => return writeEach(v, receiver, name, args[0]);
        }
    }

    method append(list: string, type: string, value: string) {
        emit("if (${list}->len == ${list}->cap) gp_array_grow(${list}, sizeof(${type}));");
        emit("((${type}*)${list}->data)[${list}->len++] = ${value};");
    }

    method(Code) writeEdit(v: Value, receiver: Value, name: string, args: Value[]) {
        let element = elementOf(receiver.type);
        let type = typeOf(element);
        let isAllSimple = args.all(a => isSimple(a));
        let list = text(receiver, isAllSimple);
        let t = newTemp();
        let i = text(args[0], isAllSimple);
        if (name == "insert") {
            let value = writer.writeOwned(args[1]);
            let at = newTemp();
            emit("int64_t ${at} = ${i};");
            emit("gp_array_open(${list}, ${at}, sizeof(${type}), ${writer.where(v.span)});");
            emit("((${type}*)${list}->data)[${at}] = ${value};");
            return nothing();
        }
        if (name == "removeAt") { // la référence du tableau passe à l'appelant
            let at = newTemp();
            emit("int64_t ${at} = ${i};");
            emit("gp_check_index(${at}, ${list}, ${writer.where(v.span)});");
            emit("${type}${t} = ((${type}*)${list}->data)[${at}];");
            emit("gp_array_close(${list}, ${at}, sizeof(${type}));");
            return writer.own(v.type, t);
        }
        let end = if (args.length > 1) text(args[1], false) else "${list}->len";
        emit("gp_array *${t} = gp_array_slice(${list}, ${i}, ${end}, sizeof(${type}), ${writer.where(v.span)});");
        if (hasRefs(element)) {
            let k = newTemp();
            emit("for (int64_t ${k} = 0; ${k} < ${t}->len; ${k}++) {");
            writer.out.indent();
            writer.retain(element, "((${type}*)${t}->data)[${k}]");
            writer.out.unindent();
            emit("}");
        }
        return writer.own(v.type, t);
    }

    method(Code) writeSearch(receiver: Value, searched: Value, isContains: bool) {
        let element = elementOf(receiver.type);
        let type = typeOf(element);
        let list = text(receiver, isSimple(searched));
        let value = text(searched, false);
        let x = newTemp();
        let at = newTemp();
        let i = newTemp();
        emit("${type}${x} = ${value};");
        emit("int64_t ${at} = -1;");
        emit("for (int64_t ${i} = 0; ${i} < ${list}->len && ${at} < 0; ${i}++)");
        let item = "((${type}*)${list}->data)[${i}]";
        emit("    if (${if (isText(element)) "gp_string_eq(${item}, ${x})" else "${item} == ${x}"}) ${at} = ${i};");
        return Code { text: if (isContains) "(${at} >= 0)" else "((gp_opt_int){${at} >= 0, ${at} >= 0 ? ${at} : 0})" };
    }

    // Suffixe des fonctions de tri et champ de gp_rank pour ce type de critère.
    method(string) sortKind(type: Type) {
        return if (isText(type)) "text" else if (isInt(type) || isChar(type)) "int" else "real";
    }

    method(string) sortField(type: Type) {
        return if (isText(type)) "s" else if (isInt(type) || isChar(type)) "i" else "d";
    }

    method(Code) writeSort(receiver: Value) { // les éléments eux-mêmes comme critère
        let element = elementOf(receiver.type);
        let type = typeOf(element);
        let list = text(receiver, true);
        let t = newTemp();
        let ranks = newTemp();
        let i = newTemp();
        emit("gp_array *${t} = ${list};");
        emit("gp_rank *${ranks} = gp_ranks_new(${t}->len);");
        emit("for (int64_t ${i} = 0; ${i} < ${t}->len; ${i}++) {");
        emit("    ${ranks}[${i}].key.${sortField(element)} = ((${type}*)${t}->data)[${i}];");
        emit("    ${ranks}[${i}].at = ${i};");
        emit("}");
        emit("gp_sort_${sortKind(element)}(${ranks}, ${t}->len);");
        emit("gp_array_arrange(${t}, ${ranks}, ${t}->len, sizeof(${type}), NULL);");
        emit("free(${ranks});");
        return nothing();
    }

    // Méthodes dont l'argument est une expression : elle est écrite dans une boucle, sans appel. Elle peut contenir
    // n'importe quel appel, qui peut lui-même modifier le tableau : la longueur et les éléments sont donc relus à chaque
    // tour, et l'élément retenu.
    method(Code) writeEach(v: Value, receiver: Value, name: string, function: Value) {
        let lambda = match (function.kind) { Lambda(lambda) => lambda; else => null; };
        if (lambda == null) { return nothing(); }
        let body = lambda.value!;
        let element = elementOf(receiver.type);
        let type = typeOf(element);
        let x = writer.names.variable(lambda.variables[0]);
        let list = newTemp();
        let result = newTemp();
        let i = newTemp();
        let source = text(receiver, false);
        emit("gp_array *${list} = ${source};");
        let bound = lambda.bound;
        if (bound != null) { // la fonction ou l'objet à utiliser pour chaque élément
            let value = writer.writeOwned(lambda.boundValue!);
            let kept = writer.names.variable(bound);
            emit("${typeOf(bound.type)}${kept} = ${value};");
            writer.own(bound.type, kept);
        }
        var count = "";
        match (name) {
            "sortBy" => {
                count = newTemp();
                emit("int64_t ${count} = ${list}->len;");
                emit("gp_rank *${result} = gp_ranks_new(${count});");
            }
            "filter", "map" => emit("gp_array *${result} = gp_array_new(&${writer.names.list(v.type)}_type, 0, "
                + "sizeof(${typeOf(elementOf(v.type))}));");
            "find" => emit("${typeOf(v.type)}${result} = ${writer.names.nothing(v.type)};");
            else => emit("bool ${result} = ${name == "all"};");
        }
        emit("for (int64_t ${i} = 0; ${i} < ${list}->len; ${i}++) {");
        writer.out.indent();
        if (name == "sortBy") { emit("if (${i} >= ${count}) break;"); } // signalé par gp_array_arrange
        emit("${type}${x} = ((${type}*)${list}->data)[${i}];");
        writer.retain(element, x);
        if (name == "sortBy" || name == "map") {
            let mark = writer.temps.length;
            let value = writer.writeOwned(body);
            let t = newTemp();
            emit("${typeOf(body.type)}${t} = ${value};");
            writer.releaseTemps(mark);
            writer.release(element, x);
            if (name == "map") { append(result, typeOf(body.type), t); }
            else {
                emit("${result}[${i}].key.${sortField(body.type)} = ${t};");
                emit("${result}[${i}].at = ${i};");
            }
        } else {
            writeChoice(v, element, name, x, result, writer.writeCondition(body));
        }
        writer.out.unindent();
        emit("}");
        if (name != "sortBy") { return writer.own(v.type, result); }
        emit("gp_sort_${sortKind(body.type)}(${result}, ${list}->len == ${count} ? ${count} : 0);");
        emit("gp_array_arrange(${list}, ${result}, ${count}, sizeof(${type}), ${writer.where(v.span)});");
        if (hasRefs(body.type)) {
            emit("for (int64_t ${i} = 0; ${i} < ${count}; ${i}++) gp_release(${result}[${i}].key.s);");
        }
        emit("free(${result});");
        return nothing();
    }

    // Ce que font filter, find, any et all de l'élément x une fois sa condition calculée.
    method writeChoice(v: Value, element: Type, name: string, x: string, result: string, condition: string) {
        emit("if (${if (name == "all") "!" else ""}${condition}) {");
        writer.out.indent();
        if (name == "filter") { // la référence de x passe au résultat
            append(result, typeOf(element), x);
            if (hasRefs(element)) { emit("continue;"); }
        } else {
            if (name == "find") { emit("${result} = ${writer.optionalOf(v.type, element, x)};"); }
            else {
                emit("${result} = ${name == "any"};");
                writer.release(element, x);
            }
            emit("break;");
        }
        writer.out.unindent();
        emit("}");
        writer.release(element, x);
    }
}
