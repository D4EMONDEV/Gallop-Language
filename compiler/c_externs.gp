// Traduit les blocs « extern » : chaque fonction du C est appelée par une petite fonction, qui convertit ses arguments et son
// résultat.
//
// Tout ce qui dépend d'un fichier C est écrit à la fin du programme, après lui avoir donné ces fichiers : leurs macros ne
// changent ainsi rien au reste. Le compilateur C vérifie alors chaque annonce, même celle d'une fonction jamais appelée. Il
// montre ses erreurs dans le fichier .gp, grâce à #line et à des espaces qui placent chaque nom sous le sien.
//
// Une bibliothèque déjà compilée, comme libz.so.1, n'a pas de tel fichier : le programme la charge en démarrant, et l'annonce dit elle-même
// la taille de chaque nombre. `ref` est alors le type tel qu'il est écrit, et null pour un fichier .h.
import ast;
import c_output;
import c_writer;
import externs;
import source;
import type;
import typed;

// Une fonction de Gallop donnée au C.
struct Callback {
    code: string;       // la fonction C qui l'exécute
    type: Type;
    ref: TypeRef?;
    where: string;
}

private method(TypeRef?) refOf(m: MethodSymbol, i: int) { return if (m.decl.header!.isShared()) m.decl.params[i].type else null; }
private method(TypeRef?) refOf(f: FieldSymbol) { return if (f.owner!.decl.header!.isShared()) f.decl.type else null; }

// Le type C d'un nombre dont la taille est écrite.
private method(string?) wholeInC(ref: TypeRef?) {
    let size = writtenSize(ref);
    return if (size == null) null else "${if (size < 0 || size == 8) "int" else "uint"}${abs(size) * 8}_t ";
}

class ExternWriter {
    let writer: Writer;
    let typed: TypedProgram;
    let files: SourceFile[];        // un par fichier du programme
    let externs: Extern[] = [];
    let ranks: int[] = [];          // pour chaque bloc, le rang de son fichier

    method add(block: Extern, rank: int) {
        externs.push(block);
        ranks.push(rank);
    }

    method emit(line: string) { writer.emit(line); }
    method(string) typeOf(type: Type) { return writer.names.type(type); }

    // Le nom que donne ce programme à un type du C : l'adresse d'un objet, ou une struct.
    method(string) typeInC(s: TypeSymbol) { return writer.names.symbol(s) + "_c"; }

    // Les fonctions annoncées, que le programme peut appeler avant qu'elles soient écrites.
    method declare() {
        emit("typedef void (*gp_c_function)(void);");
        emit("static void gp_load_libraries(void);");
        for (let m in typed.foreign) { emit("${header(m)};"); }
    }

    method(string) header(m: MethodSymbol) {
        let params: string[] = [];
        for (let i, type in m.params) { params.push("${if (isFunction(type)) "gp_c_function " else typeOf(type)}gp_p${i}"); }
        return "static ${typeOf(m.result)}${writer.names.function(m)}(${if (params.length > 0) params.join(", ") else "void"})";
    }

    // Tout ce qui dépend du C.
    method(string) run() {
        let result = Output { };
        writer.out = result;
        emit(HELPERS);
        writeLibraries();       // avant les fichiers du C, dont les macros pourraient changer un nom
        writeIncludes();
        writeGroup(false);
        for (let i, c in writer.callbacks) { if (c.ref == null) { writeCallback(i + 1, c); } }
        return result.text();
    }

    // Les types et les fonctions des bibliothèques déjà compilées, ou ceux des fichiers du C.
    private method writeGroup(isShared: bool) {
        let types = typed.types.map(t => t.symbol).filter(s => s.decl.header != null && s.decl.header!.isShared() == isShared);
        for (let s in types) {
            enter(s);
            if (!isShared) { place(s.decl.name.span, "typedef ", "${s.name()} ${if (s.isForeign()) "*" else ""}${typeInC(s)};"); }
            else if (s.isForeign()) { emit("typedef void *${typeInC(s)};"); }
        }
        let structs = types.filter(s => !s.isForeign());
        if (isShared) { for (let s in structs) { writeShape(s); } }
        for (let s in structs) {
            emit("static ${typeInC(s)} ${writer.names.symbol(s)}_to_c(${typeOf(s.type)}gp_v);");
            emit("static ${typeOf(s.type)}${writer.names.symbol(s)}_from_c(${typeInC(s)} gp_v);");
        }
        for (let s in structs) { enter(s); writeStruct(s); }
        for (let m in typed.foreign) {
            if (m.decl.header!.isShared() != isShared) { continue; }
            writer.here = files[m.module.rank];
            writeFunction(m);
        }
    }

    // --- Bibliothèques déjà compilées ---

    private method(string) pointerName(m: MethodSymbol) { return writer.names.function(m) + "_so"; }

    private method writeLibraries() {
        let shared = typed.foreign.filter(m => m.decl.header!.isShared());
        let blocks: int[] = [];
        for (let i, e in externs) { if (e.isShared()) { blocks.push(i); } }
        if (blocks.length > 0) { emit(LOADER); }
        for (let m in shared) { if (m.decl.isValue) { emit("static void *${pointerName(m)};"); } else { emit("static gp_c_function ${pointerName(m)};"); } }
        writeGroup(true);
        for (let i, c in writer.callbacks) { if (c.ref != null) { writeCallback(i + 1, c); } }
        emit("static void gp_load_libraries(void) {");
        for (let i in blocks) {
            let e = externs[i];
            writer.here = files[ranks[i]];
            emit("{");
            emit("void *gp_so = gp_library(${quotedC(e.file.text)}, ${writer.where(e.file.span)});");
            for (let m in shared) {
                if (m.decl.header! != e) { continue; }
                let kind = if (m.decl.isValue) "void *" else "gp_c_function";
                emit("${pointerName(m)} = (${kind})gp_symbol(gp_so, ${quotedC(e.file.text)}, ${quotedC(m.name())}, ${writer.where(m.decl.name.span)});");
            }
            emit("}");
        }
        emit("}");
    }

    // Une struct, telle que la bibliothèque la range. Celles qu'elle contient la précèdent déjà.
    private method writeShape(s: TypeSymbol) {
        emit("typedef struct {");
        for (let f in s.fields) {
            let size = sizeOf(f.type);
            let ref = refOf(f);
            emit(if (size != null) "${valueInC(elementOf(f.type), elementRef(ref))}${f.decl.name.text}_[${size}];" else "${valueInC(f.type, ref)}${f.decl.name.text}_;");
        }
        emit("} ${typeInC(s)};");
    }

    // Un nombre que l'on range dans moins de 64 bits.
    private method(string) fitted(value: string, ref: TypeRef?, what: string, span: Span) {
        let size = writtenSize(ref);
        if (size == null || size == 8) { return value; }
        return "gp_fitted(${value}, ${size}, ${quotedC("« ${what} »")}, ${writer.where(span)})";
    }

    method enter(s: TypeSymbol) { writer.here = files[s.module.rank]; }

    // Écrit une ligne que le compilateur C croira venue du fichier .gp. `text` commence par le nom qui s'y trouve à cet
    // endroit.
    method place(span: Span, before: string, text: string) {
        let here = writer.here;
        let start = here.places.start(span);
        let column = byteLength(here.text.substring(start, span.start));
        let line = "#line ${writer.lineOf(span)} ${quotedC(here.path)}";
        emit(line);
        if (before.length > column && before != "#include") { // sur la ligne d'avant, faute de place
            emit(before);
            emit(line);
            emit("".alignLeft(column) + text);
        } else {
            emit("".alignLeft(column - before.length) + before + text);
        }
    }

    method writeIncludes() {
        let seen: string[] = [];
        for (let i, e in externs) {
            if (e.isShared()) { continue; }
            let path = e.path;
            let text = e.text;
            if (text != null) {
                emit("#line 1 ${quotedC(e.file.text)}");
                emit(text);
                continue;
            }
            let name = if (path != null) "\"${path}\"" else "<${e.file.text}>";
            if (seen.contains(name)) { continue; }
            seen.push(name);
            writer.here = files[ranks[i]];
            place(e.file.span, "#include", name);
        }
    }

    // --- Fonctions et constantes ---

    method writeFunction(m: MethodSymbol) {
        let name = m.decl.name;
        let args: string[] = [];
        emit("${header(m)} {");
        for (let i, type in m.params) { args.push(writeArgument(m, i)); }
        let isConstant = m.decl.isValue;
        let call = if (isConstant) name.text else "${name.text}(${args.join(", ")})";
        if (m.decl.header!.isShared()) {
            let result = valueInC(m.result, m.decl.result);
            let kinds: string[] = [];
            for (let i, type in m.params) { kinds.push(givenInC(type, refOf(m, i))); }
            // « ... » : certaines fonctions, comme printf, comptent sur ce que le C fait alors en plus.
            let shape = if (kinds.length == 0) "void" else kinds.join(", ") + ", ...";
            let run = if (isConstant) "*(${result}*)${pointerName(m)}" else "((${result}(*)(${shape}))${pointerName(m)})(${args.join(", ")})";
            emit("${if (isVoid(m.result)) "" else "${result}gp_r = "}${run};");
        } else if (isVoid(m.result)) {
            place(name.span, "", call + ";");
        } else if (isStruct(m.result)) {
            place(name.span, "${typeInC(m.result.symbol!)} gp_r = ", call + ";");
        } else {
            place(name.span, "__auto_type gp_r = ", call + ";");
            verify(name.span, "gp_r", m.result, "${name.text} ${if (isConstant) "n'est" else "ne renvoie"} pas ");
            emit("#line ${writer.lineOf(name.span)} ${quotedC(writer.here.path)}"); // pour ce que cette erreur entraîne
        }
        if (!isVoid(m.result)) {
            let what = "« ${name.text} » ${if (isConstant) "vaut" else "a renvoyé"} null, mais ${if (isConstant) "son type" else "son résultat"} "
                + "est « ${typeName(m.result)} » ; écrivez « ${typeName(m.result)}? »";
            emit("${typeOf(m.result)}gp_result = ${fromC(m.result, "gp_r", writer.where(name.span), what)};");
        }
        // Le résultat peut désigner un élément d'un tableau : il est converti avant que le reste ne disparaisse.
        for (let i, type in m.params) { writeReturned(type, i, refOf(m, i)); }
        for (let i, type in m.params) { writeForgotten(type, i, refOf(m, i)); }
        if (!isVoid(m.result)) { emit("return gp_result;"); }
        emit("}");
    }

    // Prépare un argument, et renvoie ce que l'on écrit dans l'appel.
    method(string) writeArgument(m: MethodSymbol, i: int) {
        let type = m.params[i];
        let ref = refOf(m, i);
        let p = "gp_p${i}";
        let c = "gp_c${i}";
        let base = underlying(type);
        match (base.shape) {
            Function => return "(${functionInC(base, "", ref)})${p}";
            Foreign => {
                let isLost = writer.hasTasks && !base.symbol!.module.isLibrary && !isNullable(type);
                let why = "cette tâche n'a pas reçu ce « ${typeName(base)} » : ce qui vient du C reste à la tâche qui l'a créé";
                emit("${typeInC(base.symbol!)} ${c} = ${if (isLost) "gp_given(${p}, gp_site, ${quotedC(why)})" else p};");
                return c;
            }
            Struct => {
                let s = base.symbol!;
                if (!isNullable(type)) {
                    emit("${typeInC(s)} ${c} = ${writer.names.symbol(s)}_to_c(${p});");
                    return c;
                }
                emit("${typeInC(s)} ${c};");
                emit("if (${p}.has) ${c} = ${writer.names.symbol(s)}_to_c(${p}.value);");
                return "(${p}.has ? &${c} : NULL)";
            }
            List(element) => {
                let items = "((${typeOf(element)}*)gp_items(${p}))";
                if (isResized(ref)) {
                    emit("int64_t gp_n${i} = gp_count(${p});");
                    emit("${wholeInC(elementRef(ref))!}*${c} = gp_c_items(gp_n${i}, sizeof *${c});");
                    emit("for (int64_t i = 0; i < gp_n${i}; i++) ${c}[i] = ${fitted("${items}[i]", elementRef(ref), m.name(), m.decl.name.span)};");
                    return c;
                }
                if (underlying(element).shape is Foreign) { return "((${typeInC(underlying(element).symbol!)} *)gp_items(${p}))"; }
                if (!isStruct(element)) { return items; }
                let s = element.symbol!; // le C reçoit une copie du tableau, faite de ses propres struct
                emit("int64_t gp_n${i} = gp_count(${p});");
                emit("${typeInC(s)} *${c} = gp_c_items(gp_n${i}, sizeof *${c});");
                emit("${typeOf(element)}*gp_old${i} = gp_c_items(gp_n${i}, sizeof *gp_old${i});");
                emit("for (int64_t i = 0; i < gp_n${i}; i++) {");
                emit("gp_old${i}[i] = ${items}[i];");
                writer.retain(element, "gp_old${i}[i]");  // le C peut déplacer les éléments : leurs textes restent là jusqu'à la fin
                emit("${c}[i] = ${writer.names.symbol(s)}_to_c(gp_old${i}[i]);");
                emit("}");
                return c;
            }
            else => return if (writtenSize(ref) != null) fitted(p, ref, m.name(), m.decl.name.span) else toC(type, p);
        }
    }

    // Un tableau dont la bibliothèque attend des nombres plus petits que ceux de Gallop : elle en reçoit une copie.
    private method(bool) isResized(ref: TypeRef?) {
        let size = writtenSize(elementRef(ref));
        return size != null && size != 8;
    }

    // Après l'appel : ce que le C a changé dans la copie d'un tableau revient dans celui du programme.
    method writeReturned(type: Type, i: int, ref: TypeRef?) {
        if (!isList(type)) { return; }
        let element = elementOf(type);
        let items = "((${typeOf(element)}*)gp_items(gp_p${i}))";
        if (isResized(ref)) { emit("for (int64_t i = 0; i < gp_n${i} && i < gp_count(gp_p${i}); i++) ${items}[i] = gp_c${i}[i];"); }
        if (!isStruct(element)) { return; }
        emit("for (int64_t i = 0; i < gp_n${i} && i < gp_count(gp_p${i}); i++) {");
        emit("${typeOf(element)}gp_new = ${writer.names.symbol(element.symbol!)}_from_c(gp_c${i}[i]), gp_old = ${items}[i];");
        emit("${items}[i] = gp_new;");
        writer.release(element, "gp_old");
        emit("}");
    }

    // Quand plus rien ne peut désigner l'ancien contenu d'un tableau de struct.
    method writeForgotten(type: Type, i: int, ref: TypeRef?) {
        if (isList(type) && isResized(ref)) { emit("free(gp_c${i});"); }
        if (!isList(type) || !isStruct(elementOf(type))) { return; }
        if (hasRefs(elementOf(type))) {
            emit("for (int64_t i = 0; i < gp_n${i}; i++) {");
            writer.release(elementOf(type), "gp_old${i}[i]");
            emit("}");
        }
        emit("free(gp_old${i});");
        emit("free(gp_c${i});");
    }

    // --- Valeurs ---

    // Le type C d'une valeur, à faire suivre d'un nom ou de rien.
    method(string) valueInC(type: Type, ref: TypeRef?) {
        let base = underlying(type);
        return wholeInC(ref) ?? match (base.shape) {
            String => "const char *";
            Foreign => typeInC(base.symbol!) + " ";
            Struct => typeInC(base.symbol!) + (if (isNullable(type)) " *" else " ");
            else => typeOf(type);
        };
    }

    // Le type C d'un argument, quand aucun fichier .h ne le dit.
    private method(string) givenInC(type: Type, ref: TypeRef?) {
        let base = underlying(type);
        return match (base.shape) {
            Function => functionInC(base, "", ref);
            List => "void *";
            else => valueInC(type, ref);
        };
    }

    // int64_t (*nom)(const char *, bool)
    method(string) functionInC(type: Type, name: string, ref: TypeRef?) {
        let params = if (type.shape is Function(params, _)) params else [];
        let texts: string[] = [];
        for (let i, p in params) { texts.push(valueInC(p, partRef(ref, i))); }
        return "${valueInC(elementOf(type), partRef(ref, params.length))}(*${name})(${if (texts.length > 0) texts.join(", ") else "void"})";
    }

    // Le type écrit pour ce paramètre d'un type de fonction, ou pour son résultat, qui vient après eux.
    private method(TypeRef?) partRef(ref: TypeRef?, i: int) {
        return if (ref != null && ref.shape is Function(params, result)) (if (i < params.length) params[i] else result) else null;
    }

    // Cette valeur, pour le C. Un texte lui est seulement prêté.
    method(string) toC(type: Type, value: string) {
        let base = underlying(type);
        return match (base.shape) {
            String => "gp_text_to_c(${value})";
            Struct => "${writer.names.symbol(base.symbol!)}_to_c(${value})";
            else => value;
        };
    }

    // Une adresse venue du C. Si elle est null et ne doit pas l'être, `what` est le message.
    method(string) pointer(type: Type, value: string, where: string, what: string) {
        let address = "(void *)(intptr_t)${value}";     // toujours valide en C : une erreur de type est signalée par `verify`
        return if (isNullable(type)) address else "gp_given(${address}, ${where}, ${quotedC(what)})";
    }

    // Cette valeur du C, pour Gallop.
    method(string) fromC(type: Type, value: string, where: string, what: string) {
        let base = underlying(type);
        let name = if (base.symbol != null) writer.names.symbol(base.symbol!) else "";
        let given = pointer(type, value, where, what);
        return match (base.shape) {
            Char => "gp_char_from_c(${value})";
            String => "gp_text_from_c(${given})";
            Foreign => given;
            Struct => if (isNullable(type)) "gp_r ? ${some(type, "${name}_from_c(*gp_r)")} : ${writer.names.nothing(type)}".replace("gp_r", value)
                else "${name}_from_c(${value})";
            else => "(${typeOf(type)})${value}";
        };
    }

    method(string) some(type: Type, value: string) {
        return "(${writer.names.optional(underlying(type))}){true, ${value}}";
    }

    // Le compilateur C vérifie que cette valeur est bien de la sorte annoncée. Selon la langue du système, il n'affiche pas les
    // accents.
    method verify(span: Span, value: string, type: Type, start: string) {
        let base = underlying(type);
        let test = match (base.shape) {
            Int, Char => "GP_C_INT(${value})";
            Float, Double, Bool => "GP_C_NUMBER(${value})";
            String => "GP_C_TEXT(${value})";
            Foreign => "GP_C_ADDRESS(${value}, __typeof__(*(${typeInC(base.symbol!)})0))";
            Struct => "GP_C_ADDRESS(${value}, ${typeInC(base.symbol!)})";
            else => "1";
        };
        let kind = match (base.shape) {
            Int, Char => "un entier";
            Float, Double, Bool => "un nombre";
            String => "un texte";
            else => "l'adresse d'un " + typeName(base);
        };
        place(span, "", "_Static_assert(${test}, ${quotedC(start + kind)});");
    }

    // --- Struct ---

    method writeStruct(s: TypeSymbol) {
        let name = writer.names.symbol(s);
        let isShared = s.decl.header!.isShared();
        emit("static ${typeInC(s)} ${name}_to_c(${typeOf(s.type)}gp_v) {");
        emit("${typeInC(s)} gp_r;");
        emit("memset(&gp_r, 0, sizeof gp_r);");
        for (let f in s.fields) {
            let own = f.decl.name.text;
            let span = f.decl.name.span;
            let value = "gp_v.${writer.names.field(f)}";
            let size = sizeOf(f.type);
            if (isShared) {
                let what = "${s.name()}.${own}";
                emit(if (size != null) "for (int64_t i = 0; i < ${size}; i++) gp_r.${own}_[i] = "
                        + "${fitted(toC(elementOf(f.type), value + ".v[i]"), elementRef(refOf(f)), what, span)};"
                    else "gp_r.${own}_ = ${fitted(toC(f.type, value), refOf(f), what, span)};");
            } else if (size != null) {
                place(span, "for (int64_t i = 0; i < ${size}; i++) gp_r.", "${own}[i] = ${toC(elementOf(f.type), value + ".v[i]")};");
                if (!isStruct(elementOf(f.type))) { verify(span, "gp_r.${own}[0]", elementOf(f.type), "un element de ${own} n'est pas "); }
                place(span, "", "_Static_assert(sizeof gp_r.${own} / sizeof gp_r.${own}[0] == ${size}, "
                    + "${quotedC("${own} n'a pas ${size} elements en C")});");
            } else if (isText(underlying(f.type))) {
                verify(span, "gp_r.${own}", f.type, "${own} n'est pas ");
                emit("gp_text_into_c(&gp_r.${own}, GP_C_ROOM(gp_r.${own}), ${value});");
            } else {
                place(span, "gp_r.", "${own} = ${toC(f.type, value)};");
                if (!isStruct(f.type)) { verify(span, "gp_r.${own}", f.type, "${own} n'est pas "); }
            }
        }
        emit("return gp_r;");
        emit("}");

        emit("static ${typeOf(s.type)}${name}_from_c(${typeInC(s)} gp_v) {");
        emit("${typeOf(s.type)}gp_r;");
        for (let f in s.fields) {
            let what = "le C a donné null au champ « ${f.decl.name.text} » de « ${s.name()} » ; écrivez « ${typeName(f.type)}? »";
            let own = f.decl.name.text + (if (isShared) "_" else "");
            let target = "gp_r.${writer.names.field(f)}";
            let size = sizeOf(f.type);
            let where = writer.where(f.decl.name.span);
            emit("#line ${writer.lineOf(f.decl.name.span)} ${quotedC(writer.here.path)}");
            if (size != null) {
                emit("for (int64_t i = 0; i < ${size}; i++) ${target}.v[i] = "
                    + "${fromC(elementOf(f.type), "gp_v.${own}[i]", where, what)};");
            } else if (isText(underlying(f.type))) {
                let data = pointer(f.type, "gp_v.${own}", where, what);
                emit("${target} = gp_text_in_c(${data}, GP_C_ROOM(gp_v.${own}));");
            } else {
                emit("${target} = ${fromC(f.type, "gp_v.${own}", where, what)};");
            }
        }
        emit("return gp_r;");
        emit("}");
    }

    // --- Fonctions données au C ---

    method writeCallback(number: int, c: Callback) {
        let params = if (c.type.shape is Function(params, _)) params else [];
        let result = elementOf(c.type);
        let written: string[] = [];
        for (let i, p in params) { written.push("${valueInC(p, partRef(c.ref, i))}gp_a${i}"); }
        emit("static ${valueInC(result, partRef(c.ref, params.length))}gp_callback_${number}_c(${if (params.length > 0) written.join(", ") else "void"}) {");
        let args = ["NULL"];    // elle ne garde aucune variable
        for (let i, p in params) {
            let what = "le C a donné null à une fonction qui attend « ${typeName(p)} » ; écrivez « ${typeName(p)}? »";
            emit("${typeOf(p)}gp_b${i} = ${fromC(p, "gp_a${i}", c.where, what)};");
            args.push("gp_b${i}");
        }
        emit("${if (isVoid(result)) "" else typeOf(result) + "gp_r = "}${c.code}(${args.join(", ")});");
        for (let i, p in params) { if (hasRefs(p)) { writer.release(p, "gp_b${i}"); } }
        emit("if (gp_is_thrown) gp_stop_in_c();");
        let size = writtenSize(partRef(c.ref, params.length)) ?? 8;
        if (size != 8) { emit("gp_r = gp_fitted(gp_r, ${size}, \"la fonction donnée au C\", ${c.where});"); }
        if (!isVoid(result)) { emit("return ${toC(result, "gp_r")};"); }
        emit("}");
        emit("static gp_c_function gp_callback_${number}(void) { return (gp_c_function)gp_callback_${number}_c; }");
    }
}

// Pour les bibliothèques déjà compilées.
private let LOADER = """

    #include <dlfcn.h>
    static void *gp_library(const char *name, const char *where) {
        void *library = dlopen(name, RTLD_NOW);
        if (library) return library;
        const char *why = dlerror();
        size_t n = strlen(name);
        static char text[1024];
        if (!why || (!strncmp(why, name, n) && strstr(why, "No such file"))) {
            snprintf(text, sizeof text, "la bibliothèque « %s » n'est pas installée sur cet ordinateur", name);
        } else {
            snprintf(text, sizeof text, "la bibliothèque « %s » ne peut pas être chargée : %s", name, why);
        }
        gp_panic(where, text);
    }
    static void *gp_symbol(void *library, const char *file, const char *name, const char *where) {
        void *symbol = dlsym(library, name);
        if (symbol) return symbol;
        static char text[1024];
        snprintf(text, sizeof text, "la bibliothèque « %s » de cet ordinateur n'a pas « %s »", file, name);
        gp_panic(where, text);
    }
    // `size` : le nombre d'octets, négatif s'il a un signe.
    static int64_t gp_fitted(int64_t v, int size, const char *what, const char *where) {
        int bits = (size < 0 ? -size : size) * 8;
        int64_t top = (int64_t)1 << (size < 0 ? bits - 1 : bits), low = size < 0 ? -top : 0;
        if (__builtin_expect(v >= low && v < top, 1)) return v;
        static char text[512];
        snprintf(text, sizeof text, "%s : %lld n'entre pas dans un « %s%d »", what, (long long)v, size < 0 ? "int" : "uint", bits);
        gp_panic(where, text);
    }
    """;

// Écrit avant les fichiers C, dont les macros pourraient changer ces noms.
private let HELPERS = """

    // ===== Bibliothèques C =====

    #define GP_C_NUMBER(v) (__builtin_classify_type(v) != 5 && __builtin_classify_type(v) != 12 && __builtin_classify_type(v) != 13)
    #define GP_C_INT(v) _Generic((v), float: 0, double: 0, long double: 0, default: GP_C_NUMBER(v))
    #define GP_C_TEXT(v) _Generic((v), char *: 1, const char *: 1, unsigned char *: 1, const unsigned char *: 1, default: 0)
    #define GP_C_ADDRESS(v, type) _Generic((v), type *: 1, const type *: 1, void *: 1, const void *: 1, default: 0)
    static inline char *gp_text_to_c(gp_string *s) { return s ? s->data : NULL; }
    static inline void *gp_items(gp_array *a) { return a->data; }
    static inline int64_t gp_count(gp_array *a) { return a->len; }
    static gp_string *gp_text_from_c(const void *s) { return s ? gp_string_from_bytes(s, (int64_t)strlen(s)) : NULL; }
    // Un texte peut aussi être rangé dans la struct elle-même : char nom[32]. `room` est alors sa place, et 0 pour un char *.
    #define GP_C_ROOM(f) (__builtin_types_compatible_p(__typeof__(f), __typeof__((f) + 0)) ? 0 : sizeof(f))
    static void gp_text_into_c(void *field, size_t room, gp_string *s) {
        const char *data = gp_text_to_c(s);
        if (!room) {
            memcpy(field, &data, sizeof data);
            return;
        }
        size_t n = s ? (size_t)s->len : 0;
        if (n >= room) for (n = room - 1; n && ((unsigned char)data[n] & 0xC0) == 0x80;) n--; // sans couper une lettre
        memcpy(field, s ? data : "", n); // la suite est déjà à zéro
    }
    static gp_string *gp_text_in_c(const void *s, size_t room) {
        return room ? gp_string_from_bytes(s, (int64_t)strnlen(s, room)) : gp_text_from_c(s);
    }
    static uint32_t gp_char_from_c(int64_t c) { return c < 0 || c > 0x10FFFF || (c >= 0xD800 && c < 0xE000) ? 0xFFFD : (uint32_t)c; }
    static inline void *gp_given(const void *p, const char *where, const char *message) {
        if (__builtin_expect(!p, 0)) gp_panic(where, message);
        return (void *)p;
    }
    static void *gp_c_items(int64_t n, size_t size) {
        void *items = calloc(n ? (size_t)n : 1, size);
        if (!items) gp_panic(NULL, "mémoire insuffisante");
        return items;
    }
    __attribute__((noreturn, cold)) static void gp_stop_in_c(void) {
        gp_report_uncaught("une fonction appelée par le C", NULL);
        exit(101);
    }
    """;
