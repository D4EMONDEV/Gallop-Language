// Les types d'un programme et ses déclarations, une fois leurs noms résolus.
import ast;
import modules;
import source;
import typed;

let MAX_CELLS = 16384;  // voir cellsOf
let BYTE = 12;          // le numéro de Types.byteType

// Chaque type n'existe qu'une fois : deux types sont égaux si c'est le même objet.
class Type {
    let id: int;
    let shape: TypeShape;
    let isAbstract: bool = false;   // contient un type que l'on choisira plus tard : T, T[], Pile<T>
    weak var symbol: TypeSymbol?;   // Struct, Class, Enum, Interface et Foreign ; faible, car ses champs mènent souvent ici
    var number: int = 0;            // List, Fixed et Map : voir c_names.gp
}

enum TypeShape {
    Error,                          // déjà signalé : ne provoque pas d'autre message
    Untyped,                        // [] ou [null] : le type viendra du contexte
    Lambda,                         // x => ... dont les types viendront du contexte
    Param(name: string),            // T, dans class Pile<T> : le type que l'on choisira plus tard
    Void, Null, Bool, Char, Int, Float, Double, String,
    Struct, Class, Enum, Interface,
    Nullable(base: Type),
    List(element: Type),
    Fixed(element: Type, size: int),
    Map(value: Type, key: Type),
    Function(params: Type[], result: Type),
    AnyException,                   // e, dans catch (e) : n'importe quelle exception
    Foreign,                        // class SDL_Window; dans un bloc « extern » : l'adresse d'un objet du C
}

// Là où le programme demande une version d'un type ou d'une méthode générique, comme Pile<int>.
class Request {
    let module: Module;
    let span: Span;
    let choice: string;             // « T = int »
    let from: Request?;             // si cet endroit est lui-même dans une version : celle-ci
}

// Un type générique, comme Pile<T>, est aussi un TypeSymbol : ses `args` sont ses propres T. Chaque version demandée par
// le programme, comme Pile<int>, a le sien, dont `template` est le type générique.
class TypeSymbol {
    let decl: TypeDecl;
    let module: Module;
    let type: Type;
    let args: Type[] = [];
    weak var template: TypeSymbol? = null;
    let request: Request? = null;   // d'une version : qui l'a demandée d'abord
    var isDeclared: bool = false;   // ses champs, ses données et ses interfaces sont connus
    var hasMembers: bool = false;   // ses méthodes et ses constructeurs aussi
    var hasInherited: bool = false; // de même pour ce qu'elle reçoit de sa classe parente et de ses interfaces
    let hasData: bool;              // enum dont au moins un cas transporte des données
    var place: string = "";         // le fichier, si deux types portent le même nom
    var label: string;              // nom affiché, avec le fichier et les types choisis
    var hasRefs: bool = false;      // contient, même indirectement, une référence comptée
    var cells: int = 1;             // d'une struct : voir cellsOf
    var visit: Visit = Visit.New;
    var number: int = 0;            // voir c_names.gp
    var parent: TypeSymbol? = null;     // la classe dont une classe hérite
    var hasHeirs: bool = false;         // d'autres héritent de celle-ci
    var isCopied: bool = false;         // « with » copie des objets de cette classe, ou de celles qui en héritent
    let interfaces: TypeSymbol[] = [];  // celles qu'une classe implémente ; sa classe parente peut en ajouter
    let cases: CaseSymbol[] = [];
    let statics: ConstantSymbol[] = [];     // ses champs « static »
    let fields: FieldSymbol[] = [];         // d'abord ceux de la classe parente : ce sont les mêmes
    var firstField: int = 0;                // le premier de ses propres champs
    let constructors: MethodSymbol[] = [];  // les siens, ou ceux qu'elle reçoit de sa classe parente
    var cleanup: MethodSymbol? = null;      // le destructeur
    let methods: MethodSymbol[] = [];
    let inherited: MethodSymbol[] = [];     // qu'une classe reçoit de sa classe parente et de ses interfaces

    method(string) name() { return decl.name.text; }
    method(bool) isTemplate() { return args.length > 0 && template == null; }
    method(bool) isClass() { return decl.kind == DeclKind.Class; }
    method(bool) isEnum() { return decl.kind == DeclKind.Enum; }
    method(bool) isInterface() { return decl.kind == DeclKind.Interface; }
    method(bool) isException() { return decl.kind == DeclKind.Exception; }
    method(bool) isForeign() { return decl.kind == DeclKind.Foreign; }
    method(bool) hasMethod(name: string) { return callable().any(m => m.decl.name.text == name); }
    method(FieldSymbol?) findField(name: string) { return fields.find(f => f.decl.name.text == name); }
    method(CaseSymbol?) findCase(name: string) { return cases.find(c => c.name.text == name); }
    method(ConstantSymbol?) findStatic(name: string) { return statics.find(c => c.name() == name); }
    method(bool) hasStaticMethod(name: string) { return methods.any(m => m.decl.isStatic && m.decl.name.text == name); }
    method(bool) hasStatic(name: string) { return findStatic(name) != null || hasStaticMethod(name); }

    method(FieldSymbol[]) ownFields() { return if (firstField == 0) fields else fields.slice(firstField); }

    // Un objet de cette classe en est-il aussi un de celle-ci, ou implémente-t-il cette interface ?
    method(bool) isKindOf(other: TypeSymbol) {
        return this == other || interfaces.contains(other) || parent != null && parent!.isKindOf(other);
    }

    // Cette classe, puis celles dont elle hérite, de la plus proche à la plus lointaine.
    method(TypeSymbol[]) line() {
        let all = [this];
        var next = parent;
        while (next != null) {
            all.push(next);
            next = next.parent;
        }
        return all;
    }

    // Ses interfaces, et celles des classes dont elle hérite.
    method(TypeSymbol[]) allInterfaces() {
        let all: TypeSymbol[] = [];
        for (let c in line()) { for (let i in c.interfaces) { if (!all.contains(i)) { all.push(i); } } }
        return all;
    }

    // Son constructeur doit-il appeler celui de sa classe parente ?
    method(bool) needsSuper() { return parent != null && parent!.constructors.length > 0; }
    method(bool) isInFamily() { return parent != null || hasHeirs; }

    // Un objet vu à travers ce type peut-il être d'une classe plus précise, que « match » retrouve ?
    method(bool) hasKinds() {
        return isInterface() || hasHeirs || decl.isAbstract || template != null && template!.hasHeirs;
    }

    // Les méthodes que l'on peut appeler sur une valeur de ce type.
    method(MethodSymbol[]) callable() {
        return if (inherited.length == 0) methods else methods + inherited;
    }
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
    weak var owner: TypeSymbol? = null; // le type qui le déclare ; null pour une donnée d'enum
    let risk: Risk = Risk { };      // de sa valeur par défaut

    method(bool) isVar() { return decl.binding == Binding.Var || decl.binding == Binding.WeakVar; }
    method(bool) isWeak() { return decl.binding == Binding.WeakVar; }
    method(bool) needsValue() { return decl.value == null && !isNullable(type); } // T? vaut null par défaut
}

// Une erreur peut-elle sortir de ce code ? Voir c_risks.gp.
class Risk {
    var isReal: bool = false;
    var users: Risk[] = [];         // ce qui s'en sert sans attraper ses erreurs
}

class MethodSymbol {
    let decl: Method;
    let module: Module;
    weak var owner: TypeSymbol?;    // null pour une méthode globale
    let host: Type? = null;         // le type auquel elle s'ajoute, sans en faire partie : voir added.gp
    let args: Type[] = [];          // comme pour un type : premier<T>, ou sa version premier<int>
    let id: int = 0;                // celui d'une méthode générique ; ses versions ont le même
    let isVersion: bool = false;    // premier<int>
    var isWanted: bool = false;     // d'une version : le programme l'appelle
    var request: Request? = null;   // et c'est là
    var number: int = 0;            // voir c_names.gp
    var result: Type;
    var params: Type[] = [];
    weak var origin: MethodSymbol? = null;  // d'une version, tant que l'on n'a pas cherché ces types : voir Generics.sign
    var changedAt: Span? = null;    // où une méthode de struct modifie « this » ; voir changes.gp
    var isReplaced: bool = false;   // une classe qui hérite de la sienne en écrit une autre : voir c_writer.gp
    let risk: Risk = Risk { };

    method(string) name() { return if (decl.isConstructor && owner != null) owner!.name() else decl.name.text; }

    // Une interface donne-t-elle cette méthode, avec son corps, aux classes qui l'implémentent ?
    method(bool) isGiven() { return isInInterface() && decl.body != null && !decl.isPrivate; }
    method(bool) isInInterface() { return owner != null && owner!.isInterface(); }
    method(bool) isTemplate() { return args.length > 0 && !isVersion; }
    // Un constructeur que sa classe reçoit de sa classe parente, faute d'en écrire un.
    method(bool) isReceived() { return decl.isConstructor && owner!.decl.constructors.length == 0; }
    method(bool) isOrder() { return module.isLibrary && decl.name.text == "order"; } // le nombre qui classe les dates
}

private struct Sized { element: Type; size: int; }
private struct Pair { value: Type; key: Type; }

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
    let anyException: Type = Type { id: 11, shape: TypeShape.AnyException };
    let byteType: Type = Type { id: BYTE, shape: TypeShape.Int };       // un int qui va de 0 à 255, dans un tableau rangé serré : voir bytes.gp
    let builtins: Type[string] = [];    // ceux qui s'écrivent, par leur nom
    var nextId: int = 13;
    // Les types déjà créés à partir d'autres.
    let nullables: Type[Type] = [];
    let lists: Type[Type] = [];
    let fixeds: Type[Sized] = [];
    let maps: Type[Pair] = [];
    let functions: Type[string] = [];   // un tableau ne peut pas servir de clé : les numéros des types en tiennent lieu

    constructor() {
        for (let type in [voidType, boolType, charType, intType, floatType, doubleType, stringType]) {
            builtins[typeName(type)] = type;
        }
    }

    method(Type) create(shape: TypeShape, isAbstract: bool) {
        nextId++;
        return Type { id: nextId - 1, shape: shape, isAbstract: isAbstract };
    }

    method(Type) nullable(base: Type) { // déjà T? : inchangé
        if (isNullable(base)) { return base; }
        nullables[base] ??= create(TypeShape.Nullable(base), base.isAbstract);
        return nullables[base]!;
    }

    method(Type) list(element: Type) {
        lists[element] ??= create(TypeShape.List(element), element.isAbstract);
        return lists[element]!;
    }

    method(Type) fixed(element: Type, size: int) {
        let key = Sized { element: element, size: size };
        fixeds[key] ??= create(TypeShape.Fixed(element, size), element.isAbstract);
        return fixeds[key]!;
    }

    method(Type) map(value: Type, key: Type) {
        let pair = Pair { value: value, key: key };
        maps[pair] ??= create(TypeShape.Map(value, key), value.isAbstract || key.isAbstract);
        return maps[pair]!;
    }

    method(Type) function(params: Type[], result: Type) {
        let id = "${params.map(p => "${p.id}").join(" ")} => ${result.id}";
        functions[id] ??= create(TypeShape.Function(params, result), result.isAbstract || params.any(p => p.isAbstract));
        return functions[id]!;
    }
}

// Le nom du type tel qu'il s'écrit en Gallop.
method(string) typeName(type: Type) { return typeName(type, s => s.label); }

// De même, en choisissant comment s'écrit une classe, une struct, un enum ou une interface.
method(string) typeName(type: Type, name: (TypeSymbol) => string) {
    return match (type.shape) {
        Error => "?";
        Untyped => "[]";
        Lambda => "fonction";
        Param(letter) => letter;
        Void => "void";
        Null => "null";
        Bool => "bool";
        Char => "char";
        Int => "int";
        Float => "float";
        Double => "double";
        String => "string";
        Struct, Class, Enum, Interface, Foreign => name(type.symbol!);
        Nullable(base) => partName(base, name) + "?";
        List(element) => partName(element, name) + "[]";
        Fixed => fixedName(type, name);
        Map(value, key) => "${partName(value, name)}[${typeName(key, name)}]";
        Function(params, result) => "(${params.map(p => typeName(p, name)).join(", ")}) => ${typeName(result, name)}";
        AnyException => "exception";
    };
}

private method(string) partName(type: Type, name: (TypeSymbol) => string) { // ((int) => bool)[] : tableau de fonctions
    return if (type.shape is Function) "(${typeName(type, name)})" else typeName(type, name);
}

// Trois fois int[4] s'écrit int[3][4] : les tailles sont dans l'ordre des indices.
private method(string) fixedName(type: Type, name: (TypeSymbol) => string) {
    var sizes = "";
    var inner = type;
    while (true) {
        if (inner.shape is Fixed(element, size)) {
            sizes += "[${size}]";
            inner = element;
        } else { return partName(inner, name) + sizes; }
    }
}

// Ne sait-on rien de ce type : une erreur déjà signalée, ou un T que l'on choisira plus tard ? Tout est alors permis.
method(bool) isError(type: Type) { return match (type.shape) { Error, Param => true; else => false; }; }

// Retire le « ? » éventuel : T? donne T, T donne T.
method(Type) underlying(type: Type) {
    return if (type.shape is Nullable(base)) base else type;
}

method(bool) isNullable(type: Type) { return type != underlying(type); }

method(bool) holdsFloat(type: Type) { // float, float?, float[]...
    return match (type.shape) {
        Float => true;
        Nullable(base) => holdsFloat(base);
        List(element) => holdsFloat(element);
        Fixed(element, _) => holdsFloat(element);
        Map(value, _) => holdsFloat(value);
        Function(_, result) => holdsFloat(result);
        else => false;
    };
}

method(bool) isNumeric(type: Type) {
    return match (type.shape) { Int, Float, Double => true; else => false; };
}

method(bool) isClass(type: Type) { return type.shape is Class; }

// Un nombre, un « bool » ou un « char ».
method(bool) isPlain(type: Type) {
    return isNumeric(type) || match (type.shape) { Char, Bool => true; else => false; };
}

// Une fonction, ou une fonction qui peut être null.
method(bool) isFunction(type: Type) {
    return underlying(type).shape is Function;
}

method(bool) isStruct(type: Type) { return type.shape is Struct; }
method(bool) isForeign(type: Type) { return type.shape is Foreign; }
method(bool) isInterface(type: Type) { return type.shape is Interface; }

// Une exception déclarée par le programme, et l'erreur de n'importe quel type que donne catch (e).
method(bool) isException(type: Type) { return type.symbol != null && type.symbol!.isException(); }
// Pourquoi on ne peut pas `action` avec l'erreur que donne catch (e).
method(string) reasonAnyException(action: string) {
    return "cette erreur peut être de n'importe quel type ; pour ${action}, attrapez d'abord celui qui convient : catch (e: Type)";
}

method(bool) isAnyException(type: Type) { return type.shape is AnyException; }

// Une valeur de ce type désigne-t-elle un objet, partagé par tous ceux qui l'utilisent ?
method(bool) isObject(type: Type) { return match (type.shape) { Class, Interface => true; else => false; }; }

// Voir TypeSymbol.hasKinds.
method(bool) hasKinds(type: Type) { return isObject(type) && type.symbol!.hasKinds(); }

// Ce type est-il une classe qui hérite de cette autre, ou qui implémente cette interface ?
method(bool) isA(type: Type, wanted: Type) {
    return isClass(type) && type != wanted && isObject(wanted) && type.symbol!.isKindOf(wanted.symbol!);
}

method(bool) isText(type: Type) { return type.shape is String; }
method(bool) isInt(type: Type) { return type.shape is Int; }
method(bool) isPacked(type: Type) { return type.shape is List(element) && element.id == BYTE; }     // un int[] rangé serré
method(bool) isChar(type: Type) { return type.shape is Char; }
method(bool) isVoid(type: Type) { return type.shape is Void; }
method(bool) isMap(type: Type) { return type.shape is Map; }
method(bool) isEnum(type: Type) { return type.shape is Enum; }

// Le type des éléments d'un tableau, des valeurs d'un dictionnaire, ou de ce que renvoie une fonction.
method(Type) elementOf(type: Type) {
    return match (type.shape) {
        List(element) => element;
        Fixed(element, _) => element;
        Map(value, _) => value;
        Function(_, result) => result;
        else => type;
    };
}

method(Type) keyOf(type: Type) { return if (type.shape is Map(_, key)) key else type; }

method(bool) isGrowing(type: Type) { return isList(type) || isMap(type); }
method(bool) isList(type: Type) { return type.shape is List; }

// Un tableau, extensible ou de taille fixe.
method(bool) isRow(type: Type) { return match (type.shape) { List, Fixed => true; else => false; }; }

// Le nombre de cases d'un tableau de taille fixe ; null pour tout autre type.
method(int?) sizeOf(type: Type) { return if (type.shape is Fixed(_, size)) size else null; }

// Le nombre de valeurs simples rangées sur place dans une valeur de ce type. Elles vont sur la pile, dont la place est
// comptée : au-delà de MAX_CELLS, le type est refusé.
method(int) cellsOf(type: Type) {
    let cells = match (type.shape) {
        Nullable(base) => cellsOf(base);
        Fixed(element, size) => if (size > MAX_CELLS) size else size * cellsOf(element);
        Struct => type.symbol!.cells;
        else => 1;
    };
    return if (cells > MAX_CELLS) MAX_CELLS + 1 else cells;
}

// Une valeur de ce type contient-elle des références à compter ?
method(bool) hasRefs(type: Type) {
    return match (type.shape) {
        Nullable(base) => hasRefs(base);
        String, Class, Interface, List, Map, Function, AnyException => true;
        Fixed(element, _) => hasRefs(element);
        Struct => type.symbol!.hasRefs;
        Enum => type.symbol!.hasData;
        else => false;
    };
}

// Cette valeur contient-elle, sur place, l'adresse d'un objet du C que le programme a déclaré ? Une tâche n'en reçoit jamais.
method(bool) holdsAddress(type: Type) {
    return match (type.shape) {
        Foreign => !type.symbol!.module.isLibrary;
        Nullable(base) => holdsAddress(base);
        Fixed(element, _) => holdsAddress(element);
        Struct => type.symbol!.fields.any(f => holdsAddress(f.type));
        else => false;
    };
}

// Une struct, un T[3] et un enum qui transporte des données contiennent d'autres valeurs, qui n'y changent pas de place.
method(bool) isComposite(type: Type) {
    return match (type.shape) { Struct, Fixed => true; Enum => type.symbol!.hasData; else => false; };
}

// Cette clé est-elle un objet, ou une struct qui en contient ? On la retrouve alors par l'adresse de cet objet.
method(bool) isKeyedByObject(key: Type) {
    return isObject(key) || isStruct(key) && key.symbol!.fields.any(f => isKeyedByObject(f.type));
}

// Une valeur de ce type en contient-elle d'autres ? Une fonction écrite pour ce type les compare ou les affiche alors une
// à une : voir c_equality.gp et c_display.gp.
method(bool) hasContent(type: Type) { return isComposite(type) || isGrowing(type) || isAnyException(type); }

// Comparer deux valeurs de ce type compare-t-il des décimaux ? Avec nan, l'une d'elles peut être différente d'elle-même.
method(bool) holdsDecimal(type: Type, seen: TypeSymbol[]) {
    return match (type.shape) {
        Float, Double => true;
        Nullable(base) => holdsDecimal(base, seen);
        Fixed(element, _) => holdsDecimal(element, seen);
        List(element) => holdsDecimal(element, seen);
        Map(value, _) => holdsDecimal(value, seen);
        Struct, Enum => isNew(type, seen) && partsOf(type.symbol!).any(f => holdsDecimal(f.type, seen));
        else => false;
    };
}

// Une valeur de ce type peut-elle contenir un tableau ou un dictionnaire de cet autre type, ou en être un ? Un objet, lui,
// se compare sans regarder ses champs.
method(bool) mayHold(type: Type, wanted: Type, seen: TypeSymbol[]) {
    if (type == wanted) { return true; }
    return match (type.shape) {
        Nullable(base) => mayHold(base, wanted, seen);
        Fixed(element, _) => mayHold(element, wanted, seen);
        List(element) => mayHold(element, wanted, seen);
        Map(value, _) => mayHold(value, wanted, seen);
        Struct, Enum => isNew(type, seen) && partsOf(type.symbol!).any(f => mayHold(f.type, wanted, seen));
        else => false;
    };
}

// Les champs d'une struct, ou les données de tous les cas d'un enum.
private method(FieldSymbol[]) partsOf(symbol: TypeSymbol) {
    return symbol.fields + symbol.cases.map(c => c.fields).flatten();
}

// Est-ce la première fois que l'on rencontre ce type ? Un enum peut se contenir lui-même.
method(bool) isNew(type: Type, seen: TypeSymbol[]) {
    let symbol = type.symbol!;
    if (seen.contains(symbol)) { return false; }
    seen.push(symbol);
    return true;
}

// Ce que l'on veut faire d'une valeur : la comparer avec « == », s'en servir comme clé de dictionnaire, ou l'afficher.
enum Use { Compare, Key, Show }

// Ce qui empêche cet usage pour les valeurs de ce type. null si rien ne l'empêche ; un texte vide si c'est le type
// lui-même ; sinon, le champ responsable.
//
// Une clé est un objet, reconnu comme par « == », ou une valeur simple et immuable. Pas de décimaux : nan != nan, et 0.1 + 0.2 ne
// retrouverait pas 0.3.
method(string?) obstacleIn(type: Type, use: Use, seen: TypeSymbol[]) {
    let isKey = use == Use.Key;
    let isShow = use == Use.Show;
    match (type.shape) {
        String, Int, Char, Bool, Error, Param => return null;
        Foreign => return if (use == Use.Compare) null else "";
        Float, Double => return if (isKey) "" else null;
        Class, Interface => return if (isShow && !hasText(type.symbol!)) "" else null;
        AnyException => return if (isShow) null else "";
        Nullable(base) => return if (isKey) "" else obstacleIn(base, use, seen);
        Fixed(element, _) => return if (isKey) "" else obstacleIn(element, use, seen);
        List(element) => return if (isKey) "" else obstacleIn(element, use, seen);
        Map(value, key) => return if (isKey) "" else obstacleIn(key, use, seen) ?? obstacleIn(value, use, seen);
        Struct, Enum => {
            let symbol = type.symbol!;
            if (isKey && symbol.hasData) { return ""; }
            if (isShow && hasText(symbol) || !isNew(type, seen)) { return null; }
            for (let f in symbol.fields) {
                if (isShow && f.decl.isPrivate) { continue; }
                let found = obstacleIn(f.type, use, seen);
                if (found != null) { return "le champ « ${f.decl.name.text} » est de type ${partText(f.type, found)}"; }
            }
            for (let c in symbol.cases) {
                for (let f in c.fields) {
                    let found = obstacleIn(f.type, use, seen) ?? continue;
                    return "la donnée « ${f.decl.name.text} » de « ${c.name.text} » est de type ${partText(f.type, found)}";
                }
            }
            return null;
        }
        else => return "";
    }
}

private method(string) partText(type: Type, found: string) {
    return "« ${typeName(type)} »${if (found == "") "" else ", dont " + found}";
}

// --- Affichage ---

method(bool) isPrintable(type: Type) { return !isNullable(type) && obstacleIn(type, Use.Show, []) == null; }

// Le premier type rencontré dans celui-ci qui ne s'affiche pas : une fonction, ou une classe sans « toString ».
method(Type?) hiddenIn(type: Type, seen: TypeSymbol[]) {
    match (type.shape) {
        Nullable(base) => return hiddenIn(base, seen);
        Fixed(element, _) => return hiddenIn(element, seen);
        List(element) => return hiddenIn(element, seen);
        Map(value, key) => return hiddenIn(key, seen) ?? hiddenIn(value, seen);
        Struct, Enum => {
            if (hasText(type.symbol!) || !isNew(type, seen)) { return null; }
            for (let f in partsOf(type.symbol!)) {
                let found = if (f.decl.isPrivate) null else hiddenIn(f.type, seen);
                if (found != null) { return found; }
            }
            return null;
        }
        else => return if (obstacleIn(type, Use.Show, []) != null) type else null;
    }
}

// Est-ce la méthode qui choisit le texte affiché pour les valeurs de son type ?
method(bool) isTextMethod(m: Method) { return m.name.text == "toString" && m.params.length == 0; }

private method(bool) writesText(s: TypeSymbol) { return s.decl.methods.any(m => isTextMethod(m)); }

// Les valeurs de ce type s'affichent-elles avec « toString » ? Une classe peut recevoir cette méthode.
method(bool) hasText(s: TypeSymbol) {
    return writesText(s) || s.interfaces.any(i => writesText(i)) || s.parent != null && hasText(s.parent!);
}

method(MethodSymbol?) textMethod(s: TypeSymbol) { return s.callable().find(m => isTextMethod(m.decl)); }

// Afficher une valeur de ce type peut-il exécuter un « toString » écrit dans le programme ?
method(bool) runsText(type: Type, seen: TypeSymbol[]) {
    let symbol = type.symbol;
    if (symbol != null && hasText(symbol)) { return true; }
    return match (type.shape) {
        Nullable(base) => runsText(base, seen);
        Fixed(element, _) => runsText(element, seen);
        List(element) => runsText(element, seen);
        Map(value, key) => runsText(key, seen) || runsText(value, seen);
        Struct, Enum => isNew(type, seen) && partsOf(type.symbol!).any(f => runsText(f.type, seen));
        AnyException => true;
        else => false;
    };
}

test "un même type n'est créé qu'une fois" {
    let types = Types();
    let number = types.intType;
    let text = types.stringType;
    check(types.list(number) == types.list(number));
    check(types.list(number) != types.list(text));
    check(types.map(number, text) == types.map(number, text));
    check(types.map(number, text) != types.map(text, number));
    check(types.fixed(number, 3) == types.fixed(number, 3));
    check(types.fixed(number, 3) != types.fixed(number, 4));
    check(types.function([number], text) == types.function([number], text));
    check(types.function([number], text) != types.function([number, number], text));
    check(types.nullable(types.nullable(number)) == types.nullable(number));
}

test "écrit le nom d'un type comme dans un programme" {
    let types = Types();
    let number = types.intType;
    let predicate = types.function([number, types.stringType], types.boolType);
    check(typeName(types.nullable(types.list(number))) == "int[]?");
    check(typeName(types.list(types.nullable(number))) == "int?[]");
    check(typeName(types.map(number, types.stringType)) == "int[string]");
    check(typeName(types.fixed(types.fixed(number, 4), 3)) == "int[3][4]");
    check(typeName(predicate) == "(int, string) => bool");
    check(typeName(types.list(predicate)) == "((int, string) => bool)[]");
    check(typeName(types.nullable(predicate)) == "((int, string) => bool)?");
    check(typeName(types.function([], types.nullable(number))) == "() => int?");
}

test "compte les cases d'un tableau de taille fixe" {
    let types = Types();
    let grid = types.fixed(types.fixed(types.intType, 4), 3);
    check(cellsOf(types.intType) == 1);
    check(cellsOf(types.list(grid)) == 1);                  // ses éléments ne sont pas rangés sur place
    check(cellsOf(types.nullable(grid)) == 12);
    check(cellsOf(types.fixed(grid, MAX_CELLS)) == MAX_CELLS + 1);
    check(cellsOf(types.fixed(grid, 4611686018427387904)) == MAX_CELLS + 1); // le produit dépasserait un int
}

test "sait quelles valeurs contiennent des références" {
    let types = Types();
    check(!hasRefs(types.nullable(types.fixed(types.intType, 3))));
    check(hasRefs(types.fixed(types.stringType, 3)));
    check(hasRefs(types.list(types.intType)));
}

test "dit ce qui empêche de comparer ou d'afficher" {
    let types = Types();
    let lists = types.map(types.list(types.intType), types.stringType);
    let functions = types.map(types.list(types.function([], types.intType)), types.stringType);
    for (let use in [Use.Compare, Use.Show]) {
        check(obstacleIn(lists, use, []) == null);
        check(obstacleIn(functions, use, []) != null);
    }
    check(obstacleIn(types.stringType, Use.Key, []) == null);
    check(obstacleIn(types.list(types.stringType), Use.Key, []) != null);
    check(!isPrintable(types.nullable(types.intType)));
}
