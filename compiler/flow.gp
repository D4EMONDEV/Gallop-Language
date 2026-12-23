// Les variables visibles, et ce que l'on sait à chaque endroit d'une méthode : quelles variables T? ne sont pas
// null, et quels champs un constructeur a déjà remplis. Seules les variables locales et les paramètres sont
// suivis : un champ peut être modifié par n'importe quel appel.
import ast;
import declarations;
import source;
import type;
import typed;

// Ce que l'on savait à un endroit.
class Snapshot {
    let nonnull: bool[];
    let assigns: int[];
    let isSet: bool[]?;         // champs, dans un constructeur
    let mayBeSet: bool[]?;
}

// Lecture d'une « var » de type T? comme si elle était un T, parce qu'un test l'a prouvé. C'est faux si une
// fonction x => ... peut la modifier entre-temps. Quand cette fonction est écrite plus haut, on le sait déjà et
// la variable reste un T?. Écrite plus bas, elle ne compte que si la lecture peut avoir lieu après sa création :
// dans une même boucle, ou dans une autre fonction. On note donc les lectures pour les revoir.
class Narrowed {
    let variable: Variable;
    let span: Span;
    let isCaptured: bool;       // lue par une fonction x => ... qui ne l'a pas déclarée
    var isSettled: bool = false; // sans danger, ou déjà signalée
}

class Flow {
    let program: Declarations;
    var owner: TypeSymbol? = null;      // type dont une méthode est en cours d'analyse
    var isConstructor: bool = false;
    var lambda: Lambda? = null;         // fonction x => ... en cours d'analyse
    var scope: Variable[] = [];         // variables visibles, de la plus ancienne à la plus récente
    var narrowed: Narrowed[] = [];

    // Dans un constructeur : champs de l'objet en construction, par indice.
    var isSet: bool[] = [];             // a reçu une valeur sur tous les chemins
    var mayBeSet: bool[] = [];          // a pu en recevoir une sur au moins un chemin
    var initTarget: Expr? = null;       // cible de l'affectation simple en cours
    var storedValue: Expr? = null;      // valeur rangée telle quelle dans le champ `storedField`
    var storedField: int = 0;

    method enter(owner: TypeSymbol?, isConstructor: bool, params: Variable[]) {
        this.owner = owner;
        this.isConstructor = isConstructor;
        lambda = null;
        scope = params.copy();
        if (isConstructor && owner != null) {
            // Un champ « var » de type T? vaut null au départ ; un « let » doit être explicite.
            isSet = owner.fields.map(f => f.decl.value != null || (f.isVar() && isNullable(f.type)));
            mayBeSet = owner.fields.map(f => false);
        }
    }

    method(bool) inConstructor() { return isConstructor && lambda == null; }

    // --- Ce que l'on sait ---

    method(Snapshot) save() {
        return Snapshot {
            nonnull: scope.map(v => v.isNonnull),
            assigns: scope.map(v => v.assignCount),
            isSet: if (inConstructor()) isSet.copy() else null,
            mayBeSet: if (inConstructor()) mayBeSet.copy() else null
        };
    }

    method restore(s: Snapshot) {
        for (var i = 0; i < s.nonnull.length && i < scope.length; i++) { scope[i].isNonnull = s.nonnull[i]; }
        let set = s.isSet;
        let maybe = s.mayBeSet;
        if (set != null && maybe != null) { // copie : le même état peut être restauré plusieurs fois
            isSet = set.copy();
            mayBeSet = maybe.copy();
        }
    }

    // Garde uniquement ce qui est vrai sur les deux chemins.
    method merge(s: Snapshot) {
        for (var i = 0; i < s.nonnull.length && i < scope.length; i++) {
            scope[i].isNonnull = scope[i].isNonnull && s.nonnull[i];
        }
        let set = s.isSet;
        let maybe = s.mayBeSet;
        if (set == null || maybe == null) { return; }
        for (var i = 0; i < set.length; i++) {
            isSet[i] = isSet[i] && set[i];
            mayBeSet[i] = mayBeSet[i] || maybe[i];
        }
    }

    // Une boucle revient à son début avec les variables que son corps a modifiées : on oublie donc d'avance ce que
    // l'on savait d'elles. Le corps n'étant pas encore analysé, la recherche se fait par nom, ce qui est prudent
    // en cas de masquage.
    method forgetAssigned(block: Block) { for (let s in block.statements) { forgetAssigned(s); } }

    method forgetAssigned(s: Stmt) {
        match (s.kind) {
            Assign(target, op, value) => {
                if (op != null) { return; }
                match (target.kind) {
                    Variable(name) => { for (let v in scope) { if (v.name == name) { v.isNonnull = false; } } }
                    else => {}
                }
            }
            Nested(block) => forgetAssigned(block);
            If(condition, body, otherwise) => {
                forgetAssigned(body);
                if (otherwise != null) { forgetAssigned(otherwise); }
            }
            While(condition, body) => forgetAssigned(body);
            For(first, condition, step, body) => {
                if (first != null) { forgetAssigned(first); }
                if (step != null) { forgetAssigned(step); }
                forgetAssigned(body);
            }
            ForEach(name, second, values, body) => forgetAssigned(body);
            Match(choice) => {
                for (let arm in choice.arms) {
                    let body = arm.body;
                    if (body != null) { forgetAssigned(body); }
                }
            }
            Let, Evaluate, Return, Break, Continue => {}
        }
    }

    method forgetAssignedSince(s: Snapshot) {
        for (var i = 0; i < s.assigns.length; i++) {
            if (scope[i].assignCount != s.assigns[i]) { scope[i].isNonnull = false; }
        }
    }

    // Applique ce que l'on apprend quand la condition vaut `truth`.
    method assume(condition: Value, truth: bool) {
        match (condition.kind) {
            Unary(op, operand) => { if (op == Op.Not) { assume(operand, !truth); } }
            Binary(op, left, right) => {
                if (op == (if (truth) Op.And else Op.Or)) {
                    assume(left, truth);
                    assume(right, truth);
                } else if (op == (if (truth) Op.NotEqual else Op.Equal)) {
                    if (isNullLiteral(right)) { assumeNonnull(left); }
                    else if (isNullLiteral(left)) { assumeNonnull(right); }
                }
            }
            else => {}
        }
    }

    method assumeNonnull(v: Value) {
        match (v.kind) {
            Convert(value) => assumeNonnull(value);
            Adapt(value) => assumeNonnull(value);
            Local(variable) => { if (isNullable(variable.type) && !variable.isWeak) { variable.isNonnull = true; } }
            else => {}
        }
    }

    // --- Lectures d'une variable T? comme un T ---

    // Cette variable est lue pour elle-même, sans supposer qu'elle n'est pas null.
    method widen(v: Value) {
        let variable = localOf(v);
        if (variable == null || !variable.isVar || v.type == variable.type) { return; }
        v.type = variable.type;
        for (var i = narrowed.length - 1; i >= 0; i--) {
            if (narrowed[i].variable == variable && narrowed[i].span.start == v.span.start) {
                narrowed[i].isSettled = true;
                return;
            }
        }
    }

    method checkNarrowed(n: Narrowed) {
        if (n.isSettled || !n.variable.writtenByLambda) { return; }
        program.error(n.span, "cette valeur de type « ${typeName(n.variable.type)} » peut redevenir null : une "
            + "fonction « => » écrite plus loin la modifie ; copiez-la dans une variable « let » pour la tester, ou "
            + "utilisez « ! »");
        n.isSettled = true;
    }

    // À la fin d'une boucle : lectures faites depuis `first`, des `visible` variables déclarées avant elle.
    method checkNarrowedInLoop(first: int, visible: int) {
        for (var i = first; i < narrowed.length; i++) {
            for (var j = 0; j < visible; j++) {
                if (scope[j] == narrowed[i].variable) { checkNarrowed(narrowed[i]); }
            }
        }
    }

    method checkNarrowedCaptures() { // à la fin d'une méthode
        for (let n in narrowed) { if (n.isCaptured) { checkNarrowed(n); } }
        narrowed = [];
    }

    // --- Variables ---

    method(Variable?) find(name: string) {
        for (var i = scope.length - 1; i >= 0; i--) { if (scope[i].name == name) { return scope[i]; } }
        return null;
    }

    // `start` : début de la portée où deux variables ne peuvent pas porter le même nom.
    method(Variable) add(name: Name, type: Type, start: int) {
        for (var i = start; i < scope.length; i++) {
            if (scope[i].name == name.text) {
                program.error(name.span, "« ${name.text} » est déjà déclarée dans ce bloc");
                program.here.module.source.note(scope[i].span, "première déclaration ici");
            }
        }
        let variable = Variable { name: name.text, span: name.span, type: type, owner: lambda };
        scope.push(variable);
        return variable;
    }

    method close(start: int) { while (scope.length > start) { scope.pop(); } }

    // Une fonction x => ... qui utilise une variable extérieure doit la garder. Celles qui l'entourent aussi, pour
    // pouvoir la lui donner.
    method use(variable: Variable) {
        var f = lambda;
        while (f != null && f != variable.owner) {
            if (!f.captures.contains(variable)) { f.captures.push(variable); }
            if (variable.isVar) { variable.isShared = true; }
            f = f.outer;
        }
    }

    method(Value) read(variable: Variable, span: Span) {
        use(variable);
        return newValue(span, variable.type, ValueKind.Local(variable));
    }

    // Note les variables visibles là où une fonction x => ... est écrite.
    method remember(l: Lambda) {
        l.outer = lambda;
        l.scope = scope.copy();
        l.nonnull = scope.map(v => v.isNonnull && !v.isVar); // une « var » aura pu changer avant l'appel
    }

    // --- Initialisation des champs dans un constructeur ---
    // Tant que tous les champs n'ont pas de valeur, l'objet est incomplet : on peut seulement affecter ses champs et
    // relire ceux qui sont prêts. « this » ne peut donc pas s'échapper, et aucun autre code ne voit un champ non
    // initialisé.

    method(string?) missingFields() { // null si l'objet est complet
        let names: string[] = [];
        for (let f in owner!.fields) { if (!isSet[f.index]) { names.push(f.decl.name.text); } }
        return if (names.length > 0) names.join(", ") else null;
    }

    method checkComplete(span: Span) {
        let missing = if (inConstructor()) missingFields() else null;
        if (missing != null) {
            program.error(span, "l'objet n'est pas encore complet ; donnez d'abord une valeur à : ${missing}");
        }
    }

    // Une fonction x => ... qui utilise « this » garde l'objet : il doit déjà être complet.
    method useThis(span: Span) {
        var f = lambda;
        if (f == null) { return; }
        while (f != null) {
            f.usesThis = true;
            f = f.outer;
        }
        let missing = if (isConstructor) missingFields() else null;
        if (missing != null) {
            program.error(span, "l'objet n'est pas encore complet et une fonction « => » l'utilise ; donnez d'abord "
                + "une valeur à : ${missing}");
        }
    }

    // `source` : l'expression qui lit ce champ de « this ».
    method checkFieldRead(source: Expr?, field: FieldSymbol, span: Span) {
        if (!inConstructor() || (source != null && source == initTarget) || isSet[field.index]) { return; }
        program.error(span, "le champ « ${field.decl.name.text} » est lu avant d'avoir reçu une valeur");
    }
}

method(bool) isNullLiteral(v: Value) { return match (v.kind) { Null => true; else => false; }; }

// La variable lue par cette expression, ou null.
method(Variable?) localOf(v: Value) { return match (v.kind) { Local(variable) => variable; else => null; }; }
