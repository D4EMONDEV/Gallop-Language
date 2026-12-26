// Traduit le programme entier en C : types, méthodes, puis main.
import c_copy;
import c_display;
import c_equality;
import c_externs;
import c_json;
import c_output;
import c_risks;
import c_statements;
import c_tests;
import c_writer;
import declarations;
import display;
import externs;
import json_c;
import source;
import type;
import typed;

// Note les méthodes que cette classe remplace, dans celles dont elle hérite.
method markReplaced(c: TypeSymbol) {
    for (let m in c.methods) { if (m.decl.isAbstract) { m.isReplaced = true; } }
    for (let parent in c.line().slice(1)) {
        for (let m in parent.methods) {
            if (!m.decl.isPrivate && !m.decl.isStatic && implementationOf(c, m) != m) { m.isReplaced = true; }
        }
    }
}

class ProgramWriter {
    let program: Declarations;
    let typed: TypedProgram;
    let isLeakCheck: bool;      // signale à la fin les objets jamais libérés
    let isTest: bool;           // lance les tests au lieu de « main »
    let writer: Writer;
    let files: SourceFile[];    // un par fichier du programme

    constructor(program: Declarations, typed: TypedProgram, isDebug: bool, isLeakCheck: bool, isTest: bool) {
        this.program = program;
        this.typed = typed;
        this.isLeakCheck = isLeakCheck;
        this.isTest = isTest;
        files = program.modules.map(m => SourceFile {
            path: m.source.path, text: m.source.text, places: Places(m.source.text), isLibrary: m.isLibrary
        });
        let classes = typed.types.map(t => t.symbol).filter(s => s.isClass());
        for (let c in classes) { markReplaced(c); }
        let risks = RiskFinder { typed: typed, hasTasks: program.hasTasks() };
        if (program.hasThrow) { risks.run(); }
        writer = Writer {
            isDebug: isDebug, here: files[0], classes: classes, hasThrow: program.hasThrow, hasTasks: program.hasTasks(),
            anyException: program.types.anyException, texts: risks.texts, applied: risks.applied
        };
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
            else if (hasStruct(t.symbol)) { emit("typedef struct ${name} ${name};"); }
        }
        let order = sortTypes(typed.types.map(t => t.symbol).filter(s => !isPlainEnum(s) && hasStruct(s)));
        for (let type in order) { if (isFixed(type)) { writeFixedType(type); } else { writeType(type.symbol!); } }
        if (writer.hasTasks) {
            for (let s in typed.types.map(t => t.symbol).filter(s => s.isForeign() && s.module.isLibrary)) {
                emit("static void *gp_share_${s.name()}(void *object);"); // dans le fichier C qui le déclare
            }
        }
        for (let type in order) {
            if (isFixed(type)) { writeFixedReferences(type); } else { writeReferences(type.symbol!); }
        }
        for (let t in typed.types) { declareMembers(t); }
        for (let m in typed.methods) { emit("${header(m)};"); }
        if (isTest) { for (let t in typed.tests) { emit("${header(t)};"); } }
        for (let t in typed.types) { for (let m in t.symbol.methods) { if (isChosenLater(m)) { writeChoice(m, t.symbol); } } }
        for (let c in typed.statics) { emit("${if (writer.hasTasks) "GP_LOCAL" else "static"} ${typeOf(c.type)}${writer.nameOf(c)};"); }
        let externs = ExternWriter { writer: writer, typed: typed, files: files };
        for (let m in program.modules) { for (let e in m.tree.externs) { externs.add(e, m.rank); } }
        let usesC = externs.externs.length > 0;
        if (usesC) { externs.declare(); }

        // Les littéraux, les types T[] et les fonctions x => ... découverts en écrivant les méthodes doivent les
        // précéder.
        let methods = Output { };
        writer.out = methods;
        for (let t in typed.types) { writeMembers(t); }
        for (let m in typed.methods) { writeMethod(m, null); }
        if (isTest) { for (let t in typed.tests) { writeMethod(t, null); } }
        for (let c in typed.statics) { writeStart(c); }
        if (isTest) { writeTests(); } else { writeMain(); }

        // Ces fonctions peuvent se servir d'autres types T[].
        let display = DisplayWriter { writer: writer }.run();
        let json = JsonWriter { writer: writer }.run();
        let collections = Output { };
        writer.out = collections;
        for (let type in writer.names.lists) { writeListType(type); }
        for (let type in writer.names.maps) { writeMapType(type); }

        let native = if (usesC) externs.run() else "";

        return [
            "// Généré par ${VERSION}. À compiler avec : cc -O2 -fwrapv -w fichier.c ${linkOptions(program.modules).join(" ")}\n",
            if (usesC) "#define _GNU_SOURCE // comme l'attendent beaucoup de bibliothèques\n" else "",
            if (isLeakCheck) "#define GP_LEAK_CHECK\n" else "",
            if (isTest) "#define GP_TEST\n" else "",
            if (writer.hasTasks) "#define GP_TASKS\n" else "",
            runtime,
            if (json != "") jsonCode() else "",
            "\n// ===== Programme =====\n\n",
            types.text(),
            "\n",
            EqualityWriter { writer: writer, names: writer.names }.run(),
            display,
            collections.text(),
            json,
            writer.literals.text(),
            writer.constants.text(),
            writer.lambdaTypes.text(),
            "\n",
            writer.lambdaBodies.text(),
            methods.text(),
            native,
        ].join("");
    }

    // Les enums sans données sont déclarés en premier : une struct peut en contenir.
    // Une interface, ou une classe du C, n'a pas de contenu à décrire.
    method(bool) hasStruct(s: TypeSymbol) { return !s.isInterface() && !s.isForeign(); }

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

    // Ajoute les tableaux de taille fixe aux types déclarés : chacun suit le type de ses éléments, et précède les types
    // qui le contiennent.
    method(Type[]) sortTypes(symbols: TypeSymbol[]) {
        let order: Type[] = [];
        for (let s in symbols) {
            for (let c in s.cases) { for (let f in c.fields) { addFixed(f.type, order); } }
            for (let f in s.fields) { addFixed(f.type, order); }
            order.push(s.type);
        }
        for (let type in typed.fixedTypes) { addFixed(type, order); }
        return order;
    }

    method addFixed(type: Type, order: Type[]) {
        let base = underlying(type);
        if (!isFixed(base) || order.contains(base)) { return; }
        addFixed(elementOf(base), order);
        order.push(base);
    }

    method writeFixedType(type: Type) {
        let name = writer.names.fixed(type);
        emit("typedef struct { ${typeOf(elementOf(type))}v[${sizeOf(type)!}]; } ${name};");
        emit("typedef struct { bool has; ${name} value; } ${writer.names.optional(type)};\n");
    }

    method writeFixedReferences(type: Type) {
        if (!hasRefs(type)) { return; }
        let name = writer.names.fixed(type);
        for (let action in ["retain", "release"]) {
            openFunction("static inline void ${name}_${action}(${name} a)");
            emit(if (action == "retain") "for (int64_t i = 0; i < ${sizeOf(type)!}; i++) {"
                else "for (int64_t i = ${sizeOf(type)!}; i-- > 0;) {");
            indent();
            if (action == "retain") { writer.retain(elementOf(type), "a.v[i]"); }
            else { writer.release(elementOf(type), "a.v[i]"); }
            unindent();
            emit("}");
            closeFunction("}\n");
        }
        copies().writeInner(type);
    }

    method(CopyWriter) copies() { return CopyWriter { writer: writer }; }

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
            let parent = s.parent;
            if (parent != null) { emit("${writer.names.symbol(parent)} parent;"); } // un Chien commence comme un Animal
            else if (s.isClass()) { emit("gp_obj head;"); }
            else if (s.fields.length == 0) { emit("char empty;"); } // le C n'a pas de struct vide
            writeFields(s.ownFields());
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
            copies().writeInner(s.type);
            if (!s.hasRefs) { return; }
            openFunction("static inline void ${name}_retain(${name} v)");
            for (let f in s.fields) { writer.retain(f.type, "v.${writer.names.field(f)}"); }
            closeFunction("}\n");
            openFunction("static inline void ${name}_release(${name} v)");
            releaseFields(s.fields, "v.");
            closeFunction("}\n");
            return;
        }
        let cleanup = s.cleanup;
        var ending = "";
        if (cleanup != null) {
            let function = writer.names.function(cleanup);
            emit("static void ${function}(${name} *self);");
            emit("static void ${name}_destructor(void *object) { ${function}(object); }");
            writer.here = files[s.module.rank];
            ending = ", .destructor = ${name}_destructor, .where = ${writer.where(cleanup.decl.name.span)}";
        }
        if (s.isInFamily()) { ending = familyOf(s, true); }
        let hasDrop = if (s.isInFamily()) s.ownFields().any(f => hasRefs(f.type)) else s.hasRefs;
        if (hasDrop) {
            openFunction("static void ${name}_drop(void *object)");
            emit("${name} *self = object;");
            if (s.isEnum()) { writeCasesDrop(s); }
            else { releaseFields(s.ownFields(), "self->"); }
            closeFunction("}");
        }
        if (s.line().any(c => c.isCopied)) {
            writeTwin(s);
            ending += ", .twin = ${name}_twin";
        }
        let drop = if (!s.hasRefs) "NULL" else if (s.isInFamily()) "gp_drop_parts" else "${name}_drop";
        let number = if (s.interfaces.length > 0 || s.isInFamily()) ", ${s.number}" else ""; // voir writeChoice
        let start = "{${quotedC(typeName(s.type))}, ${drop}, 0${number}";
        let isOwner = writer.hasTasks && s.line().any(c => c.cleanup != null) && s.fields.any(f => holdsAddress(f.type));
        if (isOwner) {
            writer.infos.push("${name}_lost");
            emit("static gp_type ${name}_lost_type;");
        }
        let remap = copies().writeObject(s, if (isOwner) "${name}_lost_type" else null);
        let size = copies().describe(name, remap);
        if (isOwner) { emit("static gp_type ${name}_lost_type = ${start}${if (s.isInFamily()) familyOf(s, false) else ""}${size}};"); }
        emit("static gp_type ${name}_type = ${start}${ending}${size}};${if (s.isClass()) "\n" else ""}");
        for (let c in s.cases.filter(c => c.fields.length == 0)) {
            emit("static ${name} ${name}_case_${c.index} = {{GP_IMMORTAL, GP_WEAK, &${name}_type}, ${c.index}};");
        }
    }

    // Copie un objet, pour « with ».
    method writeTwin(s: TypeSymbol) {
        let name = writer.names.symbol(s);
        emit("static gp_type ${name}_type;");
        openFunction("static void *${name}_twin(void *object)");
        emit("${name} *self = gp_alloc(sizeof(${name}), &${name}_type);");
        emit("memcpy((gp_obj *)self + 1, (gp_obj *)object + 1, sizeof(${name}) - sizeof(gp_obj));");
        for (let f in s.fields) {
            let place = "${writer.view("self", s, f.owner ?? s)}->${writer.names.field(f)}";
            if (f.isWeak()) { emit("gp_weak_retain(${place});"); } else { writer.retain(f.type, place); }
        }
        emit("return self;");
        closeFunction("}");
    }

    // Dans le gp_type d'une classe qui hérite d'une autre, ou dont d'autres héritent : ce qui concerne sa part de l'objet.
    method(string) familyOf(s: TypeSymbol, isFinished: bool) {
        let names = writer.names;
        let parent = s.parent;
        var text = "";
        if (parent != null) { text += ", .parent = &${names.symbol(parent)}_type"; }
        if (s.ownFields().any(f => hasRefs(f.type))) { text += ", .drop_part = ${names.symbol(s)}_drop"; }
        if (s.cleanup != null) { text += ", .finish_part = ${names.symbol(s)}_destructor"; }
        let owner = s.line().find(c => c.cleanup != null);
        if (owner == null || !isFinished) { return text; }
        writer.here = files[owner.module.rank];
        return text + ", .destructor = gp_finish_parts, .where = ${writer.where(owner.cleanup!.decl.name.span)}";
    }

    // Ce qui disparaît en même temps se relâche toujours en commençant par le dernier : les variables d'un bloc, les
    // champs d'un objet, les éléments d'un tableau.
    method releaseFields(fields: FieldSymbol[], start: string) {
        for (let i in fields.length - 1..0 by -1) {
            let f = fields[i];
            writer.release(f.type, start + writer.names.field(f), f.isWeak());
        }
    }

    method writeCasesDrop(s: TypeSymbol) {
        emit("switch (self->tag) {");
        for (let c in s.cases) {
            emit("case ${c.index}:");
            indent();
            releaseFields(c.fields, "self->u.c${c.index}.");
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

    // Une valeur d'un type d'interface est un gp_obj *. Appeler une de ses méthodes, ou celle d'une classe parente que
    // d'autres remplacent, c'est appeler celle de la classe de l'objet, que donne le numéro rangé dans son gp_type.
    method writeChoice(m: MethodSymbol, s: TypeSymbol) {
        let names = writer.names;
        var params = "${typeOf(s.type)}self";
        var args = "";
        for (let i, param in m.params) {
            params += ", ${typeOf(param)}a${i}";
            args += ", a${i}";
        }
        // Une classe « abstract » n'a pas toutes ses méthodes : on n'arrive là que si la construction d'un objet échoue, et que
        // son destructeur en appelle une.
        let classes = writer.classesOf(s).filter(c => !implementationOf(c, m)!.decl.isAbstract);
        let unfinished = writer.classesOf(s).filter(c => implementationOf(c, m)!.decl.isAbstract);
        openFunction("static ${typeOf(m.result)}${names.function(m)}(${params})");
        if (classes.length == 0) { emit("__builtin_trap(); // aucune classe ne l'${if (s.isInterface()) "implémente" else "écrit"}"); }
        else { emit("switch (${if (s.isInterface()) "self" else "((gp_obj *)self)"}->type->number) {"); }
        writer.here = files[m.module.rank];
        for (let c in unfinished.filter(c => classes.length > 0)) {
            emit("case ${c.number}: gp_panic(${writer.where(m.decl.name.span)}, ${quotedC("« ${m.name()} » est appelée sur un objet « ${c.label} » dont la création "
                + "a échoué")});");
        }
        for (let i, c in classes) {
            let label = if (i == classes.length - 1) "default" else "case ${c.number}";
            let body = implementationOf(c, m)!;
            let call = "${names.bodyOf(body)}((${typeOf(body.owner!.type)})self${args});";
            emit("${label}: ${if (isVoid(m.result)) "${call} break;" else "return ${call}"}");
        }
        if (classes.length > 0) { emit("}"); }
        closeFunction("}\n");
    }

    // Applique une action à chaque élément, s'il peut contenir des références, en partant du dernier.
    method forEachItem(type: Type, action: (string) => void) {
        if (!hasRefs(type)) { return; }
        emit("for (int64_t i = a->len; i-- > 0;) {");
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
        emit("gp_array_free(a, sizeof(${typeOf(element)}));");
        closeFunction("}");
        let ending = copies().writeGrowing(type);
        emit("static gp_type ${name}_type = {${quotedC(typeName(type))}, ${name}_drop, 0${ending}};");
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
        let ending = copies().writeGrowing(type);
        emit("static gp_type ${name}_type = {${quotedC(typeName(type))}, ${name}_drop, 0${ending}};");
        openFunction("static gp_map *${name}_copy(const gp_map *source)");
        emit("gp_map *m = gp_map_clone(source, sizeof(${typeOf(elementOf(type))}));");
        forEachEntry(type, (t, item) => writer.retain(t, item));
        emit("return m;");
        closeFunction("}");
    }

    // Applique une action à chaque clé, puis à sa valeur, si elles peuvent contenir des références.
    method forEachEntry(type: Type, action: (Type, string) => void) {
        if (!hasRefs(keyOf(type)) && !hasRefs(elementOf(type))) { return; }
        emit("for (int64_t i = m->used; i-- > 0;) {");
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
        let isPart = symbol.decl.isConstructor && owner!.isInFamily();
        let start = "static ${if (isPart) "gp_type *" else typeOf(symbol.result)}${writer.names.bodyOf(symbol)}(";
        let params: string[] = [];
        if (owner != null && (!symbol.decl.isConstructor || isPart) && !symbol.decl.isStatic) {
            params.push("${typeOf(owner.type)}${if (symbol.changedAt != null) "*" else ""}self");
        }
        if (symbol.host != null) { params.push("${typeOf(symbol.host!)}${if (symbol.changedAt != null) "*" else ""}self"); }
        for (let x in m.params) { params.push(typeOf(x.type) + writer.names.variable(x)); }
        return start + (if (params.length > 0) params.join(", ") else "void") + ")";
    }

    method(string) defaultHeader(s: TypeSymbol, f: FieldSymbol) {
        return "static ${typeOf(f.type)}${writer.names.symbol(s)}_default_${f.index}(void)";
    }

    method declareMembers(t: TypedType) {
        for (let f in t.symbol.ownFields()) { if (f.decl.value != null) { emit("${defaultHeader(t.symbol, f)};"); } }
        for (let m in t.constructors) { emit("${header(m)};"); }
        for (let m in creatorsOf(t.symbol)) { emit("${creatorHeader(m)};"); }
        for (let m in t.methods) { emit("${header(m)};"); }
    }

    method writeMembers(t: TypedType) {
        writer.here = files[t.symbol.module.rank];
        for (let f in t.symbol.ownFields()) {
            let value = t.defaults[f.index];
            if (value != null) { writeDefault(t.symbol, f, value); }
        }
        for (let m in t.constructors) { writeMethod(m, t.symbol); }
        for (let m in creatorsOf(t.symbol)) { writeCreator(m); }
        for (let m in t.methods) { writeMethod(m, t.symbol); }
    }

    // La fonction qui calcule la valeur par défaut d'un champ.
    method writeDefault(s: TypeSymbol, f: FieldSymbol, value: Value) {
        writeValue(defaultHeader(s, f), f.type, value);
    }

    // Une fonction qui renvoie cette valeur.
    method writeValue(header: string, type: Type, value: Value) {
        openFunction(header);
        writer.result = type;
        let text = writer.writeOwned(value);
        let t = writer.newTemp();
        emit("${typeOf(type)}${t} = ${text};");
        writer.releaseTemps(0);
        emit("return ${t};");
        closeFunction("}\n");
    }

    method writeMethod(m: TypedMethod, owner: TypeSymbol?) {
        let isConstructor = m.symbol.decl.isConstructor;
        writer.here = files[m.symbol.module.rank];
        writer.inConstructor = isConstructor;
        writer.isPart = isConstructor && owner!.isInFamily();
        writer.result = if (isVoid(m.symbol.result)) null else m.symbol.result;
        writer.owner = owner;
        writer.self = m.symbol.host ?? owner?.type;
        writer.isChanging = m.symbol.changedAt != null;
        emit("${header(m)} {");
        if (writer.isPart) { if (owner!.needsSuper()) { emit("    gp_type *done = NULL;"); } }
        else if (isConstructor && owner != null) { writeNewObject(owner); }
        let ends = StatementWriter { writer: writer }.writeBlock(m.body);
        if (isConstructor && !ends) {
            indent();
            writer.become();
            emit(if (writer.isPart) "return NULL;" else "return self;");
            unindent();
        }
        emit("}\n");
        writer.inConstructor = false;
        writer.isPart = false;
    }

    // --- Création d'un objet dont la classe hérite d'une autre, ou dont d'autres héritent ---
    // Chaque constructeur ne remplit que la part de sa classe : une autre fonction crée d'abord l'objet.

    method(MethodSymbol[]) creatorsOf(s: TypeSymbol) {
        if (!s.isInFamily() || s.decl.isAbstract) { return []; }
        return s.constructors.filter(m => s.template == null || m.isWanted);
    }

    method(string) creatorHeader(m: MethodSymbol) {
        let params: string[] = [];
        for (let i, p in m.params) { params.push("${typeOf(p)}a${i}"); }
        return "static ${typeOf(m.owner!.type)}${writer.names.function(m)}(${if (params.length > 0) params.join(", ") else "void"})";
    }

    method writeCreator(m: MethodSymbol) {
        let owner = m.owner!;
        let source = sourceOf(m);
        let type = "${writer.names.symbol(owner)}_type";
        writer.here = files[owner.module.rank];
        writer.inConstructor = true;
        writer.result = null;
        writer.owner = owner;
        writer.self = owner.type;
        openFunction(creatorHeader(m));
        unindent();
        writeNewObject(owner);
        indent();
        var args = writer.view("self", owner, source.owner!);
        for (let i in 0..<m.params.length) { args += ", a${i}"; }
        let call = "${writer.names.bodyOf(source)}(${args});";
        if (source.risk.isReal) {
            emit("gp_type *done = ${call}");
            emit("if (gp_is_thrown) {");
            indent();
            emit("gp_undo(self, &${type}, done);");
            emit("return NULL;");
            unindent();
            emit("}");
        } else {
            emit(call);
        }
        if (source != m) { emit("gp_become(self, &${type});"); }
        emit("return self;");
        closeFunction("}\n");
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
            emit("${writer.view("self", owner, f.owner!)}->${writer.names.field(f)} = ${value};");
        }
        unindent();
    }

    // --- Champs « static var » ---

    // La fonction qui donne à un champ « static var » sa valeur de départ.
    method writeStart(c: ConstantSymbol) {
        writer.here = files[c.module.rank];
        writeValue("static ${typeOf(c.type)}${writer.nameOf(c)}_start(void)", c.type, c.value!);
    }

    // Quand « main » est terminé, les objets que ces champs gardent disparaissent, du dernier champ déclaré au premier.
    // Leurs destructeurs peuvent encore se servir de tous : un champ que l'on vide reprend donc sa valeur de départ. S'ils y
    // rangent d'autres objets, on recommence.
    method writeEnd() {
        let kept = typed.statics.filter(c => !c.isWeak() && mayHoldObject(c.type, []));
        kept.reverse();
        if (kept.length > 0 && typed.types.any(t => t.symbol.cleanup != null)) {
            emit("int64_t before;");
            emit("int rounds = 0;");
            emit("do {");
            indent();
            emit("before = gp_destroyed;");
            emit("rounds++;");
            for (let c in kept) {
                writer.here = files[c.module.rank];
                let name = writer.nameOf(c);
                let old = writer.newTemp();
                emit("${typeOf(c.type)}${old} = ${name};");
                emit("${name} = ${name}_start();");
                writer.release(c.type, old);
                emit("if (rounds == GP_MAX_ROUNDS && gp_destroyed != before) gp_panic(${writer.where(c.decl.name.span)}, "
                    + "\"les destructeurs rangent sans fin de nouveaux objets dans les champs « static »\");");
            }
            unindent();
            emit("} while (gp_destroyed != before);");
        }
        let all = typed.statics.copy();
        all.reverse();
        for (let c in all) { writer.release(c.type, writer.nameOf(c), c.isWeak()); }
    }

    // Avec des tâches, chacune vide aussi les siens quand elle est finie.
    method writeStaticsEnd() {
        if (!writer.hasTasks) { return; }
        copies().writeStatics(typed.statics);
        openFunction("static void gp_statics_end(void)");
        writeEnd();
        closeFunction("}\n");
    }

    // Ce qui suit « main », ou un test.
    method writeClosing() {
        if (writer.hasTasks) {
            emit("gp_tasks_finish();");
            emit("gp_statics_end();");
        } else {
            writeEnd();
        }
        if (isLeakCheck) { writeLeakReport(); }
    }

    method writeMain() {
        let main = program.main;
        if (main == null) { return; }
        writeStaticsEnd();
        let takesArgs = main.params.length > 0;
        let args = if (takesArgs) "args" else "";
        openFunction("int main(${if (takesArgs) "int argc, char **argv" else "void"})");
        writeLoad();
        writeStarts();
        if (takesArgs) { emit("gp_array *args = gp_program_args(argc, argv, &${writer.names.list(main.params[0])}_type);"); }
        let call = "${writer.names.function(main)}(${args});";
        let hasCode = isInt(main.result) || main.risk.isReal;
        if (hasCode && !isInt(main.result)) { emit("int code = 0;"); }
        emit(if (isInt(main.result)) "int code = (int)${call}" else call);
        if (main.risk.isReal) {
            emit("if (gp_thrown) {");
            indent();
            emit("gp_report_uncaught(NULL, NULL);");
            emit(if (writer.hasTasks) "gp_stop(101);" else "code = 101;");
            unindent();
            emit("}");
        }
        if (takesArgs) { emit("gp_release(args);"); }
        writeClosing();
        emit("return ${if (hasCode) "code" else "0"};");
        closeFunction("}");
    }

    // Chaque test a son propre processus, et part donc des mêmes champs « static var ».
    method writeTests() {
        writeStaticsEnd();
        openFunction("static void gp_run_test(const gp_test *test)");
        writeStarts();
        emit("test->run();");
        if (program.hasThrow) { emit("if (gp_thrown) gp_report_uncaught(NULL, NULL);"); }
        writeClosing();
        closeFunction("}\n");
        openFunction("int main(void)");
        writeLoad();
        TestWriter { writer: writer }.writeTable(typed.tests, files);
        emit("return gp_run_tests(tests, ${typed.tests.length});");
        closeFunction("}");
    }

    // Les bibliothèques dont il a besoin, avant quoi que ce soit d'autre.
    method writeLoad() { if (program.modules.any(m => m.tree.externs.any(e => e.isShared()))) { emit("gp_load_libraries();"); } }

    method writeStarts() {
        for (let c in typed.statics) { emit("${writer.nameOf(c)} = ${writer.nameOf(c)}_start();"); }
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

// Une valeur de ce type peut-elle garder un objet en vie ? `seen` : les types déjà examinés.
method(bool) mayHoldObject(type: Type, seen: Type[]) {
    if (!hasRefs(type) || seen.contains(type)) { return false; }
    seen.push(type);
    let symbol = type.symbol;
    return match (type.shape) {
        Class, Interface, Function => true;
        Struct => symbol!.fields.any(f => !f.isWeak() && mayHoldObject(f.type, seen));
        Enum => symbol!.cases.any(c => c.fields.any(f => mayHoldObject(f.type, seen)));
        Nullable(base) => mayHoldObject(base, seen);
        List(element) => mayHoldObject(element, seen);
        Fixed(element, _) => mayHoldObject(element, seen);
        Map(value, key) => mayHoldObject(value, seen) || mayHoldObject(key, seen);
        else => false;
    };
}

private method(bool) isFixed(type: Type) { return sizeOf(type) != null; }
