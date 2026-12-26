// Écrit les fonctions C qui lisent une valeur dans un texte JSON, ou qui l'y écrivent. Seuls les types que le programme lit ou
// écrit en ont besoin. Elles se servent de runtime/gallop_json.h.
//
// Une fonction qui lit reçoit l'endroit où ranger la valeur, déjà rempli de zéros. Après une erreur, ce qui s'y trouve peut
// toujours être relâché, même incomplet : c'est celui qui l'a demandée qui s'en charge.
import c_names;
import c_output;
import c_writer;
import json_types;
import type;

let MAX_CHOICES = 8;    // cas d'un enum cités dans un message

class JsonWriter {
    let writer: Writer;
    let headers: Output = Output { };   // un type peut se contenir : toutes les fonctions sont annoncées d'abord

    method(string) run() {
        let before = writer.out;
        let bodies = Output { };
        writer.out = bodies;
        for (let type in writer.names.read) { writeReader(type); }      // ces listes s'allongent en route
        for (let type in writer.names.written) { writeWriter(type); }
        writer.out = before;
        return headers.text() + bodies.text();
    }

    method emit(line: string) { writer.emit(line); }
    method(string) typeOf(type: Type) { return writer.names.type(type); }

    method open(line: string) {
        emit(line + " {");
        writer.out.indent();
    }

    method close() {
        writer.out.unindent();
        emit("}");
    }

    method openFunction(header: string) {
        headers.write(header + ";");
        open(header);
    }

    method closeFunction() {
        writer.out.unindent();
        emit("}\n");
    }

    // --- Lecture ---

    // Écrit de quoi lire une valeur de ce type et la ranger ici.
    method read(type: Type, place: string) {
        let simple = match (type.shape) {
            Int => "int"; Float => "float"; Double => "double"; Bool => "bool"; Char => "char"; String => "string";
            else => "";
        };
        if (simple != "") { emit("gp_json_read_${simple}(r, &${place});"); return; }
        if (type.shape is Nullable(base)) {
            open("if (!gp_json_at_null(r))");
            if (isValueOptional(type)) {
                read(base, place + ".value");
                emit("${place}.has = !r->failed;");
            } else { read(base, place); }
            close();
        } else { emit("${writer.names.reader(type)}(r, &${place});"); }
    }

    method writeReader(type: Type) {
        let names = writer.names;
        let s = type.symbol;
        if (s != null && s.isEnum() && !isJson(type)) {
            let cases = s.cases.map(c => "{${quotedC(c.name.text)}, ${byteLength(c.name.text)}}");
            headers.write("static const gp_json_name ${names.symbol(s)}_names[] = {${cases.join(", ")}};");
        }
        if (s != null) { for (let c in s.cases) { if (c.fields.length > 0 && !isJson(type)) { writeCaseReader(type, c); } } }
        if (isClass(type)) {
            openFunction("static void ${names.symbol(s!)}_fields_from_json(gp_json *r, ${typeOf(type)}self)");
            readFields(s!.fields, f => "${writer.view("self", s!, f.owner!)}->${names.field(f)}");
            closeFunction();
        }
        openFunction("static void ${names.reader(type)}(gp_json *r, ${typeOf(type)}*out)");
        match (type.shape) {
            Struct => {
                if (isJsonDate(type)) {
                    emit("int64_t part[7];");
                    emit("if (!gp_json_read_date(r, part)) return;");
                    for (let f in s!.fields) { emit("out->${names.field(f)} = part[${f.index}];"); }
                } else { readFields(s!.fields, f => "out->${names.field(f)}"); }
            }
            Class => {
                let name = names.symbol(s!);
                expect("{", "un objet { }");
                emit("${name} *self = gp_alloc(sizeof(${name}), &${name}_type);");
                emit("memset((char *)self + sizeof(gp_obj), 0, sizeof *self - sizeof(gp_obj));");
                emit("${name}_fields_from_json(r, self);");
                emit("if (r->failed) gp_abandon(self); else *out = self;");
            }
            Enum => { if (isJson(type)) { readAny(type); } else { readCase(type); } }
            List(element) => {
                expect("[", "un tableau [ ]");
                emit("gp_array *a = *out = gp_array_new(&${names.list(type)}_type, 0, sizeof(${typeOf(element)}));");
                emit("gp_json_step here;");
                emit("if (!gp_json_enter(r, &here)) return;");
                open("while (gp_json_next_item(r, &here))");
                emit("if (a->len == a->cap) gp_array_grow(a, sizeof(${typeOf(element)}));");
                emit("${typeOf(element)}*x = (${typeOf(element)}*)a->data + a->len++;");
                emit("memset(x, 0, sizeof *x);");
                read(element, "(*x)");
                close();
            }
            Fixed(element, size) => {
                expect("[", "un tableau de ${size} élément${if (size > 1) "s" else ""}");
                emit("int64_t n = 0, start = r->pos;");
                emit("gp_json_step here;");
                emit("if (!gp_json_enter(r, &here)) return;");
                open("for (; gp_json_next_item(r, &here); n++)");
                emit("if (n >= ${size}) { gp_json_skip(r); continue; }");
                read(element, "out->v[n]");
                close();
                emit("if (n != ${size}) gp_json_miscounted(r, start, ${size}, n);");
            }
            Map(value, key) => readEntries(type, key, value);
            else => {}
        }
        closeFunction();
    }

    method expect(sign: string, what: string) { emit("if (!gp_json_expect(r, '${sign}', ${quotedC(what)})) return;"); }

    // Les champs d'une struct, d'une classe ou d'un cas d'enum, dans un objet JSON.
    method readFields(fields: FieldSymbol[], placeOf: (FieldSymbol) => string) {
        let seen = fields.filter(isInJson);
        let count = seen.length;
        expect("{", "un objet { }");
        emit("gp_json_step here;");
        if (count > 0) {
            let names = seen.map(f => "{${quotedC(jsonName(f.decl))}, ${byteLength(jsonName(f.decl))}}");
            emit("static const gp_json_name names[] = {${names.join(", ")}};");
            emit("bool has[${count}] = {0};");
        }
        emit("if (!gp_json_enter(r, &here)) return;");
        open("while (gp_json_next_field(r, &here))");
        if (count == 0) { emit("gp_json_skip(r);"); }
        else {
            emit("switch (gp_json_field(r, &here, names, ${count})) {");
            for (let i, f in seen) {
                let place = placeOf(f);
                emit("case ${i}:");
                writer.out.indent();
                open("if (has[${i}])"); // écrit deux fois : le dernier compte
                writer.release(f.type, place);
                emit("memset(&${place}, 0, sizeof ${place});");
                close();
                emit("has[${i}] = true;");
                read(f.type, place);
                emit("break;");
                writer.out.unindent();
            }
            emit("default: gp_json_skip(r);");
            emit("}");
        }
        close();
        emit("if (r->failed) return;");
        for (let i, f in seen) {
            if (needsJson(f)) { emit("if (!has[${i}]) { gp_json_missing(r, &here, names[${i}].text, names[${i}].len); return; }"); }
        }
        // Les valeurs de départ, une fois que l'on sait qu'il ne manque rien.
        for (let f in fields) {
            let i = seen.indexOf(f);
            let start = if (i != null) "if (!has[${i}])" else "";
            if (f.decl.value != null) { readDefault(f, placeOf(f), start); }
            else if (i != null && isJson(f.type)) { emit("${start} ${placeOf(f)} = &${writer.names.symbol(f.type.symbol!)}_case_0;"); }
        }
    }

    method readDefault(f: FieldSymbol, place: string, start: string) {
        open(start);
        emit("${place} = ${writer.names.symbol(f.owner!)}_default_${f.index}();");
        if (writer.hasThrow && f.risk.isReal) { emit("if (gp_is_thrown) { r->failed = true; return; }"); }
        if (f.isWeak()) { // l'objet par défaut n'a pas d'autre propriétaire
            emit("void *x = ${place};");
            emit("gp_weak_retain(x);");
            emit("gp_release(x);");
        }
        close();
    }

    // {"Zoé": 12, "Luc": 9}
    method readEntries(type: Type, key: Type, value: Type) {
        let names = writer.names;
        let size = "sizeof(${typeOf(value)})";
        expect("{", "un objet { }");
        emit("gp_map *m = *out = gp_map_new(&${names.map(type)}_type);");
        emit("gp_json_step here;");
        emit("if (!gp_json_enter(r, &here)) return;");
        if (!isText(key)) { emit("char label[32];"); }
        open("while (gp_json_next_field(r, &here))");
        match (key.shape) {
            String => {
                emit("gp_string *k = gp_json_new_string(r->name, r->name_len);");
                emit("int64_t i = gp_map_slot_text(m, k, ${size});");
                emit("gp_release(k);");
                emit("here.name = m->keys[i].s->data;");
                emit("here.len = m->keys[i].s->len;");
            }
            Int, Char => {
                emit("${typeOf(key)}k;");
                emit("if (!gp_json_key_${if (isInt(key)) "int" else "char"}(r, &k)) return;");
            }
            else => {
                let isBool = key.symbol == null;
                let table = if (isBool) "gp_json_bools" else names.symbol(key.symbol!) + "_names";
                let count = if (isBool) 2 else key.symbol!.cases.length;
                if (!isBool) { names.reader(key); }
                emit("int k = gp_json_key_choice(r, ${table}, ${count}, ${quotedC(if (isBool) "true ou false" else choices(key))});");
                emit("if (k < 0) return;");
            }
        }
        if (!isText(key)) {
            emit("gp_json_label(r, &here, label, sizeof label);");
            emit("int64_t i = gp_map_slot_int(m, k, ${size});");
        }
        emit("${typeOf(value)}*x = &${writer.valueAt(type, "m", "i")};");
        writer.release(value, "(*x)"); // la même clé, écrite deux fois : la dernière compte
        emit("memset(x, 0, sizeof *x);");
        read(value, "(*x)");
        close();
    }

    // "Nord", ou {"Rond": {"rayon": 2}} pour un cas qui transporte des données.
    method readCase(type: Type) {
        let s = type.symbol!;
        let name = writer.names.symbol(s);
        let expected = quotedC(choices(type));
        let count = s.cases.length;
        if (!s.hasData) {
            emit("int i = gp_json_choice(r, ${name}_names, ${count}, ${expected});");
            emit("if (i >= 0) *out = i;");
            return;
        }
        emit("bool is_text = gp_json_peek(r) == '\"';");
        emit("int64_t start = r->pos;");
        open("if (is_text)");
        emit("switch (gp_json_choice(r, ${name}_names, ${count}, ${expected})) {");
        for (let c in s.cases) { if (c.fields.length == 0) { emit("case ${c.index}: *out = &${name}_case_${c.index}; return;"); } }
        emit("default: gp_json_refuse(r, start, ${expected}); return;");
        emit("}");
        close();
        emit("gp_json_step here;");
        emit("if (!gp_json_expect(r, '{', ${expected}) || !gp_json_enter(r, &here)) return;");
        emit("if (!gp_json_next_field(r, &here)) { gp_json_refuse(r, start, ${expected}); return; }");
        emit("${name} *self;");
        emit("switch (gp_json_field(r, &here, ${name}_names, ${count})) {");
        for (let c in s.cases) {
            if (c.fields.length == 0) { continue; }
            emit("case ${c.index}:");
            writer.out.indent();
            newCase(name, "${c.index}");
            emit("${name}_case_${c.index}_from_json(r, self);");
            emit("break;");
            writer.out.unindent();
        }
        emit("default: gp_json_wrong_case(r, &here, ${expected}); return;");
        emit("}");
        emit("if (gp_json_next_field(r, &here)) gp_json_wrong(r, r->pos, \"un seul cas est attendu ici\");");
    }

    method newCase(name: string, index: string) {
        emit("self = gp_alloc(sizeof(${name}), &${name}_type);");
        emit("self->tag = ${index};");
        emit("memset(&self->u, 0, sizeof self->u);");
        emit("*out = self;");
    }

    method writeCaseReader(type: Type, c: CaseSymbol) {
        let name = writer.names.symbol(type.symbol!);
        openFunction("static void ${name}_case_${c.index}_from_json(gp_json *r, ${name} *self)");
        readFields(c.fields, f => "self->u.c${c.index}.${writer.names.field(f)}");
        closeFunction();
    }

    // Les cas de cet enum, tels qu'ils s'écrivent en JSON : "Vide" ou {"Rond": { }}.
    method(string) choices(type: Type) {
        let cases = type.symbol!.cases;
        let all = cases.slice(0, min(cases.length, MAX_CHOICES))
            .map(c => if (c.fields.length > 0) "{\"${c.name.text}\": { }}" else "\"${c.name.text}\"");
        if (cases.length > MAX_CHOICES) { return "${all.join(", ")}..."; }
        let last = all.pop();
        return if (all.length > 0) "${all.join(", ")} ou ${last}" else last;
    }

    // N'importe quelle valeur, dans un Json : ses cas sont ceux que donne gp_json_kind, dans le même ordre.
    method readAny(type: Type) {
        let s = type.symbol!;
        let name = writer.names.symbol(s);
        emit("int kind = gp_json_kind(r);");
        emit("if (kind < 0) return;");
        emit("if (kind == GP_JSON_NULL) { *out = &${name}_case_0; return; }");
        emit("${name} *self;");
        newCase(name, "kind");
        emit("switch (kind) {");
        for (let c in s.cases) {
            if (c.fields.length == 0) { continue; }
            emit("case ${c.index}:");
            writer.out.indent();
            read(c.fields[0].type, "self->u.c${c.index}.${writer.names.field(c.fields[0])}");
            emit("break;");
            writer.out.unindent();
        }
        emit("}");
    }

    // --- Écriture ---

    // Écrit de quoi ajouter cette valeur au texte ; `value` désigne une variable, un champ ou un élément.
    method write(type: Type, value: string) { write(type, value, false); }

    method write(type: Type, value: string, isKept: bool) {
        match (type.shape) {
            Int, Bool => emit("gp_text_part(&o->text, ${writer.names.part(type)}(${value}));");
            Float, Double => emit("gp_json_write_real(o, ${value}, ${writer.names.part(type)}(${value}), ${isKept});");
            String => emit("gp_json_write_string(o, ${value});");
            Char => emit("gp_json_write_part(o, gp_part_char(${value}));");
            Nullable(base) => {
                let isOptional = isValueOptional(type);
                open("if (${value}${if (isOptional) ".has" else ""})");
                write(base, if (isOptional) value + ".value" else value);
                writer.out.unindent();
                emit("} else {");
                writer.out.indent();
                addNull();
                close();
            }
            else => {
                let s = type.symbol;
                if (s != null && s.isEnum() && !s.hasData) { emit("gp_json_write_part(o, ${writer.names.part(type)}(${value}));"); }
                else { emit("${writer.names.jsonWriter(type)}(o, ${if (isInPlace(type)) "&" else ""}${value});"); }
            }
        }
    }

    method addNull() { emit("gp_text_add(&o->text, \"null\", 4);"); }

    // Une struct ou un T[3] peut être très grand : son adresse suffit.
    method(bool) isInPlace(type: Type) { return match (type.shape) { Struct, Fixed => true; else => false; }; }

    method writeWriter(type: Type) {
        let names = writer.names;
        let s = type.symbol;
        openFunction("static void ${names.jsonWriter(type)}(gp_json_out *o, ${typeOf(type)}${if (isInPlace(type)) "*" else ""}v)");
        match (type.shape) {
            Struct => {
                if (isJsonDate(type)) { emit("gp_json_write_date(o, (int64_t[]){${s!.fields.map(f => "v->" + names.field(f)).join(", ")}});"); }
                else { writeFields(s!.fields, f => "v->${names.field(f)}"); }
            }
            Class, Interface => writeObject(s!);
            Enum => writeCase(type);
            List(element) => writeElements(element, "v->len", "((${typeOf(element)}*)v->data)[i]");
            Fixed(element, size) => writeElements(element, "${size}", "v->v[i]");
            Map(value, key) => writeEntries(type, key, value);
            else => {}
        }
        closeFunction();
    }

    method writeFields(fields: FieldSymbol[], placeOf: (FieldSymbol) => string) {
        begin("here", "{");
        for (let f in fields) {
            if (!isInJson(f)) { continue; }
            let name = jsonName(f.decl);
            emit("gp_json_member(o, &here, ${quotedC(name)}, ${byteLength(name)});");
            write(f.type, placeOf(f));
        }
        end("here", "}");
    }

    method begin(step: string, sign: string) {
        emit("gp_json_step ${step};");
        emit("if (!gp_json_begin(o, &${step}, \"${sign}\")) return;");
    }

    method end(step: string, sign: string) { emit("gp_json_end(o, &${step}, \"${sign}\");"); }

    // Un objet s'écrit avec les champs de sa classe, même s'il est vu à travers une classe parente ou une interface.
    method writeObject(s: TypeSymbol) {
        let names = writer.names;
        if (s.isClass() && !s.isInFamily()) { writeFields(s.fields, f => "v->${names.field(f)}"); return; }
        emit("switch (((gp_obj *)v)->type->number) {");
        for (let c in writer.classesOf(s)) {
            // Seule une classe générique, demandée tardivement, peut encore contenir une fonction : le compilateur a vérifié les autres.
            if (whyNotJson(c.type, false, [], []) != null) { continue; }
            open("case ${c.number}:");
            emit("${names.type(c.type)}self = (void *)v;");
            writeFields(c.fields, f => "${writer.view("self", c, f.owner!)}->${names.field(f)}");
            emit("break;");
            close();
        }
        emit("}");
    }

    method writeCase(type: Type) {
        let isAny = isJson(type);
        emit("switch (v->tag) {");
        for (let c in type.symbol!.cases) {
            let name = "${quotedC(c.name.text)}, ${byteLength(c.name.text)}";
            let place = (f: FieldSymbol) => "v->u.c${c.index}.${writer.names.field(f)}";
            open("case ${c.index}:");
            if (isAny) {
                if (c.fields.length == 0) { addNull(); } else { write(c.fields[0].type, place(c.fields[0]), true); }
            } else if (c.fields.length == 0) {
                emit("gp_json_write_text(o, ${name});");
            } else {
                begin("outer", "{");
                emit("gp_json_member(o, &outer, ${name});");
                writeFields(c.fields, place);
                end("outer", "}");
            }
            emit("break;");
            close();
        }
        emit("}");
    }

    method writeElements(element: Type, count: string, item: string) {
        begin("here", "[");
        open("for (int64_t i = 0; i < ${count} && !o->failed; i++)");
        emit("gp_json_item(o, &here);");
        write(element, item);
        close();
        end("here", "]");
    }

    method writeEntries(type: Type, key: Type, value: Type) {
        begin("here", "{");
        open("for (int64_t i = 0; i < v->used && !o->failed; i++)");
        emit("if (!v->hashes[i]) continue; // entrée supprimée");
        emit("gp_part k = ${writer.names.part(key)}(${writer.keyAt(type, "v", "i")});");
        emit("gp_json_member(o, &here, k.text ? k.text : k.buf, k.len);");
        write(value, writer.valueAt(type, "v", "i"));
        close();
        end("here", "}");
    }
}
