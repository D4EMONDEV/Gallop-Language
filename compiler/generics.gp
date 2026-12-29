// Les types et les méthodes génériques : class Pile<T>, method(T?) premier<T>(t: T[]). Chaque version que le programme
// demande, comme Pile<int>, est un type à part entière : ses membres sont ceux de Pile<T>, où int prend la place de T.
import ast;
import checker;
import conversions;
import declarations;
import flow;
import source;
import type;
import typed;

private let MAX_CHOICE = 80;    // dans un message, on coupe un choix plus long
private let MAX_LABEL = 300;    // un nom plus long est celui d'un type qui se demande lui-même, toujours plus grand
private let MAX_REQUESTS = 3;   // endroits montrés pour expliquer d'où vient une version

class Generics {
    let program: Declarations;

    // --- Versions ---

    // La version de ce type générique pour ces types ; null après un message.
    method(TypeSymbol?) version(template: TypeSymbol, args: Type[], at: Span) {
        if (args == template.args) { return template; }
        let key = versionKey(template.type.id, args);
        let known = program.versions[key];
        if (known != null) { return known; }
        let label = labelOf(template.decl, args, template.place);
        if (label.length > MAX_LABEL) {
            program.error(at, "Ce type demande une version de lui-même toujours plus grande : « ${shortened(label)} ».");
            return null;
        }
        let request = Request {
            module: program.here.module, span: at, choice: choiceOf(template.decl.params, args), from: program.request
        };
        let symbol = program.newSymbol(template.decl, template.module, template, args, request);
        program.versions[key] = symbol;
        if (!program.isSettling && !program.isSorted) { // run() s'en occupera, avec les autres types
            program.symbols.push(symbol);
        } else {
            program.fresh.push(symbol);
            if (!program.isSettling) { settle(); }
        }
        return symbol;
    }

    // De même pour une méthode.
    method(MethodSymbol?) version(template: MethodSymbol, args: Type[], at: Span) {
        if (args == template.args) { return template; }
        let key = "${template.owner?.type?.id ?? 0} ${versionKey(template.id, args)}";
        let known = program.methodVersions[key];
        if (known != null) { return known; }
        let choice = choiceOf(template.decl.typeParams, args);
        if (choice.length > MAX_LABEL) {
            program.error(at, "« ${template.decl.name.text} » demande une version d'elle-même toujours plus grande : "
                + shortened(choice));
            return null;
        }
        let symbol = MethodSymbol {
            decl: template.decl, module: template.module, owner: template.owner,
            host: if (template.host != null) replace(template.host!, template.args, args, at) else null, args: args, id: template.id,
            isVersion: true, result: replace(template.result, template.args, args, at)
        };
        for (let p in template.params) { symbol.params.push(replace(p, template.args, args, at)); }
        program.methodVersions[key] = symbol;
        return symbol;
    }

    method(string) versionKey(id: int, args: Type[]) { return "${id}: ${args.map(a => "${a.id}").join(" ")}"; }

    // Ce type, où ceux de `to` prennent la place de ceux de `from`.
    method(Type) replace(type: Type, from: Type[], to: Type[], at: Span) {
        if (!type.isAbstract || from.length == 0) { return type; }
        let types = program.types;
        let error = types.error;
        match (type.shape) {
            Param => {
                let i = from.indexOf(type);
                return if (i != null) to[i] else type;
            }
            Nullable(base) => {
                let inner = replace(base, from, to, at);
                return if (inner == error) error else types.nullable(inner);
            }
            List(element) => {
                let inner = replace(element, from, to, at);
                return if (inner == error) error else types.list(inner);
            }
            Fixed(element, size) => {
                let inner = replace(element, from, to, at);
                return if (inner == error) error else program.fixedType(inner, size, at);
            }
            Map(value, key) => {
                let inner = replace(value, from, to, at);
                return if (inner == error) error else program.mapType(inner, replace(key, from, to, at), at);
            }
            Function(params, result) => {
                let inner = params.map(p => replace(p, from, to, at));
                let last = replace(result, from, to, at);
                return if (last == error || inner.contains(error)) error else types.function(inner, last);
            }
            else => {
                let symbol = type.symbol!;
                let inner = symbol.args.map(a => replace(a, from, to, at));
                return if (inner.contains(error)) error else version(symbol.template ?? symbol, inner, at)?.type ?? error;
            }
        }
    }

    // Déclare les versions demandées depuis que les types sont triés, et celles qu'elles demandent à leur tour.
    method settle() {
        let here = program.here;
        let home = program.home;
        let request = program.request;
        let done: TypeSymbol[] = [];
        var inherited = 0;
        program.isSettling = true;
        while (program.fresh.length > 0 || program.isReady && inherited < done.length) {
            if (program.fresh.length == 0) {
                program.inherit(done[inherited]);
                inherited++;
                continue;
            }
            program.isSorted = false;
            for (var i = 0; i < program.fresh.length; i++) { program.declareType(program.fresh[i]); }
            let group = program.fresh;
            program.fresh = [];
            for (let s in group) { program.visit(s, program.symbols); }
            program.isSorted = true;
            program.checkWaiting();
            for (let s in group) {
                if (program.isReady) { program.declareMembers(s); }
                done.push(s);
            }
        }
        program.isSettling = false;
        program.here = here;
        program.home = home;
        program.request = request;
    }

    // La classe parente, les champs, les données et les interfaces d'une version.
    method declareType(symbol: TypeSymbol, template: TypeSymbol) {
        let request = symbol.request!;
        program.declareType(template);
        program.here = program.scopes[request.module.rank];
        program.request = request;
        for (let c in template.cases) {
            for (let f in c.fields) { addField(symbol, template, symbol.cases[c.index].fields, f); }
        }
        let parent = template.parent;
        if (parent != null) {
            let found = replace(parent.type, template.args, symbol.args, request.span).symbol;
            if (found != null) { program.receiveFields(symbol, found); }
        }
        for (let f in template.ownFields()) {
            addField(symbol, template, symbol.fields, f);
            symbol.fields.last().owner = symbol;
        }
        for (let i in template.interfaces) {
            let found = replace(i.type, template.args, symbol.args, request.span).symbol;
            if (found != null) { symbol.interfaces.push(found); }
        }
    }

    method addField(symbol: TypeSymbol, template: TypeSymbol, fields: FieldSymbol[], f: FieldSymbol) {
        let request = symbol.request!;
        let source = symbol.module.source;
        let errors = source.report.found;
        let type = replace(f.type, template.args, symbol.args, request.span);
        if (source.report.found != errors) {
            source.note(f.decl.name.span, "À cause de « ${f.decl.name.text}: ${typeName(f.type)} »");
        }
        program.here = program.scopes[symbol.module.rank];
        if (f.type.isAbstract && !program.checkWeak(f.decl.name.span, f.decl.binding, type)) { noteRequest(request); }
        program.here = program.scopes[request.module.rank];
        fields.push(FieldSymbol { decl: f.decl, index: f.index, type: type });
    }

    // Les méthodes et les constructeurs d'une version.
    method declareMembers(symbol: TypeSymbol, template: TypeSymbol) {
        let request = symbol.request!;
        program.declareMembers(template);
        let parent = symbol.parent;
        if (parent != null) { program.declareMembers(parent); }
        program.here = program.scopes[request.module.rank];
        program.request = request;
        for (let m in template.methods) { symbol.methods.push(memberOf(m, symbol, template)); }
        for (let m in template.constructors) { symbol.constructors.push(memberOf(m, symbol, template)); }
        let cleanup = template.cleanup;
        if (cleanup != null) { symbol.cleanup = memberOf(cleanup, symbol, template); }
    }

    // Ses types ne sont cherchés que si l'on s'en sert : une méthode de Liste<T> peut renvoyer une Liste<Paire<int, T>>, qui
    // en a donc une aussi, et ainsi de suite sans fin.
    method(MethodSymbol) memberOf(m: MethodSymbol, owner: TypeSymbol, template: TypeSymbol) {
        return MethodSymbol {
            decl: m.decl, module: m.module, owner: owner, args: m.args, id: m.id, origin: m, result: program.types.error
        };
    }

    // Donne à cette méthode d'une version les types de ses paramètres et de son résultat.
    method sign(m: MethodSymbol) {
        let origin = m.origin ?? return;
        m.origin = null;
        let owner = m.owner!;
        let from = owner.template!.args;
        let request = owner.request!;
        let here = program.here;
        let outer = program.request;
        program.here = program.scopes[request.module.rank];
        program.request = request;
        m.params = origin.params.map(p => replace(p, from, owner.args, request.span));
        m.result = replace(origin.result, from, owner.args, request.span);
        program.here = here;
        program.request = outer;
    }

    // Ce qu'une version reçoit, d'après ce que reçoit le type générique.
    method inherit(symbol: TypeSymbol, template: TypeSymbol) {
        program.inherit(template);
        for (let m in template.inherited) { symbol.inherited.push(sameMethod(template, symbol, m)); }
    }

    // --- Explications ---

    // Ajoute au message qui précède les endroits qui ont demandé cette version.
    method noteRequest(request: Request?) {
        var next = request;
        let shown: string[] = [];   // une méthode qui s'appelle elle-même demande toujours au même endroit
        while (next != null && shown.length < MAX_REQUESTS) {
            let place = "${next.module.rank}:${next.span.start}";
            if (!shown.contains(place)) {
                next.module.source.note(next.span, "Avec ${shortened(next.choice)}, demandé ici");
                shown.push(place);
            }
            next = next.from;
        }
    }

    // --- Types écrits ---

    // Le type générique `symbol`, suivi dans le programme de ces types. Error après un message.
    method(Type) resolve(symbol: TypeSymbol, refs: TypeRef[], at: Span) {
        let error = program.types.error;
        if (refs.length == 0 && symbol.module.isLibrary && symbol.name() == "Task") { return program.provided("VoidTask").type; }
        let args = refs.map(r => program.resolve(r, false));
        if (args.contains(error) || !checkCount(symbol.name(), symbol.decl.params, refs.length, at)) { return error; }
        return if (refs.length == 0) symbol.type else version(symbol, args, at)?.type ?? error;
    }

    // Ce nom est-il suivi d'autant de types qu'il en attend ? Sinon, le signale.
    method(bool) checkCount(name: string, params: Name[], count: int, at: Span) {
        if (params.length == count) { return true; }
        let names = params.map(p => p.text).join(", ");
        program.error(at, if (params.length == 0) "« ${name} » n'attend aucun type entre « < » et « > »."
            else if (count == 0) "« ${name} » attend ${if (params.length == 1) "un type" else "${params.length} types"}.\nSolution : écris par exemple "
            + "« ${name}<${sampleTypes(params.length).join(", ")}> »."
            else "« ${name}<${names}> » attend ${params.length} type${plural(params.length)}, et tu en donnes ${count}.");
        return false;
    }

    // Les noms des types que l'on choisira plus tard. `outer` : ceux du type qui contient la méthode.
    method checkParams(params: Name[], outer: Name[]) {
        for (let i, p in params) {
            let text = p.text;
            if (params.slice(0, i).any(other => other.text == text)) {
                program.error(p.span, "Deux types à choisir s'appellent « ${text} ».");
            } else if (outer.any(other => other.text == text)) {
                program.error(p.span, "« ${text} » est déjà le nom d'un type à choisir de « ${program.home!.label} ».\n"
                    + "Solution : donne-lui un autre nom.");
            } else if (program.here.findType(text) != null) {
                program.error(p.span, "« ${text} » est déjà le nom d'un type.\nSolution : donne un autre nom à celui que l'on "
                    + "choisira plus tard, comme « T ».");
            }
        }
    }
}

// Des types à montrer en exemple.
method(string[]) sampleTypes(count: int) {
    let samples = ["int", "string", "double", "bool"];
    let chosen: string[] = [];
    for (let i in 0..<count) { chosen.push(samples[i % samples.length]); }
    return chosen;
}

// `from` et `to` sont deux formes du même type : Pile<T> et Pile<int>. La méthode de `to` qui correspond à `m`, que `from`
// a écrite, ou reçue de sa classe parente ou d'une interface.
method(MethodSymbol) sameMethod(from: TypeSymbol, to: TypeSymbol, m: MethodSymbol) {
    let owner = m.owner!;
    if (owner == from) { return to.methods.find(x => x.decl == m.decl)!; }
    let rank = from.interfaces.indexOf(owner);
    if (rank != null) { return to.interfaces[rank].methods.find(x => x.decl == m.decl)!; }
    return if (from == to) m else sameMethod(from.parent!, to.parent!, m);
}

// Pile<int>
method(string) labelOf(decl: TypeDecl, args: Type[], place: string) {
    let types = if (args.length > 0) "<${args.map(a => typeName(a)).join(", ")}>" else "";
    return decl.name.text + types + place;
}

private method(string) shortened(text: string) {
    return if (text.length > MAX_CHOICE) text.substring(0, MAX_CHOICE - 20) + "..." else text;
}

// T = int, U = string
method(string) choiceOf(params: Name[], args: Type[]) {
    let parts: string[] = [];
    for (let i, p in params) { parts.push("${p.text} = ${typeName(args[i])}"); }
    return parts.join(", ");
}

// Ce qui est demandé à une version de méthode : les types de son objet, puis les siens.
method(string) choiceOf(m: MethodSymbol) {
    let owner = m.owner;
    let parts: string[] = [];
    if (owner != null && owner.template != null) { parts.push(choiceOf(owner.decl.params, owner.args)); }
    if (m.isVersion) { parts.push(choiceOf(m.decl.typeParams, m.args)); }
    return parts.join(", ");
}

// --- Types devinés ------------------------------------------------------------------

// Une valeur dont il faut deviner les types : Paire { a: 1, b: "x" }, Option.Vide, premier(liste). Les données suffisent
// souvent ; sinon, le type attendu à cet endroit décide. Il peut aussi changer d'avis : 1 convient à un double.
class Guess {
    let program: Declarations;
    let name: Name;                 // du type ou de la méthode
    let owner: TypeSymbol?;         // le type générique à deviner ; null si seule la méthode est générique
    let creation: Creation;
    let params: Type[];             // T, U... : ceux de `owner`, puis ceux de la méthode
    let written: Type?[] = [];      // ceux que l'appel donne : premier<int>(...)
    let wanted: Type[];             // ce qu'attendent ces données, avec des T
    let values: Value[];
    let result: Type;               // Paire<A, B>
    var known: Type?[] = [];        // ce que les données ont appris
    var target: MethodSymbol? = null;   // la version appelée, si c'est un appel et que l'on connaît tous les types

    // Cherche ces types. L'objet d'une méthode ajoutée à T[] ou à Pile<T> en apprend déjà.
    method(Matcher) matcher() {
        let matcher = Matcher(program, params);
        for (let i, type in written) { matcher.known[i] = type; }
        if (creation is Call(receiver, m) && receiver != null && m.host != null) {
            matcher.fitType(m.host!, underlying(receiver.type));
        }
        return matcher;
    }

    // Les types qu'il faut si la valeur doit être de type `to` ; null s'il en manque.
    method(Type[]?) argsFor(to: Type) {
        let matcher = this.matcher();
        let other = to.symbol;
        let symbol = result.symbol;
        let through = if (symbol != null && other != null && isObject(other.type)) sameTemplate(result, other) else null;
        matcher.fitType(through?.type ?? result, to);
        for (let i, v in values) { matcher.fitValue(wanted[i], v); }
        return matcher.all();
    }

    method(Type) replace(type: Type, args: Type[]) {
        return Generics { program: program }.replace(type, params, args, name.span);
    }

    // De même, en laissant les types que l'on ne connaît pas encore.
    method(Type) replaceKnown(type: Type) {
        let from: Type[] = [];
        let to: Type[] = [];
        for (let i, k in known) { if (k != null) { from.push(params[i]); to.push(k); } }
        return Generics { program: program }.replace(type, from, to, name.span);
    }

    // Ce type contient-il encore un T que l'on ne connaît pas ?
    method(bool) isOpen(type: Type) {
        for (let i, k in known) { if (k == null && mentions(type, params[i])) { return true; } }
        return false;
    }
}

enum Creation {
    Object(given: FieldValue[]),                    // Paire { a: 1, b: 2 }
    Case(which: CaseSymbol),                        // Option.Vide
    Call(receiver: Value?, target: MethodSymbol),   // Pile(10), Pile.vide(), premier(liste)
}

private method(bool) mentions(type: Type, param: Type) {
    if (type == param) { return true; }
    if (!type.isAbstract) { return false; }
    return match (type.shape) {
        Nullable(base) => mentions(base, param);
        List(element) => mentions(element, param);
        Fixed(element, _) => mentions(element, param);
        Map(value, key) => mentions(value, param) || mentions(key, param);
        Function(params, result) => mentions(result, param) || params.any(p => mentions(p, param));
        else => (type.symbol?.args ?? []).any(a => mentions(a, param));
    };
}

// Cherche les types à donner à T, U... `wanted` désigne toujours un type où ils figurent.
class Matcher {
    let program: Declarations;
    let params: Type[];             // T, U...
    let known: Type?[] = [];        // ceux que des types imposent : un int[] donné pour T[]
    let values: Value[][] = [];     // pour chacun, les valeurs données telles quelles : le type doit convenir à toutes

    constructor(program: Declarations, params: Type[]) {
        this.program = program;
        this.params = params;
        for (let p in params) {
            known.push(null);
            values.push([]);
        }
    }

    // Le type trouvé pour chacun ; null pour ceux que rien n'indique.
    method(Type?[]) results() {
        let checker = program.checker!;
        let found: Type?[] = [];
        for (let i, type in known) {
            found.push(type ?? (if (values[i].length > 0) checker.commonType(values[i]) else null));
        }
        return found;
    }

    // De même, ou null s'il en manque un.
    method(Type[]?) all() {
        let found: Type[] = [];
        for (let type in results()) {
            if (type == null) { return null; }
            found.push(type);
        }
        return found;
    }

    method fitTypes(wanted: Type[], given: Type[]) {
        for (let i, w in wanted) { if (i < given.length) { fitType(w, given[i]); } }
    }

    // Une valeur de type `given` est donnée là où `wanted` est attendu.
    method fitType(wanted: Type, given: Type) {
        if (!wanted.isAbstract || given == program.types.error) { return; }
        match (wanted.shape) {
            Param => {
                let i = params.indexOf(wanted);
                if (i != null && known[i] == null && !program.checker!.isPending(given)) { known[i] = given; }
            }
            Nullable(base) => fitType(base, underlying(given));
            List(element) => { if (isList(given)) { fitType(element, elementOf(given)); } }
            Fixed(element, _) => { if (sizeOf(given) != null) { fitType(element, elementOf(given)); } }
            Map(value, key) => {
                if (isMap(given)) {
                    fitType(key, keyOf(given));
                    fitType(value, elementOf(given));
                }
            }
            Function(wantedParams, wantedResult) => {
                if (given.shape is Function(params, result)) {
                    fitTypes(wantedParams, params);
                    fitType(wantedResult, result);
                }
            }
            else => {
                let same = sameTemplate(given, wanted.symbol!);
                if (same != null) { fitTypes(wanted.symbol!.args, same.args); }
            }
        }
    }

    // Cette valeur est donnée là où `wanted` est attendu. Un [] ou un null n'apprend rien.
    method fitValue(wanted: Type, v: Value) {
        if (!wanted.isAbstract || v.type == program.types.error) { return; }
        let choices = branches(v);
        if (choices != null) {
            for (let c in choices) { fitValue(wanted, c); }
            return;
        }
        match (wanted.shape) {
            Param => {
                let i = params.indexOf(wanted);
                if (i != null) { values[i].push(v); }
                return;
            }
            Nullable(base) => {
                if (isNullable(v.type)) { fitType(base, underlying(v.type)); }
                else if (!isNullLiteral(v)) { fitValue(base, v); }
                return;
            }
            else => {}
        }
        let isArray = isList(wanted) || sizeOf(wanted) != null;
        match (v.kind) {
            List(elements) => { if (isArray) { for (let x in elements) { fitValue(elementOf(wanted), x); } } }
            Repeat(value, _) => { if (isArray) { fitValue(elementOf(wanted), value); } }
            Map(keys, given) => {
                if (isMap(wanted)) {
                    for (let k in keys) { fitValue(keyOf(wanted), k); }
                    for (let x in given) { fitValue(elementOf(wanted), x); }
                }
            }
            else => fitType(wanted, v.type);
        }
    }
}

// Ce type, une classe dont il hérite ou l'une de ses interfaces, si c'est une version du même type générique que `wanted`.
method(TypeSymbol?) sameTemplate(given: Type, wanted: TypeSymbol) {
    let symbol = given.symbol ?? return null;
    if (symbol.decl == wanted.decl) { return symbol; }
    let found = if (wanted.isInterface()) symbol.interfaces.find(i => i.decl == wanted.decl) else null;
    let parent = symbol.parent;
    return if (found == null && parent != null) sameTemplate(parent.type, wanted) else found;
}

// Une valeur de type `from` pourrait-elle convenir là où `to` est attendu, une fois connus les T de l'un ou de l'autre ?
method(bool) mayMatch(from: Type, to: Type) {
    if (from == to || isError(from) || isError(to)) { return true; }
    if (!from.isAbstract && !to.isAbstract) { return false; }
    let size = sizeOf(to) ?? 0;
    return match (from.shape) {
        Nullable(base) => isNullable(to) && mayMatch(base, underlying(to));
        List(element) => isList(to) && mayMatch(element, elementOf(to));
        Fixed(element, count) => count == size && mayMatch(element, elementOf(to));
        Map(value, key) => isMap(to) && mayMatch(value, elementOf(to)) && mayMatch(key, keyOf(to));
        Function(params, result) => to.shape is Function(others, last) && params.length == others.length
            && mayMatch(result, last) && allMatch(params, others);
        Struct, Class, Enum, Interface => to.symbol != null && from.symbol!.decl == to.symbol!.decl
            && allMatch(from.symbol!.args, to.symbol!.args);
        else => false;
    };
}

private method(bool) allMatch(from: Type[], to: Type[]) {
    for (let i, type in from) { if (!mayMatch(type, to[i])) { return false; } }
    return true;
}
