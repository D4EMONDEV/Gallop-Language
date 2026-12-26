// Traduit les appels des méthodes intégrées en C : affichage, fichiers et système, tableaux, dictionnaires et chaînes.
import c_json;
import c_tests;
import c_writer;
import calls;
import conversions;
import declarations;
import ownership;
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
        if (isChar(receiver.type)) {
            return Code { text: "gp_change_case(${text(receiver, true)}, ${name == "toUpper"})" };
        }
        if (isInt(receiver.type)) { return writeBits(v, receiver, name, args); }
        if (isText(receiver.type)) { return writeText(v, receiver, name, args); }
        return if (isMap(receiver.type)) writeMap(v, receiver, name, args) else writeList(v, receiver, name, args);
    }

    method(Code) writeBits(v: Value, receiver: Value, name: string, args: Value[]) {
        let n = text(receiver, args.all(a => isSimple(a)));
        if (name == "countBits") { return Code { text: "((int64_t)__builtin_popcountll((uint64_t)${n}))" }; }
        let t = newTemp();
        if (name == "lowestBit") {
            emit("gp_opt_int ${t} = gp_lowest_bit(${n});");
            return Code { text: t };
        }
        let width = if (args.length > 0) text(args[0], true) else "0";
        emit("gp_string *${t} = gp_int_digits(${n}, ${if (name == "toHex") 4 else 1}, ${width});");
        return writer.own(v.type, t);
    }

    // --- Affichage, saisie, fichiers et système ---

    method(Code) writeGlobal(v: Value, name: string, args: Value[]) {
        if (name == JOIN) { return writeJoin(v, args); }
        if (name == RANGE) { return writeSteps(v, args); }
        if (mathParams(name) != null) { return writeMath(v, name, args); }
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
        if (name == "check") {
            TestWriter { writer: writer }.writeCheck(v.span, args[0]);
            return nothing();
        }
        if (name == "exit") {
            emit("gp_exit(${text(args[0], true)}, ${writer.where(v.span)});");
            return nothing();
        }
        if (name == "gp_give") { return Code { text: "(void *)${writer.writeOwned(args[0])}" }; }
        if (name == "gp_take") {
            let t = newTemp();
            let given = writer.write(args[0], false).text;
            emit("${typeOf(v.type)}${t} = (void *)${given};");
            return writer.own(v.type, t);
        }
        if (name == "gp_read_json") { return readJson(v, args[0]); }
        if (name == "gp_write_json") { return writeJson(v, args); }
        if (name == "seedRandom" || name == "sleep") {
            emit("${if (name == "sleep") "gp_sleep" else "gp_seed_random"}(${text(args[0], true)});");
            return nothing();
        }
        if (name == "now" || name == "date") { return writeDate(v, name, args); }
        if (name == "readBytes") { return writeReadBytes(v, args); }
        let first = if (args.length > 0) text(args[0], args.length == 1 || isSimple(args[1])) else "";
        let t = newTemp();
        let content = if (args.length > 1) text(args[1], true) else "";
        let call = match (name) {
            "readFile" => "gp_read_file(${first})";
            "readInput" => "gp_read_input(${first}, ${writer.where(v.span)})";
            "readLines" => "gp_read_lines(${first}, &${writer.names.list(underlying(v.type))}_type)";
            "listFolder" => "gp_list_folder(${first}, &${writer.names.list(underlying(v.type))}_type)";
            "fileExists" => "gp_file_exists(${first})";
            "fileSize" => "gp_file_size(${first})";
            "writeBytes", "appendBytes" =>
                "gp_write_bytes(${first}, ${content}, \"${if (name == "appendBytes") "ab" else "wb"}\", ${writer.where(v.span)})";
            "folderExists" => "gp_folder_exists(${first})";
            "createFolder" => "gp_create_folder(${first})";
            "makeExecutable" => "gp_make_executable(${first})";
            "moveFile" => "gp_transfer(${first}, ${content}, gp_move)";
            "copyFile" => "gp_transfer(${first}, ${content}, gp_copy)";
            "replaceFile" => "gp_transfer(${first}, ${content}, gp_replace)";
            "deleteFile" => "gp_delete(${first}, unlink)";
            "deleteFolder" => "gp_delete(${first}, rmdir)";
            "createTempFolder" => "gp_create_temp_folder()";
            "fullPath" => "gp_full_path(${first})";
            "clock" => "gp_clock()";
            "gp_json_message" => "gp_json_message()";
            "getEnv" => "gp_get_env(${first})";
            "runProgram" => "gp_run_program(${first}, ${content})";
            else => "gp_write_file(${first}, ${content}, \"${if (name == "appendFile") "ab" else "wb"}\")";
        };
        emit("${typeOf(v.type)}${t} = ${call};");
        return writer.own(v.type, t);
    }

    // Tout le fichier, ou un morceau.
    method(Code) writeReadBytes(v: Value, args: Value[]) {
        let isSimpleEnd = args.length < 3 || isSimple(args[2]);
        let path = text(args[0], isSimpleEnd && (args.length < 2 || isSimple(args[1])));
        let from = if (args.length > 1) text(args[1], isSimpleEnd) else "0";
        let count = if (args.length > 2) text(args[2], true) else "INT64_MAX";
        let t = newTemp();
        emit("gp_array *${t} = gp_read_bytes(${path}, ${from}, ${count}, &${writer.names.list(underlying(v.type))}_type, ${writer.where(v.span)});");
        return writer.own(v.type, t);
    }

    // Un tableau qui contient la valeur lue dans ce texte ; il est vide après une erreur. Voir c_json.gp.
    method(Code) readJson(v: Value, source: Value) {
        let element = elementOf(v.type);
        let given = text(source, false);
        let list = newTemp();
        let r = newTemp();
        let x = newTemp();
        emit("gp_array *${list} = gp_array_new(&${writer.names.list(v.type)}_type, 0, sizeof(${typeOf(element)}));");
        let result = writer.own(v.type, list);
        emit("gp_json ${r} = gp_json_open(${given});");
        emit("${typeOf(element)}${x} = {0};");
        emit("{");
        writer.out.indent();
        emit("gp_json *r = &${r};");
        JsonWriter { writer: writer }.read(element, x);
        emit("if (!r->failed) gp_json_finish(r);");
        emit("if (r->failed) {");
        writer.out.indent();
        writer.release(element, x);
        writer.out.unindent();
        emit("} else {");
        writer.out.indent();
        append(list, typeOf(element), x);
        writer.out.unindent();
        emit("}");
        emit("gp_json_close(r);");
        writer.out.unindent();
        emit("}");
        writer.checkThrown(Risk { isReal: writer.hasThrow }); // une valeur de départ peut lancer une erreur
        return result;
    }

    // Le texte JSON de cette valeur, avec ce décalage à chaque niveau ; null après une erreur.
    method(Code) writeJson(v: Value, args: Value[]) {
        let x = newTemp();
        let o = newTemp();
        let t = newTemp();
        let given = text(args[0], false);
        let indent = text(args[1], true);
        emit("${typeOf(args[0].type)}${x} = ${given};");
        emit("gp_json_out ${o} = {.indent = ${indent}};");
        emit("{");
        writer.out.indent();
        emit("gp_json_out *o = &${o};");
        JsonWriter { writer: writer }.write(args[0].type, x);
        writer.out.unindent();
        emit("}");
        emit("gp_string *${t} = gp_json_result(&${o});");
        return writer.own(v.type, t);
    }

    method(Code) writeMath(v: Value, name: string, args: Value[]) {
        let kind = numberKind(v.type);
        let first = text(args[0], args.length == 1 || isSimple(args[1]));
        let given = if (args.length > 1) "${first}, ${text(args[1], true)}" else first;
        let call = match (name) {
            "min", "max" => "gp_${name}_${kind}(${given})";
            "abs" => "${if (kind == "int") "gp_abs" else "fabs"}(${given})";
            "round", "floor", "ceil" => "gp_to_int(${name}(${given}))";
            "sqrt" => "sqrt(${given})";
            "pow" => if (kind == "int") "gp_pow_int(${given}, ${writer.where(v.span)})" else "gp_pow(${given})";
            else => "gp_${name}(${given})";
        };
        let t = newTemp();
        emit("${typeOf(v.type)}${t} = ${call};");
        return Code { text: t };
    }

    // Suffixe des fonctions de calcul pour ce type de nombre.
    method(string) numberKind(type: Type) { return if (isInt(type)) "int" else if (isFloat(type)) "float" else "double"; }

    // gp_now donne les champs de DateTime, dans l'ordre ; gp_date vérifie ceux qu'on lui donne et complète le dernier.
    method(Code) writeDate(v: Value, name: string, args: Value[]) {
        let type = v.type;
        let fields = type.symbol!.fields;
        let given = args.map(a => text(a, false));
        let parts = newTemp();
        let t = newTemp();
        emit("int64_t ${parts}[${fields.length}] = {${if (given.length > 0) given.join(", ") else "0"}};");
        emit(if (name == "now") "gp_now(${parts});" else "gp_date(${parts}, ${writer.where(v.span)});");
        let values = fields.map(f => ".${writer.names.field(f)} = ${parts}[${f.index}]");
        emit("${typeOf(type)}${t} = {${values.join(", ")}};");
        return Code { text: t };
    }

    method(Code) writeRandom(v: Value, range: TypedRange?) {
        var draw = "gp_random_double()";
        if (range != null) {
            let step = range.step;
            let first = writer.writeCount(range.first);
            let last = writer.writeCount(range.last);
            let gap = if (step != null) writer.writeCount(step) else "1";
            draw = "gp_random_in(${first}, ${last}, ${gap}, ${range.isExclusive}, ${isChar(range.type)}, ${writer.where(v.span)})";
        }
        let t = newTemp();
        emit("${typeOf(v.type)}${t} = ${draw};");
        return Code { text: t };
    }

    // --- Chaînes ---

    method(Code) writeText(v: Value, receiver: Value, name: string, args: Value[]) {
        if (name == LETTERS) {
            let t = newTemp();
            emit("gp_array *${t} = gp_string_letters(${text(receiver, true)}, &${writer.names.list(v.type)}_type);");
            return writer.own(v.type, t);
        }
        let lambda = if (stringMethod(name)!.takesFunction) lambdaOf(args[0]) else null;
        if (lambda != null) { return writeEachChar(v, receiver, name, lambda); }
        let s = text(receiver, args.all(a => isSimple(a)));
        let a = args.map(a => text(a, false));
        let call = match (name) {
            "substring" => "substring(${s}, ${a[0]}, ${if (a.length > 1) a[1] else "gp_string_length(${s})"}, "
                + "${writer.where(v.span)})";
            "split" => "split(${s}, ${a[0]}, &${writer.names.list(v.type)}_type, ${writer.where(v.span)})";
            "replace", "replaceFirst" => "replace(${s}, ${a[0]}, ${a[1]}, ${name == "replaceFirst"}, ${writer.where(v.span)})";
            "indexOf" => "index_of(${s}, ${a[0]})";
            "contains" => "contains(${s}, ${a[0]})";
            "startsWith" => "starts_with(${s}, ${a[0]})";
            "endsWith" => "ends_with(${s}, ${a[0]})";
            "trim" => "trim(${s})";
            "toUpper", "toLower" => "change_case(${s}, ${name == "toUpper"})";
            "alignLeft", "alignCenter", "alignRight" => "align(${s}, ${a[0]}, ${if (a.length > 1) a[1] else "' '"}, "
                + "${if (name == "alignLeft") 0 else if (name == "alignCenter") 1 else 2})";
            "toInt" => if (a.length > 0) "to_int_in(${s}, ${a[0]}, ${writer.where(v.span)})" else "to_int(${s})";
            "toBytes" => "bytes(${s}, &${writer.names.list(v.type)}_type)";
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
            "clear" => {
                emit("gp_map_clear(${map});");
                return nothing();
            }
            "setAll" => return writeSetAll(type, map, a[0]);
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
        emit("gp_map_unlink(${map}, ${i});");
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

    // Range une à une les entrées de l'autre dictionnaire, comme d[clé] = valeur. Relâcher une ancienne valeur peut lancer un
    // destructeur : rien n'est donc supposé d'un tour à l'autre.
    method(Code) writeSetAll(type: Type, map: string, other: string) {
        let key = keyOf(type);
        let element = elementOf(type);
        let i = newTemp();
        let k = newTemp();
        let x = newTemp();
        emit("${other}->walkers++;");
        emit("for (int64_t ${i} = ${other}->first; ${i} < ${other}->used; ${i}++) {");
        writer.out.indent();
        emit("if (!${other}->hashes[${i}]) continue;");
        emit("${typeOf(key)}${k} = ${writer.keyAt(type, other, i)};");
        writer.retain(key, k);
        emit("${typeOf(element)}${x} = ${writer.valueAt(type, other, i)};");
        writer.retain(element, x);
        writer.storeInMap(type, map, k, x);
        writer.release(key, k);
        writer.out.unindent();
        emit("}");
        emit("${other}->walkers--;");
        return nothing();
    }

    // --- Tableaux ---

    // a + b + c : un nouveau tableau, où l'on recopie leurs éléments.
    method(Code) writeJoin(v: Value, parts: Value[]) {
        let element = elementOf(v.type);
        let lists: string[] = [];
        for (let i, p in parts) { lists.push(listOf(v, p, parts.slice(i + 1).all(x => isSimple(x)))); }
        let all = newTemp();
        let t = newTemp();
        emit("const gp_array *${all}[] = {${lists.join(", ")}};");
        emit("gp_array *${t} = gp_array_join_all(&${writer.names.list(v.type)}_type, ${all}, ${lists.length}, sizeof(${typeOf(element)}));");
        retainItems(element, t, "0", "${t}->len");
        return writer.own(v.type, t);
    }

    // [[1, 2], [3]].flatten(). Des tableaux de taille fixe sont déjà rangés les uns à la suite des autres.
    method(Code) writeFlatten(v: Value, receiver: Value) {
        let element = elementOf(v.type);
        let size = sizeOf(elementOf(receiver.type));
        let list = listOf(v, receiver, true);
        let t = newTemp();
        let name = if (size != null) "gp_array_flatten_fixed" else "gp_array_flatten";
        emit("gp_array *${t} = ${name}(&${writer.names.list(v.type)}_type, ${list}, ${if (size != null) "${size}, " else ""}sizeof(${typeOf(element)}));");
        retainItems(element, t, "0", "${t}->len");
        return writer.own(v.type, t);
    }

    // Ces éléments viennent d'être recopiés tels quels : retient ce qu'ils désignent.
    method retainItems(element: Type, list: string, first: string, end: string) {
        if (!hasRefs(element)) { return; }
        let i = newTemp();
        emit("for (int64_t ${i} = ${first}; ${i} < ${end}; ${i}++) {");
        writer.out.indent();
        writer.retain(element, "((${typeOf(element)}*)${list}->data)[${i}]");
        writer.out.unindent();
        emit("}");
    }

    // 1..5, donnée à pushAll : un tableau de ses valeurs.
    method(Code) writeSteps(v: Value, args: Value[]) {
        let first = writer.writeCount(args[0]);
        let last = writer.writeCount(args[1]);
        let step = writer.writeCount(args[2]);
        let t = newTemp();
        emit("gp_array *${t} = gp_array_${if (isChar(elementOf(v.type))) "letters" else "steps"}(&${writer.names.list(v.type)}_type, ${first}, ${last}, ${step}, "
            + "${text(args[3], true)}, ${writer.where(args[2].span)});");
        return writer.own(v.type, t);
    }

    method(Code) writeList(v: Value, receiver: Value, name: string, args: Value[]) {
        let element = elementOf(receiver.type);
        let type = typeOf(element);
        match (name) {
            "insert", "removeAt", "slice" => return writeEdit(v, receiver, name, args);
            "flatten" => return writeFlatten(v, receiver);
            "pushAll", "insertAll" => {
                let list = text(receiver, args.all(a => isSimple(a)));
                let given = if (args.length > 1) text(args[0], isSimple(args[1])) else "";
                let other = listOf(v, args.last(), true);
                let at = newTemp();
                let end = newTemp();
                emit("int64_t ${at} = ${if (given != "") given else "${list}->len"};");
                emit("int64_t ${end} = ${at} + gp_array_insert_all(${list}, ${at}, ${other}, sizeof(${type}), ${writer.where(v.span)});");
                if (hasRefs(element)) { retainItems(element, list, at, end); } else { emit("(void)${end};"); }
                return nothing();
            }
            "indexOf", "contains" => return writeSearch(v, receiver, args[0], name == "contains");
            "sort", "reverse", "shuffle", "clear" => {
                let list = listOf(v, receiver, true);
                if (name == "sort") { writeSort(list, element); }
                else { emit("gp_array_${name}(${list}, sizeof(${type}));"); }
                return nothing();
            }
            "join" => {
                let list = listOf(v, receiver, isSimple(args[0]));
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
            "intAt", "littleIntAt" => {
                let list = listOf(v, receiver, args.all(a => isSimple(a)));
                let at = text(args[0], isSimple(args[1]));
                let t = newTemp();
                emit("int64_t ${t} = gp_bytes_int(${list}, ${at}, ${text(args[1], true)}, ${name == "littleIntAt"}, ${writer.where(v.span)});");
                return Code { text: t };
            }
            "pushInt", "pushLittleInt" => {
                let list = text(receiver, args.all(a => isSimple(a)));
                let n = text(args[0], isSimple(args[1]));
                emit("gp_bytes_push(${list}, ${n}, ${text(args[1], true)}, ${name == "pushLittleInt"}, ${writer.where(v.span)});");
                return nothing();
            }
            "doubleAt", "littleDoubleAt" => {
                let list = listOf(v, receiver, args.all(a => isSimple(a)));
                let at = text(args[0], isSimple(args[1]));
                let t = newTemp();
                emit("double ${t} = gp_bytes_double(${list}, ${at}, ${text(args[1], true)}, ${name == "littleDoubleAt"}, ${writer.where(v.span)});");
                return Code { text: t };
            }
            "pushDouble", "pushLittleDouble" => {
                let list = text(receiver, args.all(a => isSimple(a)));
                let n = text(args[0], isSimple(args[1]));
                emit("gp_bytes_push_double(${list}, ${n}, ${text(args[1], true)}, ${name == "pushLittleDouble"}, ${writer.where(v.span)});");
                return nothing();
            }
            "toText" => {
                let t = newTemp();
                emit("gp_string *${t} = gp_bytes_text(${listOf(v, receiver, true)}, ${writer.where(v.span)});");
                return writer.own(v.type, t);
            }
            "pop" => { // la référence du tableau passe à l'appelant
                let t = newTemp();
                let list = text(receiver, true);
                emit("gp_check_pop(${list}, ${writer.where(v.span)});");
                emit("${typeOf(v.type)}${t} = ((${type}*)${list}->data)[--${list}->len];");
                return writer.own(v.type, t);
            }
            "last" => {
                let t = newTemp();
                let list = listOf(v, receiver, true);
                emit("${typeOf(v.type)}${t} = ((${type}*)${list}->data)[gp_last_index(${list}, ${writer.where(v.span)})];");
                writer.retain(v.type, t);
                return writer.own(v.type, t);
            }
            "pick" => {
                let t = newTemp();
                let list = listOf(v, receiver, true);
                emit("${typeOf(v.type)}${t} = ((${type}*)${list}->data)[gp_random_index(${list}, ${writer.where(v.span)})];");
                writer.retain(v.type, t);
                return writer.own(v.type, t);
            }
            "sum", "min", "max" => {
                let t = newTemp();
                let list = listOf(v, receiver, true);
                emit("${typeOf(v.type)}${t} = gp_array_${name}_${numberKind(element)}(${list});");
                return Code { text: t };
            }
            "copy" => {
                let t = newTemp();
                let list = listOf(v, receiver, true);
                emit("gp_array *${t} = ${writer.names.list(v.type)}_copy(${list});");
                return writer.own(v.type, t);
            }
            else => return writeEach(v, receiver, name, args[0]);
        }
    }

    // Le gp_array dont ces méthodes lisent les éléments. Un tableau de taille fixe n'en est pas un : on lui en prête un,
    // qui les désigne là où ils sont rangés. `v` : l'appel, dont le résultat peut être un tableau du même type.
    method(string) listOf(v: Value, receiver: Value, isTransient: bool) {
        let list = text(receiver, isTransient);
        return if (sizeOf(receiver.type) != null) viewOf(v, receiver.type, list) else list;
    }

    method(string) viewOf(v: Value, type: Type, place: string) {
        let t = newTemp();
        let size = sizeOf(type)!;
        let head = if (isList(v.type)) ".head.type = &${writer.names.list(v.type)}_type, " else "";
        emit("gp_array ${t} = {${head}.len = ${size}, .cap = ${size}, .data = (void *)${place}.v};");
        return "(&${t})";
    }

    method append(list: string, type: string, value: string) {
        emit("if (${list}->len == ${list}->cap) gp_array_grow(${list}, sizeof(${type}));");
        emit("((${type}*)${list}->data)[${list}->len++] = ${value};");
    }

    method(Code) writeEdit(v: Value, receiver: Value, name: string, args: Value[]) {
        let element = elementOf(receiver.type);
        let type = typeOf(element);
        let isAllSimple = args.all(a => isSimple(a));
        let list = listOf(v, receiver, isAllSimple);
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
        retainItems(element, t, "0", "${t}->len");
        return writer.own(v.type, t);
    }

    method(Code) writeSearch(v: Value, receiver: Value, searched: Value, isContains: bool) {
        let element = elementOf(receiver.type);
        let type = typeOf(element);
        let list = listOf(v, receiver, isSimple(searched));
        let value = text(searched, false);
        let x = newTemp();
        let at = newTemp();
        let i = newTemp();
        emit("${type}${x} = ${value};");
        emit("int64_t ${at} = -1;");
        emit("for (int64_t ${i} = 0; ${i} < ${list}->len && ${at} < 0; ${i}++)");
        let item = "((${type}*)${list}->data)[${i}]";
        emit("    if (${writer.names.equal(element, item, x)}) ${at} = ${i};");
        return Code { text: if (isContains) "(${at} >= 0)" else "((gp_opt_int){${at} >= 0, ${at} >= 0 ? ${at} : 0})" };
    }

    // Suffixe des fonctions de tri et champ de gp_rank pour ce type de critère.
    method(string) sortKind(type: Type) {
        return if (isText(type)) "text" else if (isInt(type) || isChar(type)) "int" else "real";
    }

    method(string) sortField(type: Type) {
        return if (isText(type)) "s" else if (isInt(type) || isChar(type)) "i" else "d";
    }

    method writeSort(list: string, element: Type) { // les éléments eux-mêmes comme critère
        if (isInt(element)) { emit("gp_array_sort_int(${list});"); return; }
        let type = typeOf(element);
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
    }

    // Méthodes dont l'argument est une expression : elle est écrite dans une boucle, sans appel. Elle peut contenir
    // n'importe quel appel, qui peut lui-même modifier le tableau : la longueur et les éléments sont donc relus à chaque
    // tour, et l'élément retenu.
    method(Code) writeEach(v: Value, receiver: Value, name: string, function: Value) {
        if (name != "sortBy" || sizeOf(receiver.type) == null) {
            return writeEach(v, receiver.type, listOf(v, receiver, false), name, function);
        }
        writer.change(receiver.type, writer.placeOf(receiver, true), place => {
            writeEach(v, receiver.type, viewOf(v, receiver.type, place), name, function);
        });
        return nothing();
    }

    method(Code) writeEach(v: Value, from: Type, source: string, name: string, function: Value) {
        let lambda = if (function.kind is Lambda(lambda)) lambda else null;
        if (lambda == null) { return nothing(); }
        let body = lambda.value!;
        let element = elementOf(from);
        let type = typeOf(element);
        let x = writer.names.variable(lambda.variables[0]);
        let list = newTemp();
        let result = newTemp();
        let i = newTemp();
        emit("gp_array *${list} = ${source};");
        writeBound(lambda);
        var count = "";
        let isMapped = name == "map" && sizeOf(from) != null; // donne un tableau de même taille
        match (name) {
            "sortBy" => {
                count = newTemp();
                emit("int64_t ${count} = ${list}->len;");
                emit("gp_rank *${result} = gp_ranks_new(${count});");
                let cleanup = "gp_ranks_drop(${result}, ${i}, ${hasRefs(body.type)});";
                writer.temps.push(Tracked { name: result, type: body.type, cleanup: cleanup });
            }
            "filter", "map" => {
                emit(if (isMapped) "${typeOf(v.type)}${result}${if (writer.hasThrow) " = {0}" else ""};"
                    else "gp_array *${result} = gp_array_new(&${writer.names.list(v.type)}_type, 0, "
                        + "sizeof(${typeOf(elementOf(v.type))}));");
                if (name == "map" && !isMapped) { emit("gp_array_reserve(${result}, ${list}->len, sizeof(${typeOf(elementOf(v.type))}));"); }
                writer.hold(v.type, result, false);
            }
            "find" => emit("${typeOf(v.type)}${result} = ${writer.names.nothing(v.type)};");
            else => emit("bool ${result} = ${name == "all"};");
        }
        emit("for (int64_t ${i} = 0; ${i} < ${list}->len; ${i}++) {");
        writer.out.indent();
        if (name == "sortBy") { emit("if (${i} >= ${count}) break;"); } // signalé par gp_array_arrange
        emit("${type}${x} = ((${type}*)${list}->data)[${i}];");
        writer.retain(element, x);
        writer.hold(element, x, false);
        if (name == "sortBy" || name == "map") {
            let mark = writer.temps.length;
            let value = writer.writeOwned(body);
            let t = newTemp();
            emit("${typeOf(body.type)}${t} = ${value};");
            writer.releaseTemps(mark);
            writer.disown(x);
            writer.release(element, x);
            if (isMapped) { emit("${result}.v[${i}] = ${t};"); }
            else if (name == "map") { append(result, typeOf(body.type), t); }
            else {
                emit("${result}[${i}].key.${sortField(body.type)} = ${t};");
                emit("${result}[${i}].at = ${i};");
            }
        } else {
            let condition = writer.writeCondition(body);
            writer.disown(x);
            writeChoice(v, element, name, x, result, condition);
        }
        writer.out.unindent();
        emit("}");
        writer.disown(result);
        if (name != "sortBy") { return writer.own(v.type, result); }
        emit("gp_sort_${sortKind(body.type)}(${result}, ${list}->len == ${count} ? ${count} : 0);");
        emit("gp_array_arrange(${list}, ${result}, ${count}, sizeof(${type}), ${writer.where(v.span)});");
        if (hasRefs(body.type)) {
            emit("for (int64_t ${i} = 0; ${i} < ${count}; ${i}++) gp_release(${result}[${i}].key.s);");
        }
        emit("free(${result});");
        return nothing();
    }

    // La fonction ou l'objet à utiliser pour chaque élément.
    method writeBound(lambda: Lambda) {
        let bound = lambda.bound;
        if (bound == null) { return; }
        let value = writer.writeOwned(lambda.boundValue!);
        let kept = writer.names.variable(bound);
        emit("${typeOf(bound.type)}${kept} = ${value};");
        writer.own(bound.type, kept);
    }

    // De même pour les caractères d'un texte, que rien ne peut modifier pendant ce temps.
    method(Code) writeEachChar(v: Value, receiver: Value, name: string, lambda: Lambda) {
        let source = newTemp();
        let result = newTemp();
        let i = newTemp();
        let size = newTemp();
        let x = writer.names.variable(lambda.variables[0]);
        let element = lambda.variables[0].type;
        emit("gp_string *${source} = ${text(receiver, false)};");
        writeBound(lambda);
        match (name) {
            "filter" => {
                emit("gp_string *${result} = gp_string_new(${source}->len);");
                emit("int64_t ${size} = 0;");
                writer.hold(v.type, result, false);
            }
            "find" => emit("${typeOf(v.type)}${result} = ${writer.names.nothing(v.type)};");
            else => emit("bool ${result} = ${name == "all"};");
        }
        emit("for (int64_t ${i} = 0; ${i} < ${source}->len;) {");
        writer.out.indent();
        emit("${typeOf(element)}${x} = gp_utf8_next(${source}->data, &${i});");
        let condition = writer.writeCondition(lambda.value!);
        if (name == "filter") { emit("if (${condition}) ${size} += gp_utf8_encode(${x}, ${result}->data + ${size});"); }
        else { writeChoice(v, element, name, x, result, condition); }
        writer.out.unindent();
        emit("}");
        writer.disown(result);
        if (name == "filter") { emit("${result} = gp_string_cut(${result}, ${size});"); }
        return writer.own(v.type, result);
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
