// Les types d'un programme et ses déclarations, une fois leurs noms résolus.
import ast;
import modules;

// Chaque type n'existe qu'une fois : deux types sont égaux si c'est le même objet.
class Type {
    let id: int;
    let shape: TypeShape;
    weak var symbol: TypeSymbol?;   // Struct, Class et Enum ; faible, car ses champs mènent souvent ici
    var number: int = 0;            // List et Map : voir c_names.gp
}

enum TypeShape {
    Error,                          // déjà signalé : ne provoque pas d'autre message
    Untyped,                        // [] ou [null] : le type viendra du contexte
    Lambda,                         // x => ... dont les types viendront du contexte
    Void, Null, Bool, Char, Int, Float, Double, String,
    Struct, Class, Enum,
    Nullable(base: Type),
    List(element: Type),
    Map(value: Type, key: Type),
    Function(params: Type[], result: Type),
}

class TypeSymbol {
    let decl: TypeDecl;
    let module: Module;
    let type: Type;
    let hasData: bool;              // enum dont au moins un cas transporte des données
    var label: string;              // nom affiché, avec le fichier si deux types portent le même
    var hasRefs: bool = false;      // contient, même indirectement, une référence comptée
    var visit: Visit = Visit.New;
    var number: int = 0;            // voir c_names.gp
    let cases: CaseSymbol[] = [];
    let fields: FieldSymbol[] = [];
    let constructors: MethodSymbol[] = [];
    let methods: MethodSymbol[] = [];

    method(string) name() { return decl.name.text; }
    method(bool) isClass() { return decl.kind == DeclKind.Class; }
    method(bool) isEnum() { return decl.kind == DeclKind.Enum; }
    method(bool) hasMethod(name: string) { return methods.any(m => m.decl.name.text == name); }
    method(FieldSymbol?) findField(name: string) { return fields.find(f => f.decl.name.text == name); }
    method(CaseSymbol?) findCase(name: string) { return cases.find(c => c.name.text == name); }
}

enum Visit { New, Started, Done }   // pour trouver les struct qui se contiennent elles-mêmes

class CaseSymbol {
    let name: Name;
    let index: int;
    let fields: FieldSymbol[] = [];
}

class FieldSymbol {
    let decl: Field;
    let index: int;
    var type: Type;

    method(bool) isVar() { return decl.binding == Binding.Var || decl.binding == Binding.WeakVar; }
    method(bool) isWeak() { return decl.binding == Binding.WeakVar; }
}

class MethodSymbol {
    let decl: Method;
    let module: Module;
    weak var owner: TypeSymbol?;    // null pour une méthode globale
    var number: int = 0;            // voir c_names.gp
    let result: Type;
    let params: Type[] = [];
}

// Crée les types, et répond aux questions sur eux.
class Types {
    let error: Type = Type { id: 0, shape: TypeShape.Error };
    let untypedType: Type = Type { id: 1, shape: TypeShape.Untyped };
    let lambdaType: Type = Type { id: 2, shape: TypeShape.Lambda };
    let nullType: Type = Type { id: 3, shape: TypeShape.Null };
    let voidType: Type = Type { id: 4, shape: TypeShape.Void };
    let boolType: Type = Type { id: 5, shape: TypeShape.Bool };
    let charType: Type = Type { id: 6, shape: TypeShape.Char };
    let intType: Type = Type { id: 7, shape: TypeShape.Int };
    let floatType: Type = Type { id: 8, shape: TypeShape.Float };
    let doubleType: Type = Type { id: 9, shape: TypeShape.Double };
    let stringType: Type = Type { id: 10, shape: TypeShape.String };
    let builtins: Type[string] = [];    // ceux qui s'écrivent, par leur nom
    var nextId: int = 11;
    // Les types déjà créés à partir d'autres, retrouvés par le numéro de ceux-ci.
    let nullables: Type[int] = [];
    let lists: Type[int] = [];
    let maps: Type[string] = [];
    let functions: Type[string] = [];

    constructor() {
        for (let type in [voidType, boolType, charType, intType, floatType, doubleType, stringType]) {
            builtins[typeName(type)] = type;
        }
    }

    method(Type) create(shape: TypeShape) {
        nextId++;
        return Type { id: nextId - 1, shape: shape };
    }

    method(Type) nullable(base: Type) { // déjà T? : inchangé
        if (isNullable(base)) { return base; }
        if (!nullables.contains(base.id)) { nullables[base.id] = create(TypeShape.Nullable(base)); }
        return nullables[base.id]!;
    }

    method(Type) list(element: Type) {
        if (!lists.contains(element.id)) { lists[element.id] = create(TypeShape.List(element)); }
        return lists[element.id]!;
    }

    method(Type) map(value: Type, key: Type) {
        let id = "${value.id} ${key.id}";
        if (!maps.contains(id)) { maps[id] = create(TypeShape.Map(value, key)); }
        return maps[id]!;
    }

    method(Type) function(params: Type[], result: Type) {
        let id = "${params.map(p => "${p.id}").join(" ")} => ${result.id}";
        if (!functions.contains(id)) { functions[id] = create(TypeShape.Function(params, result)); }
        return functions[id]!;
    }
}

// Le nom du type tel qu'il s'écrit en Gallop.
method(string) typeName(type: Type) {
    return match (type.shape) {
        Error => "?";
        Untyped => "[]";
        Lambda => "fonction";
        Void => "void";
        Null => "null";
        Bool => "bool";
        Char => "char";
        Int => "int";
        Float => "float";
        Double => "double";
        String => "string";
        Struct, Class, Enum => type.symbol!.label;
        Nullable(base) => partName(base) + "?";
        List(element) => partName(element) + "[]";
        Map(value, key) => "${partName(value)}[${typeName(key)}]";
        Function(params, result) => "(${params.map(p => typeName(p)).join(", ")}) => ${typeName(result)}";
    };
}

private method(string) partName(type: Type) { // ((int) => bool)[] : tableau de fonctions
    return match (type.shape) {
        Function => "(${typeName(type)})";
        else => typeName(type);
    };
}

// Retire le « ? » éventuel : T? donne T, T donne T.
method(Type) underlying(type: Type) {
    return match (type.shape) {
        Nullable(base) => base;
        else => type;
    };
}

method(bool) isNullable(type: Type) { return type != underlying(type); }

method(bool) holdsFloat(type: Type) { // float, float?, float[]...
    return match (type.shape) {
        Float => true;
        Nullable(base) => holdsFloat(base);
        List(element) => holdsFloat(element);
        Map(value, _) => holdsFloat(value);
        Function(_, result) => holdsFloat(result);
        else => false;
    };
}

method(bool) isNumeric(type: Type) {
    return match (type.shape) { Int, Float, Double => true; else => false; };
}

method(bool) isClass(type: Type) { return match (type.shape) { Class => true; else => false; }; }

method(bool) isText(type: Type) { return match (type.shape) { String => true; else => false; }; }
method(bool) isInt(type: Type) { return match (type.shape) { Int => true; else => false; }; }
method(bool) isChar(type: Type) { return match (type.shape) { Char => true; else => false; }; }
method(bool) isVoid(type: Type) { return match (type.shape) { Void => true; else => false; }; }
method(bool) isMap(type: Type) { return match (type.shape) { Map => true; else => false; }; }
method(bool) isEnum(type: Type) { return match (type.shape) { Enum => true; else => false; }; }

method(bool) isPrintable(type: Type) {
    return match (type.shape) {
        Int, Float, Double, Bool, Char, String, Error => true;
        Enum => !type.symbol!.hasData;
        else => false;
    };
}

// Une valeur de ce type contient-elle des références à compter ?
method(bool) hasRefs(type: Type) {
    return match (type.shape) {
        Nullable(base) => hasRefs(base);
        String, Class, List, Map, Function => true;
        Struct => type.symbol!.hasRefs;
        Enum => type.symbol!.hasData;
        else => false;
    };
}

// Une clé est une valeur simple et immuable. Pas de décimaux : nan != nan, et 0.1 + 0.2
// ne retrouverait pas 0.3.
method(bool) isKey(type: Type) {
    return match (type.shape) {
        String, Int, Char, Bool => true;
        Enum => !type.symbol!.hasData;
        else => false;
    };
}
