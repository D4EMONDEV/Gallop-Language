// Écrit les fonctions C qui comparent deux valeurs avec « == », et celles qui cherchent une struct parmi les clés d'un
// dictionnaire. Seuls les types que le programme compare en ont besoin.
import c_names;
import c_output;
import c_writer;
import type;

class EqualityWriter {
    let writer: Writer;
    let names: Names;
    let headers: Output = Output { };   // une struct peut contenir un enum qui la contient : toutes sont annoncées d'abord
    let bodies: Output = Output { };

    method(string) run() {
        var keys = 0;
        var hashed = 0;
        var compared = 0;
        while (keys < names.keys.length || hashed < names.hashed.length || compared < names.compared.length) {
            for (; keys < names.keys.length; keys++) { writeKey(names.keys[keys]); }    // ces listes s'allongent en route
            for (; hashed < names.hashed.length; hashed++) { writeHash(names.hashed[hashed]); }
            for (; compared < names.compared.length; compared++) { writeEqual(names.compared[compared]); }
        }
        return headers.text() + bodies.text();
    }

    method emit(line: string) { bodies.write(line); }

    method open(header: string) {
        headers.write(header + ";");
        emit(header + " {");
        bodies.indent();
    }

    method close(end: string) {
        bodies.unindent();
        emit(end);
    }

    // --- Comparer ---

    method writeEqual(type: Type) {
        let c = names.type(type);
        open("static bool ${names.composite(type)}_eq(${c}a, ${c}b)");
        let size = sizeOf(type);
        if (isEnum(type)) { writeEqualCases(type); }
        else if (isList(type)) { writeEqualElements(type); }
        else if (isMap(type)) { writeEqualEntries(type); }
        else if (size != null) {
            emit("for (int64_t i = 0; i < ${size}; i++) {");
            writeTest(elementOf(type), "a.v[i]", "b.v[i]");
            emit("}");
            emit("return true;");
        } else {
            for (let f in type.symbol!.fields) { writeTest(f.type, "a.${names.field(f)}", "b.${names.field(f)}"); }
            emit("return true;");
        }
        close("}\n");
    }

    method writeTest(type: Type, a: string, b: string) { emit("if (!${names.equal(type, a, b)}) return false;"); }

    // Un enum qui transporte des données est un pointeur, et peut se contenir. L'une de ces données, la suite d'une liste
    // par exemple, est alors comparée après les autres par un tour de boucle, et non par un appel qui remplirait la pile.
    method writeEqualCases(type: Type) {
        let cases = type.symbol!.cases.filter(c => c.fields.length > 0);
        emit("for (;;) {");
        bodies.indent();
        if (cases.any(c => (nextIn(c, type)?.type ?? type) != type)) { emit("if (!a || !b) return a == b;"); }
        if (!holdsDecimal(type, [])) { emit("if (a == b) return true;"); }  // nan != nan, même dans la même valeur
        emit("if (a->tag != b->tag) return false;");
        emit("switch (a->tag) {");
        for (let c in cases) {
            emit("case ${c.index}:");
            bodies.indent();
            let next = nextIn(c, type);
            for (let f in c.fields) { if (f != next) { writeTest(f.type, dataOf("a", c, f), dataOf("b", c, f)); } }
            if (next != null) {
                emit("a = ${dataOf("a", c, next)};");
                emit("b = ${dataOf("b", c, next)};");
                emit("continue;");
            } else {
                emit("return true;");
            }
            bodies.unindent();
        }
        emit("default: return true;");
        emit("}");
        bodies.unindent();
        emit("}");
    }

    // La dernière donnée de ce cas qui est du même enum, ou null.
    method(FieldSymbol?) nextIn(c: CaseSymbol, type: Type) {
        var next: FieldSymbol? = null;
        for (let f in c.fields) { if (underlying(f.type) == type) { next = f; } }
        return next;
    }

    method(string) dataOf(value: string, c: CaseSymbol, f: FieldSymbol) {
        return "${value}->u.c${c.index}.${names.field(f)}";
    }

    // Deux tableaux : les mêmes éléments, dans le même ordre.
    method writeEqualElements(type: Type) {
        let element = elementOf(type);
        let c = names.type(element);
        openContent(type);
        emit("for (int64_t i = 0; same && i < a->len; i++) {");
        emit("    same = ${names.equal(element, "((${c}*)a->data)[i]", "((${c}*)b->data)[i]")};");
        emit("}");
        closeContent(type);
    }

    // Deux dictionnaires : les mêmes clés avec les mêmes valeurs, dans n'importe quel ordre.
    method writeEqualEntries(type: Type) {
        openContent(type);
        emit("for (int64_t i = 0; same && i < a->used; i++) {");
        bodies.indent();
        emit("if (!a->hashes[i]) continue; // entrée supprimée");
        emit("int64_t j = ${names.keyFunction(keyOf(type), "find")}(b, ${writer.keyAt(type, "a", "i")});");
        emit("same = j >= 0 && ${names.equal(elementOf(type), writer.valueAt(type, "a", "i"), writer.valueAt(type, "b", "j"))};");
        bodies.unindent();
        emit("}");
        closeContent(type);
    }

    // Un tableau qui se contient lui-même serait comparé sans fin : le runtime retient alors les paires déjà rencontrées.
    method(bool) isLoop(type: Type) { return mayHold(elementOf(type), type, []); }

    method openContent(type: Type) {
        if (!holdsDecimal(type, [])) { emit("if (a == b) return true;"); }
        emit("if (a->len != b->len) return false;");
        if (isLoop(type)) { emit("if (!gp_compare_enter(a, b)) return true;"); }
        emit("bool same = true;");
    }

    method closeContent(type: Type) {
        if (isLoop(type)) { emit("gp_compare_leave();"); }
        emit("return same;");
    }

    // --- Clés ---

    method writeHash(type: Type) {
        open("static uint64_t ${names.composite(type)}_hash(${names.type(type)}v)");
        emit("uint64_t h = 0;");
        for (let f in type.symbol!.fields) { emit("h = gp_hash_mix(h, ${names.hash(f.type, "v.${names.field(f)}")});"); }
        emit("return h;");
        close("}\n");
    }

    method writeKey(type: Type) {
        let name = names.composite(type);
        let c = names.type(type);
        emit("static bool ${name}_same(const void *a, const void *b) { return "
            + "${names.equal(type, "*(const ${c}*)a", "*(const ${c}*)b")}; }");
        open("static int64_t ${name}_find(const gp_map *m, ${c}k)");
        emit("return m->len ? gp_map_search_struct(m, &k, gp_hash_end(${names.hash(type, "k")}), ${name}_same) : -1;");
        close("}");
        open("static int64_t ${name}_slot(gp_map *m, ${c}k, size_t elem)");
        emit("uint32_t h = gp_hash_end(${names.hash(type, "k")});");
        emit("int64_t e = gp_map_search_struct(m, &k, h, ${name}_same);");
        emit("if (e >= 0) return e;");
        if (hasRefs(type)) { emit("${name}_retain(k);"); }
        emit("e = gp_map_enter(m, h, elem);");
        emit("((${c}*)m->keys)[e] = k;");
        emit("return e;");
        close("}\n");
    }
}
