// Cherche les appels d'où peut sortir une erreur : ce sont les seuls après lesquels le programme en cherche une. Un
// programme qui n'en lance aucune n'a donc rien à vérifier.
//
// Chaque méthode a un Risk, qui note celles qui l'appellent. Le risque part des « throw » et remonte vers elles, sauf si un
// « catch (e) » attrape tout en chemin.
import declarations;
import type;
import typed;

class RiskFinder {
    let typed: TypedProgram;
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

    // --- Instructions ---

    method visit(block: TypedBlock) { for (let s in block.statements) { visit(s); } }
    method visit(s: TypedStmt?) { if (s != null) { visit(s); } }
    method visit(v: Value?) { if (v != null) { visit(v); } }
    method visitAll(values: Value[]) { for (let v in values) { visit(v); } }

    method visit(s: TypedStmt) {
        match (s.kind) {
            Let(_, value) => visit(value);
            Assign(target, _, value) => { visit(target); visit(value); }
            Evaluate(value) => visit(value);
            Nested(block) => visit(block);
            If(condition, body, otherwise) => { visit(condition); visit(body); visit(otherwise); }
            While(condition, body) => { visit(condition); visit(body); }
            For(first, condition, step, body) => { visit(first); visit(condition); visit(step); visit(body); }
            ForEach(_, _, values, body) => { visit(values); visit(body); }
            ForRange(_, range, body) => { visit(range); visit(body); }
            Match(choice) => visit(choice);
            Return(value) => visit(value);
            Give(value) => visit(value);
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
            Invalid, Break, Continue => {}
        }
    }

    method visit(range: TypedRange) { visit(range.first); visit(range.last); visit(range.step); }

    method visit(choice: TypedChoice) {
        visit(choice.value);
        for (let arm in choice.arms) { visit(arm.body); visit(arm.value); }
    }

    // --- Valeurs ---

    method visit(v: Value) {
        match (v.kind) {
            Field(base, _) => visit(base);
            Length(base) => visit(base);
            Access(_, value, result) => { visit(value); visit(result); }
            Call(receiver, target, args) => {
                visit(receiver);
                visitAll(args);
                use(target.risk);
            }
            Builtin(receiver, _, args) => {
                visit(receiver);
                for (let a in args) {
                    match (a.kind) {
                        Lambda(l) => { visit(l.boundValue); visit(l.value); } // appelée sur place : voir c_builtins.gp
                        else => visit(a);
                    }
                }
            }
            Random(range) => { if (range != null) { visit(range); } }
            Apply(callee, args) => {
                visit(callee);
                visitAll(args);
                use(applied);
            }
            Insert(parts) => {
                visitAll(parts);
                if (parts.any(p => runsText(p.type, []))) { use(texts); }
            }
            List(elements) => visitAll(elements);
            Repeat(value, count) => { visit(value); visit(count); }
            Map(keys, values) => { visitAll(keys); visitAll(values); }
            Index(base, index) => { visit(base); visit(index); }
            Object(symbol, fields) => {
                for (let g in fields) { visit(g.value); }
                for (let f in symbol.fields) { use(f.risk); }
            }
            With(base, fields, _) => { visit(base); for (let g in fields) { visit(g.value); } }
            Let(_, value) => visit(value);
            Is(value, _) => visit(value);
            Case(_, args) => visitAll(args);
            Match(choice) => visit(choice);
            If(condition, values) => { visit(condition); visitAll(values); }
            Otherwise(_, value, values) => { visit(value); visitAll(values); }
            OrLeave(_, value, _, exit) => { visit(value); visit(exit); }
            Lambda(l) => visit(l);
            Unary(_, operand) => visit(operand);
            Binary(_, left, right) => { visit(left); visit(right); }
            Unwrap(operand) => visit(operand);
            Convert(value) => visit(value);
            Adapt(value) => visit(value);
            Invalid, Integer, Decimal, Boolean, Character, Text, Null, This, Super, Local, Constant, Static => {}
        }
    }

    // Une fonction rangée dans une valeur sera appelée ailleurs, on ne sait pas où.
    method visit(l: Lambda) {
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
