// Traduit les blocs « extern » : chaque fonction du C est appelée par une petite fonction, qui convertit ses arguments et son
// résultat.
//
// Tout ce qui dépend d'un fichier C est écrit à la fin du programme, après lui avoir donné ces fichiers : leurs macros ne
// changent ainsi rien au reste. Le compilateur C vérifie alors chaque annonce, même celle d'une fonction jamais appelée. Il
// montre ses erreurs dans le fichier .gp, grâce à #line et à des espaces qui placent chaque nom sous le sien.
import ast;
import c_output;
import c_writer;
import source;
import type;
import typed;

// Une fonction de Gallop donnée au C.
struct Callback {
    code: string;       // la fonction C qui l'exécute
    type: Type;
    where: string;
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
        writeIncludes();
        let types = typed.types.map(t => t.symbol).filter(s => s.decl.header != null);
        for (let s in types) {
            enter(s);
            place(s.decl.name.span, "typedef ", "${s.name()} ${if (s.isForeign()) "*" else ""}${typeInC(s)};");
        }
        let structs = types.filter(s => !s.isForeign());
        for (let s in structs) {
            emit("static ${typeInC(s)} ${writer.names.symbol(s)}_to_c(${typeOf(s.type)}gp_v);");
            emit("static ${typeOf(s.type)}${writer.names.symbol(s)}_from_c(${typeInC(s)} gp_v);");
        }
        for (let s in structs) { enter(s); writeStruct(s); }
        for (let m in typed.foreign) {
            writer.here = files[m.module.rank];
            writeFunction(m);
        }
        for (let i, c in writer.callbacks) { writeCallback(i + 1, c); }
        return result.text();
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
        for (let i, type in m.params) { args.push(writeArgument(type, i)); }
        let isConstant = m.decl.isValue;
        let call = if (isConstant) name.text else "${name.text}(${args.join(", ")})";
        if (isVoid(m.result)) {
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
        for (let i, type in m.params) { writeReturned(type, i); }
        for (let i, type in m.params) { writeForgotten(type, i); }
        if (!isVoid(m.result)) { emit("return gp_result;"); }
        emit("}");
    }

    // Prépare un argument, et renvoie ce que l'on écrit dans l'appel.
    method(string) writeArgument(type: Type, i: int) {
        let p = "gp_p${i}";
        let c = "gp_c${i}";
        let base = underlying(type);
        match (base.shape) {
            Function => return "(${functionInC(base, "")})${p}";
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
            else => return toC(type, p);
        }
    }

    // Après l'appel : ce que le C a changé dans un tableau de struct revient dans celui du programme.
    method writeReturned(type: Type, i: int) {
        if (!isList(type) || !isStruct(elementOf(type))) { return; }
        let element = elementOf(type);
        let items = "((${typeOf(element)}*)gp_items(gp_p${i}))";
        emit("for (int64_t i = 0; i < gp_n${i} && i < gp_count(gp_p${i}); i++) {");
        emit("${typeOf(element)}gp_new = ${writer.names.symbol(element.symbol!)}_from_c(gp_c${i}[i]), gp_old = ${items}[i];");
        emit("${items}[i] = gp_new;");
        writer.release(element, "gp_old");
        emit("}");
    }

    // Quand plus rien ne peut désigner l'ancien contenu d'un tableau de struct.
    method writeForgotten(type: Type, i: int) {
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
    method(string) valueInC(type: Type) {
        let base = underlying(type);
        return match (base.shape) {
            String => "const char *";
            Foreign => typeInC(base.symbol!) + " ";
            Struct => typeInC(base.symbol!) + (if (isNullable(type)) " *" else " ");
            else => typeOf(type);
        };
    }

    // int64_t (*nom)(const char *, bool)
    method(string) functionInC(type: Type, name: string) {
        let params = if (type.shape is Function(params, _)) params else [];
        let texts = params.map(p => valueInC(p));
        return "${valueInC(elementOf(type))}(*${name})(${if (texts.length > 0) texts.join(", ") else "void"})";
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
        emit("static ${typeInC(s)} ${name}_to_c(${typeOf(s.type)}gp_v) {");
        emit("${typeInC(s)} gp_r;");
        emit("memset(&gp_r, 0, sizeof gp_r);");
        for (let f in s.fields) {
            let own = f.decl.name.text;
            let span = f.decl.name.span;
            let value = "gp_v.${writer.names.field(f)}";
            let size = sizeOf(f.type);
            if (size != null) {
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
            let own = f.decl.name.text;
            let target = "gp_r.${writer.names.field(f)}";
            let size = sizeOf(f.type);
            let where = writer.where(f.decl.name.span);
            let what = "le C a donné null au champ « ${own} » de « ${s.name()} » ; écrivez « ${typeName(f.type)}? »";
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
        for (let i, p in params) { written.push("${valueInC(p)}gp_a${i}"); }
        emit("static ${valueInC(result)}gp_callback_${number}_c(${if (params.length > 0) written.join(", ") else "void"}) {");
        let args = ["NULL"];    // elle ne garde aucune variable
        for (let i, p in params) {
            let what = "le C a donné null à une fonction qui attend « ${typeName(p)} » ; écrivez « ${typeName(p)}? »";
            emit("${typeOf(p)}gp_b${i} = ${fromC(p, "gp_a${i}", c.where, what)};");
            args.push("gp_b${i}");
        }
        emit("${if (isVoid(result)) "" else typeOf(result) + "gp_r = "}${c.code}(${args.join(", ")});");
        for (let i, p in params) { if (hasRefs(p)) { writer.release(p, "gp_b${i}"); } }
        emit("if (gp_is_thrown) gp_stop_in_c();");
        if (!isVoid(result)) { emit("return ${toC(result, "gp_r")};"); }
        emit("}");
        emit("static gp_c_function gp_callback_${number}(void) { return (gp_c_function)gp_callback_${number}_c; }");
    }
}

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
