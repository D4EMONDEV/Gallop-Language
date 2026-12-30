// Ce qui est permis, mais ne fait sûrement pas ce que l'on croit : une division entière rangée dans un décimal, une condition toujours vraie, un
// élément retiré du tableau que l'on parcourt. Le programme se construit quand même. Contrairement aux conseils de advice.gp, « gallop run » en
// parle aussi : c'est en essayant son programme que l'on se demande d'où vient un résultat faux.
import ast;
import conversions;
import declarations;
import modules;
import project;
import source;
import type;
import typed;
import walker;

method doubt(program: Declarations, typed: TypedProgram) { DoubtFinder { home: program.modules[0].home, module: program.modules[0] }.run(typed); }

// Y a-t-il dans cette valeur un calcul qui peut dépasser ce que contient un int ?
private method(bool) hasWork(v: Value) { let finder = WorkFinder { }; finder.visit(v); return finder.isFound; }
private class WorkFinder extends Walker {
    var isFound: bool = false;
    override method visit(v: Value) {
        let isWork = match (v.kind) {
            Binary(op, _, _) => op is Add or Subtract or Multiply or Divide;
            Unary(op, _) => op == Op.Negate;
            Builtin(_, name, _) => name is "abs" or "pow" or "sum";
            else => false;
        };
        if (isWork && isInt(v.type)) { isFound = true; }
        super.visit(v);
    }
}

class DoubtFinder extends Walker {
    let home: Package;
    var module: Module;
    let loops: Loop[] = [];             // celles où l'on est, de la première à la dernière
    let settled: Value[] = [];

    method run(typed: TypedProgram) {
        for (let c in typed.constants) { if (enter(c.module)) { visit(c.value); } }
        for (let t in typed.types) {
            if (!enter(t.symbol.module)) { continue; }
            for (let d in t.defaults) { visit(d); }
            for (let m in t.constructors) { visit(m.body); }
            for (let m in t.methods) { visit(m.body); }
        }
        for (let m in typed.methods) { if (enter(m.symbol.module)) { visit(m.body); } }
        for (let m in typed.tests) { if (enter(m.symbol.module)) { visit(m.body); } }
    }

    // Un paquet reçoit ses avertissements chez lui.
    private method(bool) enter(m: Module) {
        module = m;
        return !m.isLibrary && m.home == home;
    }

    private method warn(span: Span, text: string) { module.source.warning(span, text); }
    private method(string) written(v: Value) { return module.source.text.substring(v.span.start, v.span.end()); }

    // --- Instructions ---

    override method visit(s: TypedStmt) {
        match (s.kind) {
            Let(_, value) => { if (value != null) { checkDivision(value); } }
            Return(value) => { if (value != null) { checkDivision(value); } }
            Assign(target, op, value) => {
                if (op == null) { checkDivision(value); }
                if (op == null && sameThing(target, value)) { warn(s.span, "Cette ligne ne change rien : « ${written(target)} » y reçoit sa propre valeur."); }
            }
            If(condition, _, _) => checkSame(condition);
            While(condition, _) => checkSame(condition);
            For, ForEach, ForRange => {
                let outer = isLeaving;
                isLeaving = false;
                let count = loops.length;
                match (s.kind) {
                    ForRange(variable, range, _) => { if (range.isExclusive && range.step == null && range.last.kind is Length(list)) { loops.push(Loop { list: list, place: variable }); } }
                    ForEach(_, _, list, _) => loops.push(Loop { list: list, place: null });
                    else => {}
                }
                super.visit(s);
                while (loops.length > count) { loops.pop(); }
                isLeaving = outer;
                return;
            }
            else => {}
        }
        super.visit(s);
    }

    override method visit(block: TypedBlock) {
        let outer = isLeaving;
        if (block.statements.length > 0 && block.statements.last().kind is Break or Return or Throw) { isLeaving = true; }
        let known = refilled.length;
        for (let s in block.statements) {
            if (s.kind is Evaluate(value) && value.kind is Builtin(receiver, name, _) && name == "insert" && receiver != null) { refilled.push(receiver); }
        }
        super.visit(block);
        while (refilled.length > known) { refilled.pop(); }
        isLeaving = outer;
    }
    private let refilled: Value[] = [];     // les tableaux où ce bloc remet un élément : le premier passe devant, et rien n'est sauté
    private var isLeaving: bool = false;    // la boucle s'arrête à la fin de ce bloc, ou de l'un de ceux qui l'entourent

    // --- Valeurs ---

    override method visit(v: Value) {
        match (v.kind) {
            Adapt(value) => {
                if (isFloating(v.type) && value.kind is Binary(op, a, b) && op == Op.Divide && a.kind is Integer && b.kind is Integer) { tellDivision(value, a, b); }
            }
            Binary(op, left, right) => checkBinary(v, op, left, right);
            If(condition, _) => checkSame(condition);
            Builtin(receiver, name, args) => {
                if (name == "removeAt" && receiver != null) { checkRemoved(v, receiver, args[0]); }
                if (name == WRAP && receiver == null && !hasWork(args[0])) {
                    warn(v.span, "« wrap » ne sert à rien ici : il n'y a aucun calcul entre ses parenthèses.\nPourquoi : il ne change que les calculs écrits à cet endroit, "
                        + "pas ceux des méthodes appelées.");
                }
            }
            else => {}
        }
        super.visit(v);
    }

    private method checkBinary(v: Value, op: Op, left: Value, right: Value) {
        match (op) {
            Divide => {
                if (isWhole(v.type) && left.kind is Integer(a) && right.kind is Integer(b) && b != 0 && a / b == 0) { tellDivision(v, left, right); }
            }
            Multiply => {
                if (left.kind is Binary(inner, a, b) && inner == Op.Divide && isWhole(left.type) && right.kind is Integer(n) && n == 100 && !(b.kind is Integer)) {
                    warn(left.span, "« ${written(left)} » est une division entre deux int : elle oublie tout ce qui est après la virgule, avant de multiplier.\n"
                        + "Solution : multiplie d'abord, « ${written(right)} * ${written(a)} / ${written(b)} ».");
                }
            }
            And, Or => {
                checkSame(left);
                checkSame(right);
                if (settled.contains(v)) { return; }        // une partie d'une condition que l'on a déjà lue en entier
                checkTogether(v, op, testsIn(v, op));
            }
            else => {}
        }
    }

    // « return somme / n » dans une méthode qui donne un décimal. Au milieu d'un calcul, ou donnée à une méthode qui dessine, une division
    // entière est souvent voulue : la ligne d'une grille, le milieu d'une fenêtre.
    private method checkDivision(v: Value) {
        match (v.kind) {
            If(_, values) => { for (let one in values) { checkDivision(one); } }
            Adapt(value) => { if (isFloating(v.type) && value.kind is Binary(op, left, right) && op == Op.Divide) { tellDivision(value, left, right); } }
            else => {}
        }
    }

    private method tellDivision(v: Value, left: Value, right: Value) {
        if (literalOf(left).kind is Integer(a) && literalOf(right).kind is Integer(b) && (b == 0 || a % b == 0)) { return; }     // 800 / 2 tombe juste
        let better = if (left.kind is Integer) "${written(left)}.0 / ${written(right)}" else "double(${written(left)}) / ${written(right)}";
        warn(v.span, "Cette division entre deux int oublie ce qui est après la virgule.\nSolution : écris « ${better} ».");
    }

    // --- Conditions ---

    private method checkSame(v: Value) {
        if (v.kind is Binary(op, left, right) && op is Equal or NotEqual or Less or LessEqual or Greater or GreaterEqual && sameThing(left, right) && !isFloating(left.type)) {
            warn(v.span, "Cette comparaison est toujours ${if (op is Equal or LessEqual or GreaterEqual) "vraie" else "fausse"}.\nPourquoi : il y a la même chose des deux côtés.");
        }
    }

    // Les tests que réunissent les « && », ou les « || », de cette condition.
    private method(Value[]) testsIn(v: Value, op: Op) {
        if (v.kind is Binary(o, left, right) && o == op) {
            settled.push(v);
            return testsIn(left, op) + testsIn(right, op);
        }
        return [v];
    }

    private method checkTogether(v: Value, op: Op, tests: Value[]) {
        let isOr = op == Op.Or;
        for (let i in 0..<tests.length) {
            for (let j in i + 1..<tests.length) {
                if (!isDecided(tests[i], tests[j], isOr)) { continue; }
                warn(v.span, if (isOr) "Cette condition est toujours vraie : « ${written(tests[i])} » ou « ${written(tests[j])} », l'un des deux l'est forcément.\nSolution : pour qu'ils le soient tous les deux, écris « && »."
                    else "Cette condition est toujours fausse : « ${written(tests[i])} » et « ${written(tests[j])} » ne sont jamais vrais ensemble.\nSolution : pour que l'un des deux suffise, écris « || ».");
                return;
            }
        }
    }

    // Avec « || », l'un des deux est-il toujours vrai ? Avec « && », l'un des deux est-il toujours faux ?
    private method(bool) isDecided(a: Value, b: Value, isOr: bool) {
        if (a.kind is Binary(first, x, one) && b.kind is Binary(second, y, two)) {
            if (!sameThing(x, y)) { return false; }
            if (first == second && first == (if (isOr) Op.NotEqual else Op.Equal)) { return isFixed(one) && isFixed(two) && !sameConstant(one, two); }
            let from = numberIn(one) ?? return false;
            let to = numberIn(two) ?? return false;
            // Pour « || », ce que les deux laissent de côté : x > 0 || x < 10 est faux si x <= 0 && x >= 10.
            let f = if (isOr) opposite(first) else first;
            let s = if (isOr) opposite(second) else second;
            let isStrict = f is Less or Greater || s is Less or Greater;
            let isTight = isWhole(x.type) && f is Less or Greater && s is Less or Greater;      // aucun entier entre 3 et 4
            if (f is Less or LessEqual && s is Greater or GreaterEqual) { return to > from || to == from && isStrict || isTight && to + 1 >= from; }
            if (f is Greater or GreaterEqual && s is Less or LessEqual) { return from > to || to == from && isStrict || isTight && from + 1 >= to; }
        }
        return false;
    }

    private method(Op) opposite(op: Op) {
        return match (op) { Less => Op.GreaterEqual; LessEqual => Op.Greater; Greater => Op.LessEqual; GreaterEqual => Op.Less; else => op; };
    }

    private method(bool) isFixed(v: Value) { return bareOf(v).kind is Integer or Character or Boolean or Text or Case; }
    private method(double?) numberIn(v: Value) {
        return match (bareOf(v).kind) { Integer(n) => double(n); Decimal(n) => n; Character(n) => double(n); else => null; };
    }

    // --- Un tableau que l'on parcourt ---

    private method checkRemoved(v: Value, list: Value, place: Value) {
        if (isLeaving || refilled.any(r => sameThing(r, list))) { return; }
        for (let l in loops) {
            if (!sameThing(l.list, list)) { continue; }
            let known = l.place;
            if (known != null && !(place.kind is Local(p) && p == known)) { continue; }
            let name = written(list);
            warn(v.span, "Retirer un élément de « ${name} » pendant qu'on le parcourt fait sauter le suivant.\nSolution : pars de la fin, "
                + "« for (let i in ${name}.length - 1..0 by -1) », ou garde les autres avec « ${name}.filter(...) ».");
        }
    }

    private method(bool) isWhole(t: Type) { return t.shape is Int; }
    private method(bool) isFloating(t: Type) { return t.shape is Double or Float; }

    // Deux façons d'écrire la même variable, le même champ ou la même case, sans rien appeler.
    private method(bool) sameThing(a: Value, b: Value) {
        return match (a.kind) {
            Local(x) => b.kind is Local(y) && x == y;
            This => b.kind is This;
            Static(x) => b.kind is Static(y) && x == y;
            Field(x, f) => b.kind is Field(y, g) && f == g && sameThing(x, y);
            Length(x) => b.kind is Length(y) && sameThing(x, y);
            Unwrap(x) => b.kind is Unwrap(y) && sameThing(x, y);
            Index(x, i) => b.kind is Index(y, j) && sameThing(x, y) && (sameThing(i, j) || isFixed(i) && isFixed(j) && sameConstant(i, j));
            else => false;
        };
    }
}

private struct Loop {
    list: Value;
    place: Variable?;       // celle qui compte les places, avec 0..<t.length
}
