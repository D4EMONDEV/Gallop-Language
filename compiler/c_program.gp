// Traduit le programme entier en C : types, méthodes, puis main.
import c_lambdas;
import c_names;
import c_output;
import c_statements;
import c_writer;
import declarations;
import display;
import modules;
import type;
import typed;

class ProgramWriter {
    let program: Declarations;
    let typed: TypedProgram;
    let isLeakCheck: bool;      // signale à la fin les objets jamais libérés
    let writer: Writer;
    let files: SourceFile[];    // un par fichier du programme

    constructor(program: Declarations, typed: TypedProgram, isDebug: bool, isLeakCheck: bool) {
        this.program = program;
        this.typed = typed;
        this.isLeakCheck = isLeakCheck;
        files = program.modules.map(m => SourceFile { path: m.source.path, places: Places(m.source.text) });
        writer = Writer { isDebug: isDebug, here: files[0] };
    }

    method emit(line: string) { writer.emit(line); }
    method(string) typeOf(type: Type) { return writer.names.type(type); }
    method indent() { writer.out.indent(); }
    method unindent() { writer.out.unindent(); }

    // Le programme C, précédé de `runtime`, le contenu de runtime/gallop_rt.h.
    method(string) run(runtime: string) {
        let types = writer.out;
        for (let t in typed.types) {
            let name = writer.names.symbol(t.symbol);
            if (isPlainEnum(t.symbol)) { writePlainEnum(t.symbol, name); }
            else { emit("typedef struct ${name} ${name};"); }
        }
        let others = typed.types.filter(t => !isPlainEnum(t.symbol));
        for (let t in others) { writeType(t.symbol); }
        for (let t in others) { writeReferences(t.symbol); }
        for (let t in typed.types) { declareMembers(t); }
        for (let m in typed.methods) { emit("${header(m)};"); }

        // Les littéraux, les types T[] et les fonctions x => ... découverts en écrivant les méthodes doivent les
        // précéder.
        let methods = Output { };
        writer.out = methods;
        for (let t in typed.types) { writeMembers(t); }
        for (let m in typed.methods) { writeMethod(m, null); }
        writeMain();

        let collections = Output { };
        writer.out = collections;
        for (let type in writer.names.lists) { writeListType(type); }
        for (let type in writer.names.maps) { writeMapType(type); }

        return [
            "// Généré par Gallop 0.1.0. À compiler avec : cc -O2 -fwrapv -w fichier.c -lm\n",
            if (isLeakCheck) "#define GP_LEAK_CHECK\n" else "",
            runtime,
            "\n// ===== Programme =====\n\n",
            types.text(),
            "\n",
            collections.text(),
            writer.literals.text(),
            writer.lambdaTypes.text(),
            "\n",
            writer.lambdaBodies.text(),
            methods.text(),
        ].join("");
    }

    // Les enums sans données sont déclarés en premier : une struct peut en contenir.
    method(bool) isPlainEnum(s: TypeSymbol) { return s.isEnum() && !s.hasData; }

    // --- Types ---

    method writePlainEnum(s: TypeSymbol, name: string) {
        emit("typedef int32_t ${name};");
        emit("typedef struct { bool has; ${name} value; } ${writer.names.optional(s.type)};");
        emit("static gp_part ${name}_part(${name} v) {");
        indent();
        emit("switch (v) {");
        for (let c in s.cases) {
            let label = if (c.index == s.cases.length - 1) "default" else "case ${c.index}";
            emit("${label}: return gp_part_text(${quotedC(c.name.text)}, ${byteLength(c.name.text)});");
        }
        emit("}");
        unindent();
        emit("}\n");
    }

    method writeFields(fields: FieldSymbol[]) {
        for (let f in fields) { emit("${typeOf(f.type)}${writer.names.field(f)};"); }
    }

    method writeType(s: TypeSymbol) {
        let name = writer.names.symbol(s);
        emit("struct ${name} {");
        indent();
        if (s.isEnum()) {
            emit("gp_obj head;");
            emit("int32_t tag;");
            emit("union {");
            indent();
            for (let c in s.cases.filter(c => c.fields.length > 0)) {
                emit("struct {");
                indent();
                writeFields(c.fields);
                unindent();
                emit("} c${c.index};");
            }
            unindent();
            emit("} u;");
        } else {
            if (s.isClass()) { emit("gp_obj head;"); }
            else if (s.fields.length == 0) { emit("char empty;"); } // le C n'a pas de struct vide
            writeFields(s.fields);
        }
        unindent();
        emit("};\n");
        if (s.isClass() || s.isEnum()) { return; }
        emit("typedef struct { bool has; ${name} value; } ${writer.names.optional(s.type)};\n");
    }

    // Les fonctions qui retiennent ou relâchent les références contenues dans un type.
    method writeReferences(s: TypeSymbol) {
        let name = writer.names.symbol(s);
        if (!s.isClass() && !s.isEnum()) {
            if (!s.hasRefs) { return; }
            openFunction("static inline void ${name}_retain(${name} v)");
            for (let f in s.fields) { writer.retain(f.type, "v.${writer.names.field(f)}"); }
            closeFunction("}\n");
            openFunction("static inline void ${name}_release(${name} v)");
            for (let f in s.fields) { writer.release(f.type, "v.${writer.names.field(f)}"); }
            closeFunction("}\n");
            return;
        }
        if (s.hasRefs) {
            openFunction("static void ${name}_drop(void *object)");
            emit("${name} *self = object;");
            if (s.isEnum()) { writeCasesDrop(s); }
            else { for (let f in s.fields) { writer.release(f.type, "self->${writer.names.field(f)}", f.isWeak()); } }
            closeFunction("}");
        }
        let drop = if (s.hasRefs) "${name}_drop" else "NULL";
        emit("static gp_type ${name}_type = {${quotedC(typeName(s.type))}, ${drop}, 0};${if (s.isClass()) "\n" else ""}");
        for (let c in s.cases.filter(c => c.fields.length == 0)) {
            emit("static ${name} ${name}_case_${c.index} = {{GP_IMMORTAL, 1, &${name}_type}, ${c.index}};");
        }
    }

    method writeCasesDrop(s: TypeSymbol) {
        emit("switch (self->tag) {");
        for (let c in s.cases) {
            emit("case ${c.index}:");
            indent();
            for (let f in c.fields) { writer.release(f.type, "self->u.c${c.index}.${writer.names.field(f)}"); }
            emit("break;");
            unindent();
        }
        emit("}");
    }

    method openFunction(header: string) {
        emit("${header} {");
        indent();
    }

    method closeFunction(end: string) {
        unindent();
        emit(end);
    }

    // Applique une action à chaque élément, s'il peut contenir des références.
    method forEachItem(type: Type, action: (string) => void) {
        if (!hasRefs(type)) { return; }
        emit("for (int64_t i = 0; i < a->len; i++) {");
        indent();
        action("((${typeOf(type)}*)a->data)[i]");
        unindent();
        emit("}");
    }

    method writeListType(type: Type) {
        let name = writer.names.list(type);
        let element = elementOf(type);
        openFunction("static void ${name}_drop(void *object)");
        emit("gp_array *a = object;");
        forEachItem(element, item => writer.release(element, item));
        emit("free(a->data);");
        closeFunction("}");
        emit("static gp_type ${name}_type = {${quotedC(typeName(type))}, ${name}_drop, 0};");
        openFunction("static gp_array *${name}_copy(const gp_array *source)");
        emit("gp_array *a = gp_array_clone(source, sizeof(${typeOf(element)}));");
        forEachItem(element, item => writer.retain(element, item));
        emit("return a;");
        closeFunction("}\n");
    }

    method writeMapType(type: Type) {
        let name = writer.names.map(type);
        openFunction("static void ${name}_drop(void *object)");
        emit("gp_map *m = object;");
        forEachEntry(type, (t, item) => writer.release(t, item));
        emit("gp_map_free(m);");
        closeFunction("}");
        emit("static gp_type ${name}_type = {${quotedC(typeName(type))}, ${name}_drop, 0};");
        openFunction("static gp_map *${name}_copy(const gp_map *source)");
        emit("gp_map *m = gp_map_clone(source, sizeof(${typeOf(elementOf(type))}));");
        forEachEntry(type, (t, item) => writer.retain(t, item));
        emit("return m;");
        closeFunction("}");
    }

    // Applique une action à chaque clé, puis à sa valeur, si elles peuvent contenir des références.
    method forEachEntry(type: Type, action: (Type, string) => void) {
        if (!hasRefs(keyOf(type)) && !hasRefs(elementOf(type))) { return; }
        emit("for (int64_t i = 0; i < m->used; i++) {");
        indent();
        emit("if (!m->hashes[i]) continue;");
        action(keyOf(type), writer.keyAt(type, "m", "i"));
        action(elementOf(type), writer.valueAt(type, "m", "i"));
        unindent();
        emit("}");
    }

    // --- Méthodes ---

    method(string) header(m: TypedMethod) {
        let symbol = m.symbol;
        let owner = symbol.owner;
        let start = "static ${typeOf(symbol.result)}${writer.names.function(symbol)}(";
        let params: string[] = [];
        if (owner != null && !symbol.decl.isConstructor) { params.push("${writer.names.symbol(owner)} *self"); }
        for (let x in m.params) { params.push(typeOf(x.type) + writer.names.variable(x)); }
        return start + (if (params.length > 0) params.join(", ") else "void") + ")";
    }

    method(string) defaultHeader(s: TypeSymbol, f: FieldSymbol) {
        return "static ${typeOf(f.type)}${writer.names.symbol(s)}_default_${f.index}(void)";
    }

    method declareMembers(t: TypedType) {
        for (let f in t.symbol.fields) { if (f.decl.value != null) { emit("${defaultHeader(t.symbol, f)};"); } }
        for (let m in t.constructors) { emit("${header(m)};"); }
        for (let m in t.methods) { emit("${header(m)};"); }
    }

    method writeMembers(t: TypedType) {
        writer.here = files[t.symbol.module.rank];
        for (let f in t.symbol.fields) {
            let value = t.defaults[f.index];
            if (value != null) { writeDefault(t.symbol, f, value); }
        }
        for (let m in t.constructors) { writeMethod(m, t.symbol); }
        for (let m in t.methods) { writeMethod(m, t.symbol); }
    }

    // La fonction qui calcule la valeur par défaut d'un champ.
    method writeDefault(s: TypeSymbol, f: FieldSymbol, value: Value) {
        openFunction(defaultHeader(s, f));
        let text = writer.writeOwned(value);
        let t = writer.newTemp();
        emit("${typeOf(f.type)}${t} = ${text};");
        writer.releaseTemps(0);
        emit("return ${t};");
        closeFunction("}\n");
    }

    method writeMethod(m: TypedMethod, owner: TypeSymbol?) {
        let isConstructor = m.symbol.decl.isConstructor;
        writer.here = files[m.symbol.module.rank];
        writer.inConstructor = isConstructor;
        writer.owner = owner;
        emit("${header(m)} {");
        if (isConstructor && owner != null) { writeNewObject(owner); }
        let ends = StatementWriter { writer: writer }.writeBlock(m.body);
        if (isConstructor && !ends) { emit("    return self;"); }
        emit("}\n");
        writer.inConstructor = false;
    }

    // Les champs partent de zéro, ce que les affectations peuvent relâcher sans risque ; la vérification garantit
    // qu'aucun n'est lu avant d'avoir sa vraie valeur.
    method writeNewObject(owner: TypeSymbol) {
        let type = writer.names.symbol(owner);
        indent();
        emit("${type} *self = gp_alloc(sizeof(${type}), &${type}_type);");
        emit("memset((char *)self + sizeof(gp_obj), 0, sizeof(${type}) - sizeof(gp_obj));");
        for (let f in owner.fields) {
            if (f.decl.value == null) { continue; }
            let value = writer.writeDefault(owner, f);
            emit("self->${writer.names.field(f)} = ${value};");
        }
        unindent();
    }

    method writeMain() {
        let main = program.main;
        if (main == null) { return; }
        let takesArgs = main.params.length > 0;
        let args = if (takesArgs) "args" else "";
        openFunction("int main(${if (takesArgs) "int argc, char **argv" else "void"})");
        if (takesArgs) { emit("gp_array *args = gp_program_args(argc, argv, &${writer.names.list(main.params[0])}_type);"); }
        let call = "${writer.names.function(main)}(${args});";
        emit(if (isInt(main.result)) "int code = (int)${call}" else call);
        if (takesArgs) { emit("gp_release(args);"); }
        if (isLeakCheck) { writeLeakReport(); }
        emit("return ${if (isInt(main.result)) "code" else "0"};");
        closeFunction("}");
    }

    method writeLeakReport() {
        let names = writer.names;
        let types = ["gp_type_string"];
        for (let t in typed.types) {
            if (t.symbol.isClass() || t.symbol.hasData) { types.push("${names.symbol(t.symbol)}_type"); }
        }
        for (let type in names.lists) { types.push("${names.list(type)}_type"); }
        for (let type in names.maps) { types.push("${names.map(type)}_type"); }
        for (let name in writer.infos) { types.push("${name}_type"); }
        emit("gp_report_leaks((gp_type *const[]){${types.map(t => "&${t}").join(", ")}}, ${types.length});");
    }
}
