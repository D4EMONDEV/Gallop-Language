// Les blocs « extern » qui nomment un fichier .h ou .c. Gallop ne lit pas le C : il écrit ici un petit fichier C, le « pont », que le
// compilateur C de l'ordinateur transforme en une bibliothèque, rangée dans l'exécutable. Un programme sans bloc de ce genre s'en passe.
//
// Le pont donne à chaque fonction annoncée une forme que Gallop connaît d'avance : un entier y a toujours 64 bits, et une struct, ses champs
// dans l'ordre de l'annonce. Le reste est le travail de m_foreign.gp, le même que pour une bibliothèque comme libz.so.1.
//
// Le compilateur C vérifie alors chaque annonce, même celle d'une fonction jamais appelée. Il montre ses erreurs dans le fichier .gp, grâce à
// #line et à des espaces qui placent chaque nom sous le sien.
import ast;
import display;
import source;
import type;

let BRIDGE_TABLE = "gp_table";      // les adresses de tout ce que le programme appelle

// Une fonction de Gallop donnée au C.
struct Callback {
    code: int;                      // celle qui l'exécute
    type: Type;
}

class Bridge {
    let files: SourceFile[];        // un par fichier du programme
    let methods: MethodSymbol[];    // celles de ces blocs, dans l'ordre de la table
    let structs: TypeSymbol[];
    let objects: TypeSymbol[];
    let externs: Extern[] = [];
    private let ranks: int[] = [];  // pour chaque bloc, le rang de son fichier
    let callbacks: Callback[] = []; // elles suivent les fonctions dans la table
    private let lines: string[] = [];
    private var here: SourceFile = SourceFile { path: "", text: "", places: Places(""), isLibrary: false };
    private var isKeeping: bool = false;    // le résultat peut montrer un texte qui va disparaître

    method add(block: Extern, rank: int) {
        externs.push(block);
        ranks.push(rank);
    }

    // La place de cette fonction donnée au C.
    method(int) placeOf(code: int, type: Type) {
        for (let i, c in callbacks) { if (c.code == code && c.type == type) { return methods.length + i; } }
        callbacks.push(Callback { code: code, type: type });
        return methods.length + callbacks.length - 1;
    }

    method(string) text() {
        emit(HELPERS);
        writeIncludes();
        for (let i, s in objects) { enter(s); place(s.decl.name.span, "typedef ", "${s.name()} *gp_x${i};"); }
        for (let i, s in structs) {
            enter(s);
            place(s.decl.name.span, "typedef ", "${s.name()} gp_r${i};");
            writeShape(s, i);
        }
        for (let i, s in structs) { enter(s); writeStruct(s, i); }
        for (let i, m in methods) { here = files[m.module.rank]; writeFunction(m, i); }
        for (let i, c in callbacks) { writeCallback(c.type, i); }
        let table = [tableOf("gp_c", methods.length), tableOf("gp_b", callbacks.length)].filter(t => t != "");
        emit("GP_SHOWN void *${BRIDGE_TABLE}[] = { ${(table + ["0"]).join(", ")} };");
        return lines.join("\n") + "\n";
    }
    private method(string) tableOf(name: string, count: int) {
        let all: string[] = [];
        for (let i in 0..<count) { all.push("(void *)${name}${i}"); }
        return all.join(", ");
    }

    // --- Écrire ---

    private method emit(line: string) { lines.push(line); }
    private method enter(s: TypeSymbol) { here = files[s.module.rank]; }
    private method(int) rowOf(span: Span) { return here.places.row(span) + 1; }

    // Écrit une ligne que le compilateur C croira venue du fichier .gp. `text` commence par le nom qui s'y trouve à cet endroit.
    private method place(span: Span, before: string, text: string) {
        let start = here.places.start(span);
        let column = byteLength(here.text.substring(start, span.start));
        let line = "#line ${rowOf(span)} ${quotedC(here.path)}";
        emit(line);
        if (before.length > column && before != "#include") { // sur la ligne d'avant, faute de place
            emit(before);
            emit(line);
            emit("".alignLeft(column) + text);
        } else {
            emit("".alignLeft(column - before.length) + before + text);
        }
    }

    private method writeIncludes() {
        let seen: string[] = [];
        for (let i, e in externs) {
            let path = e.path;
            let name = if (path != null) "\"${path}\"" else "<${e.file.text}>";
            if (seen.contains(name)) { continue; }
            seen.push(name);
            here = files[ranks[i]];
            place(e.file.span, "#include", name);
        }
    }

    // --- Les types ---

    private method(int) indexOf(all: TypeSymbol[], type: Type) { return all.indexOf(type.symbol!)!; }

    // Le type d'une valeur telle que Gallop la donne et la reçoit.
    private method(string) known(type: Type) {
        let base = underlying(type);
        return match (base.shape) {
            Void => "void ";
            Bool => "bool ";
            Char => "uint32_t ";
            Float => "float ";
            Double => "double ";
            String => "const char *";
            Foreign => "void *";
            Struct => "gp_s${indexOf(structs, base)} " + (if (isNullable(type)) "*" else "");
            Function => "gp_function ";
            List(element) => known(element) + "*";
            else => "int64_t ";
        };
    }

    // Le vrai type, dans une fonction que le C appelle.
    private method(string) real(type: Type) {
        let base = underlying(type);
        return match (base.shape) {
            Foreign => "gp_x${indexOf(objects, base)} ";
            Struct => "gp_r${indexOf(structs, base)} " + (if (isNullable(type)) "*" else "");
            else => known(type);
        };
    }

    // Le type d'une fonction donnée au C, telle qu'il la voit : void (*)(int64_t)
    private method(string) realFunction(type: Type) {
        let params = if (type.shape is Function(params, _)) params.map(real) else [];
        return "${real(elementOf(type))}(*)(${if (params.length > 0) params.join(", ") else "void"})";
    }

    // De Gallop au C.
    private method(string) toC(type: Type, value: string) {
        let base = underlying(type);
        return if (isStruct(base)) "gp_to${indexOf(structs, base)}(${value})" else value;
    }

    // Du C à Gallop.
    private method(string) fromC(type: Type, value: string) {
        let base = underlying(type);
        return match (base.shape) {
            Char => "gp_letter(${value})";
            String => "gp_text_in((void *)(intptr_t)${value}, GP_ROOM(${value}))";
            Foreign => "(void *)(intptr_t)${value}";            // toujours valide en C : une erreur de type est signalée par `verify`
            Struct => "gp_from${indexOf(structs, base)}(${value})";
            else => "(${known(type)})${value}";
        };
    }

    // Le compilateur C vérifie que cette valeur est bien de la sorte annoncée. Selon la langue du système, il n'affiche pas les accents.
    private method verify(span: Span, value: string, type: Type, start: string) {
        let base = underlying(type);
        let test = match (base.shape) {
            Int, Char => "GP_INT(${value})";
            Float, Double, Bool => "GP_NUMBER(${value})";
            String => "GP_TEXT(${value})";
            Foreign => "GP_ADDRESS(${value}, __typeof__(*(gp_x${indexOf(objects, base)})0))";
            Struct => "GP_ADDRESS(${value}, gp_r${indexOf(structs, base)})";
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

    // Une struct telle que Gallop la donne et la reçoit. Celles qu'elle contient la précèdent déjà.
    private method writeShape(s: TypeSymbol, number: int) {
        emit("typedef struct {");
        for (let i, f in s.fields) {
            let size = sizeOf(f.type);
            emit(if (size != null) "${known(elementOf(f.type))}gp_f${i}[${size}];" else "${known(f.type)}gp_f${i};");
        }
        emit("} gp_s${number};");
    }

    private method writeStruct(s: TypeSymbol, number: int) {
        emit("static gp_r${number} gp_to${number}(gp_s${number} gp_v) {");
        emit("gp_r${number} gp_r;");
        emit("memset(&gp_r, 0, sizeof gp_r);");
        for (let i, f in s.fields) {
            let own = f.decl.name.text;
            let span = f.decl.name.span;
            let size = sizeOf(f.type);
            if (size != null) {
                let element = elementOf(f.type);
                place(span, "for (int64_t i = 0; i < ${size}; i++) gp_r.", "${own}[i] = ${toC(element, "gp_v.gp_f${i}[i]")};");
                if (!isStruct(element)) { verify(span, "gp_r.${own}[0]", element, "un element de ${own} n'est pas "); }
                place(span, "", "_Static_assert(sizeof gp_r.${own} / sizeof gp_r.${own}[0] == ${size}, "
                    + "${quotedC("${own} n'a pas ${size} elements en C")});");
            } else if (isText(underlying(f.type))) {
                verify(span, "gp_r.${own}", f.type, "${own} n'est pas ");
                emit("gp_text_into(&gp_r.${own}, GP_ROOM(gp_r.${own}), gp_v.gp_f${i});");
            } else {
                place(span, "gp_r.", "${own} = ${toC(f.type, "gp_v.gp_f${i}")};");
                if (!isStruct(f.type)) { verify(span, "gp_r.${own}", f.type, "${own} n'est pas "); }
            }
        }
        emit("return gp_r;");
        emit("}");

        emit("static gp_s${number} gp_from${number}(gp_r${number} gp_v) {");
        emit("gp_s${number} gp_r;");
        emit("memset(&gp_r, 0, sizeof gp_r);");
        for (let i, f in s.fields) {
            let own = f.decl.name.text;
            let size = sizeOf(f.type);
            emit("#line ${rowOf(f.decl.name.span)} ${quotedC(here.path)}");
            if (size != null) { emit("for (int64_t i = 0; i < ${size}; i++) gp_r.gp_f${i}[i] = ${fromC(elementOf(f.type), "gp_v.${own}[i]")};"); }
            else { emit("gp_r.gp_f${i} = ${fromC(f.type, "gp_v.${own}")};"); }
        }
        emit("return gp_r;");
        emit("}");
    }

    // --- Fonctions et constantes ---

    private method writeFunction(m: MethodSymbol, number: int) {
        let name = m.decl.name;
        let params: string[] = [];
        for (let i, type in m.params) {
            params.push("${known(type)}gp_p${i}");
            if (isStructs(type)) { params.push("int64_t gp_n${i}"); }
        }
        isKeeping = m.params.any(isStructs);
        let mayKeep = isKeeping || isStruct(underlying(m.result));
        emit("GP_SHOWN ${known(m.result)}gp_c${number}(${if (params.length > 0) params.join(", ") else "void"}) {");
        if (mayKeep) { emit("gp_fresh();"); }
        let args: string[] = [];
        for (let i, type in m.params) { args.push(writeArgument(type, i)); }
        let isConstant = m.decl.isValue;
        let call = if (isConstant) name.text else "${name.text}(${args.join(", ")})";
        if (isVoid(m.result)) { place(name.span, "", call + ";"); }
        else if (isStruct(m.result)) { place(name.span, "gp_r${indexOf(structs, m.result)} gp_r = ", call + ";"); }
        else {
            place(name.span, "__auto_type gp_r = ", call + ";");
            verify(name.span, "gp_r", m.result, "${name.text} ${if (isConstant) "n'est" else "ne renvoie"} pas ");
            emit("#line ${rowOf(name.span)} ${quotedC(here.path)}"); // pour ce que cette erreur entraîne
        }
        // Le résultat peut désigner un élément d'un tableau : il est converti avant que le reste ne disparaisse.
        if (!isVoid(m.result)) { emit("${known(m.result)}gp_result = ${result(m.result)};"); }
        for (let i, type in m.params) {
            if (!isStructs(type)) { continue; }
            emit("for (int64_t i = 0; i < gp_n${i}; i++) gp_p${i}[i] = gp_from${indexOf(structs, elementOf(type))}(gp_a${i}[i]);");
            emit("free(gp_a${i});");
        }
        if (!isVoid(m.result)) { emit("return gp_result;"); }
        emit("}");
    }

    private method(bool) isStructs(type: Type) { return isList(type) && isStruct(elementOf(type)); }

    private method(string) result(type: Type) {
        let base = underlying(type);
        if (isStruct(base) && isNullable(type)) { return "gp_r ? gp_shown(&(gp_s${indexOf(structs, base)}[1]){${fromC(base, "*gp_r")}}, sizeof(gp_s${indexOf(structs, base)})) : NULL"; }
        if (isText(base) && isKeeping) { return "gp_text_in((void *)(intptr_t)gp_r, gp_r ? strlen((void *)(intptr_t)gp_r) + 1 : 0)"; }
        return fromC(type, "gp_r");
    }

    // Prépare un argument, et renvoie ce que l'on écrit dans l'appel.
    private method(string) writeArgument(type: Type, i: int) {
        let base = underlying(type);
        match (base.shape) {
            Function => return "(${realFunction(base)})gp_p${i}";
            Foreign => return "(gp_x${indexOf(objects, base)})gp_p${i}";
            Struct => {
                let number = indexOf(structs, base);
                if (!isNullable(type)) { emit("gp_r${number} gp_a${i} = gp_to${number}(gp_p${i});"); return "gp_a${i}"; }
                emit("gp_r${number} gp_a${i};");
                emit("if (gp_p${i}) gp_a${i} = gp_to${number}(*gp_p${i});");
                return "(gp_p${i} ? &gp_a${i} : NULL)";
            }
            List(element) => {
                if (underlying(element).shape is Foreign) { return "((gp_x${indexOf(objects, underlying(element))} *)gp_p${i})"; }
                if (!isStruct(element)) { return "gp_p${i}"; }
                let number = indexOf(structs, element);     // le C reçoit une copie du tableau, faite de ses propres struct
                emit("gp_r${number} *gp_a${i} = calloc(gp_n${i} ? gp_n${i} : 1, sizeof *gp_a${i});");
                emit("if (!gp_a${i}) abort();");
                emit("for (int64_t i = 0; i < gp_n${i}; i++) gp_a${i}[i] = gp_to${number}(gp_p${i}[i]);");
                return "gp_a${i}";
            }
            else => return "gp_p${i}";
        }
    }

    // --- Fonctions données au C ---

    // Le C appelle gp_o, qui appelle celle de Gallop. gp_b reçoit l'adresse de la seconde, et donne la première.
    private method writeCallback(type: Type, number: int) {
        let params = if (type.shape is Function(params, _)) params else [];
        let result = elementOf(type);
        let given: string[] = [];
        let kinds: string[] = [];
        let args: string[] = [];
        for (let i, p in params) { given.push("${real(p)}gp_p${i}"); kinds.push(known(p)); }
        emit("static gp_function gp_t${number};");
        emit("static ${real(result)}gp_o${number}(${if (params.length > 0) given.join(", ") else "void"}) {");
        if (params.any(p => isStruct(underlying(p)))) { emit("gp_fresh();"); }
        for (let i, p in params) {
            let base = underlying(p);
            if (isStruct(base) && isNullable(p)) {
                emit("gp_s${indexOf(structs, base)} gp_a${i};");
                emit("if (gp_p${i}) gp_a${i} = ${fromC(base, "*gp_p${i}")};");
                args.push("(gp_p${i} ? &gp_a${i} : NULL)");
            } else { args.push(fromC(p, "gp_p${i}")); }
        }
        let call = "((${known(result)}(*)(${if (params.length > 0) kinds.join(", ") else "void"}))gp_t${number})(${args.join(", ")})";
        emit(if (isVoid(result)) call + ";" else "return ${toC(result, call)};");
        emit("}");
        emit("GP_SHOWN gp_function gp_b${number}(gp_function gp_f) { gp_t${number} = gp_f; return (gp_function)gp_o${number}; }");
    }
}

// Écrit avant les fichiers C, dont les macros pourraient changer ces noms.
private let HELPERS = """
    // Avec -O2, GCC pour ARM64 oublie parfois le signe d'un entier reçu dans une struct : vu avec sa version 15.2, et dans du C sans Gallop.
    #if defined(__aarch64__) && defined(__GNUC__) && !defined(__clang__)
    #pragma GCC optimize("no-split-wide-types")
    #endif
    #define _GNU_SOURCE
    #include <stdbool.h>
    #include <stddef.h>
    #include <stdint.h>
    #include <stdlib.h>
    #include <string.h>
    #include <pthread.h>
    typedef void (*gp_function)(void);
    #define GP_SHOWN __attribute__((visibility("default")))
    #define GP_NUMBER(v) (__builtin_classify_type(v) != 5 && __builtin_classify_type(v) != 12 && __builtin_classify_type(v) != 13)
    #define GP_INT(v) _Generic((v), float: 0, double: 0, long double: 0, default: GP_NUMBER(v))
    #define GP_TEXT(v) _Generic((v), char *: 1, const char *: 1, unsigned char *: 1, const unsigned char *: 1, default: 0)
    #define GP_ADDRESS(v, type) _Generic((v), type *: 1, const type *: 1, void *: 1, const void *: 1, default: 0)
    // Un texte peut aussi être rangé dans la struct elle-même : char nom[32]. `room` est alors sa place, et 0 pour un char *.
    #define GP_ROOM(f) (__builtin_types_compatible_p(__typeof__(f), __typeof__((f) + 0)) ? 0 : sizeof(f))
    static void gp_text_into(void *field, size_t room, const char *s) {
        if (!room) {
            memcpy(field, &s, sizeof s);
            return;
        }
        size_t n = s ? strlen(s) : 0;
        if (n >= room) for (n = room - 1; n && ((unsigned char)s[n] & 0xC0) == 0x80;) n--; // sans couper une lettre
        memcpy(field, s ? s : "", n); // la suite est déjà à zéro
    }
    // Ce que Gallop va lire juste après, et qui n'existerait plus : gardé jusqu'au prochain échange de ce fil avec le C.
    static pthread_key_t gp_kept;
    static void gp_forget(void *all) {
        while (all) {
            void *next = *(void **)all;
            free(all);
            all = next;
        }
    }
    __attribute__((constructor)) static void gp_open(void) { pthread_key_create(&gp_kept, gp_forget); }
    static void gp_fresh(void) {
        void *all = pthread_getspecific(gp_kept);
        if (!all) return;
        pthread_setspecific(gp_kept, NULL);
        gp_forget(all);
    }
    static void *gp_shown(const void *from, size_t size) {
        void **block = malloc(16 + size);
        if (!block) abort();
        *block = pthread_getspecific(gp_kept);
        pthread_setspecific(gp_kept, block);
        return memcpy(block + 2, from, size);
    }
    static const char *gp_text_in(const char *s, size_t room) {
        if (!room || !s) return s;
        size_t n = strnlen(s, room);
        char *copy = gp_shown(s, n + 1);
        copy[n] = 0;
        return copy;
    }
    static uint32_t gp_letter(int64_t c) { return c < 0 || c > 0x10FFFF || (c >= 0xD800 && c < 0xE000) ? 0xFFFD : (uint32_t)c; }
    """;

// Le compilateur C n'a pas pu faire le pont.
exception NoBridge { reason: string; }

// Le nombre d'octets de ce texte en UTF-8.
method(int) byteLength(text: string) {
    var length = 0;
    for (let c in text) {
        let code = int(c);
        length += if (code < 0x80) 1 else if (code < 0x800) 2 else if (code < 0x10000) 3 else 4;
    }
    return length;
}

// Littéral de chaîne C. L'octal sur trois chiffres évite toute ambiguïté.
method(string) quotedC(text: string) {
    var result = "\"";
    for (let c in text) {
        if (c == '\n') { result += "\\n"; }
        else if (c < ' ' || c > '~' || c is '"' or '\\' or '?') {
            for (let b in "${c}".toBytes()) { result += "\\${b / 64}${b / 8 % 8}${b % 8}"; }
        } else { result += c; }
    }
    return result + '"';
}

test "compte les octets d'un texte" {
    check(byteLength("aé€😀") == 10);
}

test "écrit un texte pour le C" {
    check(quotedC("Bonjour !") == "\"Bonjour !\"");
    check(quotedC("a\nb") == "\"a\\nb\"");
    check(quotedC("\"\\") == "\"\\042\\134\"");
    check(quotedC("??=") == "\"\\077\\077=\"");             // « ??= » serait un trigraphe
    check(quotedC("é1") == "\"\\303\\2511\"");              // le 1 ne fait pas partie du code
}
