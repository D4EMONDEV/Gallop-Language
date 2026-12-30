// Ce qu'un programme échange avec une bibliothèque C, annoncé par un bloc « extern ». La traduction est dans m_foreign.gp et bridge.gp.
import ast;
import modules;
import source;
import type;

// Où ce type est écrit.
enum Way {
    Param, Result, Field,
    GivenParam, GivenResult,    // d'une fonction de Gallop donnée au C
}

// Un nombre entier dont on dit la taille, dans le bloc d'une bibliothèque : le nombre d'octets, négatif s'il a un signe. Partout ailleurs,
// c'est un « int » ordinaire.
method(int?) sizeOfWhole(name: string) {
    return match (name) {
        "int8" => -1; "int16" => -2; "int32" => -4; "int64" => 8; "uint8" => 1; "uint16" => 2; "uint32" => 4;
        else => null;
    };
}

// La taille écrite par ce type, s'il en dit une.
method(int?) writtenSize(ref: TypeRef?) { return if (ref != null && ref.shape is Named(name, _)) sizeOfWhole(name) else null; }

// Le type des éléments, dans int32[] ou int32[3].
method(TypeRef?) elementRef(ref: TypeRef?) {
    return if (ref == null) null else match (ref.shape) { List(element) => element; Fixed(element, _) => element; Brackets(element, _) => element; else => null; };
}

// Ce qui manque à un type écrit dans le bloc d'une bibliothèque.
struct Unsized {
    span: Span;
    message: string;
}

// Une bibliothèque compilée ne dit pas la taille de ses nombres. Ceux qu'on lui donne passent toujours ; ceux qui viennent d'elle, et ceux
// d'un tableau ou d'une struct, seraient mal lus.
method(Unsized?) findUnsized(ref: TypeRef, way: Way) {
    match (ref.shape) {
        Named(name, _) => {
            if (way is Param or GivenResult) { return null; }
            if (name == "int") {
                return Unsized { span: ref.span, message: "Je ne connais pas la taille de ce nombre : la bibliothèque ne la dit pas.\nSolution : écris « int32 », le plus courant, « uint32 » "
                    + "s'il n'est jamais négatif, ou « int64 »." };
            }
            if (name == "char") {
                return Unsized { span: ref.span, message: "Une bibliothèque range un caractère dans un nombre.\nSolution : dis sa taille, comme « uint8 » ou « uint32 » ; "
                    + "« char(n) » en fait ensuite un caractère." };
            }
            return null;
        }
        List(element) => return findUnsized(element, Way.Field);
        Fixed(element, _) => return findUnsized(element, Way.Field);
        Brackets(element, _) => return findUnsized(element, Way.Field);
        Function(params, result) => {
            for (let p in params) { if (let found = findUnsized(p, Way.GivenParam)) { return found; } }
            return findUnsized(result, Way.GivenResult);
        }
        else => return null;
    }
}

// La struct que contient ce type, s'il y en a une.
private method(TypeSymbol?) structIn(type: Type) {
    return match (type.shape) {
        Struct => type.symbol;
        Nullable(base) => structIn(base);
        List(element) => structIn(element);
        Fixed(element, _) => structIn(element);
        Function(params, result) => (params + [result]).map(structIn).find(s => s != null);
        else => null;
    };
}

// Une struct d'un fichier .h n'a pas de forme connue de Gallop, et celle d'une bibliothèque n'est pas connue du compilateur C.
method(string?) obstacleBetween(type: Type, block: Extern) {
    let header = structIn(type)?.decl?.header;
    if (header == null || header.isShared() == block.isShared()) { return null; }
    return if (block.isShared()) "seul le compilateur C sait comment elle est rangée, d'après « ${header.file.text} ».\nSolution : décris-la aussi dans ce bloc"
        else "elle est décrite pour la bibliothèque « ${header.label()} ».\nSolution : annonce-la aussi dans ce bloc";
}

// Pourquoi une valeur de ce type ne peut pas passer par là ; null si rien ne l'empêche.
method(string?) obstacleForC(type: Type, way: Way) {
    let isParam = way == Way.Param;
    match (type.shape) {
        Error, Bool, Char, Int, Float, Double, Foreign => return null;
        Void => return if (way is Result or GivenResult) null else "rien n'est attendu";
        String => return if (way == Way.GivenResult) "le C ne saurait pas quand libérer ce texte" else null;
        Nullable(base) => match (base.shape) {
            String, Foreign, Function => return obstacleForC(base, way);
            Struct => { // l'adresse d'une struct, ou NULL
                if (way == Way.Field) { return "le champ contient une adresse.\nSolution : écris une classe à la place de cette struct"; }
                if (way == Way.GivenResult) { return "le C recevrait l'adresse d'une valeur qui n'existe plus"; }
                return obstacleForC(base, way);
            }
            else => return if (isPlain(base)) "seuls un texte, un objet du C, une struct du C ou une fonction peuvent y être null"
                else obstacleForC(base, way);
        }
        Struct => {
            let symbol = type.symbol!;
            if (symbol.decl.header == null) {
                return "c'est une ${kindText(symbol.decl.kind)} de Gallop.\nSolution : pour l'échanger avec le C, déclare-la dans un bloc « extern »";
            }
            if (way == Way.GivenResult && hasRefs(type)) { return "cette struct contient un texte, que le C ne saurait pas quand libérer"; }
            return null;
        }
        List(element) => {
            if (!isParam) { return "le C ne dit pas combien un tableau a d'éléments.\nSolution : donne-lui plutôt un tableau à remplir"; }
            if (element.shape is Foreign) { return "le C peut y mettre une adresse nulle.\nSolution : écris « ${typeName(element)}?[] »"; }
            let isObject = isNullable(element) && underlying(element).shape is Foreign;
            let isKnown = isStruct(element) && obstacleForC(element, way) == null;
            return if (isPlain(element) || isObject || isKnown) null
                else "seul un tableau de nombres, de « bool », de « char », d'objets du C ou de struct du C a la même forme en C";
        }
        Fixed(element, _) => {
            if (way != Way.Field) { return "le C reçoit l'adresse des éléments.\nSolution : écris « ${typeName(element)}[] »"; }
            return if (sizeOf(element) != null) "un tableau n'y a qu'une dimension" else obstacleForC(element, way);
        }
        Function(params, result) => {
            if (!isParam) { return "une fonction ne peut qu'être donnée au C, comme argument"; }
            for (let p in params) {
                let obstacle = obstacleForC(p, Way.GivenParam);
                if (obstacle != null) { return "pour son paramètre « ${typeName(p)} », ${obstacle}"; }
            }
            let obstacle = obstacleForC(result, Way.GivenResult);
            return if (obstacle != null) "pour son résultat « ${typeName(result)} », ${obstacle}" else null;
        }
        else => return "ce type n'existe que dans Gallop";
    }
}

// Le chemin d'un fichier C, tel que deux blocs « extern » qui l'annoncent l'écrivent de la même façon : outils/../pont.c et
// pont.c sont le même fichier.
method(string) shortPath(path: string) {
    let parts: string[] = [];
    for (let i, part in path.split('/')) {
        let last = if (parts.length > 0) parts.last() else "";
        if (part == "." || part == "" && i > 0) { continue; }
        if (part == ".." && last != "" && last != "..") { parts.pop(); } else { parts.push(part); }
    }
    return parts.join("/");
}

test "connaît la taille des nombres" {
    check(sizeOfWhole("int32") == -4);
    check(sizeOfWhole("uint8") == 1);
    check(sizeOfWhole("int") == null);
}

test "raccourcit le chemin d'un fichier C" {
    check(shortPath("pont.c") == "pont.c");
    check(shortPath("./outils/../pont.c") == "pont.c");
    check(shortPath("../../a//b/./pont.c") == "../../a/b/pont.c");
    check(shortPath("/usr/../pont.c") == "/pont.c");
}

// Ce que le compilateur C doit savoir de ces blocs : les bibliothèques, et où chercher les fichiers du programme.
method(string[]) linkOptions(modules: Module[]) {
    let options = ["-lm"];
    for (let m in modules) {
        for (let e in m.tree.externs) {
            if (m.isLibrary || e.isShared()) { continue; }      // chargée quand le programme démarre, ou trouvée par lui
            let added = e.libraries.map(l => "-l" + l.text);
            if (e.path != null) { added.push("-iquote."); }
            for (let option in added) { if (!options.contains(option)) { options.push(option); } }
        }
    }
    return options;
}

method(string) whyMadeInC(name: string) {
    return "« ${name} » est un objet du C : c'est une fonction du C qui le crée, et qui renvoie « ${name} » ou « ${name}? ».";
}

// Une valeur du C, là où le compilateur doit la connaître.
method(string) whyForeign(name: string, subject: string) {
    return "« ${name} » vient du C : sa valeur n'est connue qu'une fois le programme lancé, et ${subject} est fixée d'avance.";
}
