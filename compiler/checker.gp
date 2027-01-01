// Seconde partie de la vérification des types : le corps des méthodes. Donne un type à chaque expression, relie les
// noms à ce qu'ils désignent, choisit les surcharges et écrit les conversions.
// Les appels sont dans calls.gp, les instructions dans statements.gp.
import added;
import advice;
import ast;
import calls;
import changes;
import constants;
import conversions;
import declarations;
import externs;
import flow;
import frame;
import generics;
import habits;
import json_types;
import lexer;
import modules;
import source;
import statements;
import type;
import typed;

// Une expression dont un éditeur demande le type : celle qui finit à cet endroit du fichier principal. S'il y en a
// plusieurs, comme dans « a + b », c'est la plus courte.
class Watch {
    let end: int;
    var start: int = -1;            // celui de l'expression trouvée ; -1 : aucune
    var type: Type? = null;
    var scope: Variable[] = [];     // les variables visibles de là, de la plus ancienne à la plus récente
    var isInStatic: bool = false;
}

// Un appel, qui demande peut-être une version de méthode : `target`, ou celle que `guess` finira par trouver.
struct Demand {
    span: Span;
    target: MethodSymbol?;
    guess: Guess?;
}

// Les cas qu'un « match » ne traite pas : un éditeur propose de les écrire.
class Lacking {
    let module: Module;
    let choice: Choice;
    let patterns: string[];
    var type: Type? = null;         // du résultat, si ce « match » en a un
}

// Un « ?. » dont on vérifie la suite, et la valeur qu'il donne quand il n'y a pas de null.
class Held {
    let expr: Expr;
    let value: Value;
}

class Checker {
    let program: Declarations;
    let types: Types;
    let flow: Flow;
    let changes: Changes;
    var current: MethodSymbol? = null;  // méthode dont on analyse le corps
    var body: Statements? = null;       // le corps que l'on analyse, s'il est fait d'instructions
    var isShort: bool = false;          // on est dans une fonction x => valeur donnée à map, filter...
    var letName: string? = null;        // variable dont on analyse la valeur initiale
    var watch: Watch? = null;           // ce que demande un éditeur
    var checkedTypes: int = 0;          // le nombre de types déjà vérifiés, dans l'ordre de program.symbols
    let typedTypes: TypedType[TypeSymbol] = [];
    let findings: Findings[string] = [];    // par corps générique
    var asked: Demand[] = [];           // dans le corps que l'on analyse
    var wanted: MethodSymbol[] = [];    // versions de méthodes à analyser
    let lacking: Lacking[] = [];
    let held: Held[] = [];              // les « ?. » dont on vérifie la suite
    let uses: VariableUses = VariableUses { };  // ce que l'on fait de chaque variable : voir advice.gp
    var isUnknown: bool = false;        // on analyse un corps générique sans rien savoir de T
    var conditionStart: int = 0;        // les variables déclarées depuis viennent de la condition en cours d'analyse
    var naming: Expr? = null;           // le test dont les noms resteront visibles après lui, ou plusieurs réunis par « && »

    constructor(program: Declarations) {
        types = program.types;
        flow = Flow { program: program };
        changes = Changes { program: program };
        this.program = program;
        program.checker = this;
    }

    // --- Programme ---

    method(TypedProgram) run() {
        let result = TypedProgram { constants: program.constants, statics: [] };
        // « gallop test » réunit des fichiers qui ne s'importent pas tous.
        let seen: Module[] = [];
        for (let m in program.modules) { if (!m.isLibrary) { program.addStaticVars(m, seen, result.statics); } }
        checkTypes(result);
        for (let m in program.methods) {
            if (m.decl.header != null) { result.foreign.push(m); }
            else if (m.isTemplate()) { checkTemplate(m, result); }
            else { result.methods.push(checkMethod(m, null)); }
            askVersions();
        }
        for (let m in program.added) {
            if (m.host == types.error) { continue; }
            if (m.isTemplate()) { checkTemplate(m, result); } else { result.methods.push(checkMethod(m, null)); }
            askVersions();
        }
        for (let t in program.tests) {
            result.tests.push(checkMethod(t, null));
            askVersions();
        }
        askImplementations();
        while (wanted.length > 0 || checkedTypes < program.symbols.length) { // chaque version peut en demander d'autres
            checkTypes(result);
            let next = wanted;
            wanted = [];
            for (let m in next) { checkVersion(m, result); }
            if (wanted.length == 0) { askImplementations(); }
        }
        for (let f in findings.values()) { f.report(program); }
        changes.check();
        for (let c in program.constants) { if (c.reader != null) { result.foreign.push(c.reader!); } }
        result.fixedTypes = types.fixeds.values().filter(t => !t.isAbstract);
        return result;
    }

    // Les types qui n'ont pas encore été vérifiés, avec leurs méthodes.
    method checkTypes(result: TypedProgram) {
        while (checkedTypes < program.symbols.length) {
            let s = program.symbols[checkedTypes];
            checkedTypes++;
            if (s.isTemplate()) { checkTemplate(s, result); }
            else if (!s.type.isAbstract) { result.types.push(checkType(s, result)); }
        }
        program.home = null;
    }

    method(TypedType) checkType(s: TypeSymbol, result: TypedProgram) {
        program.home = s;
        let type = TypedType { symbol: s };
        typedTypes[s] = type;
        if (s.template != null) {
            for (let f in s.fields) {
                if (f.owner != s) { type.defaults.push(null); continue; }
                inVersion(f.decl.name, s.decl.params, s.module, s.request!, () => { type.defaults.push(checkDefault(f, s)); });
            }
            askMembers(s);
            return type;
        }
        for (let f in s.fields) { type.defaults.push(if (f.owner == s) checkDefault(f, s) else null); }
        for (let m in s.constructors) { if (!m.isReceived()) { type.constructors.push(checkMethod(m, s)); } }
        let cleanup = s.cleanup;
        if (cleanup != null) { type.methods.push(checkMethod(cleanup, s)); }
        for (let m in s.methods) {
            if (m.decl.body == null) { continue; }
            if (m.isTemplate()) { checkTemplate(m, result); } else { type.methods.push(checkMethod(m, s)); }
        }
        askVersions();
        return type;
    }

    // --- Types et méthodes génériques ---
    // Leur corps est analysé une première fois avec un T inconnu, qui accepte tout, puis pour chaque version dont le
    // programme se sert. Une version de méthode n'est analysée, et traduite, que si on l'appelle.

    method checkTemplate(s: TypeSymbol, result: TypedProgram) {
        program.home = s;
        let type = TypedType { symbol: s };
        let names = s.decl.params;
        for (let f in s.fields) {
            if (f.owner != s) { type.defaults.push(null); continue; }
            withUnknowns(f.decl.name, names, s.module, () => { type.defaults.push(checkDefault(f, s)); });
        }
        for (let m in s.constructors) {
            if (m.isReceived()) { continue; }
            withUnknowns(m.decl.name, names, s.module, () => { type.constructors.push(checkMethod(m, s)); });
        }
        let cleanup = s.cleanup;
        if (cleanup != null) {
            withUnknowns(cleanup.decl.name, names, s.module, () => { type.methods.push(checkMethod(cleanup, s)); });
        }
        for (let m in s.methods) {
            if (m.decl.body == null) { continue; }
            withUnknowns(m.decl.name, names + m.decl.typeParams, s.module, () => { type.methods.push(checkMethod(m, s)); });
        }
        result.templates.push(type);
    }

    method checkTemplate(m: MethodSymbol, result: TypedProgram) {
        let owner = m.owner;
        withUnknowns(m.decl.name, m.decl.typeParams, m.module, () => { result.openMethods.push(checkMethod(m, owner)); });
    }

    // Analyse le corps générique qui porte ce nom, sans rien savoir de `names`.
    method withUnknowns(name: Name, names: Name[], module: Module, action: () => void) {
        let calls = changes.calls.length;
        let kept = changes.kept.length;
        let before = asked;                 // par les méthodes déjà analysées du même type : on en a encore besoin
        asked = [];
        isUnknown = true;
        let found = messagesOf(action);
        isUnknown = false;
        while (changes.calls.length > calls) { changes.calls.pop(); }
        while (changes.kept.length > kept) { changes.kept.pop(); }
        asked = before;
        findingsOf(name, names, module).open = found;
    }

    // Analyse le même corps pour l'une de ses versions.
    method inVersion(name: Name, names: Name[], module: Module, request: Request, action: () => void) {
        let outer = watch;
        watch = null;   // l'éditeur montre T, pas l'une de ses valeurs
        program.request = request;
        let found = messagesOf(action);
        findingsOf(name, names, module).versions.push(Finding { messages: found, request: request });
        askVersions();
        program.request = null;
        watch = outer;
    }

    // Les messages que cette analyse ajoute. Ils sont mis de côté : voir Findings.
    method(Message[]) messagesOf(action: () => void) {
        let report = program.here.module.source.report;
        let count = report.messages.length;
        let errors = report.errors;
        action();
        return report.takeBack(count, errors);
    }

    method(Findings) findingsOf(name: Name, names: Name[], module: Module) {
        let key = "${module.rank}:${name.span.start}";
        let known = findings[key];
        if (known != null) { return known; }
        let created = Findings { names: names };
        findings[key] = created;
        return created;
    }

    method checkVersion(m: MethodSymbol, result: TypedProgram) {
        let owner = m.owner;
        let names = (owner?.decl?.params ?? []) + m.decl.typeParams;
        program.home = owner;
        let type = if (owner != null) typedTypes[owner] else null;
        let list = if (type == null) result.methods else if (m.decl.isConstructor) type.constructors else type.methods;
        inVersion(m.decl.name, names, m.module, m.request!, () => { list.push(checkMethod(m, owner)); });
        program.home = null;
    }

    // Demande les versions de méthodes dont se sert le corps que l'on vient d'analyser.
    method askVersions() {
        let list = asked;
        asked = [];
        for (let d in list) {
            let m = d.target ?? d.guess?.target;
            if (m == null || !isVersion(m)) { continue; }
            ask(m, Request { module: program.here.module, span: d.span, choice: choiceOf(m), from: program.request });
        }
    }

    // Les méthodes d'une version que le programme appelle sans le dire : son destructeur et son texte.
    method askMembers(s: TypeSymbol) {
        let cleanup = s.cleanup;
        if (cleanup != null) { ask(cleanup, s.request!); }
        for (let m in s.methods) { if (isTextMethod(m.decl)) { ask(m, s.request!); } }
    }

    // Une méthode d'interface, ou d'une classe dont d'autres héritent, peut être appelée sur un objet de chacune d'elles.
    method askImplementations() {
        for (let s in program.symbols) {
            if (!s.isClass() || s.type.isAbstract) { continue; }
            for (let i in s.allInterfaces()) { askThrough(s, i); }
            for (let c in s.line()) { if (c != s) { askThrough(s, c); } }
            if (s.template == null) { for (let m in s.constructors) { askReceived(m); } } // tous écrits : voir c_program.gp
        }
    }

    method askThrough(s: TypeSymbol, seen: TypeSymbol) {
        for (let m in seen.methods) {
            if (m.decl.isPrivate || m.decl.isStatic || seen.template != null && !m.isWanted) { continue; }
            let request = implementationOf(s, m)?.owner?.request;
            if (request != null) { ask(implementationOf(s, m)!, request); }
        }
    }

    method ask(m: MethodSymbol, request: Request) {
        if (m.isWanted || m.isTemplate()) { return; }
        m.isWanted = true;
        m.request = request;
        program.signAll([m]);
        if (m.isReceived()) { askReceived(m); } else if (m.decl.body != null) { wanted.push(m); }
    }

    // Un constructeur reçu lance celui de la classe parente.
    method askReceived(m: MethodSymbol) {
        let request = m.owner!.parent?.request;
        if (m.isReceived() && request != null) { ask(m.owner!.parent!.constructors.find(c => c.decl == m.decl)!, request); }
    }

    method(Value?) checkDefault(field: FieldSymbol, owner: TypeSymbol) {
        program.here = program.scopes[owner.module.rank];
        let source = field.decl.value ?? return null;
        flow.enter(null, false, []); // une valeur par défaut ne voit ni « this » ni variable
        current = null;
        let v = checkValue(source);
        coerceOrError(v, field.type, "le champ « ${field.decl.name.text} »");
        flow.checkNarrowedCaptures();
        return v;
    }

    method(TypedMethod) checkMethod(m: MethodSymbol, owner: TypeSymbol?) {
        let decl = m.decl;
        program.here = program.scopes[m.module.rank];
        program.typeNames = decl.typeParams;
        program.typeArgs = m.args;
        let params: Variable[] = [];
        for (let i in 0..<m.params.length) {
            let name = decl.params[i].name;
            params.push(Variable { name: name.text, span: name.span, type: m.params[i], isParam: true });
        }
        let host = m.host;
        program.guest = host?.symbol;
        flow.enter(if (decl.isStatic) null else owner ?? host?.symbol, decl.isConstructor, params);
        if (host != null) { flow.self = host; }
        current = m;
        let source = decl.body!;
        let around = this.body;
        let statements = Statements(this);
        this.body = statements;
        let body = statements.check(source, 0); // les paramètres comptent aussi
        this.body = around;
        if (decl.isConstructor) {
            if (!body.ends) { checkConstructorExit(source.close); }
        } else if (!body.ends && m.result != types.voidType && m.result != types.error) {
            error(source.close, "« ${decl.name.text} » peut se terminer sans renvoyer de « ${typeName(m.result)} ».\n"
                + "Solution : ajoute un « return » sur ce chemin.");
        }
        flow.checkNarrowedCaptures();
        program.typeNames = [];
        program.typeArgs = [];
        program.guest = null;
        return TypedMethod { symbol: m, params: params, body: body };
    }

    // Tous les champs doivent avoir une valeur quand le constructeur se termine.
    method checkConstructorExit(span: Span) {
        if (flow.needsSuper) {
            error(span, "Ce constructeur doit d'abord appeler celui de « ${flow.owner!.parent!.name()} ».\nSolution : ajoute « super(...); ».");
            return;
        }
        let missing = flow.missingFields();
        if (missing != null) { error(span, "Ce constructeur peut se terminer sans donner de valeur à : ${missing}."); }
    }

    method error(span: Span, message: string) { program.error(span, message); }
    method(Value) invalid(span: Span) { return newValue(span, types.error, ValueKind.Invalid); }

    // De même, en gardant ce qui a pu être analysé : un éditeur saura encore ce que désignent ses noms.
    method(Value) invalid(span: Span, parts: Value[]) { return newValue(span, types.error, ValueKind.List(parts)); }

    // --- Membres « private » et « protected » ---

    // Voit-on d'ici un membre que ce type déclare ?
    method(bool) sees(owner: TypeSymbol, isPrivate: bool, isProtected: bool) {
        let type = program.home;
        if (!isPrivate && !isProtected) { return true; }
        if (owner.module.isLibrary && program.here.module.isLibrary) { return true; }   // ce que le langage fournit se tient ensemble
        if (type == null) { return false; }
        if (type.decl == owner.decl) { return true; }   // Pile<int> voit aussi dans une Pile<string>
        return isProtected && program.lineOf(type).any(c => c.decl == owner.decl);
    }

    method(bool) sees(symbol: TypeSymbol, field: FieldSymbol) {
        return sees(field.owner ?? symbol, field.decl.isPrivate, field.decl.isProtected);
    }

    method reportField(symbol: TypeSymbol, field: FieldSymbol, span: Span) {
        reportHidden(field.owner ?? symbol, "« ${field.decl.name.text} »", field.decl.isProtected, span);
    }

    method reportHidden(owner: TypeSymbol, what: string, isProtected: bool, span: Span) {
        error(span, if (isProtected) "${what} est « protected » : seules « ${owner.name()} » et les classes qui en héritent peuvent "
            + "s'en servir." else "${what} est « private » : seules les méthodes de « ${owner.name()} » peuvent s'en servir.");
    }

    // Une méthode de ce nom, que cache une classe dont ce type hérite ? Si oui, le signale.
    method(bool) isHiddenAbove(symbol: TypeSymbol?, name: Name) {
        if (symbol == null) { return false; }
        let owner = symbol.line().find(c => c.methods.any(m => m.decl.isPrivate && m.decl.name.text == name.text));
        if (owner != null) { reportHidden(owner, "« ${name.text} »", false, name.span); }
        return owner != null;
    }

    // Les méthodes de ce nom, ou les constructeurs, que l'on peut appeler ici. S'il n'en reste aucun, le signale.
    method(MethodSymbol[]) visible(owner: TypeSymbol, list: MethodSymbol[], name: Name) {
        let named = list.filter(m => m.name() == name.text);
        let seen = named.filter(m => sees(m.owner ?? owner, m.decl.isPrivate, m.decl.isProtected));
        if (seen.length == 0) {
            let m = named[0];
            reportHidden(m.owner ?? owner, if (m.decl.isConstructor) "Le constructeur de « ${name.text} »"
                else "« ${name.text} »", m.decl.isProtected, name.span);
            if (m.isReceived()) {
                m.module.source.note(m.decl.name.span, "« ${name.text} » reçoit celui de sa classe parente : écris-en un dans "
                    + "« ${name.text} » pour en créer partout");
            }
        }
        return seen;
    }

    // --- L'objet courant ---

    // Ses champs et ses méthodes s'écrivent sans « this. ».
    method(FieldSymbol?) ownField(name: string) {
        let owner = flow.owner;
        return if (owner != null) Added { program: program }.seenField(owner, name) else null;
    }

    // Celles de son type ; à défaut, celles que l'on voit d'ici et qui s'y ajoutent.
    method(MethodSymbol[]) ownMethods(name: string) {
        let type = flow.self ?? return [];
        let owner = type.symbol;
        let added = Added { program: program };
        let own = if (owner != null) added.seenMethods(owner, name) else [];
        return if (own.length > 0) own else added.find(type, name);
    }

    // De même pour ce que le langage donne à string, à int[]... `count` : le nombre d'arguments, si c'est un appel. Dans une
    // méthode ajoutée à int[], max() est celui du tableau, et max(a, b) reste une fonction de calcul.
    method(bool) isOwnBuiltin(name: string, count: int?) {
        let type = flow.self;
        if (type == null || type.symbol != null || !hasBuiltin(type, name)) { return false; }
        return count == null || (mathParams(name) ?? []).length != count || count == 0;
    }

    // Un membre de l'objet courant que cache son type, si ce nom ne désigne rien d'autre ? Si oui, le signale.
    method(bool) isHiddenHere(name: Name) {
        let owner = flow.owner ?? return false;
        let field = owner.findField(name.text);
        if (field != null && !sees(owner, field)) {
            reportField(owner, field, name.span);
            return true;
        }
        if (owner.hasMethod(name.text) && ownMethods(name.text).length == 0) { return visible(owner, owner.callable(), name).length == 0; }
        let hidden = if (program.guest != null) program.staticOwner(owner, name.text) else null;
        if (hidden != null) { reportHidden(hidden, "« ${name.text} »", false, name.span); }
        return hidden != null || isHiddenAbove(owner, name);
    }

    // --- Membres « static » ---

    // Analyse-t-on le corps d'une méthode « static » ? Elle n'appartient à aucun objet : ni « this », ni champs.
    method(bool) isInStatic() {
        let m = current;
        return m != null && m.decl.isStatic;
    }

    // Ce nom seul désigne-t-il un membre d'un objet que cette méthode « static » n'a pas ? Si oui, le signale. On ne peut
    // appeler un champ que si c'est une fonction : sinon, le nom d'un appel désigne autre chose.
    method(bool) needsObject(name: string, span: Span, isCall: bool) {
        let type = program.home;
        if (!isInStatic() || type == null) { return false; }
        let field = type.findField(name);
        let isField = field != null && (!isCall || isFunction(field.type));
        if (!isField && !type.hasMethod(name)) { return false; }
        let what = if (isField) "le champ" else "la méthode";
        error(span, "« ${name} » est ${what} d'un objet, et une méthode « static » n'en a pas.\nSolution : écris « objet.${name} », "
            + "ou retire « static ».");
        return true;
    }

    // « cartes » ou « outils.texte », s'il désigne ici un fichier importé : tout autre sens de son premier mot passe devant.
    method(string?) importIn(e: Expr) {
        let words = wordsOf(e);
        if (words == null || !program.here.isImport(words)) { return null; }
        let first = words.split('.')[0];
        return if (isGlobal(first) && program.boundType(first) == null) words else null;
    }

    // cartes.Point se lit d'abord comme un champ : c'est un nom, s'il vient d'un fichier importé.
    method(Expr) named(e: Expr) {
        if (e.kind is Field(base, name)) {
            let from = importIn(base) ?? return e;
            let full = "${from}.${name.text}";
            return Expr {
                span: e.span,
                kind: if (name.types == null) ExprKind.Variable(full)
                    else ExprKind.Generic(Name { text: full, span: e.span, types: name.types })
            };
        }
        return e;
    }

    // Si e est le nom d'un type (et pas une variable du même nom), renvoie ce type. Voir isOpen s'il est générique.
    method(TypeSymbol?) typeNamed(written: Expr) {
        let e = named(written);
        if (e.kind is Generic(name)) { return program.resolveName(name.text, name.types!, name.span).symbol; }
        let name = if (e.kind is Variable(name)) name else null;
        if (name == null || flow.find(name) != null) { return null; }
        if (ownField(name) != null || program.ownStatic(name) != null) { return null; }
        let bound = program.boundType(name);
        return if (bound != null) bound.symbol else program.here.findType(name);
    }

    // Ce type, écrit ainsi, attend-il encore ses types ? Oui pour Option.Vide, non pour Option<int>.Vide.
    method(bool) isOpen(e: Expr, owner: TypeSymbol) {
        return owner.isTemplate() && named(e).kind is Variable(name) && program.boundType(name) == null;
    }

    // Type.nom : un cas d'enum, un champ « static », ou une méthode « static » désignée par son nom.
    method(Value) checkMember(e: Expr, base: Expr, owner: TypeSymbol, name: Name) {
        let isOpen = isOpen(base, owner);
        if (isUnclear(base)) { return invalid(e.span); }
        if (owner.isEnum() && !owner.hasStatic(name.text)) { return checkCase(e.span, owner, name, null, isOpen); }
        if (!isMember(base.span, owner, name)) { return invalid(e.span); }
        let field = owner.findStatic(name.text);
        if (field != null) { return readStatic(owner, field, name, e.span); }
        if (isOpen) {
            return refuse(e.span, "Il manque les types de « ${owner.name()} ».\nSolution : écris « ${owner.label}.${name.text} », avec de vrais types.");
        }
        return checkTarget(e, name, e.span, visible(owner, owner.callable(), name), false, null);
    }

    // Le nom de ce type, devant un point, en désigne-t-il plusieurs ? Si oui, le signale.
    method(bool) isUnclear(base: Expr) {
        let name = match (named(base).kind) { Variable(name) => name; Generic(name) => name.text; else => null; };
        return name != null && program.boundType(name) == null && program.isAmbiguous(name, base.span, true);
    }

    // Ce type, nommé à cet endroit, a-t-il ce membre « static » ? Sinon, le signale.
    method(bool) isMember(span: Span, owner: TypeSymbol, name: Name) {
        if (owner.hasStatic(name.text)) { return true; }
        let above = program.staticOwner(owner, name.text);
        if (above != null) {
            error(name.span, "« ${name.text} » appartient à « ${above.name()} ».\nSolution : écris « ${above.name()}.${name.text} ».");
            return false;
        }
        let isField = owner.findField(name.text) != null;
        let what = if (isField) "chaque « ${owner.name()} » a le sien" else "elle s'appelle sur un « ${owner.name()} »";
        let isAdded = Added { program: program }.find(owner.type, name.text).length > 0;
        error(name.span, if (isField || isAdded || owner.hasMethod(name.text))
            "« ${name.text} » n'est pas « static » : ${what}.\nSolution : écris « objet.${name.text} »."
                else "« ${owner.name()} » n'a pas de membre « static » « ${name.text} ».");
        return false;
    }

    method(Value) readStatic(owner: TypeSymbol, field: ConstantSymbol, name: Name, span: Span) {
        if (!sees(owner, field.decl.isPrivate, field.decl.isProtected)) {
            reportHidden(owner, "« ${name.text} »", field.decl.isProtected, name.span);
            return invalid(span);
        }
        if (!field.isVar()) { return Constants { checker: this }.read(field, span); }
        return if (field.type == types.error) invalid(span) // déjà signalé
            else newValue(span, field.type, ValueKind.Static(field));
    }

    // objet.nom, où ce nom est celui d'un membre « static ».
    method reportStatic(owner: TypeSymbol, name: Name) {
        error(name.span, "« ${name.text} » est « static » : il appartient au type, pas à un objet.\nSolution : écris "
            + "« ${owner.name()}.${name.text} ».");
    }

    // --- Expressions ---

    // Comme check, mais refuse les expressions qui ne produisent pas de valeur.
    method(Value) checkValue(e: Expr) { return expectValue(check(e)); }

    method(Value) expectValue(v: Value) {
        if (v.type == types.voidType) {
            error(v.span, "Cet appel ne renvoie aucune valeur.${whyNoValue(v)}");
            v.type = types.error;
        }
        return v;
    }

    // t.sort() change t, au lieu d'en donner un autre.
    private method(string) whyNoValue(v: Value) {
        if (v.kind is Builtin(receiver, name, _) && receiver != null) {
            let action = match (name) { "sort", "sortDown", "sortBy", "sortDownBy" => "trie"; "reverse" => "retourne"; "shuffle" => "mélange"; else => ""; };
            if (action == "") { return ""; }
            let list = sourceOf(receiver.span, "tableau");
            let hasName = list.all(c => c == '.' || isInName(c));
            let call = "${if (hasName) list else "t"}.${name}(${if (name.endsWith("By")) "..." else ""});";
            return "\nPourquoi : « ${name} » ${action} le tableau lui-même, au lieu d'en donner un autre.\nSolution : "
                + (if (hasName) "écris d'abord « ${call} », puis sers-toi de « ${list} »." else "range-le d'abord dans une variable, « let t = ...; », puis écris « ${call} ».");
        }
        return "";
    }

    // Comme checkValue, là où aucun contexte ne donnera le type de la valeur : devant un point, par exemple.
    method(Value) checkKnown(e: Expr) {
        let v = checkValue(e);
        if (v.type == types.untypedType && !checkGuessed(v)) { return v; }
        let wanted = if (v.type == types.untypedType) sharedType(v) else null;
        if (wanted != null) {
            error(v.span, "${mixedText(v)}\nSolution : range d'abord cette valeur, « let x: ${typeName(wanted)} = ...; ».");
            v.type = types.error;
        }
        return v;
    }

    method(Value[]) checkAll(list: Expr[]) { return list.map(e => checkValue(e)); }

    method(Value) check(e: Expr) {
        let v = heldValue(e) ?? checkLinked(e) ?? checkKind(e);
        observe(e.span, v.type);
        return v;
    }

    // --- La suite de « ?. » ---
    // Dans a?.b.c[0].d(x), tout ce qui suit « ?. » n'est calculé que si a n'est pas null. On vérifie d'abord a?.b, sans le « ? » que donne
    // « ?. » : c'est cette valeur que l'on retient, pour la retrouver en vérifiant l'expression entière.

    // La valeur de cette expression, si elle est retenue.
    private method(Value?) heldValue(e: Expr) {
        let h = held.find(h => h.expr == e);
        return if (h == null) null else Value { span: h.value.span, type: h.value.type, kind: h.value.kind, guess: h.value.guess };
    }

    // null si cette expression n'est pas la suite d'un « ?. ».
    private method(Value?) checkLinked(e: Expr) {
        let link = linkOf(e);
        return if (link == null) null else openLink(e.span, link, v => check(e));
    }

    // Le « ?. » dont cette expression est la suite : a?.b pour a?.b.c[0].d(x). null s'il n'y en a pas, ou s'il est déjà ouvert. Des
    // parenthèses et « ! » terminent la suite : (a?.b).c, a?.b!.c.
    // Dans a?.b?.c, a?.b est au contraire une valeur à part, qui peut être null même si b ne l'est jamais.
    private method(Expr?) linkOf(e: Expr) { return if (let base = receiverOf(e) && !isLink(e)) linkIn(base) else null; }

    // De même, si cette expression peut être elle-même ce « ?. ».
    method(Expr?) linkIn(e: Expr) {
        var next = e;
        while (let inner = receiverOf(next) && inner.span.start == next.span.start) {
            if (isLink(next)) { return if (held.any(h => h.expr == next)) null else next; }
            next = inner;
        }
        return null;
    }

    // Vérifie a?.b, puis ce qu'en fait `rest`, qui reçoit sa valeur comme si a n'était pas null. Le résultat est null si a l'est.
    method(Value) openLink(span: Span, link: Expr, rest: (Value) => Value) {
        return if (link.kind is Access(base, name, list)) checkAccess(link, base, name, list, span, v => {
                held.push(Held { expr: link, value: v });
                let result = rest(v);
                held.pop();
                return result;
            }) else invalid(span);
    }

    // Est-ce la valeur dont un éditeur demande le type ?
    method observe(span: Span, type: Type) {
        let asked = watch;
        if (asked == null || span.end() != asked.end || span.start <= asked.start) { return; }
        if (program.here.module != program.modules[0]) { return; }
        asked.start = span.start;
        asked.type = type;
        asked.scope = flow.scope.copy();
        asked.isInStatic = isInStatic();
    }

    method(Value) checkKind(e: Expr) {
        let span = e.span;
        return match (e.kind) {
            Integer(value) => newValue(span, types.intType, ValueKind.Integer(value));
            Decimal(value) => newValue(span, types.doubleType, ValueKind.Decimal(value));
            Boolean(value) => newValue(span, types.boolType, ValueKind.Boolean(value));
            Character(code) => newValue(span, types.charType, ValueKind.Character(code));
            Text(value) => newValue(span, types.stringType, ValueKind.Text(value));
            Null => newValue(span, types.nullType, ValueKind.Null);
            This => checkThis(span);
            Super => refuse(span, "« super » ne s'écrit pas seul.\nSolution : écris « super(...) » dans un constructeur, ou « super.nom(...) ».");
            Insert(parts) => checkInsert(span, parts);
            Variable(name) => checkName(e, name, span);
            Generic(name) => checkTypeName(span, name);
            Field(base, name) => checkField(e, base, name);
            Access(base, name, args) => checkAccess(e, base, name, args, span, v => v);
            Call(receiver, name, args) => Calls { checker: this }.check(span, receiver, name, args);
            Apply(callee, args) => {
                if (callee.kind is This && flow.inConstructor()) { return anotherConstructor(callee.span, args); }
                return Calls { checker: this }.apply(span, checkValue(callee), checkAll(args));
            }
            List(elements) => checkList(span, elements);
            Repeat(value, count) => checkRepeat(span, value, count);
            Map(keys, values) => checkMap(span, keys, values);
            Index(base, index) => checkIndex(span, checkKnown(base), checkValue(index));
            Object(name, fields) => checkObject(span, name, fields);
            With(base, fields) => checkWith(span, checkKnown(base), fields);
            Match(choice) => checkMatch(span, choice);
            If(condition, first, second) => checkIf(span, condition, first, second);
            Lambda, LambdaBlock => checkLambda(newLambda(e)!);
            Unary(op, operand) => checkUnary(span, op, checkValue(operand));
            Binary(op, left, right) => if (op == Op.Otherwise) checkOtherwise(span, left, right)
                else if (op == Op.And) checkBoth(e, span, left, right) else checkBinary(span, op, checkValue(left), right);
            Is(value, pattern) => checkIs(e, span, value, pattern);
            Leave(exit) => refuse(span, "« ${sourceOf(span, "return")} » ne s'écrit ici qu'après « ?? ».");
            Unwrap(operand) => checkUnwrap(span, checkValue(operand));
            Convert(target, value) => checkConvert(span, target, checkValue(value));
            Let(name, value) => checkNamed(span, name, value);
            Range(range) => Calls { checker: this }.makeRange(range);
        };
    }

    method(Value) refuse(span: Span, message: string) {
        error(span, message);
        return invalid(span);
    }

    // --- Suites ---

    // Une suite de nombres entiers ou de caractères, pour un for ou pour random.
    method(TypedRange) checkRange(range: Range) {
        let first = checkValue(range.first);
        let last = checkValue(range.last);
        let type = if (first.type == types.charType || last.type == types.charType) types.charType else types.intType;
        let isFirstValid = coerceOrError(first, type, "le début de la suite");
        let isLastValid = coerceOrError(last, type, "la fin de la suite");
        let source = range.step;
        let step = if (source != null) checkValue(source) else null;
        if (step != null) { coerceOrError(step, types.intType, "le pas de la suite"); }
        return TypedRange {
            span: range.span, first: first, last: last, isExclusive: range.isExclusive, step: step, type: type,
            isValid: isFirstValid && isLastValid
        };
    }

    // Si l'on sait déjà que cette suite ne contient rien, ce qu'il faut ajouter au message ; sinon, null.
    // `backward` : que conseiller pour 10..1.
    method(string?) whyEmpty(range: TypedRange, backward: string) {
        let source = range.step;
        let step = if (source != null) constantOf(source) else 1;
        if (step == null || !range.isValid) { return null; }
        if (step == 0) {
            error(source!.span, "Le pas d'une suite ne peut pas être 0.\nPourquoi : elle n'avancerait jamais.");
            return null;
        }
        let first = codeOf(range.first);
        let last = codeOf(range.last);
        if (first == null || last == null) { return null; }
        if (if (step > 0) first > last else first < last) {
            return if (source == null) "\nSolution : ${backward}." else "\nPourquoi : son pas va dans l'autre sens.";
        }
        return if (range.isExclusive && first == last) "" else null;
    }

    // Les noms que donne cette condition restent visibles : c'est à l'appelant de fermer leur bloc.
    method(Value) checkCondition(e: Expr) {
        let v = checkNaming(e, () => checkValue(e));
        coerceOrError(v, types.boolType, "la condition");
        return v;
    }

    private method(Value) checkNaming(e: Expr, check: () => Value) {
        let outerStart = conditionStart;
        let outer = naming;
        conditionStart = flow.scope.length;
        naming = e;
        let v = check();
        conditionStart = outerStart;
        naming = outer;
        return v;
    }

    // a && b : ce que nomme un test de `a` sert dans `b`, puis dans la suite de la condition s'ils en sont une.
    method(Value) checkBoth(e: Expr, span: Span, first: Expr, second: Expr) {
        let isOpen = naming == e;
        if (!isOpen && testsNames(first)) {     // f is Rond(r) && r > 3, ailleurs que dans un « if » : ces noms s'arrêtent là
            let start = flow.scope.length;
            let test = checkNaming(first, () => checkBinary(span, Op.And, checkValue(first), second));
            flow.close(start);
            let answer = (value: bool) => newValue(span, types.boolType, ValueKind.Boolean(value));
            return newValue(span, types.boolType, ValueKind.If(test, [answer(true), answer(false)]));
        }
        if (isOpen) { naming = first; }
        let left = checkValue(first);
        if (isOpen) { naming = second; }
        return checkBinary(span, Op.And, left, second);
    }

    // valeur is Rond(r)
    method(Value) checkIs(e: Expr, span: Span, source: Expr, pattern: Pattern) {
        let isOpen = naming == e;
        let value = checkKnown(source);
        let start = if (isOpen) conditionStart else flow.scope.length;
        let before = errorCount();
        let typed = Statements(this).checkTest(value, pattern, start);
        if (!isOpen) {
            flow.close(start);
            if (givesNames(typed) && errorCount() == before) {
                error(pattern.span, "Ces noms ne serviraient à rien.\nPourquoi : ils n'existent qu'après « && », ou dans la suite d'un « if » ou "
                    + "d'un « while ».\nSolution : écris « _ » pour ignorer une valeur.");
            }
        }
        return newValue(span, types.boolType, ValueKind.Is(value, typed));
    }

    // let x = valeur, dans une condition : vrai si cette valeur T? n'est pas null, et `x` est alors ce T.
    method(Value) checkNamed(span: Span, name: Name, source: Expr) {
        let errors = errorCount();
        let value = checkValue(source);
        let isValid = checkMayBeNull(value, "Cette condition ne teste rien", errors);
        let known = flow.add(name, if (isValid) underlying(value.type) else types.error, conditionStart);
        return newValue(span, types.boolType, ValueKind.Let(known, value));
    }

    method(Value) checkInsert(span: Span, parts: Expr[]) {
        let values: Value[] = [];
        for (let p in parts) {
            let v = checkValue(p);
            checkPrintable(v);
            values.push(v);
        }
        return newValue(span, types.stringType, ValueKind.Insert(values));
    }

    method(Value) checkList(span: Span, elements: Expr[]) {
        let values = checkAll(elements);
        let type = unify(values, span, "Les éléments d'un tableau");
        let isKnown = type != types.error && type != types.untypedType;
        return newValue(span, if (isKnown) types.list(type) else type, ValueKind.List(values));
    }

    // La valeur est calculée dans une boucle, une fois par case.
    method(Value) checkRepeat(span: Span, source: Expr, size: Expr) {
        let start = flow.scope.length;
        let firstRead = flow.narrowed.length;
        let value = checkValue(source);
        flow.checkNarrowedInLoop(firstRead, start);
        let count = checkValue(size);
        let type = unify([value], span, "");
        let result = newValue(span, types.error, ValueKind.Repeat(value, count));
        if (!coerceOrError(count, types.intType, "la taille du tableau")) { return result; }
        if (isIntegerLiteral(count) && constantOf(count)! < 0) {
            error(count.span, "La taille d'un tableau ne peut pas être négative.");
            return result;
        }
        let isKnown = type != types.error && type != types.untypedType;
        result.type = if (isKnown) types.list(type) else type;
        return result;
    }

    method(Value) checkMap(span: Span, keyList: Expr[], valueList: Expr[]) {
        let keys: Value[] = [];
        let values: Value[] = [];
        for (let i, key in keyList) {
            keys.push(checkValue(key));
            values.push(checkValue(valueList[i]));
        }
        let result = newValue(span, types.error, ValueKind.Map(keys, values));
        let key = unify(keys, span, "Les clés d'un dictionnaire");
        let value = unify(values, span, "Les valeurs d'un dictionnaire");
        if (key == types.untypedType && !isObject(underlying(keys[0].type))) {
            error(keys[0].span, "« null » et « [] » ne peuvent pas servir de clé.");
            return result;
        }
        if (key == types.untypedType) {     // un Chien et un Chat : le contexte dira que ce sont des Animal
            result.type = if (value == types.error) value else key;
            return result;
        }
        let written = WrittenType { type: key, span: keys[0].span, source: program.here.module.source };
        if (!program.checkKey(written)) { return result; }
        for (let i in 0..<keys.length) {
            for (let j in 0..<i) {
                if (sameConstant(keys[j], keys[i])) {
                    error(keys[i].span, "Cette clé est déjà présente plus haut.");
                    break;
                }
            }
        }
        let isKnown = value != types.error && value != types.untypedType;
        result.type = if (isKnown) types.map(value, key) else value;
        return result;
    }

    // t[-1] est le dernier élément dans d'autres langages.
    private method checkPlace(base: Value, index: Value) {
        let place = constantOf(index) ?? return;
        if (place >= 0) { return; }
        let name = program.here.module.source.text.substring(base.span.start, base.span.end());
        error(index.span, "Il n'y a pas de place ${place} : la première est 0.\nSolution : " + (if (place == -1) "pour le dernier, écris « ${name}.last() »."
            else "pour compter depuis la fin, écris « ${name}[${name}.length - ${-place}] »."));
    }

    method(Value) checkIndex(span: Span, base: Value, index: Value) {
        let result = newValue(span, types.error, ValueKind.Index(base, index));
        let type = underlying(base.type);
        match (type.shape) {
            Error, Param => {}
            List(element) => {
                if (checkNotNull(base)) {
                    coerceOrError(index, types.intType, "l'indice");
                    checkPlace(base, index);
                    result.type = element;
                }
            }
            Fixed(element, size) => {
                if (checkNotNull(base)) {
                    coerceOrError(index, types.intType, "l'indice");
                    result.type = element;
                    let known = constantOf(index);
                    if (known != null && (known < 0 || known >= size)) {
                        error(index.span, "La place ${known} n'existe pas : celles d'un « ${typeName(type)} » vont de 0 à "
                            + "${size - 1}.");
                    }
                }
            }
            String => {
                if (checkNotNull(base)) {
                    coerceOrError(index, types.intType, "l'indice");
                    checkPlace(base, index);
                    result.type = types.charType;
                }
            }
            Map(value, key) => { // null si la clé est absente
                if (checkNotNull(base)) {
                    coerceOrError(index, key, "la clé");
                    result.type = types.nullable(value);
                }
            }
            else => {
                if (isJson(type)) { return checkJsonIndex(result, base, index); }
                if (isRange(type)) {
                    if (!checkNotNull(base) || !coerceOrError(index, types.intType, "l'indice")) { return result; }
                    return Calls { checker: this }.callRange(span, base, "at", [index]);
                }
                error(base.span, "« [ ] » s'applique aux tableaux, aux dictionnaires et aux textes, pas à « ${typeName(type)} ».");
            }
        }
        return result;
    }

    // doc["nom"] et doc[0] appellent Json.at, dans runtime/json.gp.
    method(Value) checkJsonIndex(result: Value, base: Value, index: Value) {
        if (!checkNotNull(base) || index.type == types.error) { return result; }
        let symbol = base.type.symbol!;
        let wanted = if (isInt(index.type)) types.intType else types.stringType;
        if (index.type == types.charType) { makeString(index); }
        if (!coerce(index, wanted)) {
            error(index.span, "Un Json se lit avec un nom de champ ou un numéro, pas avec un « ${typeName(index.type)} ».\nSolution : écris « doc[\"nom\"] » ou « doc[0] ».");
            return result;
        }
        let target = symbol.methods.find(m => m.name() == "at" && m.params[0] == wanted)!;
        result.type = symbol.type;
        result.kind = ValueKind.Call(base, target, [index]);
        return result;
    }

    method(Value) checkMatch(span: Span, choice: Choice) {
        let typed = (body ?? Statements(this)).checkMatch(choice);
        if (typed.values.length == 0 && choice.arms.length > 0) {
            error(choice.span, "Aucun cas de ce « match » ne donne de valeur : ils s'en vont tous.");
            return newValue(span, types.error, ValueKind.Match(typed));
        }
        let type = unify(typed.values, choice.span, "Les cas d'un « match »");
        for (let l in lacking) { if (l.choice == choice) { l.type = type; } }
        return newValue(span, type, ValueKind.Match(typed));
    }

    method(Value) checkIf(span: Span, condition: Expr, first: Expr, second: Expr) {
        let start = flow.scope.length;
        let test = checkCondition(condition);
        let before = flow.save();
        let values: Value[] = [];
        flow.assume(test, true);
        values.push(checkValue(first));
        flow.close(start);
        flow.interrupt(before);
        flow.assume(test, false);
        values.push(checkValue(second));
        flow.interrupt(before);
        let type = unify(values, span, "Les deux valeurs d'un « if »");
        return newValue(span, type, ValueKind.If(test, values));
    }

    // --- Opérateurs ---

    method(Value) checkUnary(span: Span, op: Op, operand: Value) {
        checkGuessed(operand);
        let type = operand.type;
        let result = newValue(span, type, ValueKind.Unary(op, operand));
        let isValid = match (op) { Negate => isNumeric(type); BitNot => type == types.intType; else => type == types.boolType; };
        if (!isError(type) && !isValid) {
            let hint = match (operand.kind) { // le signe s'applique après la méthode
                Builtin(_, name, _) => if (isAligning(name) || isBitText(name)) "\nSolution : pour un nombre négatif, écris « (-5).${name}(...) »." else "";
                else => if (op == Op.BitNot && type == types.boolType) "\nSolution : le contraire d'un bool s'écrit « ! »."
                    else if (op == Op.Not && type == types.intType) "\nSolution : pour inverser ses bits, écris « ~ »." else "";
            };
            error(span, "« ${opText(op)} » ne s'applique pas à un « ${typeName(type)} ».${hint}");
            result.type = types.error;
        }
        else if (op == Op.Negate && isInt(type)) { checkFar(span, op, operand, operand); }
        return result;
    }

    method(Value) checkUnwrap(span: Span, operand: Value) {
        checkGuessed(operand);
        flow.widen(operand);
        let type = operand.type;
        let result = newValue(span, underlying(type), ValueKind.Unwrap(operand));
        if (isError(type) || isNullable(type)) { return result; }
        let variable = localOf(operand);
        if (variable != null && isNullable(variable.type)) {
            return result; // déjà prouvée non null par un test : le « ! » est inutile mais correct
        }
        error(span, "« ! » ne sert à rien ici : « ${typeName(type)} » n'est jamais null.\nSolution : retire-le.");
        result.type = types.error;
        return result;
    }

    // Cette valeur, ou s'en aller par `exit` si elle est null.
    private method(Value) orLeave(span: Span, value: Value, exit: TypedStmt) {
        let known = knownPart(value);
        known.isTaken = true;
        let values = [newValue(value.span, known.type, ValueKind.Local(known))];
        return newValue(span, known.type, ValueKind.OrLeave(known, value, values, exit));
    }

    // valeur ?? autre
    method(Value) checkOtherwise(span: Span, first: Expr, second: Expr) {
        let hint = groupHint(first);
        if (hint != null) {
            error(first.span, hint);
            return invalid(span);
        }
        let errors = errorCount();
        let value = checkValue(first);
        let isValid = checkMayBeNull(value, "« ?? » ne sert à rien ici", errors);
        if (second.kind is Leave(exit)) {
            let before = flow.save();
            let typed = (body ?? Statements(this)).check(exit);
            flow.restore(before);
            if (exit.kind is Nested(block) && !typed.ends) {
                error(block.close, "Ce bloc peut finir sans donner de valeur.\nSolution : termine ce chemin par « give valeur; », ou va-t'en avec « return », "
                    + "« throw », « break » ou « continue ».");
            }
            return if (isValid) orLeave(span, value, typed) else invalid(span);
        }
        let before = flow.save();
        let given = check(second);
        // « ?? exit(0) » s'en va aussi, sans rien donner.
        if (given.kind is Builtin(receiver, name, _) && receiver == null && name == "exit" && given.type == types.voidType) {
            flow.restore(before);
            return if (isValid) orLeave(span, value, TypedStmt { span: given.span, kind: TypedStmtKind.Evaluate(given), ends: true }) else invalid(span);
        }
        let other = expectValue(given);
        flow.interrupt(before);
        if (!isValid || other.type == types.error) { return invalid(span); }
        if (isNullLiteral(other)) {
            error(other.span, "« ?? null » ne change rien.\nSolution : donne une autre valeur que null.");
            return invalid(span);
        }
        if (isRange(other.type) && (underlying(value.type) == types.intType || underlying(value.type) == types.charType)) {
            return refuse(span, "« a ?? b..c » se lit « a ?? (b..c) ».\nSolution : écris « (a ?? b)..c ».");
        }
        let known = knownPart(value);
        known.isTaken = true;
        let values = [newValue(value.span, known.type, ValueKind.Local(known)), other];
        let type = unify(values, span, "Les deux côtés de « ?? »");
        return newValue(span, type, ValueKind.Otherwise(known, value, values));
    }

    // a + b ?? c se lit (a + b) ?? c, où la valeur de gauche n'est jamais null : ce n'est pas ce que l'on voulait écrire.
    method(string?) groupHint(e: Expr) {
        return match (e.kind) {
            Binary(op, left, right) => if (left.span.start == e.span.start && right.span.end() == e.span.end())
                "« ${opText(op)} » se calcule avant « ?? ».\nSolution : ajoute des parenthèses, « a ${opText(op)} (b ?? c) »." else null;
            Unary(op, operand) => if (operand.span.end() == e.span.end())
                "« ${opText(op)} » se calcule avant « ?? ».\nSolution : ajoute des parenthèses, « ${opText(op)}(a ?? b) »." else null;
            else => null;
        };
    }

    // objet?.nom ou objet?.nom(valeurs) : null si l'objet est null, et les valeurs ne sont alors pas calculées. `rest` donne la suite, dont
    // `span` est l'étendue.
    method(Value) checkAccess(e: Expr, base: Expr, name: Name, list: Expr[]?, span: Span, rest: (Value) => Value) {
        let owner = typeNamed(base);
        if (owner != null) {
            error(base.span, "« ${owner.name()} » est un type, jamais null.\nSolution : écris « ${owner.name()}.${name.text} ».");
            return invalid(e.span);
        }
        let errors = errorCount();
        let value = checkKnown(base);
        if (!checkMayBeNull(value, "« ?. » ne sert à rien ici", errors)) {
            if (list != null) { checkAll(list); }
            return invalid(e.span);
        }
        let known = knownPart(value);
        let object = newValue(value.span, known.type, ValueKind.Local(known));
        let symbol = known.type.symbol;
        if (list == null && symbol != null && symbol.findField(name.text) == null && symbol.hasMethod(name.text)) {
            error(name.span, "« ${name.text} » est une méthode : après « ?. », il faut l'appeler.\nSolution : écris « ?.${name.text}(...) ».");
            return invalid(e.span);
        }
        let before = flow.save();
        flow.assumeNonnull(value);
        let member = if (list != null) Calls { checker: this }.callOn(e.span, object, name, list)
            else readMember(e, object, name, false);
        let result = if (member.type == types.error) member else rest(member);
        flow.interrupt(before);
        if (result.type == types.error) { return invalid(span); }
        if (result.type != types.voidType) { coerce(result, types.nullable(result.type)); }
        return newValue(span, result.type, ValueKind.Access(known, value, result));
    }

    // Refuse « ?? », « ?. » et « ??= » sur une valeur qui n'est jamais null. Sur une variable qu'un test a prouvée non
    // null, ils sont inutiles mais corrects. `errors` : le nombre d'erreurs avant d'analyser v ; s'il a changé, la vraie
    // faute est déjà signalée.
    method(bool) checkMayBeNull(v: Value, problem: string, errors: int) {
        if (isError(v.type) || !checkGuessed(v)) { return false; }
        flow.widen(v);
        let variable = localOf(v);
        if (variable != null) { v.type = variable.type; }
        if (isNullable(v.type)) { return true; }
        if (errorCount() != errors) { return false; }
        error(v.span, "${problem} : "
            + (if (v.type == types.nullType) "cette valeur est toujours null." else "« ${typeName(v.type)} » n'est jamais null."));
        return false;
    }

    method(int) errorCount() { return program.here.module.source.report.found; }

    // Ce que contient cette valeur T? quand elle n'est pas null, pour ne l'évaluer qu'une fois.
    method(Variable) knownPart(v: Value) {
        return Variable { name: "objet", span: v.span, type: underlying(v.type), owner: flow.lambda, isKnown: true };
    }

    method(Value) checkConvert(span: Span, target: Name, v: Value) {
        let to = program.resolve(TypeRef { span: target.span, shape: Shape.Named(target.text, []) }, false);
        let from = v.type;
        let result = newValue(span, to, ValueKind.Convert(v));
        if (isError(to) || isError(from)) { return result; }
        if (to == types.stringType) {
            if (!checkShown(v, "Je ne sais pas faire un texte avec un « ${typeName(from)} ».")) { return result; }
            makeString(v);
            return v;
        }
        let isValid = if (to == types.charType) from == types.intType || from == types.charType
            else isNumeric(to) && (isNumeric(from) || (to == types.intType && from == types.charType));
        if (!isValid) {
            let hint = if (from != types.stringType || !isNumeric(to)) ""
                else if (to == types.intType) "\nSolution : utilise « texte.toInt() »." else "\nSolution : utilise « texte.toDouble() ».";
            error(span, "Je ne sais pas transformer un « ${typeName(from)} » en « ${typeName(to)} ».${hint}");
            return result;
        }
        return result;
    }

    method(Value) checkBinary(span: Span, op: Op, left: Value, second: Expr) {
        if (op is And or Or) {
            // L'opérande droit n'est évalué que si le gauche est vrai (&&) ou faux (||).
            let before = flow.save();
            flow.assume(left, op == Op.And);
            let right = checkValue(second);
            flow.interrupt(before);
            coerceOrError(left, types.boolType, "chaque côté de « ${opText(op)} »");
            if (op == Op.Or && left.kind is Is && !isError(right.type) && right.type != types.boolType) {
                error(right.span, "« || » réunit deux conditions.\nSolution : pour un autre cas, écris « or », comme « c is 'a' or 'b' ».");
            } else { coerceOrError(right, types.boolType, "chaque côté de « ${opText(op)} »"); }
            return newValue(span, types.boolType, ValueKind.Binary(op, left, right));
        }
        let right = checkValue(second);
        let compares = isComparison(op);
        let result = newValue(span, if (compares) types.boolType else types.error,
            ValueKind.Binary(op, left, right));
        if (op is Equal or NotEqual) {
            alignLists(left, right);
            if (!alignGuesses(left, right)) { return result; }
        } else if (!checkGuessed(left) || !checkGuessed(right)) { return result; }
        let a = left.type;
        let b = right.type;
        if (isError(a) || isError(b)) { return result; }
        if ((op is Equal or NotEqual) && (isNullable(a) || isNullable(b)) && alignNullable(span, op, left, right)) { return result; }

        if (isBitwise(op) && (a == types.intType && b == a || a == types.boolType && b == a && !isShift(op))) {
            if (isShift(op)) { checkShift(op, right); }
            result.type = a;
            return result;
        }
        if (isNumeric(a) && isNumeric(b) && !isBitwise(op)) {
            unifyNumeric(left, right);
            if ((op is Divide or Modulo) && left.type == types.intType) { checkDivision(right); }
            if (!compares) { result.type = left.type; if (isInt(left.type)) { checkFar(span, op, left, right); } }
            return result;
        }
        if (compares && a == types.charType && b == types.charType) { return result; } // ordre des codes Unicode
        if (compares && op != Op.Equal && op != Op.NotEqual && isDate(a) && isDate(b)) {
            let calls = Calls { checker: this };
            result.kind = ValueKind.Binary(op, calls.orderOf(left), calls.orderOf(right));
            return result;
        }
        let isText = (a == types.stringType || a == types.charType) && (b == types.stringType || b == types.charType);
        if (op == Op.Add && isText && (a == types.stringType || b == types.stringType)) {
            let parts = match (left.kind) { // a + b + c devient une seule concaténation
                Insert(parts) => parts;
                else => [left];
            };
            parts.push(right);
            return newValue(span, types.stringType, ValueKind.Insert(parts));
        }
        if (op == Op.Add && isArray(left) && isArray(right)) { return joinLists(span, left, right); }
        if ((op is Equal or NotEqual) && checkEquality(span, op, left, right)) { return result; }

        let mayBeNull = (isNullable(a) || isNullable(b)) && op != Op.Equal && op != Op.NotEqual;
        if (underlying(a) == underlying(b) && !isObject(a) && mayBeNull) {
            let v = if (isNullable(a)) left else right;
            error(v.span, "« ${opText(op)} » ne marche pas avec null, et cette valeur de type « ${typeName(v.type)} » peut l'être.\nSolution : teste-la "
                + "d'abord avec « != null », ou donne une autre valeur avec « ?? ».");
            return result;
        }
        let isMixed = op == Op.Add && (a == types.stringType || b == types.stringType) && isPrintable(a)
            && isPrintable(b);
        let isShift = isDate(a) && b == types.intType && op is Add or Subtract
            || op == Op.Add && a == types.intType && isDate(b);
        let isGap = op == Op.Subtract && isDate(a) && isDate(b);
        let joint = if (op == Op.Add) joinHint(left, right) else "";
        let hint = if (joint != "") joint else if (isGap) "\nSolution : écris « début.daysUntil(fin) »." else if (isShift) "\nSolution : écris « date.addDays(nombre) »."
            else if ((op is Equal or NotEqual) && isRange(b) && stepOf(b, types) == a) "\nSolution : pour savoir si cette valeur en fait partie, écris « (0..9).contains(x) » ou « x is 0..9 »."
            else if (isMixed) "\nSolution : mets la valeur dans le texte, « \"\${...}\" »." else if (callHint(left) != "") callHint(left)
            else if (callHint(right) != "") callHint(right) else if (bitsHint(op, left, right) != "") bitsHint(op, left, right) else if (compares) compareHint(op, left, right) else "";
        error(span, "« ${opText(op)} » ne s'applique pas à un « ${typeName(a)} » et un « ${typeName(b)} ».${hint}");
        return result;
    }

    // s[0] == "a", 1 < x < 5 et "a" < "b"
    method(string) compareHint(op: Op, left: Value, right: Value) {
        let written = (v: Value) => program.here.module.source.text.substring(v.span.start, v.span.end());
        if (left.type == types.charType && right.kind is Text(text) && text.length == 1) { return "\nSolution : un seul caractère s'écrit entre apostrophes, « '${text}' »."; }
        if (left.type == types.stringType && right.type == types.charType) { return "\nSolution : un texte s'écrit entre guillemets, même d'un seul caractère."; }
        if (left.kind is Binary(first, _, middle) && first is Less or LessEqual or Greater or GreaterEqual && op is Less or LessEqual or Greater or GreaterEqual) {
            return "\nSolution : compare en deux fois, « ${written(left)} && ${written(middle)} ${opText(op)} ${written(right)} ».";
        }
        let isOrder = op is Less or LessEqual or Greater or GreaterEqual;
        return if (isOrder && left.type == types.stringType && right.type == types.stringType) "\nSolution : pour ranger des textes dans l'ordre, mets-les dans un tableau, et utilise « sort() »." else "";
    }

    // Un tableau, même [] dont on ne connaît pas encore les éléments.
    method(bool) isArray(v: Value) {
        return isRow(v.type) || v.type == types.untypedType && match (v.kind) { List, Repeat => true; else => false; };
    }

    // a + b + c devient une seule réunion. S'ils n'ont pas le même type, les éléments de l'un prennent celui de l'autre.
    method(Value) joinLists(span: Span, left: Value, right: Value) {
        let open = if (!isRow(left.type)) left else if (!isRow(right.type)) right else null; // [] ou [null]
        let known = if (isRow(left.type)) left else right;
        if (!isRow(known.type)) { return refuse(span, "Je n'arrive pas à deviner le type des éléments de ces tableaux."); }
        var first = elementOf(known.type);
        if (open != null && conversionCost(open, types.list(first)) < 0) { first = types.nullable(first); }
        let second = if (open == null) elementOf(right.type) else first;
        let element = if (first == second || conversionCost(right, types.list(first)) >= 0) first
            else if (conversionCost(left, types.list(second)) >= 0 || copyCost(right, types.list(first)) < 0) second
            else first;
        let whole = types.list(element);
        if (copyCost(left, whole) < 0 || copyCost(right, whole) < 0) {
            let isKind = isObject(first) && isObject(second);
            let names = [left, right].map(v => if (isRow(v.type)) "« ${typeName(v.type)} »" else "ce tableau");
            return refuse(span, "« + » ne réunit pas ${names.join(" et ")} : "
                + "leurs éléments n'ont pas le même type.${if (isKind) "\nSolution : ajoute-les, avec « pushAll », à un tableau d'un type commun." else ""}");
        }
        fitList(left, element);
        fitList(right, element);
        let parts = (joinedParts(left) ?? [left]) + (joinedParts(right) ?? [right]);
        return newValue(span, whole, ValueKind.Builtin(null, JOIN, parts));
    }

    // Fin de message pour un tableau + une seule valeur, ou pour deux dictionnaires.
    method(string) joinHint(left: Value, right: Value) {
        let list = if (isRow(left.type)) left else right;
        let other = if (isRow(left.type)) right else left;
        if (isRow(list.type) && conversionCost(other, elementOf(list.type)) >= 0) {
            return "\nSolution : pour une seule valeur, mets-la entre crochets, « ${if (isRow(left.type)) "tableau + [valeur]" else "[valeur] + tableau"} ».";
        }
        return if (isMap(left.type) && isMap(right.type)) "\nSolution : pour réunir deux dictionnaires, écris « let tout = a.copy(); », puis « tout.setAll(b); »." else "";
    }

    // Pour == et != quand l'une des deux valeurs peut être null : elles prennent le même type T?. Deux null sont égaux, et null n'est
    // égal à rien d'autre. false si cette règle ne s'applique pas : à côté du mot null, à deux objets, ou à deux types sans rapport.
    method(bool) alignNullable(span: Span, op: Op, left: Value, right: Value) {
        let a = underlying(left.type);
        let b = underlying(right.type);
        if (a == types.nullType || b == types.nullType || isObject(a) || isObject(b)) { return false; }
        if (isNumeric(a) && isNumeric(b)) {
            let common = commonNumber(left, right);
            widenTo(left, common);
            widenTo(right, common);
            return true;
        }
        if (a != b) { return false; }
        let written = WrittenType { type: a, span: span, source: program.here.module.source };
        if (!program.checkEqual(written, opText(op))) { return false; }
        coerce(left, types.nullable(a));
        coerce(right, types.nullable(a));
        return true;
    }

    // Un int? devient un double? : ce qu'il contient est converti, s'il contient quelque chose.
    method widenTo(v: Value, type: Type) {
        if (isNullable(v.type) && underlying(v.type) != type) {
            let value = newValue(v.span, v.type, v.kind);
            let known = knownPart(value);
            let result = newValue(v.span, known.type, ValueKind.Local(known));
            coerce(result, types.nullable(type));
            v.type = types.nullable(type);
            v.kind = ValueKind.Access(known, value, result);
        } else { coerce(v, types.nullable(type)); }
    }

    // Pour == et != entre valeurs qui ne sont pas des nombres. false si cette comparaison n'existe pas.
    method(bool) checkEquality(span: Span, op: Op, left: Value, right: Value) {
        let a = left.type;
        let b = right.type;
        if (a == b && (a == types.boolType || a == types.stringType)) { return true; }
        if (a == b && !isObject(a) && !isNullable(a)) { // une struct, un enum, un tableau, un dictionnaire
            let written = WrittenType { type: a, span: span, source: program.here.module.source };
            if (program.checkEqual(written, opText(op))) { return true; }
        }
        if (mayBeSameObject(left, right)) { return true; }
        if ((a == types.nullType) == (b == types.nullType)) { return false; }
        let v = if (b == types.nullType) left else right;
        let variable = localOf(v);
        let declared = variable?.type ?? v.type;
        flow.widen(v);
        let isWrong = v.kind is Binary(_, a, b) && (isError(a.type) || isError(b.type));  // déjà signalé
        if (!isNullable(declared) && !isWrong) {
            error(v.span, "Cette valeur de type « ${typeName(declared)} » n'est jamais null."
                + (if (isJson(declared)) "\nSolution : utilise « isNull() »." else ""));
        }
        return true;
    }

    // À côté d'un int[3], le tableau écrit [1, 2, 3] en est un aussi. De même, il devient un double[] à côté d'un autre.
    method alignLists(left: Value, right: Value) {
        let a = underlying(left.type);
        let b = underlying(right.type);
        if (sizeOf(a) != null && sizeOf(b) == null) { fixLiteral(right, a); }
        else if (sizeOf(b) != null && sizeOf(a) == null) { fixLiteral(left, b); }
        else if (a != b && (isGrowing(a) || isGrowing(b)) && !coerce(right, a)) { coerce(left, b); }
    }

    // De même, Option.Rien est un Option<int> à côté d'un autre. false après un message.
    method(bool) alignGuesses(left: Value, right: Value) {
        if (untypedValue(left).guess == null && untypedValue(right).guess == null) { return true; }
        let a = underlying(left.type);
        let b = underlying(right.type);
        if (a != b && !coerce(right, a)) { coerce(left, b); }
        return checkGuessed(left) && checkGuessed(right);
    }

    method fixLiteral(v: Value, type: Type) {
        let isLiteral = match (v.kind) { List, Repeat => true; else => false; };
        if (!isLiteral) { coerce(v, type); }
        else if (!coerceOrError(v, type, "le tableau comparé")) { v.type = types.error; }
    }

    // Deux objets se comparent s'il peut s'agir du même : deux Chien, un Chien et un Animal, ou deux interfaces.
    method(bool) mayBeSameObject(left: Value, right: Value) {
        let a = underlying(left.type);
        let b = underlying(right.type);
        if (isObject(a) && a == b || isInterface(a) && isInterface(b)) { return true; }
        if (isA(a, b)) { return coerce(left, if (isNullable(left.type)) types.nullable(b) else b); }
        return isA(b, a) && coerce(right, if (isNullable(right.type)) types.nullable(a) else a);
    }

    // Amène deux opérandes numériques au même type.
    method unifyNumeric(left: Value, right: Value) {
        let common = commonNumber(left, right);
        coerce(left, common);
        coerce(right, common);
    }

    // Le type où ces deux nombres se comparent et se calculent : un littéral prend celui de l'autre, s'il le peut.
    method(Type) commonNumber(left: Value, right: Value) {
        let a = underlying(left.type);
        let b = underlying(right.type);
        if (a == b) { return a; }
        let isLeftLiteral = isIntegerLiteral(left) || isFlexible(left);
        let isRightLiteral = isIntegerLiteral(right) || isFlexible(right);
        if (isLeftLiteral && !isRightLiteral && conversionCost(left, b) >= 0) { return b; }
        if (isRightLiteral && !isLeftLiteral && conversionCost(right, a) >= 0) { return a; }
        return if (a == types.intType || b == types.doubleType) b else a;       // int < float < double
    }

    method checkShift(op: Op, count: Value) {
        if (count.kind is Integer(n) && n < 0) { error(count.span, negativeShift(op, n)); }
    }

    // Fin de message pour un calcul sur les bits, ou pour a > 0 & b > 0, qui se lit a > (0 & b) > 0.
    method(string) bitsHint(op: Op, left: Value, right: Value) {
        if (isBitwise(op)) {
            let isTest = left.type == types.boolType || right.type == types.boolType || isNullLiteral(left);
            return "\nSolution : il faut deux int" + (if (isShift(op)) "" else ", ou deux bool")
                + (if (left.type == types.charType || right.type == types.charType) " ; « int(c) » donne le code d'un caractère."
                else if (isTest && op is BitAnd or BitOr) " ; entre deux conditions, écris « ${opText(op)}${opText(op)} »." else ".");
        }
        let inner = if (left.kind is Binary(outer, _, second) && isComparison(outer) && second.kind is Binary(inner, _, _)) inner else null;
        return if (inner == null || inner != Op.BitAnd && inner != Op.BitOr) "" else "\nPourquoi : « ${opText(inner)} » se calcule avant "
            + "« ${opText(op)} ».\nSolution : entre deux conditions, écris « ${opText(inner)}${opText(inner)} ».";
    }

    // Un calcul entre deux nombres connus d'avance, qui arrêterait le programme à coup sûr. Dans wrap(...), il en a le droit.
    method checkFar(span: Span, op: Op, left: Value, right: Value) {
        if (wraps > 0 || program.here.module.isLibrary) { return; }
        let a = constantOf(left) ?? return;
        let b = constantOf(right) ?? return;
        if (if (op == Op.Negate) goesTooFar(Op.Subtract, 0, b) else goesTooFar(op, a, b)) { error(span, whyTooFar(op, a, b)); }
    }
    var wraps: int = 0;             // dans combien de wrap(...) on se trouve

    method checkDivision(divisor: Value) {
        let isZero = divisor.kind is Integer(value) && value == 0;
        if (isZero) { error(divisor.span, "On ne peut pas diviser par zéro.\nPourquoi : une division par 0 n'a pas de résultat."); }
    }

    // --- Noms ---

    // « this » lui-même, sans vérifier que l'objet est complet : this.champ est permis avant.
    method(Value) readThis(span: Span) {
        let type = flow.self;
        let l = flow.lambda;
        let user = current;
        if (type == null) { reportNoObject(span, "this"); }
        else {
            if (l != null && !l.usesThis && user != null && !isObject(type)) {
                changes.kept.push(KeptThis { span: span, here: program.here, user: user });
            }
            flow.useThis(span);
        }
        return newValue(span, type ?? types.error, ValueKind.This);
    }

    method reportNoObject(span: Span, word: string) {
        error(span, if (isInStatic()) "Une méthode « static » n'a pas de « ${word} ».\nPourquoi : elle appartient au type, pas à un objet."
            else "« ${word} » n'existe que dans les méthodes d'${if (word == "super") "une classe" else "un type"}.");
    }

    // « this(x, 0) », dans un constructeur. Une seule erreur : les champs passent pour remplis, comme le croit celui qui l'écrit.
    private method(Value) anotherConstructor(span: Span, args: Expr[]) {
        let name = flow.owner!.name();
        checkAll(args);
        error(span, "Un constructeur ne peut pas en appeler un autre de la même classe.\nSolution : donne ici une valeur à chaque champ, ou remplace ce constructeur par une méthode "
            + "« static » : « static method(${name}) nom(...) { return ${name}(...); } ».");
        flow.fillAll();
        return invalid(span);
    }

    method(Value) checkThis(span: Span) {
        let v = readThis(span);
        flow.checkComplete(span);
        return v;
    }

    // `source` : l'expression qui contient ce nom, si ce n'est pas un appel.
    method(Value) checkName(source: Expr?, name: string, span: Span) {
        let variable = flow.find(name);
        if (variable != null) {
            let v = flow.read(variable, span);
            if (variable.isNonnull && !variable.writtenByLambda) {
                v.type = underlying(variable.type);
                if (variable.isVar) {
                    flow.narrowed.push(Narrowed {
                        variable: variable, span: span, isCaptured: variable.owner != flow.lambda
                    });
                }
            }
            return v;
        }
        let field = ownField(name);
        if (field != null) { // champ de l'objet courant, sans écrire « this. »
            let v = newValue(span, field.type, ValueKind.Field(readThis(span), field));
            flow.checkFieldRead(source, field, span);
            return v;
        }
        let home = program.seenStatic(name);
        let named = Name { text: name, span: span };
        if (home != null) {
            let own = home.findStatic(name);
            return if (own != null) readStatic(home, own, named, span)
                else checkTarget(source, named, span, visible(home, home.callable(), named), false, null);
        }
        if (needsObject(name, span, false)) { return invalid(span); }
        if (isOwnBuiltin(name, null)) { return readMember(source ?? Expr { span: span, kind: ExprKind.This }, readThis(span), named, true); }
        let methods = ownMethods(name);
        if (methods.length > 0) { return checkTarget(source, named, span, methods, true, null); }
        if (program.isAmbiguous(name, span, true)) { return invalid(span); }
        let constant = program.here.findConstant(name);
        if (constant != null) { return Constants { checker: this }.read(constant, span); }
        if (program.here.hasMethod(name)) { return checkTarget(source, named, span, program.here.methodsCalled(name), false, null); }
        let type = program.here.findType(name);
        if (isOwnValue(name)) {
            error(span, "« ${name} » n'existe pas encore dans sa propre valeur.${recursionHint()}");
        } else if (name == "PI" && type == null) {
            return newValue(span, types.doubleType, ValueKind.Decimal(3.141592653589793));
        } else if (name == "date" && type == null) {
            error(span, "« date » n'est pas une valeur.\nSolution : écris ${DATE_USAGE}.");
        } else if (name == "check" && type == null) {
            error(span, "« check » n'est pas une valeur.\nSolution : écris « check(condition) ».");
        } else if (isBuiltinName(name) || type == null && (isLent(name) || mathParams(name) != null)) {
            let args = if (name == "random") 0 else (systemParams(name) ?? mathParams(name))?.length ?? 1;
            let params = if (args == 2) "x, y" else if (args == 1) "x" else "";
            error(span, "« ${name} » n'est pas une valeur.\nSolution : écris « ${if (args == 1) "x" else "(${params})"} => "
                + "${name}(${if (name == "random") "1..6" else params}) ».");
        } else if (program.boundType(name) != null) {
            if (!isError(program.boundType(name)!)) { error(span, "« ${name} » est un type, pas une valeur."); }
        } else if (type != null) {
            error(span, if (type.isEnum()) "« ${name} » est un enum, pas une valeur.\nSolution : écris « ${name}.Cas »."
                else "« ${name} » est un type, pas une valeur.${if (type.isException()) "\nSolution : pour en créer une, écris « ${name} { } »." else ""}");
        } else if (!isHiddenHere(named)) {
            var hint = program.suggestCase(name);
            if (hint == "") { hint = mathHint(name); }
            if (hint == "") { hint = valueHabit(name); }
            error(span, "Je ne connais pas le nom « ${name} ».${hint}");
        }
        return invalid(span);
    }

    // Ce nom est-il lu dans la valeur initiale de la variable qui le porte ?
    method(bool) isOwnValue(name: string) {
        let own = letName;
        return own != null && own == name;
    }

    method(string) recursionHint() {
        return if (flow.lambda != null) "\nSolution : une fonction qui s'appelle elle-même s'écrit avec « method »." else "";
    }

    // Ce nom désigne-t-il autre chose qu'une variable, ou qu'un membre du type courant ?
    method(bool) isGlobal(name: string) {
        return flow.find(name) == null && program.ownStatic(name) == null && ownField(name) == null && !isOwnBuiltin(name, null)
            && ownMethods(name).length == 0;
    }

    // Enum.Cas ou Enum.Cas(valeurs) ; `args` est null sans parenthèses.
    // `isOpen` : les types de cet enum générique restent à deviner.
    method(Value) checkCase(span: Span, owner: TypeSymbol, name: Name, args: Value[]?, isOpen: bool) {
        let which = owner.findCase(name.text);
        if (which == null) {
            let example = if (owner.cases.length > 0) owner.cases[0].name.text else "Cas"; // l'enum peut être vide, par erreur
                error(name.span, if (owner.hasMethod(name.text)) "« ${name.text} » est une méthode : elle s'appelle sur une valeur.\nSolution : écris "
                + "« ${owner.name()}.${example}.${name.text}(...) »."
                else "L'enum « ${owner.name()} » n'a pas de cas « ${name.text} ».");
            return invalid(span);
        }
        let values = args ?? [];
        let expected = which.fields.length;
        if (args != null && expected == 0) {
            error(name.span, "« ${name.text} » ne transporte pas de données.\nSolution : écris « ${owner.name()}.${name.text} ».");
        } else if (values.length != expected) {
            error(name.span, "« ${name.text} » attend ${expected} valeur${plural(expected)}, et ${youGive(values.length)}.\n"
                + "Solution : écris « ${owner.name()}.${caseText(which)} ».");
        } else if (isOpen) {
            return guess(span, Guess {
                program: program, name: name, owner: owner, creation: Creation.Case(which), params: owner.args,
                wanted: which.fields.map(f => f.type), values: values, result: owner.type
            });
        } else {
            coerceData(which, values);
        }
        return newValue(span, if (isOpen) types.error else owner.type, ValueKind.Case(which, values));
    }

    method coerceData(which: CaseSymbol, values: Value[]) {
        for (let i, field in which.fields) {
            coerceOrError(values[i], field.type, "la donnée « ${field.decl.name.text} » de « ${which.name.text} »");
        }
    }

    method(Value) checkField(e: Expr, baseExpr: Expr, name: Name) {
        if (named(e).kind is Variable(full)) { return checkName(e, full, e.span); }
        let owner = typeNamed(baseExpr);
        if (owner != null) { return checkMember(e, baseExpr, owner, name); }
        let isThis = baseExpr.kind is This;
        let isSuper = baseExpr.kind is Super;
        if (isSuper) {
            let hint = if (ownField(name.text) != null) "\nSolution : ce champ est aussi celui de cet objet, « this.${name.text} »."
                else "\nSolution : écris « super.${name.text}(...) ».";
            return refuse(e.span, "« super » ne sert qu'à appeler.${hint}");
        }
        let base = if (isThis) readThis(baseExpr.span) else checkKnown(baseExpr);
        if (isThis) { observe(baseExpr.span, base.type); }
        return readMember(e, base, name, isThis);
    }

    // Le champ `name` de cette valeur. `isThis` : le programme l'a écrit this.nom.
    method(Value) readMember(e: Expr, base: Value, name: Name, isThis: bool) {
        if (isError(base.type)) { return invalid(e.span, [base]); }
        let type = underlying(base.type);
        let extra = Added { program: program };
        let added = if (extra.hasOwn(type, name.text)) [] else extra.findFor(type, name.text, name.span);
        if (added.length > 0) {
            if (!checkNotNull(base)) { return invalid(e.span); }
            return checkTarget(e, name, e.span, added, isThis, if (isThis) null else base);
        }
        let builtin = match (type.shape) { // a-t-il une méthode intégrée de ce nom ?
            String, List, Fixed, Map => hasBuiltin(type, name.text) && name.text != "length";
            else => if (hasBuiltin(type, name.text)) true else null;
        };
        if (builtin != null) {
            if (name.text == "length") {
                if (!checkOwner(base)) { return invalid(e.span); }
                return newValue(e.span, types.intType, ValueKind.Length(base));
            }
            error(name.span, if (builtin) "« ${name.text} » est une méthode.\nSolution : pour l'appeler, écris « ${name.text}() »."
                else "« ${typeName(type)} » n'a pas de champ « ${name.text} ».");
            return invalid(e.span);
        }
        let symbol = type.symbol;
        let from = extra.hint(type, name.text);
        if (from != "") {
            error(name.span, "« ${typeName(type)} » n'a pas de méthode « ${name.text} ».${from}");
            return invalid(e.span);
        }
        if (symbol == null) {
            error(name.span, if (isAnyException(type)) reasonAnyException("lire « ${name.text} »")
                else "« ${typeName(type)} » n'a pas de champs.");
            return invalid(e.span);
        }
        let field = symbol.findField(name.text);
        if (field == null) {
            let owner = if (symbol.hasMethod(name.text) && !symbol.hasStatic(name.text)) null
                else program.staticOwner(symbol, name.text);
            if (owner != null) {
                reportStatic(owner, name);
                return invalid(e.span);
            }
            if (symbol.hasMethod(name.text)) {
                if (!checkNotNull(base)) { return invalid(e.span); }
                return checkTarget(e, name, e.span, visible(symbol, symbol.callable(), name), isThis, if (isThis) null else base);
            }
            if (isHiddenAbove(symbol, name)) { return invalid(e.span); }
            let hint = if (isJson(type)) (if (name.text == "length") "\nSolution : utilise « items().length » ou « fields().length »." else "\nSolution : écris « json[\"${name.text}\"] ».")
                else if (symbol.isEnum()) "\nSolution : les données d'un cas se lisent avec « is » ou « match »."
                else if (symbol.isInterface()) "\nPourquoi : une interface ne donne accès qu'à ses méthodes." else "";
            error(name.span, "« ${symbol.name()} » n'a pas de champ « ${name.text} ».${hint}");
            return invalid(e.span);
        }
        if (!sees(symbol, field)) {
            reportField(symbol, field, name.span);
            return invalid(e.span);
        }
        if (!checkOwner(base)) { return newValue(e.span, field.type, ValueKind.Invalid); }
        if (isThis) { flow.checkFieldRead(e, field, name.span); }
        return newValue(e.span, field.type, ValueKind.Field(base, field));
    }

    method(Value) checkObject(span: Span, name: Name, given: FieldValue[]) {
        let bound = program.boundType(name.text);
        let symbol = if (bound != null) bound.symbol else program.here.findType(name.text);
        let values = given.map(f => checkValue(f.value));
        if (symbol == null) {
            if (bound == null) { error(name.span, "Je ne connais pas le type « ${name.text} ».${program.suggestImport(name.text)}"); }
            else if (!isError(bound)) {
                error(name.span, "« ${name.text} » est ici « ${typeName(bound)} », qui ne se crée pas avec des accolades.");
            }
            return invalid(span);
        }
        if (bound == null && program.isAmbiguous(name.text, name.span, false)) { return invalid(span); }
        if (symbol.isEnum()) {
            error(name.span, "« ${name.text} » est un enum.\nSolution : écris « ${name.text}.Cas ».");
            return invalid(span);
        }
        if (symbol.isForeign()) {
            error(name.span, whyMadeInC(name.text));
            return invalid(span);
        }
        if (symbol.isInterface()) {
            error(name.span, "« ${name.text} » est une interface : elle ne crée pas d'objet.\nSolution : crée un objet d'une classe qui l'implémente.");
            return invalid(span);
        }
        if (isUnfinished(symbol, name)) { return invalid(span); }
        let refs = name.types;
        let isOpen = symbol.isTemplate() && refs == null && bound == null;
        let type = if (refs != null) program.resolveName(name.text, refs, name.span) else symbol.type;
        if (type == types.error) { return invalid(span); }
        let result = newValue(span, if (isOpen) types.error else type, ValueKind.Object(type.symbol!, []));
        if (symbol.constructors.length > 0) {
            let seen = visible(symbol, symbol.constructors, Name { text: symbol.name(), span: name.span });
            if (seen.length == 0) { return result; }
            error(name.span, "« ${name.text} » a un constructeur.\nSolution : crée l'objet avec « ${name.text}(...) ».");
            for (let c in program.signAll(seen)) {
                c.module.source.note(c.decl.name.span, "constructeur : ${signature(c)}");
            }
            return result;
        }
        if (!isOpen) {
            fillObject(result, name.span, type.symbol!, given, values);
            return result;
        }
        let known: Type[] = [];
        let data: Value[] = [];
        for (let i, one in given) {
            let field = symbol.findField(one.name.text) ?? continue;
            known.push(field.type);
            data.push(values[i]);
        }
        if (data.length < given.length) { // signale les champs inconnus
            fillObject(result, name.span, symbol, given, values);
            return invalid(span);
        }
        return guess(span, Guess {
            program: program, name: name, owner: symbol, creation: Creation.Object(given), params: symbol.args, wanted: known,
            values: data, result: symbol.type
        });
    }

    // objet with { champ: valeur } : une copie, où ces champs ont une autre valeur.
    method(Value) checkWith(span: Span, base: Value, given: FieldValue[]) {
        let values = given.map(f => checkValue(f.value));
        if (isError(base.type) || !checkNotNull(base)) { return invalid(span); }
        let reason = if (isRange(base.type)) "Une suite ne se modifie pas.\nSolution : écris-en une autre." else whyNoCopy(base.type);
        if (reason != null) { return refuse(base.span, reason); }
        let symbol = base.type.symbol!;
        symbol.isCopied = true;
        let last = if (symbol.module.isLibrary) symbol.methods.find(m => m.decl.isPrivate && m.name() == "inOrder") else null;
        let result = newValue(span, base.type, ValueKind.With(base, givenFields(symbol, given, values), last));
        for (let one in given) {
            if (last != null && one.name.text == "weekday") { error(one.name.span, "« weekday » se déduit de la date : tu ne peux pas le choisir."); }
            // Une classe qui a un constructeur choisit seule ce que valent ses champs « let ».
            let field = symbol.findField(one.name.text);
            let owner = field?.owner ?? symbol;
            if (field == null || field.isVar() || owner.constructors.length == 0 || !sees(symbol, field)) { continue; }
            if (program.home != null && program.home!.decl == owner.decl) { continue; }
            error(one.name.span, "« ${one.name.text} » est déclaré avec « let » : seul un constructeur de « ${owner.name()} » lui "
                + "donne une valeur.\nSolution : crée l'objet avec « ${owner.name()}(...) ».");
        }
        return result;
    }

    // Pourquoi « with » ne copie pas une valeur de ce type ; null s'il la copie.
    method(string?) whyNoCopy(type: Type) {
        let name = typeName(type);
        if (isInterface(type)) { return "« with » copie une struct ou un objet, et « ${name} » est une interface.\nPourquoi : on ne connaît pas ses champs."; }
        if (!isStruct(type) && !isClass(type)) {
            let hint = match (type.shape) { List, Fixed, Map => "\nSolution : pour un tableau ou un dictionnaire, écris « copy() »."; else => ""; };
            return "« with » copie une struct ou un objet, pas un « ${name} ».${hint}";
        }
        let symbol = type.symbol!;
        if (symbol.isClass() && symbol.module.isLibrary) { return "« ${name} » désigne quelque chose d'unique, qui ne se copie pas."; }
        let owner = program.symbols.find(s => s.cleanup != null && (s.isKindOf(symbol) || symbol.isKindOf(s))) ?? return null;
        return if (symbol.isKindOf(owner)) "Les objets « ${owner.name()} » ne se copient pas.\nPourquoi : leur destructeur servirait alors deux fois."
            else "Cet objet ne se copie pas.\nPourquoi : c'est peut-être un « ${owner.name()} », dont le destructeur servirait alors deux fois.";
    }

    // Crée-t-on un objet d'une classe « abstract » ? Si oui, le signale.
    method(bool) isUnfinished(symbol: TypeSymbol, name: Name) {
        if (!symbol.decl.isAbstract) { return false; }
        error(name.span, "« ${name.text} » est « abstract » : elle ne crée pas d'objet.\nSolution : crée un objet d'une classe qui en hérite.");
        return true;
    }

    // Les valeurs écrites entre accolades, chacune avec son champ.
    method(GivenField[]) givenFields(symbol: TypeSymbol, given: FieldValue[], values: Value[]) {
        let fields: GivenField[] = [];
        let name = symbol.name();
        for (let i, one in given) {
            let text = one.name.text;
            let field = symbol.findField(text);
            if (field == null) {
                error(one.name.span, if (symbol.findStatic(text) != null) "« ${text} » est « static » : ce champ n'est pas dans l'objet."
                    else "« ${name} » n'a pas de champ « ${text} ».");
            } else if (!sees(symbol, field)) {
                reportField(symbol, field, one.name.span);
            } else {
                for (let other in fields) {
                    if (other.field == field) { error(one.name.span, "Tu donnes deux fois le champ « ${text} »."); }
                }
                coerceOrError(values[i], field.type, "le champ « ${text} »");
            }
            fields.push(GivenField { name: one.name, field: field, value: values[i] });
        }
        return fields;
    }

    // Donne à cette valeur le type `symbol`, écrit ici, et à ses champs les valeurs écrites.
    method fillObject(v: Value, at: Span, symbol: TypeSymbol, given: FieldValue[], values: Value[]) {
        let name = symbol.name();
        let fields = givenFields(symbol, given, values);
        let missing = symbol.fields.filter(f => f.needsValue() && !fields.any(g => g.field == f));
        let seen = missing.filter(f => sees(symbol, f)).map(f => f.decl.name.text);
        if (seen.length > 0) { error(at, "Il manque une valeur pour : ${seen.join(", ")}."); }
        let hidden = missing.find(f => f.decl.isProtected && !sees(symbol, f));     // « private » : déjà signalé
        if (hidden != null) {
            error(at, "« ${name} » ne se crée pas ici.\nPourquoi : « ${hidden.decl.name.text} », qui est « protected », n'aurait pas de valeur.");
        }
        v.type = symbol.type;
        v.kind = ValueKind.Object(symbol, fields);
    }

    // Un type suivi de ses types choisis, là où il faut une valeur.
    method(Value) checkTypeName(span: Span, name: Name) {
        let type = program.resolveName(name.text, name.types!, name.span);
        if (type != types.error) { error(span, "« ${typeName(type)} » est un type, pas une valeur."); }
        return invalid(span);
    }

    // --- Types devinés ---
    // Voir generics.gp. Une valeur dont les données ne suffisent pas à connaître les types reste, comme [], sans type : le
    // contexte le donnera.

    method(Value) guess(span: Span, g: Guess) {
        if (g.values.any(x => x.type == types.error)) { return invalid(span, g.values); } // déjà signalé
        let v = invalid(span);
        let matcher = g.matcher();
        for (let i, x in g.values) { if (!isWaiting(x)) { matcher.fitValue(g.wanted[i], x); } }
        for (let i, x in g.values) {
            if (!isWaiting(x)) { continue; }
            g.known = matcher.results();
            fitLambda(matcher, g, g.wanted[i], x);
            if (x.type == types.error) { return v; }
        }
        g.known = matcher.results();
        let args = matcher.all();
        if (args != null) {
            v.guess = g;
            settle(v, g, args);
            return v;
        }
        for (let i, param in g.params) { // 1 et "a" ne peuvent pas être tous deux un T
            let given = matcher.values[i];
            if (g.known[i] == null && given.length > 1
                && unify(given, span, "Les valeurs données pour « ${typeName(param)} »") == types.error) { return v; }
        }
        for (let i, x in g.values) {
            if (!coerceable(x, g.replaceKnown(g.wanted[i]), g, i)) { return v; }
        }
        v.type = types.untypedType;
        v.guess = g;
        return v;
    }

    // Une donnée qui ne conviendra pas, quels que soient les types qui manquent.
    method(bool) coerceable(v: Value, wanted: Type, g: Guess, index: int) {
        return conversionCost(v, wanted) >= 0 || coerceOrError(v, wanted, whatOf(g, index));
    }

    method(bool) isWaiting(v: Value) { return v.type == types.lambdaType; }

    // Donne à une fonction x => ... les types déjà connus de ses paramètres ; ce qu'elle renvoie en apprend d'autres.
    method fitLambda(matcher: Matcher, g: Guess, wanted: Type, v: Value) {
        let l = lambdaOf(v) ?? return;
        if (wanted.shape is Function(wantedParams, wantedResult)) {
            if (l.target == null && l.params.length != wantedParams.length) { return; }
            for (let i, type in l.paramTypes) { if (type != null) { matcher.fitType(wantedParams[i], type); } }
            g.known = matcher.results();
            let params = wantedParams.map(p => g.replaceKnown(p));
            let result = g.replaceKnown(wantedResult);
            if (params.any(p => g.isOpen(p))) { return; }
            let expected = if (g.isOpen(result)) null else result;
            if (l.target != null) { fillTarget(v, l, params, expected); }
            else {
                let type = checkBody(l, params, expected);
                if (type != null) { v.type = if (type == types.error) type else types.function(params, type); }
            }
            if (l.returns.length > 0) { for (let r in l.returns) { matcher.fitValue(wantedResult, r); } }
            else { matcher.fitType(wanted, v.type); }
        }
    }

    // Donne à cette valeur les types trouvés pour T, U...
    method settle(v: Value, g: Guess, args: Type[]) {
        let owner = g.owner;
        let generics = Generics { program: program };
        let count = owner?.args?.length ?? 0;
        let symbol = if (owner != null) generics.version(owner, args.slice(0, count), g.name.span) else null;
        v.type = types.error;
        if (owner != null && symbol == null) { return; } // déjà signalé
        match (g.creation) {
            Object(given) => fillObject(v, g.name.span, symbol!, given, g.values);
            Case(which) => {
                let found = symbol!.cases[which.index];
                coerceData(found, g.values);
                v.type = symbol!.type;
                v.kind = ValueKind.Case(found, g.values);
            }
            Call(receiver, target) => {
                var m = target;
                if (symbol != null) {
                    let list = if (target.decl.isConstructor) symbol.constructors else symbol.methods;
                    m = program.signAll([list.find(x => x.decl == target.decl)!])[0];
                }
                if (target.isTemplate()) {
                    let version = generics.version(m, args.slice(count), g.name.span) ?? return;
                    m = version;
                }
                for (let i, x in g.values) { coerceOrError(x, m.params[i], whatOf(g, i)); }
                if (receiver != null && m.host != null) { coerceOrError(receiver, m.host!, "l'objet de « ${g.name.text} »"); }
                v.type = m.result;
                v.kind = ValueKind.Call(receiver, m, g.values);
                g.target = m;
                asked.push(Demand { span: v.span, guess: g });
                if (receiver != null && !isObject(underlying(receiver.type))) {
                    changes.calls.push(StructCall {
                        name: g.name, here: program.here, caller: current, receiver: receiver, target: m,
                        lost: lostIn(flow, receiver)
                    });
                }
            }
        }
    }

    // La donnée de ce rang, au début d'un message.
    method(string) whatOf(g: Guess, index: int) {
        return match (g.creation) {
            Object(given) => "le champ « ${given[index].name.text} »";
            Case(which) => "la donnée « ${which.fields[index].decl.name.text} » de « ${which.name.text} »";
            Call(_, target) => "l'argument « ${target.decl.params[index].name.text} » de « ${g.name.text} »";
        };
    }

    // false après un message, si les types de cette valeur ne se devinent pas.
    method(bool) checkGuessed(v: Value) {
        let shown = untypedValue(v);
        match (shown.kind) {
            List(elements) => { if (!checkAllGuessed(v, elements)) { return false; } }  // [Pile { }]
            Repeat(value, _) => { if (!checkAllGuessed(v, [value])) { return false; } }
            Map(_, values) => { if (!checkAllGuessed(v, values)) { return false; } }
            else => {}
        }
        let g = shown.guess;
        if (g == null || shown.type != types.untypedType) { return true; }
        error(shown.span, whyOpen(g));
        v.type = types.error;
        return false;
    }

    method(bool) checkAllGuessed(v: Value, parts: Value[]) {
        if (!parts.any(x => x.type == types.untypedType && !checkGuessed(x))) { return true; }
        v.type = types.error;
        return false;
    }

    // Pourquoi ces types ne se devinent pas, et ce qu'il faut écrire.
    method(string) whyOpen(g: Guess) {
        let samples = sampleTypes(g.params.length);
        let missing: string[] = [];
        let chosen: string[] = [];
        for (let i, param in g.params) {
            let known = if (i < g.known.length) g.known[i] else null;
            if (known == null) { missing.push(typeName(param)); }
            chosen.push(if (known != null) typeName(known) else samples[i]);
        }
        let owner = g.owner;
        let count = owner?.args?.length ?? 0;
        let ownText = if (owner != null) "${owner.name()}<${chosen.slice(0, count).join(", ")}>" else "";
        let types = if (count < chosen.length) "<${chosen.slice(count).join(", ")}>" else "";
        let text = match (g.creation) {
            Object => "${ownText} { ... }";
            Case(which) => "${ownText}.${which.name.text}";
            Call(receiver, target) => if (target.decl.isConstructor) "${ownText}(...)"
                else "${if (owner != null) ownText + "." else if (receiver != null) "objet." else ""}${g.name.text}${types}(...)";
        };
        return "Je n'arrive pas à deviner ${missing.join(" et ")}.\nSolution : écris-le${if (missing.length > 1) "s" else ""}, comme dans « ${text} ».";
    }

    // --- Fonctions rangées dans des valeurs ---
    // Une fonction x => ... prend ses types dans le contexte, comme un littéral [] : son corps n'est donc analysé
    // qu'une fois ce contexte connu, avec les variables visibles là où elle est écrite. Si tous ses paramètres sont
    // typés, il l'est tout de suite, et ses valeurs renvoyées s'adaptent ensuite au type attendu, comme les cas d'un
    // match.

    method(Value) checkLambda(l: Lambda) {
        flow.remember(l);
        let result = newValue(l.span, types.lambdaType, ValueKind.Lambda(l));
        let known: Type[] = [];
        for (let p in l.params) {
            let written = p.type;
            let type = if (written != null) program.resolve(written, false) else null;
            l.paramTypes.push(type);
            if (type != null) { known.push(type); }
        }
        if (known.contains(types.error)) { result.type = types.error; }
        if (known.length < l.params.length || result.type == types.error) { return result; }
        let type = checkBody(l, known, null);
        if (type != null) { result.type = if (type == types.error) type else types.function(known, type); }
        return result;
    }

    // Le texte de cette partie du programme, pour un message ; `other` s'il est trop long.
    method(string) sourceOf(span: Span, other: string) {
        let text = program.here.module.source.text.substring(span.start, span.end());
        return if (text.length > 30 || text.contains("\n")) other else text;
    }

    // Une méthode est désignée par son nom, sans parenthèses. `base` : son objet, ou null pour une méthode globale ou
    // de « this » (`isOnThis`).
    method(Value) checkTarget(source: Expr?, name: Name, span: Span, candidates: MethodSymbol[], isOnThis: bool, base: Value?) {
        if (candidates.length == 0) { return invalid(span); }
        program.signAll(candidates);
        let l = Lambda {
            span: span, source: source, target: Name { text: shortName(name.text), span: span }, isOnThis: isOnThis,
            candidates: candidates, program: program
        };
        flow.remember(l);
        if (base != null) {
            l.bound = Variable { name: "objet", span: base.span, type: base.type, owner: flow.lambda, isObject: true };
            l.boundValue = base;
        }
        let result = newValue(span, types.lambdaType, ValueKind.Lambda(l));
        if (l.candidates.length > 1 || candidates[0].isTemplate()) { return result; } // le contexte choisira la surcharge
        let only = l.candidates[0];
        if (only.result == types.error || only.params.contains(types.error)) { result.type = types.error; }
        else { fillTarget(result, l, only.params, null); }
        return result;
    }

    // Donne à une méthode désignée par son nom le corps x => méthode(x).
    method fillTarget(v: Value, l: Lambda, params: Type[], result: Type?) {
        l.returns = [];
        l.variables = params.map(p => Variable { name: "x", span: l.span, type: p, isParam: true, owner: l });
        let errors = errorCount();
        let type = checkBody(l, params, result);
        if (errorCount() != errors) { v.type = types.error; } // une seule pour ce nom
        else if (type == null) { v.type = types.lambdaType; }
        else { v.type = if (type == types.error) type else types.function(params, type); }
    }

    // L'appel méthode(x), sur le bon objet.
    method(Value) callTarget(l: Lambda) {
        if (l.candidates[0].decl.isStatic || !l.isOnThis && l.bound == null) {
            let args = l.variables.map(x => flow.read(x, l.span));
            return Calls { checker: this }.resolve(l.span, l.target!, null, l.candidates, args, null);
        }
        let bound = l.bound;
        let receiver = if (bound != null) flow.read(bound, l.span) else checkThis(l.span);
        let args = l.variables.map(x => flow.read(x, l.span));
        return Calls { checker: this }.call(l.span, l.target!, receiver, args);
    }

    // Analyse le corps avec ces types de paramètres. Voir settleReturns pour `result` et ce qui est renvoyé.
    method(Type?) checkBody(l: Lambda, params: Type[], result: Type?) {
        let before = flow.save();
        let visible = flow.scope;
        let outer = flow.lambda;
        if (l.source != null && l.source == flow.storedValue) { // personne ne l'appellera avant
            flow.isSet[flow.storedField] = true;
        }
        flow.scope = l.scope.copy();
        for (let i, variable in l.scope) { variable.isNonnull = l.nonnull[i]; }
        flow.lambda = l;
        let start = flow.scope.length;
        for (let i, param in l.params) {
            let x = flow.add(param.name, params[i], start);
            x.isParam = true;
            l.variables.push(x);
        }
        l.isChecked = true;
        let block = l.block;
        let around = body;
        body = null;
        if (block != null) {
            let inside = Statements(this);
            body = inside;
            let statements = inside.check(block, start);
            if (!statements.ends) { l.mayFall = true; }
            l.statements = statements;
        } else {
            let body = l.body;
            let value = if (body != null) check(body) else callTarget(l);
            if (value.type != types.voidType) { l.returns.push(value); }
            l.value = value;
        }
        let settled = settleReturns(l, result);
        body = around;
        flow.lambda = outer;
        flow.scope = visible;
        flow.restore(before);
        return settled;
    }

    // Fixe le type renvoyé : `result` s'il est connu, sinon le type commun aux valeurs renvoyées, ou null si c'est au
    // contexte de décider (null, [] ou x => ...).
    method(Type?) settleReturns(l: Lambda, result: Type?) {
        let value = l.value;
        let block = l.block;
        let end = block?.close ?? value!.span;
        if (result == null) {
            if (l.returns.length == 0) { return types.voidType; }
            let common = unify(l.returns, l.span, "Les valeurs renvoyées par une fonction");
            if (common == types.error) { return common; }
            let isKnown = common != types.untypedType;
            if (l.mayFall) {
                error(end, "Cette fonction peut se terminer sans renvoyer de "
                    + "${if (isKnown) "« ${typeName(common)} »" else "valeur"}.\nSolution : ajoute un « return » sur ce chemin.");
            }
            return if (isKnown) common else null;
        }
        if (result == types.error) { return result; }
        if (result == types.voidType) {
            if (value == null) {
                if (l.returns.length > 0) {
                    error(l.returns[0].span, "La fonction attendue ici ne renvoie aucune valeur.\nSolution : écris « return; ».");
                }
            } else if (value.type != types.voidType && value.type != types.error && !isCall(value)) {
                error(value.span, "La fonction attendue ici ne renvoie aucune valeur, et cette expression n'a aucun "
                    + "effet.");
            }
            return result;
        }
        if (value == null && l.mayFall) {
            error(end, "Cette fonction peut se terminer sans renvoyer de « ${typeName(result)} ».\nSolution : ajoute un « return » sur ce chemin.");
        }
        if (value != null && value.type == types.voidType) {
            error(end, "Cette fonction doit renvoyer un « ${typeName(result)} », et cet appel ne renvoie rien.");
        }
        for (let r in l.returns) { coerceOrError(r, result, "la valeur renvoyée"); }
        return result;
    }

    method adaptLambda(v: Value, l: Lambda, type: Type) {
        if (type.shape is Function(params, result)) {
            if (l.target != null) { fillTarget(v, l, params, result); }
            else if (!l.isChecked) { checkBody(l, params, result); }
            else if (result != types.voidType) { for (let r in l.returns) { coerce(r, result); } }
        }
        v.type = type;
    }

    // Pourquoi le type de cette fonction est encore inconnu.
    method(string) whyPending(v: Value) {
        let l = lambdaOf(v) ?? return "Je n'arrive pas à deviner le type de cette fonction.";
        let target = l.target;
        if (target != null && l.candidates[0].isTemplate()) {
            return "Je n'arrive pas à deviner les types de « ${target.text} ».\nSolution : dis lequel tu attends, « let f: (type) => "
                + "type = ${target.text} ».";
        }
        if (target != null) {
            return "Il y a plusieurs méthodes « ${target.text} ».\nSolution : dis laquelle tu attends, « let f: (type) => type = "
                + "${target.text} ».";
        }
        if (l.isChecked) {
            return "Je n'arrive pas à deviner le type que renvoie cette fonction.\nSolution : écris le type de la variable.";
        }
        let params: string[] = [];
        for (let i, param in l.params) {
            let type = l.paramTypes[i];
            params.push("${param.name.text}: ${if (type != null) typeName(type) else "type"}");
        }
        return "Je n'arrive pas à deviner le type des paramètres.\nSolution : écris « (${params.join(", ")}) => ... ».";
    }

    method explainLambda(v: Value, l: Lambda, type: Type, what: string) {
        let wanted = underlying(type);
        if (wanted.shape is Function(params, result)) {
            let start = "Pour ${what}, j'attendais « ${typeName(wanted)} »";
            let target = l.target;
            if (target != null) {
                error(v.span, "${start}, ce qui ne convient pas à « ${target.text} ».");
                for (let m in l.candidates) {
                    m.module.source.note(m.decl.name.span,
                        "Cette méthode est ${signature(m)}, et renvoie « ${typeName(m.result)} »");
                }
                return;
            }
            let count = l.params.length;
            if (count != params.length) {
                error(v.span, "${start}, mais cette fonction a ${count} paramètre${plural(count)}.");
                return;
            }
            for (let i in 0..<count) {
                let written = l.paramTypes[i];
                let name = l.params[i].name;
                if (written != null && written != params[i]) {
                    error(name.span, "${start}.\nSolution : donne au paramètre « ${name.text} » le type "
                        + "« ${typeName(params[i])} ».");
                    return;
                }
            }
            let errors = errorCount();
            settleReturns(l, result); // la faute vient d'une valeur renvoyée
            if (errorCount() == errors) {
                error(v.span, notExpected(what, typeName(type), typeName(v.type)));
            }
        } else { error(v.span, "Pour ${what}, j'attendais un « ${typeName(type)} », et tu donnes une fonction.${callHint(v)}"); }
    }

    // --- Conversions ---

    // Remplace v par sa conversion vers ce type, s'il y en a une.
    method(bool) coerce(v: Value, type: Type) {
        if (conversionCost(v, type) < 0) { return false; }
        if (v.type == type || isError(v.type) || isError(type)) { return true; }
        if (v.kind is Adapt(value)) {
            v.type = value.type;
            v.kind = value.kind;
            v.guess = value.guess;
            return coerce(v, type);
        }
        let choices = branches(v);
        if (choices != null) {
            for (let c in choices) { coerce(c, type); }
            v.type = type;
            return true;
        }
        if (isNullLiteral(v)) {
            v.type = type;
            return true;
        }
        if (isNullable(type) && !guessesNullable(v)) {
            coerce(v, underlying(type));
            adapt(v, type);
            return true;
        }
        let g = v.guess;
        if (g != null && mustGuessAgain(v, type)) {
            settle(v, g, g.argsFor(type)!);
            if (v.type != type && !isError(v.type)) { adapt(v, type); }
            return true;
        }
        match (v.kind) {
            Lambda(lambda) => adaptLambda(v, lambda, type);
            List(elements) => {
                match (type.shape) {
                    List(element) => { for (let x in elements) { coerce(x, element); } }
                    Fixed(element, _) => { for (let x in elements) { coerce(x, element); } }
                    else => { v.kind = ValueKind.Map([], []); } // [] : dictionnaire vide
                }
                v.type = type;
            }
            Repeat(value, count) => {
                coerce(value, elementOf(type));
                v.type = type;
            }
            Builtin(_, _, parts) => {
                if (joinedParts(v) != null && isList(type)) {
                    for (let p in parts) { fitList(p, elementOf(type)); }
                    v.type = type;
                } else { adapt(v, type); }
            }
            Map(keys, values) => {
                if (type.shape is Map(value, key)) {
                    for (let k in keys) { coerce(k, key); }
                    for (let x in values) { coerce(x, value); }
                }
                v.type = type;
            }
            Integer(value) => {
                v.kind = ValueKind.Decimal(double(value));
                v.type = type;
            }
            else => {
                if (type == types.floatType && isFlexible(v)) { retypeFlexible(v); } else { adapt(v, type); }
            }
        }
        return true;
    }

    method adapt(v: Value, type: Type) {
        let inner = newValue(v.span, v.type, v.kind);
        inner.guess = v.guess;
        v.guess = null;
        v.kind = ValueKind.Adapt(inner);
        v.type = type;
    }

    method retypeFlexible(v: Value) {
        match (v.kind) {
            Decimal(value) => {
                if (double(float(value)) > 1e39) { error(v.span, "Ce nombre est trop grand pour un « float »."); }
            }
            Unary(op, operand) => retypeFlexible(operand);
            Binary(op, left, right) => {
                retypeFlexible(left);
                retypeFlexible(right);
            }
            else => {}
        }
        v.type = types.floatType;
    }

    // Fait de v un tableau dont les éléments, que l'on va recopier, sont de ce type. Au besoin, chacun est converti : c'est
    // alors v.map(x => x). false, sans rien changer, si c'est impossible.
    method(bool) fitList(v: Value, element: Type) {
        let wanted = types.list(element);
        if (copyCost(v, wanted) < 0) { return false; }
        if (coerce(v, wanted) || elementOf(v.type) == element) { return true; }
        let x = Variable { name: "élément", span: v.span, type: elementOf(v.type), isParam: true, owner: flow.lambda, isKnown: true };
        let item = newValue(v.span, x.type, ValueKind.Local(x));
        coerce(item, element);
        let each = Lambda { span: v.span, source: null, variables: [x] };
        each.value = item;
        let whole = newValue(v.span, v.type, v.kind);
        v.type = Calls { checker: this }.mapped(v.type, element, v.span);
        v.kind = ValueKind.Builtin(whole, "map", [newValue(v.span, element, ValueKind.Lambda(each))]);
        return true;
    }

    method(bool) coerceOrError(v: Value, type: Type, what: string) {
        if (coerce(v, type)) { return true; }
        match (v.kind) { // désigne l'élément fautif
            List(elements) => {
                match (type.shape) {
                    List(element) => {
                        for (let x in elements) {
                            if (!coerceOrError(x, element, "un élément de tableau")) { return false; }
                        }
                    }
                    Fixed(element, size) => {
                        if (elements.length != size) {
                            error(v.span, "Pour ${what}, un « ${typeName(type)} » attend ${size} valeur${plural(size)}, "
                                + "et tu en donnes ${elements.length}.");
                            return false;
                        }
                        for (let x in elements) {
                            if (!coerceOrError(x, element, "un élément de tableau")) { return false; }
                        }
                    }
                    else => {}
                }
            }
            Repeat(value, count) => {
                let size = sizeOf(type);
                let known = constantOf(count);
                if (size != null && known == null) {
                    error(count.span, "Pour ${what}, la taille d'un « ${typeName(type)} » est connue d'avance.\n"
                        + "Solution : écris « [valeur; ${size}] ».");
                    return false;
                }
                if (size != null && known != null && known != size) {
                    error(count.span, "Pour ${what}, un « ${typeName(type)} » attend ${size} valeur${plural(size)}, "
                        + "et tu en donnes ${known}.");
                    return false;
                }
                let element = elementOf(type);
                if ((size != null || isList(type)) && !coerceOrError(value, element, "un élément de tableau")) {
                    return false;
                }
            }
            Map(keys, values) => {
                if (type.shape is Map(value, key)) {
                    for (let i in 0..<keys.length) {
                        if (!coerceOrError(keys[i], key, "une clé de dictionnaire")
                            || !coerceOrError(values[i], value, "une valeur de dictionnaire")) { return false; }
                    }
                }
            }
            Match(choice) => { for (let x in choice.values) { if (!coerceOrError(x, type, what)) { return false; } } }
            If(_, values) => { for (let x in values) { if (!coerceOrError(x, type, what)) { return false; } } }
            Otherwise(_, _, values) => { for (let x in values) { if (!coerceOrError(x, type, what)) { return false; } } }
            OrLeave(_, _, values, _) => { if (!coerceOrError(values[0], type, what)) { return false; } }
            Lambda(lambda) => {
                explainLambda(v, lambda, type, what);
                return false;
            }
            Random(range) => {
                if (range == null && type == types.intType) {
                    error(v.span, notExpected(what, "int", "double") + "\nSolution : pour un nombre entier, écris « random(1..6) ».");
                    return false;
                }
            }
            else => {}
        }
        let to = typeName(type);
        let from = if (untypedValue(v).guess != null) literalText(v) else typeName(v.type);
        if (isNumeric(v.type) && isNumeric(type)) {
            error(v.span, notExpected(what, to, from) + "\nSolution : convertis-le avec « ${to}(...) ».");
        } else if (isNullLiteral(v)) {
            error(v.span, "Pour ${what}, j'attendais un « ${to} », et tu donnes null.\nSolution : pour accepter null, déclare le type « "
                + "${typeName(types.nullable(type))} ».");
        } else if (isNullable(v.type) && underlying(v.type) == type) {
            error(v.span, "Pour ${what}, j'attendais un « ${to} », mais ${nullAdvice(v, false)}");
        } else if (isTested(what) && v.type == types.intType) {
            error(v.span, notExpected(what, "bool", "int") + "\nSolution : compare ce nombre, « (...) != 0 ».");
        } else if (what.startsWith("le texte de") && v.type == types.list(types.intType)) {
            error(v.span, notExpected(what, "string", from) + "\nSolution : pour écrire des octets, utilise « "
                + "${if (what.contains("append")) "appendBytes" else "writeBytes"}(chemin, tableau) ».");
        } else if (what.startsWith("le tableau de") && v.type == types.stringType) {
            error(v.span, notExpected(what, "int[]", "string") + "\nSolution : pour écrire du texte, utilise « "
                + "${if (what.contains("append")) "appendFile" else "writeFile"}(chemin, texte) ».");
        } else if (isRange(v.type) && isList(type)) {
            error(v.span, notExpected(what, to, from) + "\nSolution : « toArray() » donne un tableau de ses valeurs.");
        } else if (isRange(v.type) && type == types.intType && what == "l'indice") {
            error(v.span, "Un indice est un seul « int ».\nSolution : pour plusieurs éléments à la suite, écris « slice(début, fin exclue) ».");
        } else if (type == types.stringType && isPrintable(v.type) && !isJson(v.type)) {
            error(v.span, notExpected(what, "string", from) + "\nSolution : utilise « string(...) » ou « \"\${...}\" ».");
        } else if (sizeOf(v.type) != null && isList(type) && elementOf(v.type) == elementOf(type)) {
            error(v.span, notExpected(what, to, from) + "\nSolution : « copy() » en donne une copie extensible.");
        } else {
            error(v.span, notExpected(what, to, from) + jsonHint(underlying(v.type), underlying(type)) + objectHint(v.type, type));
        }
        return false;
    }

    // Dans un message : comment retrouver un objet de cette classe.
    method(string) isExample(label: string) { return "if (x is ${label}(${label[0].toLower()})) { ... }"; }

    // Fin de message quand un objet est en jeu.
    method(string) objectHint(from: Type, to: Type) {
        let given = underlying(from);
        let wanted = underlying(to);
        if (isInterface(wanted) && isClass(given)) {
            return "\nPourquoi : « ${typeName(given)} » n'implémente pas « ${typeName(wanted)} ».";
        }
        let name = typeName(wanted);        // Image("chat.png") : voir runtime/graphics.gp
        if (given == types.stringType && name is "GpImage" or "GpSound") {
            return "\nSolution : pour lire un fichier, écris « ${if (name == "GpImage") "loadImage" else "loadSound"}(...) ».";
        }
        if (isA(wanted, given) || isInterface(given) && isInterface(wanted)) {
            return "\nSolution : retrouve la classe de l'objet avec « is », « ${isExample(name)} ».";
        }
        let isShared = (isList(given) && isList(wanted) || isMap(given) && isMap(wanted))
            && isA(underlying(elementOf(given)), underlying(elementOf(wanted)));
        return if (isShared) "\nPourquoi : l'un des deux pourrait y ranger ce que l'autre n'accepte pas.\nSolution : copie les éléments un à un."
            else "";
    }

    // Comment passer d'un Json à une valeur de Gallop, ou l'inverse.
    method(string) jsonHint(from: Type, to: Type) {
        let isFrom = isJson(from);
        if (isFrom == isJson(to)) { return ""; }
        let names = match ((if (isFrom) to else from).shape) {
            Int => ["Int", "toInt"];
            Float, Double => ["Double", "toDouble"];
            Bool => ["Bool", "toBool"];
            String => ["Text", "text"];
            else => [];
        };
        if (names.length == 0) { return if (isFrom && !isError(to)) "\nSolution : utilise « fromJson<${typeName(to)}>(...) »." else ""; }
        return if (isFrom) "\nSolution : utilise « ${names[1]}() », qui vaut null si ce n'en est pas un." else "\nSolution : écris « Json.${names[0]}(...) ».";
    }

    // Type commun à plusieurs valeurs : celui, parmi leurs types, vers lequel toutes se convertissent. 1 et 2.5 ont pour
    // type commun double. Il n'y en a deux possibles que si des littéraux décimaux, qui s'adaptent, accompagnent un
    // float : c'est alors float, quels que soient leur nombre et leur ordre. Convertit les valeurs vers ce type.
    // Renvoie untypedType si le contexte doit décider : [], null, ou un Chien et un Chat qui ont une interface en commun.
    method(Type) unify(values: Value[], span: Span, what: string) {
        if (values.any(v => v.type == types.error)) { return types.error; }
        let first = values.find(v => !isPending(v.type)) ?? return types.untypedType;
        let common = commonType(values);
        if (common != null) {
            for (let v in values) { coerce(v, common); }
            return common;
        }
        if (sharedInterface(values) != null) { return types.untypedType; }
        for (let v in values) {
            if (v == first || commonType([first, v]) != null || sharedInterface([first, v]) != null) { continue; }
            error(v.span, "${what} doivent avoir le même type, et tu mélanges « ${typeName(first.type)} » et "
                + "« ${literalText(v)} ».${unrelatedHint(first.type, v.type)}");
            return types.error;
        }
        error(span, "${what} n'ont pas de type commun.");
        return types.error;
    }

    // Le type d'une valeur dans un message, ou à quoi elle ressemble s'il lui en manque un : [], [null], [[null]].
    method(string) literalText(v: Value) {
        if (v.type != types.untypedType) { return typeName(v.type); }
        let g = v.guess;
        if (g != null) { return typeName(g.replaceKnown(g.result)); }   // Option<T>
        let shared = sharedType(v);
        if (shared != null) { return typeName(shared); }
        let choices = branches(v);
        if (choices != null && choices.length > 0) { return literalText(choices[0]); }
        return match (v.kind) {
            List(elements) => if (elements.length > 0) "[${literalText(elements[0])}]" else "[]";
            Repeat(value, _) => "[${literalText(value)}]";
            Map(keys, values) => if (keys.length > 0) "[${typeName(keys[0].type)}: ${literalText(values[0])}]" else "[]";
            Unwrap(value) => literalText(value);
            else => typeName(v.type);
        };
    }

    // Le contexte doit-il encore donner son type à une telle valeur : null, [], [null], ou x => ... ?
    method(bool) isPending(type: Type) {
        return type == types.nullType || type == types.untypedType || type == types.lambdaType;
    }

    // Ce type commun, ou null s'il n'y en a pas.
    method(Type?) commonType(values: Value[]) {
        let hasNull = values.any(v => mayBeNull(v));
        let candidates: Type[] = [];
        for (let v in values) {
            let type = v.type;
            if (isPending(type)) { continue; }
            if (!candidates.contains(type)) { candidates.push(type); }
            let wider = if (hasNull) types.nullable(type) else type;
            if (!candidates.contains(wider)) { candidates.push(wider); }
        }
        if (candidates.length == 0) { return null; }
        var best: Type? = null;
        for (let c in candidates) {
            if (values.all(v => conversionCost(v, c) >= 0) && (best == null || holdsFloat(c))) { best = c; }
        }
        return best ?? typeByContent(values, commonType);
    }

    // Le type commun à ces valeurs, trouvé à partir du contenu des tableaux et des dictionnaires écrits parmi elles : int?[]
    // pour [null] et [1], car null et 1 donnent int?. `find` cherche le type commun à ce contenu.
    method(Type?) typeByContent(values: Value[], find: (Value[]) => Type?) {
        let content = Content { };
        for (let v in values) { content.add(v); }
        let element = find(content.elements);
        let value = find(content.values);
        let key = content.key;
        let found = if (key != null && value != null) types.map(value, key) else listOf(element);
        if (found == null) { return null; }
        let type = if (values.any(v => mayBeNull(v))) types.nullable(found) else found;
        return if (values.all(v => conversionCost(v, type) >= 0)) type else null;
    }

    // La première classe parente, ou interface, qui convient à toutes ces valeurs : Animal pour un Chien et un Chat, ou
    // Animal[] si elles sont rangées dans des tableaux. null s'il n'y en a pas.
    method(Type?) sharedInterface(values: Value[]) {
        let hasNull = values.any(v => mayBeNull(v));
        for (let v in values) {
            let inner = classIn(v.type) ?? continue;
            for (let i in inner.line().slice(1) + inner.allInterfaces()) {
                let wanted = replaceClass(v.type, i.type);
                let type = if (hasNull) types.nullable(wanted) else wanted;
                if (values.all(x => conversionCost(x, type) >= 0)) { return type; }
            }
        }
        return if (values.length > 0) typeByContent(values, sharedInterface) else null;
    }

    // Le type à écrire pour une valeur dont unify a laissé le type au contexte ; null si ce n'est pas à cause d'une
    // interface.
    method(Type?) sharedType(v: Value) {
        let choices = branches(v);
        if (choices != null) { return sharedOf(choices); }
        return match (v.kind) {
            List(elements) => listOf(sharedOf(elements));
            Repeat(value, _) => listOf(sharedType(value));
            Map(keys, values) => sharedMap(keys, values);
            else => null;
        };
    }

    method(Type?) sharedOf(values: Value[]) {
        let type = sharedInterface(values);
        if (type != null) { return type; }
        for (let v in values) {
            let inner = sharedType(v);
            if (inner != null) { return inner; }
        }
        return null;
    }

    method(Type?) listOf(element: Type?) { return if (element != null) types.list(element) else null; }

    method(Type?) sharedMap(keys: Value[], values: Value[]) {
        let key = commonType(keys) ?? sharedInterface(keys);
        let value = commonType(values) ?? sharedOf(values);
        return if (key != null && value != null) types.map(value, key) else null;
    }

    // Fin de message pour deux types d'objets qui n'ont rien en commun.
    method(string) unrelatedHint(first: Type, second: Type) {
        let a = underlying(first);
        let b = underlying(second);
        if (!isObject(a) || !isObject(b)) { return ""; }
        if (isInterface(a) != isInterface(b)) { return if (isInterface(a)) objectHint(b, a) else objectHint(a, b); }
        let hasInterface = isInterface(a) || a.symbol!.allInterfaces().length + b.symbol!.allInterfaces().length > 0;
        if (a.symbol!.isInFamily() || b.symbol!.isInFamily()) { return "\nPourquoi : ils n'ont ni classe parente ni interface en commun."; }
        return if (hasInterface) "\nPourquoi : ils n'ont aucune interface en commun." else "";
    }

    // Remplace la classe que contient ce type : Chien[] devient Animal[].
    method(Type) replaceClass(type: Type, by: Type) {
        return match (type.shape) {
            Nullable(base) => types.nullable(replaceClass(base, by));
            List(element) => types.list(replaceClass(element, by));
            Map(value, key) => types.map(replaceClass(value, by), key);
            else => by;
        };
    }

    // Début de message : pourquoi ces valeurs n'ont pas de type commun.
    method(string) mixedText(v: Value) {
        let names: string[] = [];
        addClasses(v, names);
        return "Je n'arrive pas à deviner le type commun à ${names.map(n => "« ${n} »").join(" et ")}.";
    }

    method addClasses(v: Value, names: string[]) {
        let inner = classIn(v.type);
        if (inner != null) {
            if (names.length < 2 && !names.contains(inner.label)) { names.push(inner.label); }
            return;
        }
        let choices = branches(v);
        let parts = choices ?? match (v.kind) {
            List(elements) => elements;
            Repeat(value, _) => [value];
            Map(keys, values) => if (commonType(keys) == null) keys else values;
            else => [];
        };
        for (let p in parts) { addClasses(p, names); }
    }

    // --- Valeurs null et affichage ---

    method(bool) checkNotNull(v: Value) { return checkNotNull(v, false); }

    // Comme checkNotNull, pour se servir d'un membre de cette valeur : « ?. » convient donc aussi.
    method(bool) checkOwner(v: Value) { return checkNotNull(v, true); }

    private method(bool) checkNotNull(v: Value, isOwner: bool) {
        if (!isNullable(v.type)) { return true; }
        error(v.span, capital(nullAdvice(v, isOwner)));
        return false;
    }

    // Cette valeur est-elle lue dans la suite d'un « ?. », comme a?.b, dont b peut être null, dans a?.b.c ?
    private method(bool) isAfterLink(v: Value) {
        return match (v.kind) {
            Local(variable) => variable.isKnown && held.length > 0;
            Field(base, _) => isAfterLink(base);
            Index(base, _) => isAfterLink(base);
            Call(receiver, _, _) => receiver != null && isAfterLink(receiver);
            else => false;
        };
    }

    // Pour une valeur T? utilisée comme un T : « x », de type « int? », est peut-être null, et que faire.
    method(string) nullAdvice(v: Value, isOwner: bool) {
        let known = localOf(v);
        let subject = "${if (known != null && !known.isParam) "« ${known.name} »" else "cette valeur"}, de type « ${typeName(v.type)} »,";
        let pronoun = if (known != null && !known.isParam) "le" else "la";
        let test = "teste-${pronoun}";
        if (v.kind is Access || isOwner && isAfterLink(v)) {
            return "${subject} est peut-être null.\nSolution : ${if (isOwner) "continue avec « ?. », ou " else ""}donne une autre valeur avec « ?? ».";
        }
        let signs = "${if (isOwner) "« ?. », " else ""}« ?? » ou « ! »";
        let variable = localOf(v);
        if (variable == null || variable.isWeak) {
            return "${subject} est peut-être null.\nSolution : ${test} en ${pronoun} nommant, « if (let x = ...) », ou utilise ${signs}.";
        }
        if (variable.writtenByLambda) {
            return "${subject} est peut-être null, et une fonction « => » change cette variable.\nSolution : ${test} en ${pronoun} nommant, « if (let x = ...) », ou "
                + "utilise ${signs}.";
        }
        return "${subject} est peut-être null.\nSolution : ${test} d'abord avec « != null », ou utilise ${signs}.";
    }

    // Complète un message quand une méthode a été nommée sans être appelée.
    method(string) callHint(v: Value) {
        let l = lambdaOf(v);
        let target = l?.target ?? return "";
        return "\nSolution : « ${target.text} » est une méthode ; pour l'appeler, écris « ${target.text}() ».";
    }

    method(bool) checkPrintable(v: Value) {
        return checkShown(v, "Je ne sais pas afficher un « ${typeName(v.type)} ».");
    }

    // Cette valeur a-t-elle un texte ? Sinon, le signale par ce message, suivi de la raison.
    method(bool) checkShown(v: Value, message: string) {
        if (!checkGuessed(v)) { return false; }
        let type = v.type;
        let base = underlying(type);
        if (!program.isSorted && hasContent(type)) { // dans une constante : ses champs ne sont pas encore connus
            program.waitingTexts.push(WrittenType { type: type, span: v.span, source: program.here.module.source });
            return true;
        }
        let m = current;
        let isThis = v.kind is This;
        if (isThis && m != null && isTextMethod(m.decl)) {
            error(v.span, "Afficher « this » ici rappellerait « toString » sans fin.\nSolution : affiche plutôt ses champs.");
            return false;
        }
        if (isPrintable(type)) { return true; }
        let hint = if (isPrintable(base)) "\nSolution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? »."
            else if (callHint(v) != "") callHint(v) else program.whyHidden(base);
        error(v.span, message + hint);
        return false;
    }

    // Transforme v en chaîne : "${v}". Une valeur déjà de type string reste telle quelle.
    method makeString(v: Value) {
        if (v.type == types.stringType || isError(v.type)) { return; }
        v.kind = ValueKind.Insert([newValue(v.span, v.type, v.kind)]);
        v.type = types.stringType;
    }
}

// La fonction x => ... écrite par cette expression, pas encore analysée ; null si c'est autre chose.
method(Lambda?) newLambda(e: Expr) {
    return match (e.kind) {
        Lambda(params, body) => Lambda { span: e.span, source: e, params: params, body: body };
        LambdaBlock(params, body) => Lambda { span: e.span, source: e, params: params, block: body };
        else => null;
    };
}

// Début du message pour une valeur qui n'est pas du type attendu. `what` : « le champ « x » », « la condition »...
method(string) notExpected(what: string, wanted: string, given: string) {
    return "Pour ${what}, j'attendais un « ${wanted} », et tu donnes un « ${given} ».";
}

private method(bool) isTested(what: string) { return what == "la condition" || what.startsWith("chaque côté de"); }

method(string) plural(count: int) { return if (count > 1) "s" else ""; }

// Cercle(rayon: double)
method(string) caseText(c: CaseSymbol) {
    if (c.fields.length == 0) { return c.name.text; }
    return "${c.name.text}(${c.fields.map(f => "${f.decl.name.text}: ${typeName(f.type)}").join(", ")})";
}

// Ce que contiennent des tableaux et des dictionnaires écrits dans le programme.
private class Content {
    let elements: Value[] = [];
    let values: Value[] = [];
    var key: Type? = null;      // le type des clés, s'il y a un dictionnaire

    method add(v: Value) {
        for (let choice in branches(v) ?? []) { add(choice); }
        match (v.kind) {
            Adapt(value) => add(value);
            List(items) => elements.pushAll(items);
            Repeat(value, _) => elements.push(value);
            Map(keys, items) => {
                if (keys.length > 0) { key ??= keys[0].type; }  // un [] devenu dictionnaire n'a pas de clé
                values.pushAll(items);
            }
            else => {}
        }
    }
}

// La classe des objets que contient une valeur de ce type : Chien pour Chien, Chien? ou Chien[].
private method(TypeSymbol?) classIn(type: Type) {
    return match (type.shape) {
        Class => type.symbol;
        Nullable(base) => classIn(base);
        List(element) => classIn(element);
        Map(value, _) => classIn(value);
        else => null;
    };
}

private method(bool) isIntegerLiteral(v: Value) { return constantOf(v) != null; }

// --- Messages des corps génériques --------------------------------------------------

// Ce qu'a donné l'analyse d'une version.
private struct Finding {
    messages: Message[];
    request: Request;
}

// Ce qu'a donné l'analyse d'un corps générique : avec un T inconnu, puis avec chaque type choisi.
class Findings {
    let names: Name[];              // T, U...
    var open: Message[] = [];
    let versions: Finding[] = [];

    // Un message qui ne dépend pas de T n'est écrit qu'une fois ; les autres disent pour quel type, et qui l'a demandé.
    // Si aucune version ne sert, ce qui pourrait dépendre de T reste sous silence.
    method report(program: Declarations) {
        let report = program.modules[0].source.report;
        if (versions.length == 0) {
            for (let g in groups(open)) { if (!names.any(n => hasWord(g[0].text, n.text))) { addAll(report, g); } }
            return;
        }
        let shown: Message[] = [];
        for (let v in versions) {
            for (let g in groups(v.messages)) {
                let first = g[0];
                if (shown.any(m => m.path == first.path && m.span == first.span)) { continue; }
                shown.push(first);
                addAll(report, g);
                if (open.any(m => m.span == first.span && m.text == first.text)) { continue; }
                Generics { program: program }.noteRequest(remaining(v.request, first));
            }
        }
    }

    // Ceux qui ont demandé cette version, sans l'endroit que montre déjà ce message : voir Calls.checkJson.
    method(Request?) remaining(request: Request, shown: Message) {
        var next: Request? = request;
        while (next != null) {
            if (next.span == shown.span && next.module.source.path == shown.path) { return next.from; }
            next = next.from;
        }
        return request;
    }

    method addAll(report: Report, messages: Message[]) { for (let m in messages) { report.add(m); } }

    // Chaque message, avec les notes qui le suivent.
    method(Message[][]) groups(messages: Message[]) {
        let found: Message[][] = [];
        for (let m in messages) {
            if (m.severity != Severity.Note) { found.push([m]); }
            else if (found.length > 0) { found.last().push(m); }
        }
        return found;
    }
}

// Ce mot figure-t-il, seul, dans ce texte ?
private method(bool) hasWord(text: string, word: string) {
    var from = 0;
    while (true) {
        let found = text.substring(from).indexOf(word) ?? return false;
        let start = from + found;
        let end = start + word.length;
        if ((start == 0 || !isInName(text[start - 1])) && (end == text.length || !isInName(text[end]))) { return true; }
        from = end;
    }
}

test "reconnaît un mot entier" {
    check(hasWord("« T[] » attendu", "T"));
    check(hasWord("T", "T"));
    check(!hasWord("Total de Type", "T"));
    check(!hasWord("", "T"));
}

// Cette méthode est-elle celle de types choisis, tous connus ?
private method(bool) isVersion(m: MethodSymbol) {
    let owner = m.owner;
    if (owner != null && owner.type.isAbstract || m.args.any(a => a.isAbstract)) { return false; }
    return m.isVersion || owner != null && owner.template != null;
}
