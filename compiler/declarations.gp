// Première partie de la vérification des types : les déclarations, sans le corps des méthodes.
import ast;
import modules;
import source;
import type;

// Ce qu'un fichier peut utiliser : ses déclarations et celles, non « private », des fichiers qu'il
// importe lui-même. Un même nom peut venir de deux fichiers : ce n'est une erreur que s'il est utilisé.
class Scope {
    let module: Module;
    let types: TypeSymbol[] = [];
    let methods: MethodSymbol[] = [];

    method(TypeSymbol?) findType(name: string) { return types.find(t => t.decl.name.text == name); }
    method(bool) hasMethod(name: string) { return methods.any(m => m.decl.name.text == name); }

    // Le type de ce nom déclaré dans le fichier lui-même.
    method(TypeSymbol?) ownType(name: string) {
        return types.find(t => t.decl.name.text == name && t.module == module);
    }
}

class Declarations {
    let modules: Module[];
    let types: Types = Types();
    let scopes: Scope[] = [];           // un par fichier, dans le même ordre
    var symbols: TypeSymbol[] = [];     // chaque struct suit celles qu'elle contient par valeur
    let methods: MethodSymbol[] = [];
    var main: MethodSymbol? = null;     // celui du fichier principal
    var here: Scope;                    // fichier en cours d'analyse

    constructor(modules: Module[]) {
        this.modules = modules;
        here = Scope { module: modules[0] };
    }

    method run() {
        for (let m in modules) {
            for (let d in m.tree.types) { symbols.push(newSymbol(d, m)); }
            scopes.push(Scope { module: m });
        }
        listTypes();
        labelTypes();
        for (let s in symbols) { declareType(s); }
        sortTypes();

        for (var i = 0; i < modules.length; i++) {
            here = scopes[i];
            for (let d in modules[i].tree.methods) {
                let m = declareMethod(d, null);
                methods.push(m);
                checkTypeName(m);
            }
        }
        listMethods();
        checkDuplicates(methods);
        for (let s in symbols) { declareMembers(s); }
        checkMain();
    }

    method(TypeSymbol) newSymbol(decl: TypeDecl, module: Module) {
        let shape = match (decl.kind) {
            Class => TypeShape.Class;
            Struct => TypeShape.Struct;
            Enum => TypeShape.Enum;
        };
        let symbol = TypeSymbol {
            decl: decl, module: module, type: types.create(shape), label: decl.name.text,
            hasData: decl.cases.any(c => c.fields.length > 0)
        };
        symbol.type.symbol = symbol;
        return symbol;
    }

    // --- Noms visibles ---

    method(bool) isVisible(scope: Scope, from: Module, isPrivate: bool) {
        if (from == scope.module) { return true; }
        return !isPrivate && scope.module.imports.any(i => i != null && i == from.rank);
    }

    method listTypes() {
        for (let scope in scopes) {
            for (let s in symbols) {
                if (isVisible(scope, s.module, s.decl.isPrivate)) { scope.types.push(s); }
            }
        }
    }

    method listMethods() {
        for (let scope in scopes) {
            for (let m in methods) {
                let isPrivate = m.decl.isPrivate || m.decl.name.text == "main"; // chaque fichier a le sien
                if (isVisible(scope, m.module, isPrivate)) { scope.methods.push(m); }
            }
        }
    }

    // Deux types différents ne doivent pas s'afficher pareil.
    method labelTypes() {
        for (let a in symbols) {
            let name = a.decl.name.text;
            if (symbols.any(b => b.module != a.module && b.decl.name.text == name)) {
                a.label = "${name} (${a.module.file})";
            }
        }
    }

    // Signale un nom de type que deux fichiers visibles déclarent. `orMethod` : une méthode compte aussi.
    method(bool) isAmbiguous(name: string, at: Span, orMethod: bool) {
        let first = here.findType(name);
        if (first == null) { return false; }
        let type = here.types.find(t => t.module != first.module && t.decl.name.text == name);
        if (type != null) {
            reportAmbiguous(name, at, first.module, first.decl.name.span, type.module, type.decl.name.span);
            return true;
        }
        if (!orMethod) { return false; }
        let m = here.methods.find(m => m.module != first.module && m.decl.name.text == name);
        if (m == null) { return false; }
        reportAmbiguous(name, at, first.module, first.decl.name.span, m.module, m.decl.name.span);
        return true;
    }

    method reportAmbiguous(name: string, at: Span, a: Module, first: Span, b: Module, second: Span) {
        error(at, "« ${name} » est déclaré dans ${a.file} et dans ${b.file} ; renommez l'un des deux, "
            + "ou rendez-le « private »");
        a.source.note(first, "dans ${a.file}");
        b.source.note(second, "dans ${b.file}");
    }

    // Fin de message pour un nom inconnu ici mais déclaré dans un autre fichier du programme.
    method(string) suggestImport(name: string) {
        var from: Module? = null;
        var isPrivate = false;
        for (let s in symbols) {
            if (s.decl.name.text == name && (from == null || isPrivate)) {
                from = s.module;
                isPrivate = s.decl.isPrivate;
            }
        }
        for (let m in modules) {
            for (let f in m.tree.methods) {
                if (f.name.text == name && (from == null || isPrivate)) { from = m; isPrivate = f.isPrivate; }
            }
        }
        if (from == null || name == "main") { return ""; }
        return if (isPrivate) " ; ce nom est « private » dans ${from.file}"
            else " ; ce nom vient de ${from.file} : ajoutez « import ${from.name}; »";
    }

    // Fin de message pour un cas écrit sans le nom de son enum : Nord au lieu de Direction.Nord.
    method(string) suggestCase(name: string) {
        let owner = here.types.find(t => t.findCase(name) != null);
        return if (owner != null) " ; écrivez ${owner.name()}.${name}" else suggestImport(name);
    }

    // --- Types écrits dans le programme ---

    method error(at: Span, message: string) { here.module.source.error(at, message); }

    method(Type) resolve(ref: TypeRef, allowVoid: bool) {
        let type = resolveShape(ref);
        if (type == types.error) { return type; }
        if (type == types.voidType && (!allowVoid || ref.isNullable)) {
            error(ref.span, "« void » n'est valide que comme type de retour");
            return types.error;
        }
        return if (ref.isNullable) types.nullable(type) else type;
    }

    method(Type) resolveShape(ref: TypeRef) {
        match (ref.shape) {
            Named(name) => return resolveName(name, ref.span);
            List(element) => {
                let type = resolve(element, false);
                return if (type == types.error) type else types.list(type);
            }
            Map(valueRef, keyRef) => {
                let value = resolve(valueRef, false);
                if (value == types.error) { return value; }
                let key = resolve(keyRef, false);
                return if (checkKey(key, keyRef.span)) types.map(value, key) else types.error;
            }
            Function(paramRefs, resultRef) => {
                let params = paramRefs.map(p => resolve(p, false));
                let result = resolve(resultRef, true);
                let isValid = result != types.error && !params.any(p => p == types.error);
                return if (isValid) types.function(params, result) else types.error;
            }
        }
    }

    method(Type) resolveName(name: string, at: Span) {
        let builtin = types.builtins[name];
        if (builtin != null) { return builtin; }
        let symbol = here.findType(name);
        if (symbol == null) {
            error(at, "type inconnu « ${name} »${suggestImport(name)}");
            return types.error;
        }
        return if (isAmbiguous(name, at, false)) types.error else symbol.type;
    }

    method(bool) checkKey(type: Type, at: Span) {
        if (type == types.error) { return false; }
        if (isKey(type)) { return true; }
        error(at, "une clé de dictionnaire est de type string, int, char, bool ou enum sans données, "
            + "pas « ${typeName(type)} »");
        return false;
    }

    // --- Types déclarés ---

    method declareType(symbol: TypeSymbol) {
        let decl = symbol.decl;
        let name = decl.name.text;
        here = scopes[symbol.module.rank];
        for (let other in symbols) {
            if (other == symbol) { break; }
            if (other.module == symbol.module && other.decl.name.text == name) {
                error(decl.name.span, "le type « ${name} » est déjà défini");
                symbol.module.source.note(other.decl.name.span, "première définition ici");
            }
        }

        if (decl.kind == DeclKind.Enum && decl.cases.length == 0) {
            error(decl.name.span, "un enum doit avoir au moins un cas");
        }
        for (let c in decl.cases) {
            if (symbol.cases.any(other => other.name.text == c.name.text)) {
                error(c.name.span, "« ${name} » a déjà un cas « ${c.name.text} »");
            }
            let newCase = CaseSymbol { name: c.name, index: symbol.cases.length };
            for (let f in c.fields) { declareField(newCase.fields, f, "« ${c.name.text} » a déjà une donnée"); }
            symbol.cases.push(newCase);
        }
        for (let f in decl.fields) { declareField(symbol.fields, f, "« ${name} » a déjà un champ"); }
    }

    // `duplicate` : début du message si le nom est déjà pris.
    method declareField(fields: FieldSymbol[], decl: Field, duplicate: string) {
        let type = resolve(decl.type, false);
        checkWeak(decl.name.span, decl.binding, type);
        for (let other in fields) {
            if (other.decl.name.text == decl.name.text) {
                error(decl.name.span, "${duplicate} « ${decl.name.text} »");
            }
        }
        fields.push(FieldSymbol { decl: decl, index: fields.length, type: type });
    }

    method checkWeak(at: Span, binding: Binding, type: Type) {
        let isWeak = binding == Binding.WeakLet || binding == Binding.WeakVar;
        if (!isWeak || type == types.error) { return; }
        if (binding == Binding.WeakLet) {
            error(at, "une référence faible doit être « var » : elle devient null toute seule");
        }
        if (!isNullable(type) || !isClass(underlying(type))) {
            error(at, "une référence faible doit avoir un type de classe « T? »");
        }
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
        for (let c in symbol.cases) { // un enum peut contenir des struct par valeur
            for (let f in c.fields) {
                let inner = structOf(f.type);
                if (inner != null) { visit(inner, sorted); }
                if (hasRefs(f.type)) { symbol.hasRefs = true; }
            }
        }
        for (let f in symbol.fields) {
            let inner = structOf(f.type);
            if (inner != null && symbol.decl.kind != DeclKind.Class) {
                if (inner.visit == Visit.Started) {
                    symbol.module.source.error(f.decl.name.span, "la struct « ${inner.decl.name.text} » se "
                        + "contient elle-même : sa taille serait infinie");
                    f.type = types.error;
                    continue;
                }
                visit(inner, sorted);
            }
            if (hasRefs(f.type)) { symbol.hasRefs = true; }
        }
        symbol.visit = Visit.Done;
        sorted.push(symbol);
    }

    // --- Méthodes ---

    // `owner` : le type qui contient la méthode, ou null pour une méthode globale.
    method(MethodSymbol) declareMethod(decl: Method, owner: TypeSymbol?) {
        let name = decl.name.text;
        let result = if (decl.isConstructor && owner != null) owner.type else resolve(decl.result, true);
        if (isBuiltinName(name)) {
            error(decl.name.span, "« ${name} » est une méthode intégrée et ne peut pas être redéfinie");
        }
        let symbol = MethodSymbol { decl: decl, module: here.module, owner: owner, result: result };
        for (var i = 0; i < decl.params.length; i++) {
            let param = decl.params[i];
            let type = param.type;
            symbol.params.push(if (type != null) resolve(type, false) else types.error);
            for (var j = 0; j < i; j++) {
                if (decl.params[j].name.text == param.name.text) {
                    error(param.name.span, "deux paramètres portent le nom « ${param.name.text} »");
                }
            }
        }
        return symbol;
    }

    method declareMembers(symbol: TypeSymbol) {
        here = scopes[symbol.module.rank];
        for (let d in symbol.decl.methods) {
            let m = declareMethod(d, symbol);
            symbol.methods.push(m);
            checkTypeName(m);
            if (symbol.fields.any(f => f.decl.name.text == d.name.text)) {
                error(d.name.span, "« ${symbol.decl.name.text} » a déjà un champ « ${d.name.text} »");
            }
        }
        checkDuplicates(symbol.methods);
        for (let d in symbol.decl.constructors) { symbol.constructors.push(declareMethod(d, symbol)); }
        checkDuplicates(symbol.constructors);
    }

    method checkTypeName(m: MethodSymbol) {
        let name = m.decl.name;
        if (here.ownType(name.text) != null) { error(name.span, "« ${name.text} » est déjà le nom d'un type"); }
    }

    method checkDuplicates(list: MethodSymbol[]) {
        let seen: MethodSymbol[][string] = [];
        for (let b in list) {
            let name = b.decl.name;
            let others = seen.get(name.text, []);
            for (let a in others) {
                if (a.module != b.module || !sameParams(a, b)) { continue; }
                let hint = if (a.result == b.result) ""
                    else " ; le type de retour ne suffit pas à distinguer deux surcharges";
                b.module.source.error(name.span, "« ${signature(b)} » est déjà définie avec ces paramètres${hint}");
                a.module.source.note(a.decl.name.span, "première définition ici");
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
                source.error(at, "« main » ne prend aucun paramètre, ou un seul : main(args: string[])");
            }
            if (before != null && before.module == m.module && !sameParams(before, m)) {
                source.error(at, "un fichier n'a qu'un seul « main »");
                source.note(before.decl.name.span, "première définition ici");
            }
            if (m.result != types.voidType && m.result != types.intType && m.result != types.error) {
                source.error(at, "« main » renvoie « void », ou « int » pour un code de sortie");
            }
            if (m.module == modules[0]) { main = m; }
            before = m;
        }
    }
}

method(bool) isBuiltinName(name: string) {
    return isPrintName(name) || name == "readLine" || systemParams(name) != null;
}

// printf et println affichent ; eprintf et eprintln font de même sur la sortie d'erreur.
method(bool) isPrintName(name: string) {
    return name == "println" || name == "printf" || name == "eprintln" || name == "eprintf";
}

// Ce que désignent les arguments d'une méthode intégrée pour les fichiers et le système ; null si ce n'en est pas une.
method(string[]?) systemParams(name: string) {
    return match (name) {
        "readFile", "readLines", "fileExists", "deleteFile", "deleteFolder" => ["chemin"];
        "writeFile", "appendFile" => ["chemin", "texte"];
        "createTempFolder" => [];
        "getEnv" => ["nom"];
        "runProgram" => ["programme", "arguments"];
        else => null;
    };
}

// nom(int, string)
method(string) signature(m: MethodSymbol) {
    return "${m.decl.name.text}(${m.params.map(p => typeName(p)).join(", ")})";
}

method(bool) sameParams(a: MethodSymbol, b: MethodSymbol) {
    if (a.params.length != b.params.length) { return false; }
    for (var i = 0; i < a.params.length; i++) {
        if (a.params[i] != b.params[i]) { return false; }
    }
    return true;
}

// La struct dont une valeur de ce type contient les champs, ou null.
private method(TypeSymbol?) structOf(type: Type) {
    let base = underlying(type);
    return match (base.shape) {
        Struct => base.symbol;
        else => null;
    };
}
