// Première partie de la vérification des types : les déclarations, sans le corps des méthodes.
import added;
import ast;
import checker;
import constants;
import conversions;
import externs;
import generics;
import habits;
import json_types;
import modules;
import name_index;
import project;
import shared;
import source;
import type;
import typed;

// Un nom tel que le programme l'écrit : Point, ou cartes.Point pour dire de quel import il vient.
struct Wanted {
    name: string;
    from: int[]?;       // les rangs des fichiers où le chercher ; null : tous ceux que l'on voit

    method(bool) fits(module: Module) { // un fichier où ce nom est cherché
        let ranks = from;
        return ranks == null || ranks.contains(module.rank);
    }
}

// Ce qu'un fichier peut utiliser : ses déclarations et celles, non « private », des fichiers qu'il
// importe lui-même. Un même nom peut venir de deux fichiers : ce n'est une erreur que s'il est utilisé.
class Scope {
    let module: Module;
    let types: TypeSymbol[] = [];
    let constants: ConstantSymbol[] = [];
    let methods: MethodSymbol[] = [];
    let added: MethodSymbol[] = [];     // celles qui s'ajoutent à un type
    let used: bool[int] = [];           // le rang des fichiers dont celui-ci utilise au moins un nom
    private let typeIndex: NameIndex<TypeSymbol>;
    private let constantIndex: NameIndex<ConstantSymbol>;
    private let methodIndex: NameIndex<MethodSymbol>;

    constructor(module: Module) {
        this.module = module;
        typeIndex = NameIndex<TypeSymbol> { list: types, nameOf: t => t.decl.name.text };
        constantIndex = NameIndex<ConstantSymbol> { list: constants, nameOf: c => c.decl.name.text };
        methodIndex = NameIndex<MethodSymbol> { list: methods, nameOf: m => m.decl.name.text };
    }

    method(Wanted) want(name: string) {
        if (shortName(name) == name) { return Wanted { name: name }; }
        let short = shortName(name);
        let words = name.substring(0, name.length - short.length - 1);
        let ranks: int[] = [];
        for (let i, given in module.given) { if (module.tree.isMeant(module.tree.imports[i], words)) { ranks.pushAll(given); } }
        return Wanted { name: short, from: ranks };
    }

    method(ConstantSymbol[]) constantsCalled(name: string) {
        let wanted = want(name);
        return constantIndex.called(wanted.name).filter(c => wanted.fits(c.module) && use(c.module));
    }

    method(TypeSymbol[]) typesCalled(name: string) {
        let wanted = want(name);
        return typeIndex.called(wanted.name).filter(t => wanted.fits(t.module) && use(t.module));
    }

    method(MethodSymbol[]) methodsCalled(name: string) {
        let wanted = want(name);
        return methodIndex.called(wanted.name).filter(m => wanted.fits(m.module) && use(m.module));
    }

    // Ce fichier est donc bien importé pour quelque chose. Toujours vrai.
    method(bool) use(from: Module) {
        used[from.rank] = true;
        return true;
    }

    method(ConstantSymbol?) findConstant(name: string) { return first(constantsCalled(name)); }
    method(TypeSymbol?) findType(name: string) { return first(typesCalled(name)); }
    method(bool) hasMethod(name: string) { return methodsCalled(name).length > 0; }

    // Le programme donne-t-il lui-même ce nom à quelque chose ?
    method(bool) defines(name: string) { return findType(name) != null || findConstant(name) != null || hasMethod(name); }

    // Ces mots désignent-ils un fichier importé, et rien d'autre que l'on voit ici ?
    method(bool) isImport(words: string) {
        if (!module.tree.hasImport(words)) { return false; }
        let first = words.split('.')[0];
        return findType(first) == null && findConstant(first) == null;
    }

    // Ce nom, précédé de l'import qui mène à ce fichier. Vide s'il n'y en a pas.
    method(string) qualified(other: Module, name: string) {
        for (let i, given in module.given) {
            if (!given.contains(other.rank) || given.any(r => r != other.rank && isFrom(r, shortName(name)))) { continue; }
            let path = module.tree.imports[i].text;
            let last = shortName(path);
            let isAlone = module.tree.imports.filter(o => isCalled(o.text, last)).length == 1;
            return "${if (isAlone) last else path}.${shortName(name.split('(')[0])}";
        }
        return "";
    }

    // Un paquet peut montrer deux fichiers qui ont un même nom.
    private method(bool) isFrom(rank: int, name: string) {
        return typeIndex.called(name).any(t => t.module.rank == rank) || constantIndex.called(name).any(c => c.module.rank == rank)
            || methodIndex.called(name).any(m => m.module.rank == rank);
    }

    // Le type de ce nom déclaré dans le fichier lui-même.
    method(TypeSymbol?) ownType(name: string) {
        return typeIndex.called(name).find(t => t.module == module);
    }
}

private method(T?) first<T>(list: T[]) { return if (list.length > 0) list[0] else null; }

// Point, pour cartes.Point.
// « int.. » est un nom entier : celui d'une suite.
method(string) shortName(name: string) { return if (name.contains(".") && !name.endsWith("..")) name.split('.').pop() else name; }

// Un nom déclaré dans un fichier.
struct Declared {
    module: Module;
    span: Span;
}

// Une méthode écrite dans un fichier, en dehors de tout type.
struct WrittenMethod {
    module: Module;
    decl: Method;
}

// Une méthode qu'il manque à une classe.
struct Lack {
    owner: TypeSymbol;
    wanted: MethodSymbol;
}

// Un nom que plusieurs fichiers déclarent, et comment préciser duquel on parle : un éditeur propose de l'écrire.
struct Doubt {
    module: Module;
    at: Span;
    choices: string[];
}

// Un type écrit dans le programme, comme int[3] ou la clé de int[Point].
struct WrittenType {
    type: Type;
    span: Span;
    source: Source;
}

// Une comparaison écrite dans une constante : « op » est « == » ou « != ».
struct WrittenTest {
    written: WrittenType;
    op: string;
}

class Declarations {
    let modules: Module[];
    let types: Types = Types();
    let scopes: Scope[] = [];           // un par fichier, dans le même ordre
    var symbols: TypeSymbol[] = [];     // chaque struct suit celles qu'elle contient par valeur
    let constants: ConstantSymbol[] = [];   // sauf celles des types : voir TypeSymbol.statics
    let methods: MethodSymbol[] = [];
    let added: MethodSymbol[] = [];     // celles qui s'ajoutent à un type : voir added.gp
    let tests: MethodSymbol[] = [];
    weak var checker: Checker? = null;  // calcule les constantes, dont dépend la taille de certains types
    var main: MethodSymbol? = null;     // celui du fichier principal
    var here: Scope;                    // fichier en cours d'analyse
    // Type dont on analyse un membre : il voit ce qu'il a de « private », et ses membres « static » par leur seul nom.
    var home: TypeSymbol? = null;
    var block: Extern? = null;          // le bloc « extern » dont on analyse un type
    let finders: MethodSymbol[Extern] = [];     // pour extern find { ... }, la méthode « find »
    var guest: TypeSymbol? = null;      // de même pour une méthode ajoutée à ce type, qui ne voit rien de « private »
    var isSorted: bool = false;         // sortTypes est passé : la taille des struct est connue
    var waiting: WrittenType[] = [];    // types int[3] rencontrés avant cela
    var waitingKeys: WrittenType[] = [];    // struct qui servent de clés, dont les champs ne sont pas encore connus
    let waitingTests: WrittenTest[] = [];   // de même pour les types comparés dans une constante
    let waitingTexts: WrittenType[] = [];   // et pour ceux qu'elle affiche

    // Les types et les méthodes génériques : voir generics.gp.
    let versions: TypeSymbol[string] = [];
    let methodVersions: MethodSymbol[string] = [];
    var fresh: TypeSymbol[] = [];       // versions demandées après sortTypes, pas encore déclarées
    var isSettling: bool = false;       // on les déclare
    let heirs: TypeDecl[] = [];         // les classes dont on déclare la classe parente
    var isReady: bool = false;          // tout est déclaré ; une nouvelle version doit l'être aussitôt

    // Ce qu'un éditeur propose d'écrire : voir fixes.gp.
    let doubts: Doubt[] = [];
    let lacking: Lack[] = [];
    var typeNames: Name[] = [];         // T, U... dans la méthode dont on analyse un type ou le corps
    var typeArgs: Type[] = [];          // ce qu'ils valent
    var request: Request? = null;       // si c'est une version : qui l'a demandée
    var lastMethod: int = 0;            // numéro donné à une méthode générique
    var hasThrow: bool = false;         // le programme lance des erreurs
    private let written: NameIndex<WrittenMethod>;

    constructor(modules: Module[]) {
        this.modules = modules;
        here = Scope(modules[0]);
        let all: WrittenMethod[] = [];
        for (let m in modules) { for (let d in m.tree.methods) { all.push(WrittenMethod { module: m, decl: d }); } }
        written = NameIndex<WrittenMethod> { list: all, nameOf: w => w.decl.name.text };
    }

    method run() {
        for (let m in modules) {
            for (let d in m.tree.types) { symbols.push(newSymbol(d, m, null, [], null)); }
            for (let d in m.tree.constants) {
                constants.push(ConstantSymbol { decl: d, module: m, type: types.error });
            }
            scopes.push(Scope(m));
        }
        listTypes();
        listConstants();
        for (let s in symbols) { if (s.module.isLibrary) { listProvided(s); } }
        labelTypes();
        for (let c in constants) { checkConstantName(c); }
        for (let c in constants) { Constants { checker: checker! }.evaluate(c); }
        for (var i = 0; i < symbols.length; i++) { // chacun peut demander d'autres versions
            for (let c in symbols[i].statics) { Constants { checker: checker! }.evaluate(c); }
        }
        for (var i = 0; i < symbols.length; i++) { declareType(symbols[i]); }
        home = null;
        request = null;
        sortTypes();
        isSorted = true;
        checkWaiting();
        for (let t in waitingTests) { checkEqual(t.written, t.op); }

        for (let i, module in modules) {
            here = scopes[i];
            for (let d in module.tree.methods) {
                let m = declareMethod(d, null);
                methods.push(m);
                checkTypeName(m);
            }
            for (let d in module.tree.added) {
                let m = declareMethod(d, null);
                added.push(m);
                checkTypeName(m);
            }
            for (let d in module.tree.tests) { declareTest(d); }
        }
        listMethods();
        for (let i, module in modules) {
            here = scopes[i];
            for (let e in module.tree.externs) { if (e.isFound) { findFinder(e); } }
        }
        checkDuplicates(methods);
        checkDuplicates(added);
        for (var i = 0; i < symbols.length; i++) { declareMembers(symbols[i]); }
        home = null;
        request = null;
        isReady = true;
        for (var i = 0; i < symbols.length; i++) {
            let s = symbols[i];
            inherit(s);
            if (s.template != null) { continue; }   // ses fautes sont celles du type générique
            for (let i in s.interfaces) { checkInterface(s, i); }
            for (let m in s.methods) { checkOverride(s, m); }
            checkAbstract(s);
        }
        for (let m in added) { Added { program: this }.check(m); }
        for (let w in waitingTexts) { checkShown(w); }
        checkMain();
    }

    // Vérifie les types dont une struct pas encore connue faisait partie.
    method checkWaiting() {
        let sizes = waiting;
        let keys = waitingKeys;
        waiting = [];
        waitingKeys = [];
        for (let w in sizes) { checkSize(w); }
        for (let w in keys) { checkKey(w); }
    }

    // Ajoute les champs « static var » de ce fichier, dans l'ordre, après ceux des fichiers qu'il importe.
    method addStaticVars(m: Module, seen: Module[], found: ConstantSymbol[]) {
        if (seen.contains(m)) { return; }
        seen.push(m);
        for (let i in m.leadsTo()) { addStaticVars(modules[i], seen, found); }
        for (let d in m.tree.types) {
            for (let c in symbols.find(s => s.decl == d)!.statics) { if (c.isVar()) { found.push(c); } }
        }
    }

    // `template` et `args` : pour une version, le type générique et les types choisis.
    method(TypeSymbol) newSymbol(decl: TypeDecl, module: Module, template: TypeSymbol?, args: Type[], request: Request?) {
        let shape = match (decl.kind) {
            Class => TypeShape.Class;
            Struct, Exception => TypeShape.Struct;
            Enum => TypeShape.Enum;
            Interface => TypeShape.Interface;
            Foreign => TypeShape.Foreign;
        };
        let chosen = if (template != null) args else paramTypes(decl.params);
        let place = template?.place ?? "";
        let symbol = TypeSymbol {
            decl: decl, module: module, type: types.create(shape, chosen.any(a => a.isAbstract)), args: chosen,
            template: template, request: request, place: place, label: labelOf(decl, chosen, place),
            hasData: decl.cases.any(c => c.fields.length > 0)
        };
        symbol.type.symbol = symbol;
        for (let c in decl.cases) { symbol.cases.push(CaseSymbol { name: c.name, index: symbol.cases.length }); }
        if (template != null) { // ses « static let » ne dépendent pas des types choisis
            symbol.statics.pushAll(template.statics);
            return symbol;
        }
        for (let c in decl.statics) {
            symbol.statics.push(ConstantSymbol { decl: c, module: module, owner: symbol, type: types.error });
        }
        return symbol;
    }

    // T, U : à chaque type ou méthode générique les siens, même s'ils portent le même nom.
    method(Type[]) paramTypes(params: Name[]) { return params.map(p => types.create(TypeShape.Param(p.text), true)); }

    // --- Noms visibles ---

    method(bool) isVisible(scope: Scope, from: Module, isPrivate: bool) {
        if (from == scope.module) { return true; }
        return !isPrivate && scope.module.sees(from.rank);
    }

    method listTypes() {
        for (let scope in scopes) {
            for (let s in symbols) {
                if (isVisible(scope, s.module, s.decl.isPrivate)) { scope.types.push(s); }
            }
        }
    }

    // Un type que le langage fournit se voit partout, sauf là où le programme utilise déjà ce nom.
    method listProvided(symbol: TypeSymbol) {
        if (symbol.decl.isPrivate) { return; }
        let name = symbol.name();
        for (let scope in scopes) {
            here = scope;
            if (scope.module == symbol.module || scope.findType(name) != null || scope.findConstant(name) != null
                || methodsNamed(name).length > 0) { continue; }
            scope.types.push(symbol);
        }
    }

    // Le type de ce nom que le langage fournit. Le programme peut en avoir un autre du même nom.
    method(TypeSymbol) provided(name: string) {
        return symbols.find(s => s.module.isLibrary && s.name() == name)!;
    }

    // Le programme lance-t-il des tâches ? Voir runtime/tasks.gp.
    method(bool) hasTasks() { return symbols.any(s => s.module.isLibrary && s.name() == "Task"); }

    method listConstants() {
        for (let scope in scopes) {
            for (let c in constants) {
                if (isVisible(scope, c.module, c.decl.isPrivate)) { scope.constants.push(c); }
            }
        }
    }

    method listMethods() {
        for (let scope in scopes) {
            for (let m in methods) {
                let isPrivate = m.decl.isPrivate || m.decl.name.text == "main"; // chaque fichier a le sien
                if (isVisible(scope, m.module, isPrivate)) { scope.methods.push(m); }
            }
            for (let m in added) { if (isVisible(scope, m.module, m.decl.isPrivate)) { scope.added.push(m); } }
        }
        // De même que les types, une méthode que le langage fournit laisse la place à ce que le programme nomme ainsi.
        let provided = methods.filter(m => m.module.isLibrary && !m.decl.isPrivate);
        if (provided.length == 0) { return; }
        for (let scope in scopes) {
            let isFree = (m: MethodSymbol) => !scope.module.isLibrary && !scope.defines(m.name());
            scope.methods.pushAll(provided.filter(isFree));
        }
    }

    // Deux types différents ne doivent pas s'afficher pareil.
    method labelTypes() {
        for (let a in symbols) {
            let name = a.decl.name.text;
            if (symbols.any(b => b.module != a.module && b.decl.name.text == name)) {
                a.place = " (${a.module.file})";
                a.label = labelOf(a.decl, a.args, a.place);
            }
            if (a.module.isLibrary && name == "VoidTask") { a.label = "Task"; }     // une tâche qui ne renvoie rien
        }
    }

    // Signale un nom de type que deux fichiers visibles déclarent. `orValue` : les constantes et les méthodes comptent
    // aussi. Deux méthodes, elles, sont des surcharges.
    method(bool) isAmbiguous(name: string, at: Span, orValue: bool) {
        let found = here.typesCalled(name).map(t => Declared { module: t.module, span: t.decl.name.span });
        if (orValue) {
            for (let c in here.constantsCalled(name)) { found.push(Declared { module: c.module, span: c.decl.name.span }); }
        }
        if (found.length == 0) { return false; }
        if (orValue) { found.pushAll(methodsNamed(name)); }
        let first = found[0];
        let second = found.find(d => d.module != first.module) ?? return false;
        reportAmbiguous(name, at, first.module, first.span, second.module, second.span, found.map(d => d.module));
        return true;
    }

    // `all` : tous les fichiers qui déclarent ce nom.
    method reportAmbiguous(name: string, at: Span, a: Module, first: Span, b: Module, second: Span, all: Module[]) {
        let choices: string[] = [];
        for (let m in all) {
            let text = here.qualified(m, name);
            if (text != "" && !choices.contains(text)) { choices.push(text); }
        }
        doubts.push(Doubt { module: here.module, at: at, choices: choices });
        let full = [a, b].map(m => here.qualified(m, name)).filter(text => text != "");
        let ways = [a, b].filter(m => m != here.module).map(m => wayTo(m, name)).filter(text => text != "");
        error(at, "« ${name} » est déclaré dans ${a.file} et dans ${b.file} : je ne sais pas lequel choisir."
            + (if (full.length == 2) "\nSolution : écris « ${full[0]} » ou « ${full[1]} »."
            else if (a == here.module || b == here.module) "\nSolution : renomme le tien, ou ${ways.join("")} pour l'autre."
            else if (ways.length > 0) "\nSolution : ${ways.join(", ou ")}." else "\nPourquoi : un même import donne les deux."));
        a.source.note(first, "Dans ${a.file}");
        b.source.note(second, "Dans ${b.file}");
    }

    // Que faire pour désigner le nom de ce fichier-là, et pas un autre.
    private method(string) wayTo(m: Module, name: string) {
        let text = here.qualified(m, name);
        if (text != "") { return "écris « ${text} »"; }
        let path = ownName(here.module, m) ?? return "";
        return "ajoute « import ${path}; » et écris « ${shortName(path)}.${shortName(name)} »";
    }

    // Les méthodes de ce nom que l'on peut utiliser ici, même avant leur analyse.
    method(Declared[]) methodsNamed(name: string) {
        let found: Declared[] = [];
        let wanted = here.want(name);
        for (let w in written.called(wanted.name)) {
            if (wanted.fits(w.module) && isVisible(here, w.module, w.decl.isPrivate || name == "main")) {
                found.push(Declared { module: w.module, span: w.decl.name.span });
            }
        }
        return found;
    }

    // Fin de message pour un nom inconnu ici mais déclaré dans un autre fichier du programme.
    method(string) suggestImport(name: string) {
        if (name.endsWith("..")) { return ""; }     // « Boite.. », déjà signalé : ce n'est pas une suite
        if (name.contains(".")) { return suggestIn(name); }
        if (here.isImport(name)) { return "\nSolution : c'est un fichier importé ; écris « ${name}.Nom » pour ce qu'il déclare."; }
        var from: Module? = null;
        var isPrivate = false;
        for (let s in symbols) {
            if (s.decl.name.text == name && !s.module.isLibrary && (from == null || isPrivate)) {
                from = s.module;
                isPrivate = s.decl.isPrivate;
            }
        }
        for (let c in constants) {
            if (c.name() == name && !c.module.isLibrary && (from == null || isPrivate)) {
                from = c.module;
                isPrivate = c.decl.isPrivate;
            }
        }
        for (let m in modules) {
            if (m == here.module || m.isLibrary) { continue; }  // une méthode de ce fichier, utilisée comme un type
            for (let f in m.tree.methods) {
                if (f.name.text == name && (from == null || isPrivate)) { from = m; isPrivate = f.isPrivate; }
            }
        }
        if (from == null || name == "main") { return ""; }
        // Ce qu'un paquet cache ne regarde que lui : le même nom n'y est qu'un hasard.
        if (isPrivate) { return if (from.home == here.module.home) "\nPourquoi : ce nom est « private » dans ${from.file}." else ""; }
        let path = importName(here.module, from);
        return "\nPourquoi : ce nom vient de ${from.file}"
            + (if (path != null) ".\nSolution : ajoute « import ${path}; »." else ", dans un paquet que ${PROJECT_FILE} ne demande pas.");
    }

    // De même pour cartes.Point, quand ce fichier importé n'a rien de tel à montrer.
    method(string) suggestIn(name: string) {
        let wanted = here.want(name);
        let words = name.substring(0, name.length - wanted.name.length - 1);
        let ranks = wanted.from ?? [];
        if (ranks.length == 0) {
            return if (here.module.tree.hasImport(words)) "" else "\nPourquoi : « ${words} » n'est pas un fichier importé ici.";
        }
        let hidden = ranks.map(r => modules[r]).find(m => m.tree.types.any(t => t.name.text == wanted.name)
            || m.tree.methods.any(f => f.name.text == wanted.name) || m.tree.constants.any(c => c.name.text == wanted.name));
        return if (hidden != null) "\nPourquoi : ce nom est « private » dans ${hidden.file}."
            else if (ranks.length > 1) "\nPourquoi : « ${words} » ne montre rien de ce nom." else "\nPourquoi : ${modules[ranks[0]].file} ne déclare rien de ce nom.";
    }

    // Fin de message pour un type que d'autres langages fournissent.
    method(string) typeHint(name: string) {
        return match (name) {
            "Thread", "Promise", "Future" => "\nSolution : utilise « Task », ce que renvoie « start(() => ...) ».";
            "Mutex", "Lock", "Atomic" => "\nPourquoi : une tâche travaille sur sa propre copie, et n'a donc rien à verrouiller.";
            else => "";
        };
    }

    // Fin de message pour un cas écrit sans le nom de son enum : Nord au lieu de Direction.Nord.
    method(string) suggestCase(name: string) {
        let owner = here.types.find(t => t.findCase(name) != null);
        return if (owner != null) "\nSolution : écris « ${owner.name()}.${name} »." else suggestStatic(name);
    }

    // De même pour un membre « static » écrit en dehors de son type.
    method(string) suggestStatic(name: string) {
        let owner = here.types.find(t => t.statics.any(c => c.name() == name && !c.decl.isPrivate && !c.decl.isProtected)
            || t.decl.methods.any(m => m.isStatic && m.name.text == name && !m.isPrivate && !m.isProtected));
        return if (owner != null) "\nSolution : écris « ${owner.name()}.${name} »." else suggestImport(name) + hiddenStatic(name);
    }

    // Un membre « static » que la classe parente garde pour elle.
    method(string) hiddenStatic(name: string) {
        let owner = if (home != null) lineOf(home!).find(c => c.decl.hasStatic(name)) else null;
        return if (owner != null) "\nPourquoi : celui de « ${owner.name()} » est « private »." else "";
    }

    // --- Types écrits dans le programme ---

    method error(at: Span, message: string) { here.module.source.error(at, message); }

    method(Type) resolve(ref: TypeRef, allowVoid: bool) {
        let type = resolveShape(ref);
        if (type == types.error) { return type; }
        if (type == types.voidType && (!allowVoid || ref.isNullable)) {
            error(ref.span, "« void » ne sert que comme type de retour d'une méthode.");
            return types.error;
        }
        return if (ref.isNullable) types.nullable(type) else type;
    }

    method(Type) resolveShape(ref: TypeRef) {
        match (ref.shape) {
            Named(name, args) => return resolveName(name, args, ref.span);
            List(element) => {
                let type = resolve(element, false);
                return if (type == types.error) type else types.list(type);
            }
            Fixed(elementRef, size) => {
                let element = resolve(elementRef, false);
                return if (element == types.error) element else fixedType(element, size, ref.span);
            }
            Brackets(element, items) => return resolveBrackets(ref, element, items);
            Map(valueRef, keyRef) => {
                let value = resolve(valueRef, false);
                return if (value == types.error) value else mapType(value, resolve(keyRef, false), keyRef.span);
            }
            Function(paramRefs, resultRef) => {
                let params = paramRefs.map(p => resolve(p, false));
                let result = resolve(resultRef, true);
                let isValid = result != types.error && !params.any(p => p == types.error);
                return if (isValid) types.function(params, result) else types.error;
            }
        }
    }

    method(Type) mapType(value: Type, key: Type, at: Span) {
        let written = WrittenType { type: key, span: at, source: here.module.source };
        return if (checkKey(written)) types.map(value, key) else types.error;
    }

    method(Type) fixedType(element: Type, size: int, at: Span) {
        let type = types.fixed(element, size);
        let written = WrittenType { type: type, span: at, source: here.module.source };
        if (!isSorted && structOf(element) != null) { waiting.push(written); }
        else if (!checkSize(written)) { return types.error; }
        return type;
    }

    // Les tailles qui se suivent sont dans l'ordre des indices : avec « let N = 4; », int[3][N] est trois fois int[4],
    // et int[N][string] un dictionnaire de int[4].
    method(Type) resolveBrackets(ref: TypeRef, element: TypeRef, items: Bracket[]) {
        var type = resolve(element, false);
        var sizes: int[] = [];
        for (let b in items) {
            if (type == types.error) { return type; }
            let isFar = b.owner != null && here.isImport(b.owner!);     // int[cartes.TAILLE]
            let name = if (isFar) "${b.owner!}.${b.name!}" else b.name;
            let isParam = name != null && boundType(name) != null;
            if (name == null || b.owner != null && !isFar || !isParam && (ownStatic(name) != null || here.findType(name) == null)) {
                let size = sizeIn(b) ?? return types.error;
                sizes.push(size);
                continue;
            }
            if (!isParam && here.findConstant(name) != null && isAmbiguous(name, b.span, true)) { return types.error; }
            type = mapType(addSizes(type, sizes, ref.span), resolveName(name, [], b.span), b.span);
            sizes = [];
        }
        return addSizes(type, sizes, ref.span);
    }

    method(Type) addSizes(element: Type, sizes: int[], at: Span) {
        var type = element;
        for (var i = sizes.length - 1; i >= 0 && type != types.error; i--) { type = fixedType(type, sizes[i], at); }
        return type;
    }

    // La taille écrite entre ces crochets, ou null après un message.
    method(int?) sizeIn(b: Bracket) {
        let isFar = b.owner != null && here.isImport(b.owner!);
        let name = if (isFar) "${b.owner!}.${b.name!}" else b.name;
        if (name == null) { return b.size; }
        let owner = if (isFar) null else b.owner;
        let constant = if (owner != null) memberIn(b.span, owner, name) else constantIn(b.span, name);
        if (constant == null) { return null; }
        if (constant.isVar()) {
            error(b.span, "« ${constant.label()} » peut changer, et la taille d'un tableau est fixée d'avance.\nSolution : utilise un « let ».");
            return null;
        }
        if (constant.decl.header != null) {
            error(b.span, whyForeign(name, "la taille d'un tableau"));
            return null;
        }
        let value = Constants { checker: checker! }.read(constant, b.span);
        if (value.type == types.error) { return null; }
        let size = constantOf(value);
        if (size == null) {
            error(b.span, "La taille d'un tableau est un « int », et « ${constant.label()} » est un "
                + "« ${typeName(value.type)} ».");
        } else if (size < 1) {
            error(b.span, "Un tableau de taille fixe a au moins une case, et « ${constant.label()} » vaut ${size}.");
            return null;
        }
        return size;
    }

    // Le champ « static » que ce nom seul désigne, dans le type qui le déclare.
    method(ConstantSymbol?) ownStatic(name: string) { return seenStatic(name)?.findStatic(name); }

    // Le type dont ce nom seul désigne ici un membre « static ».
    method(TypeSymbol?) seenStatic(name: string) {
        let type = home ?? guest;
        let owner = if (type != null) staticOwner(type, name) else null;
        if (owner == null || home != null) { return owner; }
        let field = owner.decl.statics.find(s => s.name.text == name);
        let isSeen = if (field != null) !field.isPrivate && !field.isProtected
            else owner.decl.methods.any(m => m.name.text == name && !m.isPrivate && !m.isProtected);
        return if (isSeen) owner else null;
    }

    // Ce type, puis ceux dont il hérite. Les constantes sont calculées avant que l'on connaisse les classes parentes : on les
    // retrouve alors par leur nom.
    method(TypeSymbol[]) lineOf(type: TypeSymbol) {
        let line = [type];
        var last = type;
        while (true) {
            let name = last.decl.parent;
            let next = if (last.isDeclared) last.parent else if (name != null) scopes[last.module.rank].findType(name.text) else null;
            if (next == null || line.any(c => c.decl == next.decl)) { return line; }
            line.push(next);
            last = next;
        }
    }

    // Le type le plus proche, parmi celui-ci et ceux dont il hérite, qui a ce membre « static » et le lui montre.
    method(TypeSymbol?) staticOwner(type: TypeSymbol, name: string) {
        if (type.decl.parent == null) { return if (type.decl.hasStatic(name)) type else null; }
        return lineOf(type).find(c => c == type && c.decl.hasStatic(name)
            || c.decl.statics.any(s => s.name.text == name && !s.isPrivate)
            || c.decl.methods.any(m => m.isStatic && m.name.text == name && !m.isPrivate));
    }

    // Ce que désigne int[TAILLE], ou null après un message.
    method(ConstantSymbol?) constantIn(at: Span, name: string) {
        let own = ownStatic(name);
        if (own != null) { return own; }
        let constant = here.findConstant(name);
        if (constant == null) {
            let hint = suggestStatic(name);
            error(at, if (hint != "") "Je ne connais pas le nom « ${name} ».${hint}"
                else "« ${name} » n'est ni un type, ni une constante.\nSolution : la taille d'un tableau est un nombre, ou un « let » "
                + "écrit en dehors des méthodes.");
            return null;
        }
        return if (isAmbiguous(name, at, true)) null else constant;
    }

    // Ce que désigne int[Grille.TAILLE], ou null après un message.
    method(ConstantSymbol?) memberIn(at: Span, owner: string, name: string) {
        let type = here.findType(owner);
        if (type == null) {
            error(at, if (here.findConstant(owner) != null || ownStatic(owner) != null)
                "Une taille est un nombre ou une constante, pas un calcul.\nSolution : donne un nom à ce calcul avec « let TAILLE = ...; »."
                    else "Je ne connais pas le type « ${owner} ».${suggestImport(owner)}");
            return null;
        }
        if (isAmbiguous(owner, at, false)) { return null; }
        let found = type.findStatic(name);
        if (found == null) {
            error(at, "« ${owner} » n'a pas de constante « ${name} ».");
        } else if (!checker!.sees(type, found.decl.isPrivate, found.decl.isProtected)) {
            checker!.reportHidden(type, "« ${name} »", found.decl.isProtected, at);
            return null;
        }
        return found;
    }

    method(bool) checkSize(w: WrittenType) {
        if (cellsOf(w.type) <= MAX_CELLS) { return true; }
        w.source.error(w.span, "« ${typeName(w.type)} » est trop grand : un tableau de taille fixe contient au plus "
            + "${MAX_CELLS} valeurs.\nSolution : utilise un tableau extensible, écrit avec « [] ».");
        return false;
    }

    // Ce que vaut T là où l'on est : le type choisi dans une version, ou T lui-même. null si ce nom n'en est pas un.
    method(Type?) boundType(name: string) {
        for (let i, n in typeNames) { if (n.text == name) { return typeArgs[i]; } }
        let type = home;
        if (type != null) { for (let i, n in type.decl.params) { if (n.text == name) { return type.args[i]; } } }
        return null;
    }

    // `args` : les types écrits après le nom, entre « < » et « > ».
    method(Type) resolveName(name: string, args: TypeRef[], at: Span) {
        let bound = boundType(name);
        if (bound != null) {
            return if (Generics { program: this }.checkCount(name, [], args.length, at)) bound else types.error;
        }
        let builtin = types.builtins[name];
        if (builtin != null) { return builtin; }
        let symbol = here.findType(name);
        if (symbol == null && args.length == 0 && (sizeOfWhole(name) != null || name == "uint64")) { return sizedWhole(name, at); }
        if (symbol == null) {
            error(at, if (here.findConstant(name) != null) "« ${name} » est une constante, pas un type."
                else "Je ne connais pas le type « ${name} ».${if (suggestImport(name) != "") suggestImport(name) else if (typeHint(name) != "") typeHint(name) else typeHabit(name)}");
            return types.error;
        }
        return if (isAmbiguous(name, at, false)) types.error else Generics { program: this }.resolve(symbol, args, at);
    }

    // int32, uint8... : voir externs.gp.
    private method(Type) sizedWhole(name: string, at: Span) {
        let message = if (block == null) "« ${name} » ne sert que dans le bloc d'une bibliothèque, comme « extern \"libz.so.1\" ».\nSolution : ailleurs, écris « int »."
            else if (!block!.isShared()) "Le compilateur C connaît déjà la taille de ce nombre.\nSolution : écris « int »."
            else if (name == "uint64") "Un nombre de Gallop a 64 bits, signe compris.\nSolution : écris « int64 »." else null;
        if (message == null) { return types.intType; }
        error(at, message);
        return types.error;
    }

    // Deux valeurs de ce type se comparent-elles ? false si ce n'est pas le cas et qu'aucun champ n'en est la cause.
    method(bool) checkEqual(w: WrittenType, op: string) {
        if (!isSorted && hasContent(w.type)) { waitingTests.push(WrittenTest { written: w, op: op }); return true; }
        let obstacle = obstacleIn(w.type, Use.Compare, []) ?? return true;
        if (obstacle != "") { w.source.error(w.span, "« ${op} » ne compare pas les « ${typeName(w.type)} » : ${obstacle}."); }
        return obstacle != "";
    }

    method checkShown(w: WrittenType) {
        if (isPrintable(w.type)) { return; }
        w.source.error(w.span, "Je ne sais pas afficher un « ${typeName(w.type)} ».${whyHidden(w.type)}");
    }

    // Fin d'un message : pourquoi les valeurs de ce type ne s'affichent pas.
    method(string) whyHidden(type: Type) {
        let obstacle = obstacleIn(type, Use.Show, []);
        let why = if (obstacle == null || obstacle == "") "" else "\nPourquoi : ${obstacle}.";
        let hidden = hiddenIn(type, []);
        return why + (if (hidden != null && isObject(hidden) && !hidden.symbol!.module.isLibrary) "\nSolution : ajoute « method(string) toString() » à "
            + "« ${typeName(hidden)} »." else "");
    }

    method(bool) checkKey(w: WrittenType) {
        if (w.type == types.error) { return false; }
        let isStruct = w.type.shape is Struct;
        if (!isSorted && isStruct) { waitingKeys.push(w); return true; }
        let obstacle = obstacleIn(w.type, Use.Key, []) ?? return true;
        w.source.error(w.span, if (obstacle != "") "Un « ${typeName(w.type)} » ne peut pas servir de clé de dictionnaire : "
            + obstacle + "." else "Un « ${typeName(w.type)} » ne peut pas servir de clé de dictionnaire.\nSolution : utilise un string, un int, un char, un bool, "
            + "un enum sans données, une classe, ou une struct faite de ces types.");
        return false;
    }

    // --- Types déclarés ---

    method declareType(symbol: TypeSymbol) {
        if (symbol.isDeclared) { return; }
        symbol.isDeclared = true;
        let template = symbol.template;
        if (template != null) {
            Generics { program: this }.declareType(symbol, template);
            return;
        }
        let decl = symbol.decl;
        let name = decl.name.text;
        here = scopes[symbol.module.rank];
        home = symbol;
        request = null;
        Generics { program: this }.checkParams(decl.params, []);
        for (let other in symbols) {
            if (other == symbol) { break; }
            if (other.template == null && other.module == symbol.module && other.decl.name.text == name) {
                error(decl.name.span, "Le type « ${name} » existe déjà.\nSolution : donne un autre nom à celui-ci.");
                symbol.module.source.note(other.decl.name.span, "Le premier est ici");
            }
        }

        if (decl.kind == DeclKind.Enum && decl.cases.length == 0) {
            error(decl.name.span, "Cet enum n'a aucun cas.\nSolution : donne-lui au moins un cas.");
        }
        for (let c in symbol.cases) {
            if (symbol.findCase(c.name.text)! != c) { error(c.name.span, "« ${name} » a déjà un cas « ${c.name.text} »."); }
            for (let f in decl.cases[c.index].fields) {
                declareField(c.fields, f, "« ${c.name.text} » a déjà une donnée");
            }
        }
        let parent = decl.parent;
        if (parent != null) { declareParent(symbol, parent); }
        for (let f in decl.fields) {
            declareField(symbol.fields, f, "« ${name} » a déjà un champ");
            symbol.fields.last().owner = symbol;
            checkStaticAbove(symbol, f.name);
        }
        for (let c in symbol.statics) {
            let text = c.name();
            if (symbol.isTemplate() && c.isVar()) {
                error(c.decl.name.span, "« ${symbol.label} » est générique : je ne saurais pas si « ${text} » change pour toutes "
                    + "ses versions ou pour une seule.\nSolution : utilise « static let ».");
            } else if (symbol.findStatic(text)! != c || symbol.findField(text) != null) {
                error(c.decl.name.span, "« ${name} » a déjà un champ « ${text} ».");
            } else if (symbol.findCase(text) != null) {
                error(c.decl.name.span, "« ${name} » a déjà un cas « ${text} ».");
            }
        }
        if (symbol.isClass()) { for (let i in decl.interfaces) { declareInterface(symbol, i); } }
    }

    // class Chien extends Animal
    method declareParent(symbol: TypeSymbol, name: Name) {
        let type = resolveName(name.text, name.types ?? [], name.span);
        let found = type.symbol;
        if (type == types.error) { return; }
        if (found == null || !found.isClass()) {
            error(name.span, "« ${name.text} » n'est pas une classe" + (if (found != null && found.isForeign()) " de Gallop, mais un "
                + "objet du C.\nSolution : garde-le plutôt dans un champ." else if (found == null || !found.isInterface()) "."
                else ", mais une interface.\nSolution : écris « implements »."));
        } else if (found.decl == symbol.decl) {
            error(name.span, "« ${name.text} » ne peut pas hériter d'elle-même.");
        } else if (heirs.contains(found.decl)) {
            error(name.span, "« ${symbol.name()} » hériterait d'elle-même, à travers « ${name.text} ».");
        } else {
            receiveFields(symbol, found);
        }
    }

    // Une classe commence par les champs de sa classe parente.
    method receiveFields(symbol: TypeSymbol, parent: TypeSymbol) {
        let here = this.here;
        let request = this.request;
        heirs.push(symbol.decl);
        declareType(parent);
        heirs.pop();
        this.here = here;
        this.request = request;
        home = symbol;
        symbol.parent = parent;
        parent.hasHeirs = true;
        let template = parent.template;
        if (template != null) { template.hasHeirs = true; }
        symbol.fields.pushAll(parent.fields);
        symbol.firstField = parent.fields.length;
    }

    // class Chien implements Animal
    method declareInterface(symbol: TypeSymbol, name: Name) {
        let type = resolveName(name.text, name.types ?? [], name.span);
        let found = type.symbol;
        if (found == null) {
            if (type != types.error) { error(name.span, "« ${name.text} » n'est pas une interface."); }
        } else if (!found.isInterface()) {
            error(name.span, "« ${name.text} » n'est pas une interface"
                + (if (found.isClass()) ", mais une classe.\nSolution : pour en hériter, écris « extends »." else "."));
        } else if (symbol.interfaces.contains(found)) {
            error(name.span, "« ${name.text} » est déjà dans cette liste.");
        } else {
            symbol.interfaces.push(found);
        }
    }

    // `duplicate` : début du message si le nom est déjà pris.
    method declareField(fields: FieldSymbol[], decl: Field, duplicate: string) {
        block = home?.decl?.header;
        let type = resolve(decl.type, false);
        checkWeak(decl.name.span, decl.binding, type);
        if (block != null) { checkPassed(block!, decl.type, type, Way.Field); }
        block = null;
        for (let other in fields) {
            if (other.decl.name.text == decl.name.text) {
                let owner = other.owner;
                if (owner == null || owner == home) { error(decl.name.span, "${duplicate} « ${decl.name.text} »."); }
                else { reportTaken(owner, "un champ", decl.name); }
            } else if (jsonName(other.decl) == jsonName(decl) && isInJson(other) && !decl.isPrivate) {
                error((decl.json ?? decl.name).span, "« ${other.decl.name.text} » et « ${decl.name.text} » auraient le même nom en JSON.");
            }
        }
        let json = decl.json;
        if (json != null && (decl.isPrivate || decl.isProtected || decl.binding == Binding.WeakVar)) {
            let why = if (decl.isPrivate) "« private »" else if (decl.isProtected) "« protected »" else "« weak »";
            error(json.span, "Ce nom en JSON ne sert à rien.\nPourquoi : un champ ${why} n'est ni lu ni écrit en JSON.");
        }
        fields.push(FieldSymbol { decl: decl, index: fields.length, type: type });
    }

    // Un nom que porte déjà un champ d'une classe parente, même « private » : un objet a les deux.
    method reportTaken(owner: TypeSymbol, what: string, name: Name) {
        error(name.span, "« ${owner.name()} », dont « ${home!.name()} » hérite, a déjà ${what} « ${name.text} ».\nSolution : donne un autre nom.");
    }

    // Dans une classe, « total » seul désigne aussi le membre « static » de sa classe parente.
    method checkStaticAbove(symbol: TypeSymbol, name: Name) {
        let owner = staticOwner(symbol, name.text);
        if (owner != null && owner != symbol) { reportTaken(owner, "un membre « static »", name); }
    }

    // false après un message.
    method(bool) checkWeak(at: Span, binding: Binding, type: Type) {
        let isWeak = binding is WeakLet or WeakVar;
        if (!isWeak || type == types.error) { return true; }
        if (binding == Binding.WeakLet) {
            error(at, "Une référence faible doit être « var ».\nPourquoi : elle devient null toute seule.");
        }
        let isValid = isNullable(type) && (isObject(underlying(type)) || isError(underlying(type)));
        if (!isValid) { error(at, "Une référence faible désigne un objet qui peut être null.\nSolution : donne-lui un type de classe suivi de « ? »."); }
        return isValid && binding != Binding.WeakLet;
    }

    // Trie les types pour que chaque struct suive celles qu'elle contient par valeur. Les struct
    // d'abord : les classes peuvent en contenir par valeur.
    method sortTypes() {
        let sorted: TypeSymbol[] = [];
        for (let s in symbols) { if (s.decl.kind != DeclKind.Class) { visit(s, sorted); } }
        for (let s in symbols) { if (s.decl.kind == DeclKind.Class) { visit(s, sorted); } }
        symbols = sorted;
    }

    method visit(symbol: TypeSymbol, sorted: TypeSymbol[]) {
        if (symbol.visit == Visit.Done) { return; }
        symbol.visit = Visit.Started;
        let parent = symbol.parent;
        if (parent != null) { visit(parent, sorted); }
        for (let c in symbol.cases) { // un enum peut contenir des struct par valeur
            for (let f in c.fields) {
                let inner = structOf(f.type);
                if (inner != null) { visit(inner, sorted); }
                if (hasRefs(f.type)) { symbol.hasRefs = true; }
            }
        }
        for (let i, f in symbol.fields) {
            let inner = structOf(f.type);
            if (inner != null && (symbol.decl.kind != DeclKind.Class || inner.visit == Visit.New)) {
                if (inner.visit == Visit.Started) {
                    let isKnown = symbol.template != null && symbol.template!.fields[i].type == types.error;
                    if (!isKnown) {
                        errorIn(symbol, f, "La struct « ${typeName(inner.type)} » se contient elle-même.\nPourquoi : sa taille "
                            + "serait infinie.\nSolution : utilise une classe.");
                    }
                    f.type = types.error;
                    continue;
                }
                visit(inner, sorted);
            }
            if (hasRefs(f.type)) { symbol.hasRefs = true; }
        }
        if (symbol.decl.kind == DeclKind.Struct || symbol.isException()) { checkCells(symbol); }
        symbol.visit = Visit.Done;
        sorted.push(symbol);
    }

    // Une faute de ce champ ; dans une version, elle vient des types choisis, donc de l'endroit qui la demande.
    method errorIn(symbol: TypeSymbol, f: FieldSymbol, message: string) {
        let request = symbol.request;
        if (request == null) { symbol.module.source.error(f.decl.name.span, message); }
        else { request.module.source.error(request.span, message); }
    }

    method checkCells(symbol: TypeSymbol) {
        var cells = 0;
        for (let f in symbol.fields) {
            let more = cellsOf(f.type);
            cells += more;
            if (cells > MAX_CELLS && more <= MAX_CELLS) { // un seul champ trop grand est signalé par checkSize
                errorIn(symbol, f, "La struct « ${typeName(symbol.type)} » est trop grande : ses "
                    + "champs contiennent au plus ${MAX_CELLS} valeurs en tout.\nSolution : utilise un tableau extensible.");
            }
            if (cells > MAX_CELLS) { return; }
        }
        if (cells > 0) { symbol.cells = cells; }
    }

    // --- Constantes ---

    // Dans un même fichier, un nom ne désigne qu'une chose.
    method checkConstantName(c: ConstantSymbol) {
        here = scopes[c.module.rank];
        let name = c.name();
        let at = c.decl.name.span;
        let source = c.module.source;
        let first = here.constantsCalled(name).find(other => other.module == c.module)!;
        let type = here.ownType(name);
        let m = written.called(name).find(w => w.module == c.module)?.decl;
        if (isBuiltinName(name)) {
            error(at, "« ${name} » est déjà une méthode de Gallop.\nSolution : choisis un autre nom.");
        } else if (first != c) {
            error(at, "La constante « ${name} » existe déjà.\nSolution : donne un autre nom à celle-ci.");
            source.note(first.decl.name.span, "La première est ici");
        } else if (type != null) {
            error(at, "« ${name} » est déjà le nom d'un type.");
            source.note(type.decl.name.span, "Déclaré ici");
        } else if (m != null) {
            error(at, "« ${name} » est déjà le nom d'une méthode.");
            source.note(m.name.span, "Déclarée ici");
        }
    }

    // --- Méthodes ---

    // `owner` : le type qui contient la méthode, ou null pour une méthode globale.
    method(MethodSymbol) declareMethod(decl: Method, owner: TypeSymbol?) {
        let name = decl.name.text;
        let isGeneric = decl.typeParams.length > 0;
        if (isGeneric) { lastMethod++; }
        block = decl.header;
        typeNames = decl.typeParams;
        typeArgs = paramTypes(typeNames);
        if (isGeneric) { checkGeneric(decl, owner); }
        let ref = decl.host;
        let host = if (ref != null) Added { program: this }.resolve(ref, decl) else null;
        let result = if (decl.isConstructor && owner != null) owner.type else resolve(decl.result, true);
        // Dans un type, porte.open() ne se confond avec rien ; mais « println » ou « random » y servent trop pour changer de sens.
        if (isBuiltinName(name) && !here.module.isLibrary && (owner == null && ref == null || systemParams(name) == null)) {
            error(decl.name.span, "« ${name} » est déjà une méthode de Gallop.\nSolution : choisis un autre nom.");
        }
        let symbol = MethodSymbol {
            decl: decl, module: here.module, owner: owner, host: host, args: typeArgs, id: if (isGeneric) lastMethod else 0, result: result
        };
        for (let i, param in decl.params) {
            let type = param.type;
            symbol.params.push(if (type != null) resolve(type, false) else types.error);
            for (let j in 0..<i) {
                if (decl.params[j].name.text == param.name.text) {
                    error(param.name.span, "Deux paramètres s'appellent « ${param.name.text} ».");
                }
            }
        }
        typeNames = [];
        typeArgs = [];
        if (decl.header != null) { checkForeign(symbol); }
        block = null;
        return symbol;
    }

    // Ce que le C peut-il recevoir et renvoyer ? Voir externs.gp.
    method checkForeign(m: MethodSymbol) {
        if (m.args.length > 0) {
            error(m.decl.name.span, "Une fonction du C n'a pas de types à choisir.");
            return;
        }
        if (m.decl.name.text == "main") { error(m.decl.name.span, "« main » s'écrit en Gallop, pas en C.\nPourquoi : c'est elle qui lance le programme."); }
        checkPassed(m.decl.header!, m.decl.result, m.result, Way.Result);
        for (let i, type in m.params) { if (let ref = m.decl.params[i].type) { checkPassed(m.decl.header!, ref, type, Way.Param); } }
        checkExported(m.decl.header!, m.decl.name, Exported.Function);
    }

    // extern find { ... } : la méthode qui reçoit le nom de chaque fonction de ce bloc, et renvoie son adresse.
    method findFinder(block: Extern) {
        let name = block.file.text;
        if (name == MISSING_NAME) { return; }
        let named = here.methodsCalled(name);
        let isForeign = named.length > 0 && named.all(m => m.decl.header != null);
        let usage = if (isForeign) "« method(int64) ${shortName(name)}(name: string); »" else "« method(int) ${shortName(name)}(name: string) »";
        if (named.length == 0 && isBuiltinName(name)) {
            error(block.file.span, "« ${name} » fait partie de Gallop, et ne donne pas l'adresse d'une fonction.\nSolution : nomme une méthode à toi, qui la donne.");
            return;
        }
        if (named.length == 0) {
            let elsewhere = suggestImport(name);
            error(block.file.span, "Je ne connais pas de méthode « ${name} »." + (if (elsewhere != "") elsewhere
                else "\nPourquoi : c'est elle qui donne l'adresse de chaque fonction de ce bloc.\nSolution : écris-la, avec ${usage}."));
            return;
        }
        if (named.any(m => hasError(m))) { return; }
        let fitting = named.filter(m => m.args.length == 0 && m.result == types.intType && m.params == [types.stringType]
            && !(m.decl.header?.isShared() ?? false && writtenSize(m.decl.result) != 8));
        if (fitting.length == 0) {
            error(block.file.span, "« ${name} » ne peut pas trouver les fonctions de ce bloc.\nPourquoi : elle doit recevoir le nom de chacune, et renvoyer son adresse.\nSolution : écris ${usage}.");
            named[0].module.source.note(named[0].decl.name.span, "Elle est écrite ici");
        } else if (fitting.length > 1) {
            let a = fitting[0]; let b = fitting[1];
            reportAmbiguous(name, block.file.span, a.module, a.decl.name.span, b.module, b.decl.name.span, fitting.map(m => m.module));
        } else if (fitting[0].decl.header == block) {
            error(block.file.span, "« ${name} » ne peut pas donner sa propre adresse.\nSolution : annonce-la dans un autre bloc.");
        } else { finders[block] = fitting[0]; }
    }

    // Un type écrit dans un bloc « extern ».
    method(bool) checkPassed(block: Extern, ref: TypeRef, type: Type, way: Way) {
        if (type == types.error) { return false; }
        let obstacle = obstacleForC(type, way) ?? obstacleBetween(type, block);
        if (obstacle != null) { error(ref.span, "« ${typeName(type)} » ne passe pas en C : ${obstacle}."); return false; }
        let lacking = if (block.isShared()) findUnsized(ref, way) else null;
        if (lacking != null) { error(lacking.span, lacking.message); }
        return lacking == null;
    }

    // Ce nom est-il dans la bibliothèque ? Sans elle, on ne peut pas le savoir : modules.gp l'a déjà dit. Un paquet peut en connaître une version
    // plus récente que celle de cet ordinateur : ce qui lui manque n'est une faute que si le programme s'en sert, et il le dira en démarrant.
    method checkExported(block: Extern, name: Name, wanted: Exported) {
        let names = block.names;
        if (names == null || name.text == MISSING_NAME || names[name.text] == wanted) { return; }
        if (names[name.text] == null && here.module.home.rank != 0) { return; }
        let isFunction = wanted == Exported.Function;
        let more = if (names[name.text] == null) "n'existe pas dans « ${block.read} »." + (if (isFunction) "" else "\nPourquoi : ${noConstants(name.text)}")
            else if (isFunction) "est une variable de « ${block.read} », pas une fonction.\nSolution : écris « let ${name.text}: type; »."
            else "est une fonction de « ${block.read} », pas une variable.\nSolution : écris « method ${name.text}(); ».";
        if (block.isOther) { here.module.source.warning(name.span, "« ${name.text} » ${more}"); } else { error(name.span, "« ${name.text} » ${more}"); }
    }

    // Ce qu'une méthode générique ne peut pas être.
    method checkGeneric(decl: Method, owner: TypeSymbol?) {
        let at = decl.name.span;
        Generics { program: this }.checkParams(decl.typeParams, owner?.decl?.params ?? []);
        if (owner != null && owner.isInterface()) {
            error(at, "Une méthode d'interface n'a pas de types à choisir.\nSolution : donne-les à l'interface, « interface "
                + "${owner.name()}<${decl.typeParams.map(p => p.text).join(", ")}> ».");
        } else if (owner == null && decl.host == null && decl.name.text == "main" || owner != null && isTextMethod(decl)) {
            error(at, "« ${decl.name.text} » n'a pas de types à choisir.\nPourquoi : ce n'est pas le programme qui l'appelle.");
        }
    }

    method declareMembers(symbol: TypeSymbol) {
        if (symbol.hasMembers) { return; }
        symbol.hasMembers = true;
        let template = symbol.template;
        if (template != null) {
            Generics { program: this }.declareMembers(symbol, template);
            return;
        }
        let parent = symbol.parent;
        if (parent != null) { declareMembers(parent); }
        here = scopes[symbol.module.rank];
        home = symbol;
        request = null;
        for (let d in symbol.decl.methods) {
            let m = declareMethod(d, symbol);
            symbol.methods.push(m);
            checkTypeName(m);
            let isText = m.result == types.stringType || m.result == types.error;
            if (isTextMethod(d) && (d.isStatic || d.isPrivate || d.isProtected || !isText)) {
                error(d.name.span, "« toString » donne le texte qu'affiche println : elle se voit de partout.\nSolution : écris "
                    + "« method(string) toString() », sans « static » ni « ${if (d.isProtected) "protected" else "private"} ».");
            }
            if (!d.isStatic) { checkStaticAbove(symbol, d.name); }
            let owner = symbol.findField(d.name.text)?.owner;
            if (owner != null && owner != symbol) {
                reportTaken(owner, "un champ", d.name);
            } else if (owner != null || symbol.findStatic(d.name.text) != null) {
                error(d.name.span, "« ${symbol.decl.name.text} » a déjà un champ « ${d.name.text} ».");
            } else if (symbol.findCase(d.name.text) != null) {
                error(d.name.span, "« ${symbol.decl.name.text} » a déjà un cas « ${d.name.text} ».");
            }
            let other = symbol.methods.find(x => x.decl.name.text == d.name.text)!;
            if (other.decl.isStatic != d.isStatic) {
                error(d.name.span, "« ${d.name.text} » existe avec et sans « static ».\nSolution : donne un autre nom à l'une des deux.");
                symbol.module.source.note(other.decl.name.span, "L'autre est ici");
            }
        }
        checkDuplicates(symbol.methods);
        for (let d in symbol.decl.constructors) { symbol.constructors.push(declareMethod(d, symbol)); }
        checkDuplicates(symbol.constructors);
        let cleanup = symbol.decl.cleanup;
        if (cleanup != null) { symbol.cleanup = declareMethod(cleanup, symbol); }
        if (symbol.constructors.length == 0 && symbol.needsSuper()) { receiveConstructors(symbol, parent!); }
        if (symbol.constructors.length == 0) { checkPrivateFields(symbol); }
    }

    // Une classe qui n'écrit pas de constructeur se crée avec ceux de sa classe parente. Ils ne connaissent pas ses champs.
    method receiveConstructors(symbol: TypeSymbol, parent: TypeSymbol) {
        let source = symbol.module.source;
        for (let c in signAll(parent.constructors)) {
            if (c.decl.isPrivate) { continue; }
            symbol.constructors.push(MethodSymbol {
                decl: c.decl, module: c.module, owner: symbol, result: symbol.type, params: c.params.copy()
            });
        }
        if (symbol.constructors.length == 0) {
            source.error(symbol.decl.parent!.span, "« ${symbol.name()} » ne peut pas hériter de « ${parent.name()} ».\nPourquoi : le constructeur de « ${parent.name()} » "
                + "est « private », et aucune autre classe ne peut l'appeler.\nSolution : rends-le « protected ».");
            return;
        }
        for (let f in symbol.ownFields()) {
            if (!f.needsValue() || f.type == types.error) { continue; }
            source.error(f.decl.name.span, "« ${f.decl.name.text} » n'a pas de valeur.\nPourquoi : « ${symbol.name()} » se crée avec le constructeur de « ${parent.name()} », "
                + "qui ne la donne pas.\nSolution : écris-la ici, après « = », ou écris un constructeur.");
        }
    }

    // Sans constructeur, un champ « private » ne peut recevoir sa première valeur que de sa déclaration.
    method checkPrivateFields(symbol: TypeSymbol) {
        for (let f in symbol.ownFields()) {
            if (!f.decl.isPrivate || !f.needsValue() || f.type == types.error) { continue; }
            error(f.decl.name.span, "« ${f.decl.name.text} » est « private » : personne ne pourrait lui donner sa valeur "
                + "à la création.\nSolution : écris-la ici, après « = »${if (symbol.isClass()) ", ou dans un constructeur" else ""}.");
        }
    }

    // Donne à une classe les méthodes qu'elle n'écrit pas elle-même : celles de sa classe parente, puis celles de ses
    // interfaces qui ont un corps.
    method inherit(symbol: TypeSymbol) {
        if (symbol.hasInherited) { return; }
        symbol.hasInherited = true;
        let template = symbol.template;
        if (template != null) {
            Generics { program: this }.inherit(symbol, template);
            return;
        }
        for (let c in symbol.line()) {
            if (c != symbol) { signAll(c.methods); }
            for (let i in c.interfaces) { signAll(i.methods); }
        }
        let parent = symbol.parent;
        if (parent != null) {
            inherit(parent);
            for (let m in parent.callable()) {
                if (m.decl.isPrivate || m.decl.isStatic || implementationOf(symbol, m) != null) { continue; }
                receive(symbol, parent, m);
            }
        }
        for (let i in symbol.interfaces) {
            for (let m in i.methods.filter(m => m.isGiven())) {
                if (implementationOf(symbol, m) == null) { receive(symbol, i, m); }
            }
        }
    }

    method receive(symbol: TypeSymbol, from: TypeSymbol, m: MethodSymbol) {
        let name = m.decl.name.text;
        let start = "« ${from.name()} » donne déjà une méthode « ${name} » à « ${symbol.name()} ».\nSolution : ";
        let field = symbol.ownFields().find(f => f.decl.name.text == name);
        if (field != null && !symbol.inherited.any(x => x.decl.name.text == name)) {
            symbol.module.source.error(field.decl.name.span, start + "donne un autre nom à ce champ.");
        }
        let at = placeOfStatic(symbol, name);
        if (at != null) { symbol.module.source.error(at, start + "donne un autre nom à ce membre « static »."); }
        symbol.inherited.push(m);
    }

    // Avant de lire les types de ces méthodes, qui sont peut-être celles d'une version.
    method(MethodSymbol[]) signAll(list: MethodSymbol[]) {
        for (let m in list) { Generics { program: this }.sign(m); }
        return list;
    }

    method(Span?) placeOfStatic(symbol: TypeSymbol, name: string) {
        let field = symbol.findStatic(name);
        let m = symbol.methods.find(m => m.decl.isStatic && m.decl.name.text == name);
        return field?.decl?.name?.span ?? m?.decl?.name?.span;
    }

    method(bool) hasError(m: MethodSymbol) { return m.result == types.error || m.params.contains(types.error); }

    // La classe a-t-elle toutes les méthodes de cette interface, avec exactement les mêmes types ?
    method checkInterface(symbol: TypeSymbol, wanted: TypeSymbol) {
        let names = symbol.decl.interfaces;
        let rank = if (names.length == symbol.interfaces.length) symbol.interfaces.indexOf(wanted) else null;
        let at = if (rank != null) names[rank].span else names.find(i => i.text == wanted.name())!.span;
        let missing: MethodSymbol[] = [];
        for (let m in wanted.methods) {
            if (m.decl.isPrivate || hasError(m)) { continue; }
            let named = symbol.methods.filter(x => x.decl.name.text == m.decl.name.text);
            if (named.any(x => hasError(x))) { continue; } // déjà signalé
            let found = implementationOf(symbol, m);
            if (found == null) { missing.push(m); lack(symbol, m); }
            else if (found.owner == symbol) { checkImplementation(found, m); }
            else if (found.isInInterface()) { if (found != m) { checkBothGive(symbol, at, found, m); } }
            else { checkFromParent(symbol, at, found, m); }
        }
        reportMissing(symbol, at, "ce que demande « ${typeName(wanted.type)} » : ", missing, if (symbol.decl.isAbstract)
            "\nSolution : pour le demander aux classes qui héritent d'elle, écris « abstract method »." else "");
    }

    // Une classe « abstract » ne donne pas de corps à certaines de ses méthodes : celles qui en héritent doivent les écrire.
    method checkAbstract(symbol: TypeSymbol) {
        let parent = symbol.parent;
        if (parent == null || symbol.decl.isAbstract) { return; }
        let missing = symbol.inherited.filter(m => m.decl.isAbstract && !hasError(m));
        for (let m in missing) { lack(symbol, m); }
        let owner = if (missing.length > 0) missing[0].owner! else parent;
        reportMissing(symbol, symbol.decl.parent!.span, "ce que demande « ${typeName(owner.type)} » : ", missing, "");
    }

    // Un éditeur propose d'écrire cette méthode. Deux interfaces peuvent demander la même.
    method lack(symbol: TypeSymbol, m: MethodSymbol) {
        if (!lacking.any(l => l.owner == symbol && signature(l.wanted) == signature(m))) {
            lacking.push(Lack { owner: symbol, wanted: m });
        }
    }

    method reportMissing(symbol: TypeSymbol, at: Span, what: string, missing: MethodSymbol[], hint: string) {
        let source = symbol.module.source;
        if (missing.length == 0) { return; }
        source.error(at, "Il manque à « ${symbol.name()} » ${what}"
            + missing.map(m => "« ${if (m.decl.isAbstract) "override " else ""}${headerOf(m)} »").join(", ") + "." + hint);
        for (let m in missing) {
            let near = symbol.methods.find(x => x.decl.name.text == m.decl.name.text);
            if (near != null) { source.note(near.decl.name.span, "« ${signature(near)} » n'a pas les mêmes paramètres"); }
        }
    }

    // Une classe a écrit cette méthode que veut une interface.
    method checkImplementation(found: MethodSymbol, wanted: MethodSymbol) {
        let source = found.module.source;
        let at = found.decl.name.span;
        let owner = typeName(wanted.owner!.type);
        if (found.decl.isStatic) {
            source.error(at, "« ${owner} » demande cette méthode à chaque objet : elle ne peut pas être « static ».");
        } else if (found.decl.isPrivate || found.decl.isProtected) {
            source.error(at, "« ${owner} » demande cette méthode : elle ne peut pas être "
                + "« ${if (found.decl.isPrivate) "private" else "protected"} ».");
        } else if (found.result != wanted.result) {
            source.error(at, "Dans l'interface « ${owner} », « ${signature(wanted)} » ${givesText(wanted.result)}, "
                + "et ici, elle ${givesText(found.result)}.");
        } else { return; }
        wanted.module.source.note(wanted.decl.name.span, "Demandée ici");
    }

    // Une classe a reçu de sa classe parente cette méthode que veut une interface.
    method checkFromParent(symbol: TypeSymbol, at: Span, found: MethodSymbol, wanted: MethodSymbol) {
        let owner = typeName(found.owner!.type);
        let name = typeName(wanted.owner!.type);
        if (found.decl.isProtected) {
            symbol.module.source.error(at, "« ${name} » demande « ${signature(wanted)} », qui est « protected » dans « ${owner} ».");
        } else if (found.result != wanted.result) {
            symbol.module.source.error(at, "« ${symbol.name()} » ne peut pas suivre « ${name} » et « ${owner} » à la fois.\nPourquoi : « ${signature(wanted)} » "
                + "${givesText(wanted.result)} dans l'une, et ${givesText(found.result)} dans l'autre.");
        } else { return; }
        wanted.module.source.note(wanted.decl.name.span, "Dans « ${name} »");
        found.module.source.note(found.decl.name.span, "Dans « ${owner} »");
    }

    // La classe n'a pas écrit une méthode qui figure dans deux interfaces. La première en donne un corps : il convient
    // aux deux, sauf si l'autre a aussi le sien.
    method checkBothGive(symbol: TypeSymbol, at: Span, first: MethodSymbol, second: MethodSymbol) {
        let a = typeName(first.owner!.type);
        let b = typeName(second.owner!.type);
        if (first.result != second.result) {
            symbol.module.source.error(at, "Une classe ne peut pas implémenter « ${a} » et « ${b} » à la fois.\nPourquoi : « ${signature(first)} » "
                + "${givesText(first.result)} dans l'une, et ${givesText(second.result)} dans l'autre.");
        } else if (second.isGiven()) {
            symbol.module.source.error(at, "« ${a} » et « ${b} » donnent chacune un corps à « ${signature(first)} » : je ne sais pas lequel choisir.\n"
                + "Solution : écris celui de « ${symbol.name()} », « override ${headerOf(first)} { ... } ».");
        } else { return; }
        first.module.source.note(first.decl.name.span, "Dans « ${a} »");
        second.module.source.note(second.decl.name.span, "Dans « ${b} »");
    }

    // Une classe écrit une méthode que sa classe parente a déjà : `known`.
    method checkReplaced(symbol: TypeSymbol, m: MethodSymbol, known: MethodSymbol) {
        let source = m.module.source;
        let at = m.decl.name.span;
        let owner = typeName(known.owner!.type);
        let word = if (known.decl.isProtected) "protected " else "";
        if (hasError(m) || hasError(known)) { return; } // déjà signalé
        if (known.isTemplate() || m.isTemplate()) {
            source.error(at, "« ${known.decl.name.text} » est générique dans « ${owner} » : elle ne se remplace pas.\nSolution : donne un autre nom "
                + "à celle-ci.");
        } else if (m.decl.isStatic) {
            source.error(at, "« ${owner} » donne déjà une méthode « ${signature(known)} » à « ${symbol.name()} ».\nSolution : celle-ci est "
                + "« static » ; donne-lui un autre nom.");
        } else if (!m.decl.isOverride) {
            source.error(at, if (known.decl.isAbstract) "« ${owner} » demande cette méthode.\nSolution : écris « ${word}override method »."
                else "« ${owner} » a déjà une méthode « ${signature(m)} ».\nSolution : pour la remplacer, écris « ${word}override method ».");
        } else if (known.decl.isProtected && !m.decl.isProtected) {
            source.error(at, "« ${signature(m)} » est « protected » dans « ${owner} ».\nSolution : écris « protected override method ».");
        } else if (!known.decl.isProtected && (m.decl.isPrivate || m.decl.isProtected)) {
            source.error(at, "« ${signature(m)} » se voit partout dans « ${owner} » : elle ne peut pas devenir "
                + "« ${if (m.decl.isPrivate) "private" else "protected"} ».");
        } else if (m.result != known.result) {
            source.error(at, "Dans « ${owner} », « ${signature(m)} » ${givesText(known.result)}, "
                + "et ici, elle ${givesText(m.result)}.");
        } else { return; }
        known.module.source.note(known.decl.name.span, "Déclarée ici");
    }

    // La méthode de la classe parente que celle-ci remplace, ou devrait remplacer.
    method(MethodSymbol?) replacedBy(symbol: TypeSymbol, m: MethodSymbol) {
        let named = symbol.parent!.callable().filter(x => !x.decl.isPrivate && !x.decl.isStatic
            && x.decl.name.text == m.decl.name.text);
        return named.find(x => !x.isTemplate() && !m.isTemplate() && sameParams(x, m))
            ?? named.find(x => x.isTemplate() && (m.isTemplate() || m.decl.isOverride && x.params.length == m.params.length));
    }

    // « override » annonce que l'on remplace la méthode d'une classe, ou le corps donné par une interface. Ni oublié, ni
    // superflu : une faute dans le nom de la méthode se voit donc toujours.
    method checkOverride(symbol: TypeSymbol, m: MethodSymbol) {
        let parent = symbol.parent;
        let known = if (parent != null) replacedBy(symbol, m) else null;
        if (known != null) {
            checkReplaced(symbol, m, known);
            return;
        }
        if (m.decl.isStatic) { return; }
        let source = m.module.source;
        let at = m.decl.name.span;
        let named: MethodSymbol[] = [];
        if (parent != null) {
            for (let c in parent.line()) {
                for (let x in c.methods) { if (!x.decl.isStatic && x.decl.name.text == m.decl.name.text) { named.push(x); } }
            }
        }
        for (let i in symbol.interfaces) {
            for (let x in i.methods) { if (x.decl.name.text == m.decl.name.text) { named.push(x); } }
        }
        if (hasError(m) || named.any(x => hasError(x))) { return; } // déjà signalé
        let same = named.filter(x => sameParams(x, m));
        let given = same.find(x => x.isGiven());
        if (given != null) {
            if (m.decl.isOverride || m.decl.isPrivate) { return; }
            source.error(at, "« ${typeName(given.owner!.type)} » donne déjà un corps à « ${signature(m)} ».\nSolution : pour le remplacer, "
                + "écris « override method ».");
            given.module.source.note(given.decl.name.span, "Donné ici");
            return;
        }
        if (!m.decl.isOverride || symbol.interfaces.length < symbol.decl.interfaces.length) { return; }
        if (parent == null && symbol.decl.parent != null) { return; }   // de même
        if (named.length == 0) {
            let hasInterface = symbol.interfaces.length > 0;
            source.error(at, "« ${m.decl.name.text} » ne remplace rien : " + (if (parent != null)
                "« ${parent.name()} » n'a pas cette méthode${if (hasInterface) ", ni les interfaces de « ${symbol.name()} »" else ""}."
                else if (hasInterface) "aucune interface de « ${symbol.name()} » n'a cette méthode."
                else "« ${symbol.name()} » n'hérite d'aucune classe et n'implémente aucune interface.") + "\nSolution : retire « override ».");
            return;
        }
        let near = if (same.length > 0) same[0] else named[0];
        let owner = typeName(near.owner!.type);
        source.error(at, if (same.length == 0) "« ${signature(m)} » ne remplace rien : dans « ${owner} », c'est « ${signature(near)} »."
            else if (near.decl.isPrivate) "« ${signature(m)} » est « private » dans « ${owner} » : elle ne se remplace pas."
            else "« override » est de trop : « ${owner} » ne donne pas de corps à « ${signature(m)} ».");
        near.module.source.note(near.decl.name.span, "Déclarée ici");
    }

    method declareTest(decl: Method) {
        let title = decl.name;
        let same = tests.find(t => t.module == here.module && t.decl.name.text == title.text);
        if (same != null) {
            error(title.span, "Un autre test de ce fichier porte déjà ce nom.");
            here.module.source.note(same.decl.name.span, "Le premier est ici");
        }
        if (here.module.home != modules[0].home) { return; }    // un paquet a déjà essayé les siens
        tests.push(MethodSymbol { decl: decl, module: here.module, owner: null, result: types.voidType });
    }

    method checkTypeName(m: MethodSymbol) {
        let name = m.decl.name;
        if (here.ownType(name.text) != null) { error(name.span, "« ${name.text} » est déjà le nom d'un type."); }
    }

    method checkDuplicates(list: MethodSymbol[]) {
        let seen: MethodSymbol[][string] = [];
        for (let b in list) {
            let name = b.decl.name;
            let others = seen.get(name.text, []);
            for (let a in others) {
                if (a.module != b.module || a.args.length != b.args.length) { continue; }
                let params = b.params.map(p => Generics { program: this }.replace(p, b.args, a.args, name.span)); // U devient T
                if (params != a.params) { continue; }
                let host = b.host;
                if (host != null && Generics { program: this }.replace(host, b.args, a.args, name.span) != a.host!) { continue; }
                let hint = if (a.result == b.result) ""
                    else "\nPourquoi : le type de retour ne suffit pas à distinguer deux méthodes.";
                b.module.source.error(name.span, "« ${signature(b)} » existe déjà avec ces paramètres.${hint}");
                a.module.source.note(a.decl.name.span, "La première est ici");
            }
            others.push(b);
            seen[name.text] = others;
        }
    }

    // Chaque fichier peut avoir son « main » : seul compte celui du fichier donné à gallop.
    method checkMain() {
        var before: MethodSymbol? = null;
        let args = types.list(types.stringType);
        for (let m in methods.filter(m => m.decl.name.text == "main")) {
            let at = m.decl.name.span;
            let source = m.module.source;
            if (m.params.length > 1 || m.params.any(p => p != types.error && p != args)) {
                source.error(at, "« main » ne prend aucun paramètre, ou un seul.\nSolution : écris « main(args: string[]) ».");
            }
            if (before != null && before.module == m.module && !sameParams(before, m)) {
                source.error(at, "Il y a deux « main » dans ce fichier.");
                source.note(before.decl.name.span, "Le premier est ici");
            }
            if (m.result != types.voidType && m.result != types.intType && m.result != types.error) {
                source.error(at, "« main » ne renvoie rien, ou un « int » pour un code de sortie.");
            }
            if (m.module == modules[0]) { main = m; }
            before = m;
        }
    }
}

method(bool) isBuiltinName(name: string) {
    return isPrintName(name) || name is "readLine" or "random" || systemParams(name) != null && !isLent(name);
}

// Des noms ajoutés alors que des programmes existaient déjà, qui ont pu les donner à leurs propres méthodes : celles-ci passent devant.
method(bool) isLent(name: string) {
    return match (name) { "fileDate", "setFileDate", "isTerminal", "isExecutable", "isLink" => true; else => false; };
}

// printf et println affichent ; eprintf et eprintln font de même sur la sortie d'erreur.
method(bool) isPrintName(name: string) {
    return name is "println" or "printf" or "eprintln" or "eprintf";
}

// Ce que désignent les arguments d'une méthode intégrée pour les fichiers, le système, le hasard et le temps ; null si ce n'en est pas une.
// readBytes en accepte aussi trois : voir BYTES_PART.
method(string[]?) systemParams(name: string) {
    return match (name) {
        "readFile", "readLines", "readBytes", "fileSize", "fileDate", "fileExists", "deleteFile", "listFolder", "folderExists", "createFolder", "deleteFolder",
        "deleteWholeFolder", "listAllFiles", "moveToTrash", "fullPath", "makeExecutable",
        "isExecutable", "isLink"
            => ["chemin"];
        "open" => ["chemin ou adresse"];
        "inside" => ["fichier"];
        "writeFile", "appendFile" => ["chemin", "texte"];
        "writeBytes", "appendBytes" => ["chemin", "tableau"];
        "setFileDate" => ["chemin", "date"];
        "moveFile", "copyFile", "replaceFile", "moveFolder", "copyFolder" => ["ancien", "nouveau"];
        "createTempFolder" => [];
        "getEnv" => ["nom"];
        "runProgram" => ["programme", "arguments"];
        "seedRandom" => ["nombre"];
        "readInput" => ["octets"];
        "sleep" => ["secondes"];
        "exit" => ["code"];
        "clock", "now", "isTerminal" => [];
        else => null;
    };
}

// readBytes("film.mp4", 0, 12) : un morceau de fichier.
let BYTES_PART: string[3] = ["chemin", "début", "nombre"];

// Un de ces arguments, dans une phrase : le chemin, l'ancien chemin, les secondes.
method(string) argumentText(name: string) {
    return match (name) {
        "ancien" => "l'ancien chemin";
        "nouveau" => "le nouveau chemin";
        "date" => "la date";
        "arguments", "secondes" => "les ${name}";
        "octets" => "le nombre d'octets";
        else => "le ${name}";
    };
}

// wrap(calcul) : ce calcul a le droit de dépasser ce que contient un int ; après le plus grand vient alors le plus petit.
let WRAP = "wrap";

// De même pour les fonctions de calcul. Un programme peut donner ces noms à ses propres méthodes, qui passent devant.
method(string[]?) mathParams(name: string) {
    return match (name) {
        "sqrt", "exp", "log", "log10", "sin", "cos", "tan", "asin", "acos", "atan", "abs", "round", "floor", "ceil"
            => ["nombre"];
        "atan2" => ["y", "x"];
        "min", "max" => ["a", "b"];
        "pow" => ["nombre", "exposant"];
        WRAP => ["calcul"];
        else => null;
    };
}

// Ce que renvoie une méthode, dans une phrase.
private method(string) givesText(result: Type) {
    return if (result.shape is Void) "ne renvoie rien" else "renvoie un « ${typeName(result)} »";
}

// Comment créer une date ; un programme peut donner aussi ce nom à l'une de ses méthodes.
let DATE_USAGE = "« date(2026, 12, 25) », ou « date(2026, 12, 25, 20, 30, 0) »";

// Fin de message pour un nom de calcul emprunté à un autre langage.
method(string) mathHint(name: string) {
    return match (name) {
        "Math", "math" => "\nSolution : les fonctions de calcul s'écrivent directement, comme « sqrt(2.0) ».";
        "pi", "Pi" => "\nSolution : écris « PI ».";
        "sum" => "\nSolution : écris « tableau.sum() ».";
        "readAllBytes", "readBinary", "readFileBytes", "readBinaryFile" => "\nSolution : utilise « readBytes(chemin) ».";
        "writeAllBytes", "writeBinary", "writeFileBytes", "writeBinaryFile" => "\nSolution : utilise « writeBytes(chemin, tableau) ».";
        "realPath", "realpath", "absolutePath", "resolvePath", "canonicalPath" => "\nSolution : utilise « fullPath(chemin) ».";
        "getFileSize", "fileLength", "filesize", "sizeOfFile" => "\nSolution : utilise « fileSize(chemin) ».";
        else => "";
    };
}

// nom(int, string)
method(string) signature(m: MethodSymbol) {
    return "${hostText(m)}${m.name()}(${m.params.map(p => typeName(p)).join(", ")})";
}

// DateTime., devant le nom d'une méthode ajoutée à ce type.
method(string) hostText(m: MethodSymbol) { return if (m.host != null) typeName(m.host!) + "." else ""; }

// method(string) nom(x: int)
method(string) headerOf(m: MethodSymbol) {
    let result = typeName(m.result);
    let params: string[] = [];
    for (let i, param in m.params) {
        params.push("${m.decl.params[i].name.text}: ${typeName(param)}");
    }
    let types = if (m.args.length > 0) "<${m.args.map(a => typeName(a)).join(", ")}>" else "";
    return "method${if (result != "void") "(${result})" else ""} ${hostText(m)}${m.decl.name.text}${types}(${params.join(", ")})";
}

// La méthode d'une classe qui répond à celle-ci, d'une interface ou d'une classe dont elle hérite : la sienne, ou celle
// qu'elle a reçue.
method(MethodSymbol?) implementationOf(owner: TypeSymbol, wanted: MethodSymbol) {
    let template = owner.template;
    if (template == null) {
        if (wanted.isTemplate()) { return owner.callable().find(m => m == wanted); } // ne se remplace pas
        return owner.callable().find(m => !m.isTemplate() && m.decl.name.text == wanted.decl.name.text && sameParams(m, wanted));
    }
    let found = implementationOf(template, sameMethod(owner, template, wanted));
    return if (found != null) sameMethod(template, owner, found) else null;
}

// La classe de l'objet décide-t-elle, au moment de l'appel, de la méthode à lancer ? Voir c_program.gp.
method(bool) isChosenLater(m: MethodSymbol) {
    let owner = m.owner!;
    let isUsed = owner.template == null || m.isWanted;
    return isUsed && (owner.isInterface() && !m.decl.isPrivate || m.isReplaced);
}

// Le constructeur, écrit dans une classe parente, que celui-ci désigne.
method(MethodSymbol) sourceOf(m: MethodSymbol) {
    return if (m.isReceived()) sourceOf(m.owner!.parent!.constructors.find(c => c.decl == m.decl)!) else m;
}

method(bool) sameParams(a: MethodSymbol, b: MethodSymbol) {
    if (a.params.length != b.params.length) { return false; }
    for (let i, param in a.params) {
        if (param != b.params[i]) { return false; }
    }
    return true;
}

// La struct dont une valeur de ce type contient les champs, ou null.
private method(TypeSymbol?) structOf(type: Type) {
    let base = underlying(type);
    return match (base.shape) {
        Struct => base.symbol;
        Fixed(element, _) => structOf(element);
        else => null;
    };
}
