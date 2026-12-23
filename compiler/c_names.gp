// Les noms et les types C des types, méthodes et variables du programme.
import c_output;
import type;
import typed;

// Donne un numéro à chaque chose la première fois que son nom C est écrit.
class Names {
    let lists: Type[] = [];         // types T[] utilisés par le code produit : il faudra écrire leurs fonctions
    let maps: Type[] = [];          // de même pour T[K]
    var lastType: int = 0;
    var lastMethod: int = 0;
    var lastVariable: int = 0;
    var lastLambda: int = 0;

    method(string) symbol(s: TypeSymbol) {
        if (s.number == 0) { lastType++; s.number = lastType; }
        return "gp_${if (s.isClass()) "class" else if (s.isEnum()) "enum" else "struct"}_${numbered(s.name(), s.number)}";
    }

    method(string) function(m: MethodSymbol) {
        if (m.number == 0) { lastMethod++; m.number = lastMethod; }
        let owner = m.owner;
        let name = numbered(if (m.decl.isConstructor && owner != null) owner.name() else m.decl.name.text, m.number);
        return if (owner != null) "gp_method_${numbered(owner.name(), owner.number)}_${name}" else "gp_method_${name}";
    }

    method(string) variable(v: Variable) { // « gp_ » est réservé aux noms ajoutés ici
        if (v.number == 0) { lastVariable++; v.number = lastVariable; }
        let name = numbered(v.name, v.number);
        return if (name.startsWith("gp_")) "_" + name else name;
    }

    method(string) lambda(l: Lambda) {
        if (l.number == 0) { lastLambda++; l.number = lastLambda; }
        return "gp_lambda_${l.number}";
    }

    method(string) field(f: FieldSymbol) { return numbered(f.decl.name.text, f.index); }

    method(string) list(type: Type) {
        if (type.number == 0) { lists.push(type); type.number = lists.length; }
        return "gp_array_${type.number}";
    }

    method(string) map(type: Type) {
        if (type.number == 0) { maps.push(type); type.number = maps.length; }
        return "gp_map_${type.number}";
    }

    // La struct qui représente T?, pour ce T.
    method(string) optional(type: Type) {
        return match (type.shape) {
            Bool => "gp_opt_bool";
            Char => "gp_opt_char";
            Int => "gp_opt_int";
            Float => "gp_opt_float";
            Double => "gp_opt_double";
            else => "gp_opt_${symbol(type.symbol!)}";
        };
    }

    method(string) nothing(type: Type) {
        return if (isValueOptional(type)) "((${optional(underlying(type))}){0})" else "NULL";
    }

    // Le type C, à faire suivre directement par un nom : « int64_t » suivi d'une espace, ou « gp_string * ».
    method(string) type(t: Type) {
        return match (t.shape) {
            Void => "void ";
            Bool => "bool ";
            Char => "uint32_t ";
            Int => "int64_t ";
            Float => "float ";
            Double => "double ";
            String => "gp_string *";
            Struct => symbol(t.symbol!) + " ";
            Class => symbol(t.symbol!) + " *";
            Enum => symbol(t.symbol!) + (if (hasRefs(t)) " *" else " ");
            Nullable(base) => if (isValueOptional(t)) optional(base) + " " else type(base);
            List => "gp_array *";
            Map => "gp_map *";
            Function => "gp_func *";
            Error, Untyped, Lambda, Null => "void *";
        };
    }
}

// Nom C lisible et unique : le numéro évite les conflits avec les surcharges, les variables masquées et les mots-clés
// du C.
private method(string) numbered(name: string, number: int) {
    var result = "";
    for (let c in name) {
        if (c < '\u{80}') { result += c; }
        else { for (let b in bytesOf(c)) { result += "u${hex(b / 16)}${hex(b % 16)}"; } }
    }
    return "${result}_${number}";
}

private method(char) hex(digit: int) { return "0123456789abcdef"[digit]; }

// Un enum sans données est un entier. Dès qu'un de ses cas en transporte, c'est un pointeur vers un objet immuable
// { tag, données du cas } ; il peut ainsi se contenir lui-même (un arbre, par exemple). Les cas sans données sont alors
// des constantes.
//
// T? est un simple pointeur, éventuellement NULL, si T est lui-même un pointeur. Sinon c'est une struct
// { has, value }, ce que teste cette fonction.
method(bool) isValueOptional(type: Type) {
    return match (type.shape) {
        Nullable(base) => match (base.shape) {
            String, Class, List, Map, Function => false;
            Enum => !hasRefs(base);
            else => true;
        };
        else => false;
    };
}
