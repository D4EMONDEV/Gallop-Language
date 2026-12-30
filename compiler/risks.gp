// Cherche les appels d'où peut sortir une erreur : ce sont les seuls après lesquels le programme en cherche une. Un
// programme qui n'en lance aucune n'a donc rien à vérifier.
//
// Chaque méthode a un Risk, qui note celles qui l'appellent. Le risque part des « throw » et remonte vers elles, sauf si un
// « catch (e) » attrape tout en chemin.
import ast;
import declarations;
import type;
import typed;
import walker;

class RiskFinder extends Walker {
    let typed: TypedProgram;
    let finders: MethodSymbol[Extern];      // celles qui donnent l'adresse des fonctions d'un bloc « extern »
    let hasTasks: bool;             // l'arrêt d'une tâche en sort comme une erreur, et aucun « catch » ne l'attrape
    let applied: Risk = Risk { };   // de n'importe quelle fonction rangée dans une valeur
    let texts: Risk = Risk { };     // de n'importe quel « toString »
    let known: Risk[] = [];         // ceux que quelqu'un utilise
    let real: Risk[] = [];          // ceux dont une erreur sort, et dont on n'a pas encore prévenu ceux qui s'en servent
    var current: Risk = Risk { };   // du code que l'on lit
    var isCaught: bool = false;     // un « catch (e) » l'entoure

    method run() {
        let classes = typed.types.map(t => t.symbol).filter(s => s.isClass());
        for (let t in typed.types) {
            let s = t.symbol;
            for (let f in s.fields) {
                current = f.risk;
                visit(t.defaults[f.index]);
            }
            for (let m in t.constructors) {
                visit(m);
                for (let f in s.fields) { use(f.risk); }
            }
            for (let m in s.constructors.filter(m => m.isReceived())) {
                current = m.risk;
                use(sourceOf(m).risk);
                for (let f in s.fields) { use(f.risk); }
            }
            for (let m in t.methods) { visit(m); }
            if (s.isInterface() || s.hasHeirs) { visitImplementations(s, classes); }
        }
        for (let m in typed.methods) { visit(m); }
        for (let m in typed.tests) { visit(m); }
        for (let m in typed.foreign) {
            let finder = finders[m.decl.header!] ?? continue;
            current = m.risk;
            use(finder.risk);
        }
        for (let m in typed.foreign) { if (m.module.isLibrary && m.name().startsWith("gp_try_")) { mark(m.risk); } }
        while (real.length > 0) {
            for (let user in real.pop().users) { mark(user); }
        }
        for (let r in known) { r.users = []; } // une méthode peut s'appeler elle-même
    }

    method mark(risk: Risk) {
        if (risk.isReal) { return; }
        risk.isReal = true;
        real.push(risk);
    }

    // Le code que l'on lit se sert de cela.
    method use(risk: Risk) {
        if (isCaught) { return; }
        if (risk.users.length == 0) { known.push(risk); }
        risk.users.push(current);
    }

    // Appeler une méthode d'une interface ou d'une classe parente, c'est appeler celle de l'une de ces classes.
    method visitImplementations(s: TypeSymbol, classes: TypeSymbol[]) {
        for (let m in s.methods.filter(m => isChosenLater(m))) {
            current = m.risk;
            for (let c in classes.filter(c => c != s && c.isKindOf(s))) { use(implementationOf(c, m)!.risk); }
        }
    }

    method visit(m: TypedMethod) {
        current = m.symbol.risk;
        visit(m.body);
        if (isTextMethod(m.symbol.decl)) {
            current = texts;
            use(m.symbol.risk);
        }
        current = m.symbol.risk;
    }

    // Ce qui peut lancer une erreur ou l'attraper ; le reste, Walker le parcourt.

    override method visit(s: TypedStmt) {
        match (s.kind) {
            Super(target, args) => { visitAll(args); use(target.risk); }
            Throw(value) => {
                visit(value);
                if (!isCaught) { mark(current); }
            }
            Try(body, handlers, last) => {
                let outer = isCaught;
                isCaught = outer || !hasTasks && handlers.any(h => isAnyException(h.variable.type));
                visit(body);
                isCaught = outer;
                for (let h in handlers) { visit(h.body); }
                if (last != null) { visit(last); }
            }
            else => super.visit(s);
        }
    }

    override method visit(v: Value) {
        match (v.kind) {
            Builtin(receiver, _, args) => {
                visit(receiver);
                for (let a in args) {
                    match (a.kind) {
                        Lambda(l) => { visit(l.boundValue); visit(l.value); } // appelée sur place : voir c_builtins.gp
                        else => visit(a);
                    }
                }
            }
            else => super.visit(v);
        }
        match (v.kind) {
            Call(_, target, _) => use(target.risk);
            Apply => use(applied);
            Insert(parts) => { if (parts.any(p => runsText(p.type, []))) { use(texts); } }
            Object(symbol, _) => { for (let f in symbol.fields) { use(f.risk); } }
            else => {}
        }
    }

    // Une fonction rangée dans une valeur sera appelée ailleurs, on ne sait pas où.
    override method visit(l: Lambda) {
        visit(l.boundValue);
        let outer = current;
        let wasCaught = isCaught;
        current = applied;
        isCaught = false;
        visit(l.value);
        let block = l.statements;
        if (block != null) { visit(block); }
        current = outer;
        isCaught = wasCaught;
    }
}
