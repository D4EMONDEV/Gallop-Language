// Ce qu'un programme échange avec une bibliothèque C, annoncé par un bloc « extern ». La traduction est dans c_externs.gp.
import ast;
import modules;
import type;

// Où ce type est écrit.
enum Way {
    Param, Result, Field,
    GivenParam, GivenResult,    // d'une fonction de Gallop donnée au C
}

// Pourquoi une valeur de ce type ne peut pas passer par là ; null si rien ne l'empêche.
method(string?) obstacleForC(type: Type, way: Way) {
    let isParam = way == Way.Param;
    match (type.shape) {
        Error, Bool, Char, Int, Float, Double, Foreign => return null;
        Void => return if (way == Way.Result || way == Way.GivenResult) null else "rien n'est attendu";
        String => return if (way == Way.GivenResult) "le C ne saurait pas quand libérer ce texte" else null;
        Nullable(base) => match (base.shape) {
            String, Foreign, Function => return obstacleForC(base, way);
            Struct => { // l'adresse d'une struct, ou NULL
                if (way == Way.Field) { return "écrivez une class à la place de cette struct : le champ contient une adresse"; }
                if (way == Way.GivenResult) { return "le C recevrait l'adresse d'une valeur qui n'existe plus"; }
                return obstacleForC(base, way);
            }
            else => return if (isPlain(base)) "seuls un texte, un objet du C, une struct du C ou une fonction peuvent y être null"
                else obstacleForC(base, way);
        }
        Struct => {
            let symbol = type.symbol!;
            if (symbol.decl.header == null) {
                return "c'est une ${kindText(symbol.decl.kind)} de Gallop ; pour l'échanger avec le C, déclarez-la dans un bloc « extern »";
            }
            if (way == Way.GivenResult && hasRefs(type)) { return "elle contient un texte, que le C ne saurait pas quand libérer"; }
            return null;
        }
        List(element) => {
            if (!isParam) { return "le C ne dit pas combien un tableau a d'éléments ; donnez-lui plutôt un tableau à remplir"; }
            let isKnown = isStruct(element) && obstacleForC(element, way) == null;
            return if (isPlain(element) || isKnown) null
                else "seul un tableau de nombres, de « bool », de « char » ou de struct du C a la même forme en C";
        }
        Fixed(element, _) => {
            if (way != Way.Field) { return "écrivez « ${typeName(element)}[] » : le C reçoit l'adresse des éléments"; }
            return if (sizeOf(element) != null) "un tableau n'y a qu'une dimension" else obstacleForC(element, way);
        }
        Function(params, result) => {
            if (!isParam) { return "une fonction ne peut qu'être donnée au C, comme argument"; }
            for (let p in params) {
                let obstacle = obstacleForC(p, Way.GivenParam);
                if (obstacle != null) { return "son paramètre « ${typeName(p)} » ne convient pas : ${obstacle}"; }
            }
            let obstacle = obstacleForC(result, Way.GivenResult);
            return if (obstacle != null) "son résultat « ${typeName(result)} » ne convient pas : ${obstacle}" else null;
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
            let added = e.libraries.map(l => "-l" + l.text);
            if (e.path != null) { added.push("-iquote."); }
            for (let option in added) { if (!options.contains(option)) { options.push(option); } }
        }
    }
    return options;
}

method(string) whyMadeInC(name: string) {
    return "« ${name} » est un objet du C : c'est une fonction du C qui le crée, et qui renvoie « ${name} » ou « ${name}? »";
}

// Une valeur du C, là où le compilateur doit la connaître.
method(string) whyForeign(name: string, subject: string) {
    return "« ${name} » vient du C : sa valeur n'est connue qu'une fois le programme lancé, et ${subject} est fixée d'avance";
}
