// Les noms et les types C des types, méthodes et variables du programme.
import c_output;
import source;
import type;
import typed;

// Donne un numéro à chaque chose la première fois que son nom C est écrit.
class Names {
    let lists: Type[] = [];         // types T[] utilisés par le code produit : il faudra écrire leurs fonctions
    let maps: Type[] = [];          // de même pour T[K]
    let compared: Type[] = [];      // types dont on compare le contenu avec « == » : voir c_equality.gp
    let hashed: Type[] = [];        // struct contenues dans des clés
    let keys: Type[] = [];          // struct qui servent de clés
    let shown: Type[] = [];         // types composés affichés : voir c_display.gp
    let thrown: Type[] = [];        // exceptions lancées ou attrapées : de même
    let read: Type[] = [];          // types lus dans un texte JSON : voir c_json.gp
    let written: Type[] = [];       // et ceux qui s'y écrivent
    var lastFixed: int = 0;
    var lastType: int = 0;
    var lastMethod: int = 0;
    var lastVariable: int = 0;
    var lastConstant: int = 0;
    var lastLambda: int = 0;

    method(string) symbol(s: TypeSymbol) {
        if (s.number == 0) { lastType++; s.number = lastType; }
        return "gp_${if (s.isClass()) "class" else if (s.isEnum()) "enum" else if (s.isInterface()) "interface"
            else "struct"}_${numbered(s.name(), s.number)}";
    }

    method(string) function(m: MethodSymbol) {
        if (m.number == 0) { lastMethod++; m.number = lastMethod; }
        if (m.decl.isTest) { return "gp_test_${m.number}"; }
        let owner = m.owner;
        let name = numbered(if (m.decl.isConstructor && owner != null) owner.name() else m.decl.name.text, m.number);
        return if (owner != null) "gp_method_${numbered(owner.name(), owner.number)}_${name}" else "gp_method_${name}";
    }

    // La fonction qui contient le corps d'une méthode. Pour celle d'une interface, ou celle que remplace une classe qui
    // hérite de la sienne, `function` désigne la fonction qui choisit selon la classe de l'objet. Pour le constructeur d'une
    // classe parente, ou qui en a une, c'est celle qui crée l'objet avant de le remplir.
    method(string) bodyOf(m: MethodSymbol) {
        let isApart = m.isInInterface() || m.isReplaced || m.decl.isConstructor && m.owner!.isInFamily();
        return if (isApart) function(m) + "_corps" else function(m);
    }

    method(string) variable(v: Variable) { // « gp_ » est réservé aux noms ajoutés ici
        if (v.number == 0) { lastVariable++; v.number = lastVariable; }
        let name = numbered(v.name, v.number);
        return if (name.startsWith("gp_")) "_" + name else name;
    }

    method(string) constant(c: ConstantSymbol) { // un tableau, ou un champ « static var »
        lastConstant++;
        return "gp_${if (c.isVar()) "static" else "constant"}_${numbered(c.name(), lastConstant)}";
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

    method(string) fixed(type: Type) { // la struct qui contient les éléments d'un T[3]
        if (type.number == 0) { lastFixed++; type.number = lastFixed; }
        return "gp_fixed_${type.number}";
    }

    method(string) map(type: Type) {
        if (type.number == 0) { maps.push(type); type.number = maps.length; }
        return "gp_map_${type.number}";
    }

    // Le nom d'une struct, d'un enum, d'un tableau ou d'un dictionnaire, début de celui de ses fonctions.
    method(string) composite(type: Type) {
        return match (type.shape) {
            Fixed => fixed(type);
            List => list(type);
            Map => map(type);
            else => symbol(type.symbol!);
        };
    }

    // La fonction qui ajoute à un texte celui d'une valeur de ce type.
    method(string) show(type: Type) {
        if (isAnyException(type)) { return "gp_error_show"; }
        if (!shown.contains(type)) { shown.push(type); }
        return "${composite(type)}_show";
    }

    // Les fonctions qui lisent et écrivent une valeur de ce type en JSON.
    method(string) reader(type: Type) {
        if (!read.contains(type)) { read.push(type); }
        return "${composite(type)}_from_json";
    }
    method(string) jsonWriter(type: Type) {
        if (!written.contains(type)) { written.push(type); }
        return "${composite(type)}_to_json";
    }

    // L'objet qui transporte une erreur de ce type, de « throw » à « catch ».
    method(string) error(type: Type) {
        if (!thrown.contains(type)) { thrown.push(type); }
        return symbol(type.symbol!) + "_error";
    }

    // La fonction qui donne le texte d'une valeur simple.
    method(string) part(type: Type) {
        return match (type.shape) {
            Enum => symbol(type.symbol!) + "_part";
            Char => "gp_part_char";
            Int => "gp_part_int";
            Float => "gp_part_float";
            Double => "gp_part_double";
            Bool => "gp_part_bool";
            else => "gp_part_string";
        };
    }

    // Le test « a == b ». `a` et `b` n'y apparaissent qu'une fois, sauf pour un T? : ce sont alors des champs ou des
    // éléments.
    method(string) equal(type: Type, a: string, b: string) {
        match (type.shape) {
            String => return "gp_string_eq(${a}, ${b})";
            Nullable(base) => {
                if (isValueOptional(type)) {
                    return "(${a}.has == ${b}.has && (!${a}.has || ${equal(base, a + ".value", b + ".value")}))";
                }
                return if (isObject(base)) "(${a} == ${b})"
                    else "(!(${a}) || !(${b}) ? ${a} == ${b} : ${equal(base, a, b)})";
            }
            else => {
                if (!hasContent(type)) { return "(${a} == ${b})"; }
                if (!compared.contains(type)) { compared.push(type); }
                return "${composite(type)}_eq(${a}, ${b})";
            }
        }
    }

    // Le nombre qui résume une clé, ou une partie d'une clé.
    method(string) hash(type: Type, value: string) {
        match (type.shape) {
            String => return "gp_hash_text(${value})";
            Struct => {
                if (!hashed.contains(type)) { hashed.push(type); }
                return "${composite(type)}_hash(${value})";
            }
            Class, Interface => return "gp_hash_mix(0, (uint64_t)${value})";        // comme gp_hash_object
            else => return "(uint64_t)${value}";
        }
    }

    // Début du nom des fonctions qui cherchent ou ajoutent une clé de ce type.
    method(string) keyFunction(type: Type, action: string) {
        match (type.shape) {
            String => return "gp_map_${action}_text";
            Class, Interface => return "gp_map_${action}_object";
            Struct => {
                if (!keys.contains(type)) { keys.push(type); }
                return "${composite(type)}_${action}";
            }
            else => return "gp_map_${action}_int";
        }
    }

    // La struct qui représente T?, pour ce T.
    method(string) optional(type: Type) {
        return match (type.shape) {
            Bool => "gp_opt_bool";
            Char => "gp_opt_char";
            Int => "gp_opt_int";
            Float => "gp_opt_float";
            Double => "gp_opt_double";
            Fixed => "gp_opt_" + fixed(type).substring(3);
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
            Interface => "gp_obj *";
            Foreign => "void *";
            Enum => symbol(t.symbol!) + (if (hasRefs(t)) " *" else " ");
            Nullable(base) => if (isValueOptional(t)) optional(base) + " " else type(base);
            List => "gp_array *";
            Fixed => fixed(t) + " ";
            Map => "gp_map *";
            Function => "gp_func *";
            AnyException => "gp_error *";
            Error, Untyped, Lambda, Param, Null => "void *";
        };
    }
}

// Nom C lisible et unique : le numéro évite les conflits avec les surcharges, les variables masquées et les mots-clés
// du C.
private method(string) numbered(name: string, number: int) {
    var result = "";
    for (let c in name) {
        if (c < '\u{80}') { result += c; }
        else { for (let b in "${c}".toBytes()) { result += "u${b.toHex(2)}"; } }
    }
    return "${result}_${number}";
}

// Un enum sans données est un entier. Dès qu'un de ses cas en transporte, c'est un pointeur vers un objet immuable
// { tag, données du cas } ; il peut ainsi se contenir lui-même (un arbre, par exemple). Les cas sans données sont alors
// des constantes.
//
// T? est un simple pointeur, éventuellement NULL, si T est lui-même un pointeur. Sinon c'est une struct
// { has, value }, ce que teste cette fonction.
method(bool) isValueOptional(type: Type) {
    return type.shape is Nullable(base) && match (base.shape) {
            String, Class, Interface, Foreign, List, Map, Function => false;
            Enum => !hasRefs(base);
            else => true;
        };
}

test "un nom C ne garde que des lettres simples" {
    check(numbered("score", 3) == "score_3");
    check(numbered("été", 12) == "uc3ua9tuc3ua9_12");
}

test "un nom C reste le même, et n'est jamais celui de Gallop" {
    let names = Names { };
    let types = Types();
    let here = Span { start: 0, length: 1 };
    let first = Variable { name: "x", span: here, type: types.intType };
    let second = Variable { name: "x", span: here, type: types.intType };
    check(names.variable(first) == "x_1");
    check(names.variable(second) == "x_2");
    check(names.variable(first) == "x_1");
    check(names.variable(Variable { name: "gp_x", span: here, type: types.intType }) == "_gp_x_3");
}

test "un type qui peut être null est un pointeur quand c'est possible" {
    let types = Types();
    check(isValueOptional(types.nullable(types.intType)));
    check(isValueOptional(types.nullable(types.fixed(types.stringType, 2))));
    check(!isValueOptional(types.nullable(types.stringType)));
    check(!isValueOptional(types.nullable(types.list(types.intType))));
    check(!isValueOptional(types.intType));
}
