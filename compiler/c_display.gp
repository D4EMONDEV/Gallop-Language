// Écrit les fonctions C qui donnent le texte d'une struct, d'un enum, d'un tableau ou d'un dictionnaire, pour println,
// "${...}" et string(...). Seuls les types que le programme affiche en ont besoin.
//
// La valeur reçue reste en vie pendant tout l'affichage. Mais un « toString » du programme peut changer le contenu d'un
// tableau ou d'un dictionnaire en cours d'affichage : chaque élément est alors retenu le temps d'être affiché.
import c_copy;
import c_names;
import c_output;
import c_writer;
import type;

class DisplayWriter {
    let writer: Writer;
    let headers: Output = Output { };   // un type peut se contenir : toutes les fonctions sont annoncées d'abord
    var pending: string = "";           // texte fixe, pas encore écrit

    method(string) run() {
        let before = writer.out;
        let bodies = Output { };
        writer.out = bodies;
        for (let type in writer.names.thrown) { writeError(type); }
        for (let type in writer.names.shown) { writeType(type); }   // cette liste s'allonge en route
        writer.out = before;
        return headers.text() + bodies.text();
    }

    method emit(line: string) {
        if (pending != "") {
            writer.emit("gp_text_add(b, ${quotedC(pending)}, ${byteLength(pending)});");
            pending = "";
        }
        writer.emit(line);
    }

    method add(text: string) { pending += text; }

    method open(line: string) {
        emit(line);
        writer.out.indent();
    }

    method close(line: string) {
        if (pending != "") { emit(""); }
        writer.out.unindent();
        writer.emit(line);
    }

    // L'objet qui transporte une erreur lancée : voir gp_error, dans le runtime.
    method writeError(type: Type) {
        let name = writer.names.error(type);
        let value = writer.names.type(type);
        writer.infos.push(name);
        headers.write("typedef struct { gp_error base; ${value}value; } ${name};");
        headers.write("static gp_type ${name}_type;");
        if (hasRefs(type)) {
            open("static void ${name}_drop(void *object) {");
            emit("${name} *e = object;");
            writer.release(type, "e->value");
            close("}");
        }
        open("static void ${name}_show(gp_text *b, void *object) {");
        emit("${value}v = ((${name} *)object)->value;");
        writeValue(type, "v");
        close("}");
        let copies = CopyWriter { writer: writer };
        if (writer.hasTasks) {
            copies.open("static void ${name}_remap(gp_copier *c, void *object)");
            copies.remap(type, "((${name} *)object)->value", false);
            copies.close();
        }
        writer.emit("static gp_type ${name}_type = {${quotedC(typeName(type))}, ${if (hasRefs(type)) "${name}_drop" else "NULL"}, "
            + "0, .show = ${name}_show${copies.describe(name, "${name}_remap")}};\n");
    }

    method writeType(type: Type) {
        let header = "static void ${writer.names.show(type)}(gp_text *b, ${writer.names.type(type)}v)";
        headers.write(header + ";");
        open(header + " {");
        match (type.shape) {
            Struct => writeFields(type.symbol!);
            Enum => writeCases(type);
            List(element) => writeElements(element, "v->len", "((${writer.names.type(element)}*)v->data)[i]", true);
            Fixed(element, size) => writeElements(element, "${size}", "v.v[i]", false);
            Map(value, key) => writeEntries(type, key, value);
            else => {}
        }
        close("}\n");
    }

    // Écrit de quoi ajouter cette valeur au texte `b`. Contrairement à println, un texte y garde ses guillemets.
    method writeValue(type: Type, value: string) {
        let symbol = type.symbol;
        if (symbol != null && hasText(symbol)) {
            // Après une erreur, plus aucun code du programme ne s'exécute : ce texte ne servira pas.
            let isRisky = textMethod(symbol)!.risk.isReal;
            emit("${if (isRisky) "if (!gp_is_thrown) " else ""}gp_text_release(b, ${writer.textCall(type, value)});");
            return;
        }
        match (type.shape) {
            String => emit("gp_text_string(b, ${value});");
            Char => emit("gp_text_char(b, ${value});");
            Nullable(base) => {
                let isOptional = isValueOptional(type);
                open("if (${value}${if (isOptional) ".has" else ""}) {");
                writeValue(base, if (isOptional) value + ".value" else value);
                close("} else {");
                writer.out.indent();
                add("null");
                close("}");
            }
            else => {
                if (hasContent(type)) { emit("${writer.names.show(type)}(b, ${value});"); }
                else { emit("gp_text_part(b, ${writer.names.part(type)}(${value}));"); }
            }
        }
    }

    // Point { x: 1, y: 2 }. Les champs « private » ne se voient pas : « ... » dit qu'il y en a.
    method writeFields(s: TypeSymbol) {
        add(s.name() + " {");
        let seen = s.fields.filter(f => !f.decl.isPrivate);
        for (let i, f in seen) {
            add("${if (i > 0) "," else ""} ${f.decl.name.text}: ");
            writeValue(f.type, "v.${writer.names.field(f)}");
        }
        if (seen.length < s.fields.length) { add("${if (seen.length > 0) "," else ""} ..."); }
        add(" }");
    }

    // Rond(2.0). Si la dernière donnée est du même enum, comme la suite d'une liste, elle est écrite par un tour de boucle
    // et non par un appel, qui remplirait la pile.
    method writeCases(type: Type) {
        let cases = type.symbol!.cases;
        let isLoop = cases.any(c => isNested(c, type));
        if (isLoop) {
            emit("int64_t depth = 0;");
            open("for (;;) {");
            if (cases.any(c => isNested(c, type) && c.fields.last().type != type)) {
                open("if (!v) {");
                add("null");
                emit("break;");
                close("}");
            }
        }
        emit("switch (v->tag) {");
        for (let c in cases) {
            open("case ${c.index}:");
            add(c.name.text);
            for (let i, f in c.fields) {
                add(if (i == 0) "(" else ", ");
                let value = "v->u.c${c.index}.${writer.names.field(f)}";
                if (i < c.fields.length - 1 || !isNested(c, type)) { writeValue(f.type, value); continue; }
                emit("v = ${value};");
                emit("depth++;");
                emit("continue;");
            }
            if (!isNested(c, type)) {
                if (c.fields.length > 0) { add(")"); }
                emit("break;");
            }
            writer.out.unindent();
        }
        emit("}");
        if (isLoop) {
            emit("break;");
            close("}");
            emit("while (depth-- > 0) gp_text_add(b, \")\", 1);");
        }
    }

    // La dernière donnée de ce cas est-elle du même enum ?
    method(bool) isNested(c: CaseSymbol, type: Type) {
        let count = c.fields.length;
        return count > 0 && underlying(c.fields[count - 1].type) == type && !hasText(type.symbol!);
    }

    // [1, 2, 3], ou [...] pour un tableau qui se contient lui-même.
    method writeElements(element: Type, count: string, item: string, isShared: bool) {
        let isGuarded = isShared && (hasContent(underlying(element)) || runsText(element, []));
        if (isGuarded) { writeGuard(); }
        add("[");
        open("for (int64_t i = 0; i < ${count}; i++) {");
        emit("if (i) gp_text_add(b, \", \", 2);");
        emit("${writer.names.type(element)}x = ${item};");
        let isKept = isShared && runsText(element, []);
        if (isKept) { writer.retain(element, "x"); }
        writeValue(element, "x");
        if (isKept) { release(element, "x"); }
        close("}");
        add("]");
        if (isGuarded) { emit("gp_show_leave(&here);"); }
    }

    // ["Zoé": 12, "Luc": 9]
    method writeEntries(type: Type, key: Type, value: Type) {
        writeGuard();
        emit("v->walkers++;");
        emit("int64_t n = 0;");
        add("[");
        open("for (int64_t i = 0; i < v->used; i++) {");
        emit("if (!v->hashes[i]) continue; // entrée supprimée");
        emit("if (n++) gp_text_add(b, \", \", 2);");
        emit("${writer.names.type(key)}k = ${writer.keyAt(type, "v", "i")};");
        emit("${writer.names.type(value)}x = ${writer.valueAt(type, "v", "i")};");
        let isKept = runsText(type, []);
        if (isKept) {
            writer.retain(key, "k");
            writer.retain(value, "x");
        }
        writeValue(key, "k");
        add(": ");
        writeValue(value, "x");
        if (isKept) {
            release(key, "k");
            release(value, "x");
        }
        close("}");
        add("]");
        emit("v->walkers--;");
        emit("gp_show_leave(&here);");
    }

    method writeGuard() {
        emit("gp_shown here;");
        open("if (!gp_show_enter(&here, v)) {");
        add("[...]");
        emit("return;");
        close("}");
    }

    method release(type: Type, name: string) {
        if (pending != "") { emit(""); }
        writer.release(type, name);
    }
}
