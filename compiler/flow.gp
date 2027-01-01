// Les variables visibles, et ce que l'on sait à chaque endroit d'une méthode : quelles variables T? ne sont pas
// null, et quels champs un constructeur a déjà remplis. Seules les variables locales et les paramètres sont
// suivis : un champ peut être modifié par n'importe quel appel.
import ast;
import conversions;
import declarations;
import source;
import type;
import typed;

// Ce que l'on savait à un endroit.
class Snapshot {
    let nonnull: bool[];
    let assigns: int[];
    let first: int;             // le nombre de champs déjà affectés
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
    var self: Type? = null;             // celui de « this » : le même, ou string, int[]... pour une méthode qu'on y ajoute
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
    let setFields: int[] = [];          // tous les champs affectés jusqu'ici, sur n'importe quel chemin
    var needsSuper: bool = false;       // il n'a pas encore appelé le constructeur de la classe parente

    method enter(owner: TypeSymbol?, isConstructor: bool, params: Variable[]) {
        this.owner = owner;
        self = owner?.type;
        this.isConstructor = isConstructor;
        lambda = null;
        scope = params.copy();
        needsSuper = isConstructor && owner != null && owner.needsSuper();
        if (isConstructor && owner != null) {
            // Un champ « var » de type T? vaut null au départ ; un « let » doit être explicite.
            isSet = owner.fields.map(f => !isFromParent(f) && (f.decl.value != null || f.isVar() && isNullable(f.type)));
            mayBeSet = owner.fields.map(f => false);
        }
    }

    method(bool) inConstructor() { return isConstructor && lambda == null; }

    // --- Ce que l'on sait ---

    method(Snapshot) save() {
        return Snapshot {
            nonnull: scope.map(v => v.isNonnull),
            assigns: scope.map(v => v.assignCount),
            first: setFields.length,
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
        for (let i in 0..<set.length) {
            isSet[i] = isSet[i] && set[i];
            mayBeSet[i] = mayBeSet[i] || maybe[i];
        }
    }

    // Une boucle revient à son début avec les variables que son corps a modifiées : on oublie donc d'avance ce que
    // l'on savait d'elles. Le corps n'étant pas encore analysé, la recherche se fait par nom, ce qui est prudent
    // en cas de masquage.
    method forgetAssigned(block: Block) { for (let s in block.statements) { forgetAssigned(s); } }

    method forgetAssigned(s: Stmt) {
        for (let block in s.inner) { forgetAssigned(block); }
        match (s.kind) {
            Assign(target, op, value) => {
                if (op != null) { return; }
                if (target.kind is Variable(name)) { for (let v in scope) { if (v.name == name) { v.isNonnull = false; } } }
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
            ForRange(name, range, body) => forgetAssigned(body);
            Match(choice) => {
                for (let arm in choice.arms) {
                    let body = arm.body;
                    if (body != null) { forgetAssigned(body); }
                }
            }
            Try(body, handlers, last) => {
                forgetAssigned(body);
                for (let h in handlers) { forgetAssigned(h.body); }
                if (last != null) { forgetAssigned(last); }
            }
            Let, Evaluate, Return, Give, Break, Continue, Throw => {}
        }
    }

    method forgetAssignedSince(s: Snapshot) {
        for (var i = 0; i < s.assigns.length && i < scope.length; i++) {
            if (scope[i].assignCount != s.assigns[i]) { scope[i].isNonnull = false; }
        }
    }

    // Une erreur a pu interrompre n'importe où ce qui suivait `s`, ou cette partie d'une expression n'a peut-être pas été calculée : on ne
    // sait plus rien de ce qui y est affecté.
    method interrupt(s: Snapshot) {
        restore(s);
        forgetAssignedSince(s);
        for (let i in s.first..<setFields.length) { mayBeSet[setFields[i]] = true; }
    }

    // Ajoute à ce que l'on sait les effets d'un bloc « finally » analysé à part, de `start` à `end`.
    method apply(start: Snapshot, end: Snapshot) {
        for (let i, count in end.assigns) { if (start.assigns[i] != count) { scope[i].isNonnull = end.nonnull[i]; } }
        let set = end.isSet;
        let maybe = end.mayBeSet;
        if (set == null || maybe == null) { return; }
        for (let i in 0..<set.length) {
            isSet[i] = isSet[i] || set[i];
            mayBeSet[i] = mayBeSet[i] || maybe[i];
        }
    }

    // Applique ce que l'on apprend quand la condition vaut `truth`.
    method assume(condition: Value, truth: bool) { learn(condition, truth, condition.span.end()); }

    // `end` : la fin de toute la condition. Le bloc d'un cas a pu y changer, plus loin, la variable que l'on vient de tester.
    private method learn(condition: Value, truth: bool, end: int) {
        match (condition.kind) {
            Unary(op, operand) => { if (op == Op.Not) { learn(operand, !truth, end); } }
            Binary(op, left, right) => {
                if (op == (if (truth) Op.And else Op.Or) || op == (if (truth) Op.BitAnd else Op.BitOr)) {
                    learn(left, truth, end);
                    learn(right, truth, end);
                } else if (op == (if (truth) Op.NotEqual else Op.Equal)) {
                    if (isNullLiteral(right)) { assumeNonnull(left, end); }
                    else if (isNullLiteral(left)) { assumeNonnull(right, end); }
                } else if (op == (if (truth) Op.Equal else Op.NotEqual)) {      // x == 3 : x n'est donc pas null
                    if (!mayBeNull(bareOf(right))) { assumeNonnull(left, end); }
                    if (!mayBeNull(bareOf(left))) { assumeNonnull(right, end); }
                }
            }
            Let(_, value) => { if (truth) { assumeNonnull(value, end); } }
            Is(value, pattern) => {     // aucun autre motif que null ne reconnaît null
                if (truth != takesNull(pattern)) { assumeNonnull(value, end); }
            }
            else => {}
        }
    }

    method assumeNonnull(v: Value) { assumeNonnull(v, v.span.end()); }
    private method assumeNonnull(v: Value, end: int) {
        match (v.kind) {
            Convert(value) => assumeNonnull(value, end);
            Adapt(value) => assumeNonnull(value, end);
            Access(_, value, _) => assumeNonnull(value, end);        // si a?.b n'est pas null, a non plus
            Local(variable) => {
                if (variable.midway.any(at => at > v.span.start && at < end)) { return; }
                if (isNullable(variable.type) && !variable.isWeak) { variable.isNonnull = true; }
            }
            else => {}
        }
    }

    // Après « let x = nom ?? return; », ou « nom ?? return; » seul, `nom` n'est pas null.
    method assumeStayed(v: Value) { if (bareOf(v).kind is OrLeave(_, value, _, _)) { assumeNonnull(value); } }

    // --- Lectures d'une variable T? comme un T ---

    // Cette variable est lue pour elle-même, sans supposer qu'elle n'est pas null.
    method widen(v: Value) {
        let variable = localOf(v);
        if (variable == null || !variable.isVar || v.type == variable.type) { return; }
        v.type = variable.type;
        for (let i in narrowed.length - 1..0 by -1) {
            if (narrowed[i].variable == variable && narrowed[i].span.start == v.span.start) {
                narrowed[i].isSettled = true;
                return;
            }
        }
    }

    method checkNarrowed(n: Narrowed) {
        if (n.isSettled || !n.variable.writtenByLambda) { return; }
        program.error(n.span, "Cette valeur de type « ${typeName(n.variable.type)} » peut redevenir null.\nPourquoi : une "
            + "fonction « => » écrite plus loin la change.\nSolution : teste-la en la nommant, « if (let x = ...) », ou utilise « ! ».");
        n.isSettled = true;
    }

    // À la fin d'une boucle : lectures faites depuis `first`, des `visible` variables déclarées avant elle.
    method checkNarrowedInLoop(first: int, visible: int) {
        for (let i in first..<narrowed.length) {
            for (let j in 0..<visible) {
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
        for (let i in scope.length - 1..0 by -1) { if (scope[i].name == name) { return scope[i]; } }
        return null;
    }

    // `start` : début de la portée où deux variables ne peuvent pas porter le même nom.
    method(Variable) add(name: Name, type: Type, start: int) {
        for (let i in start..<scope.length) {
            if (scope[i].name == name.text) {
                program.error(name.span, "« ${name.text} » est déjà déclaré dans ce bloc.\nSolution : choisis un autre nom.");
                program.here.module.source.note(scope[i].span, "La première est ici");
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

    // Ce que déclare `owner`, ou la méthode elle-même, n'est-il ici qu'une copie, car une tâche les sépare ?
    method(bool) isCopied(owner: Lambda?) {
        var f = lambda;
        while (f != null && f != owner) {
            if (f.isTask) { return true; }
            f = f.outer;
        }
        return false;
    }

    method(Value) read(variable: Variable, span: Span) {
        use(variable);
        if (let known = variable.use) { known.reads++; }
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

    // Ce champ reçoit-il sa valeur du constructeur de la classe parente ?
    method(bool) isFromParent(field: FieldSymbol) { return owner!.needsSuper() && field.index < owner!.firstField; }

    // Le constructeur de la classe parente vient d'être appelé : ses champs sont prêts.
    method callSuper() {
        needsSuper = false;
        for (let i in 0..<owner!.firstField) { isSet[i] = true; }
    }

    method(string?) missingFields() { // null si aucun champ n'attend sa valeur
        let names: string[] = [];
        for (let f in owner!.fields) { if (!isSet[f.index] && !isFromParent(f)) { names.push(f.decl.name.text); } }
        return if (names.length > 0) names.join(", ") else null;
    }

    // Fait comme si l'objet était complet, après une erreur qui l'a déjà dit.
    method fillAll() {
        needsSuper = false;
        for (let f in owner!.fields) { isSet[f.index] = true; }
    }

    // Ce qu'il faut faire avant de pouvoir se servir de l'objet ; null s'il est complet.
    method(string?) whatMissing() {
        if (needsSuper) { return "\nSolution : appelle d'abord le constructeur de « ${owner!.parent!.name()} », « super(...) »."; }
        let missing = missingFields();
        return if (missing != null) "\nSolution : donne d'abord une valeur à : ${missing}." else null;
    }

    // Pendant le constructeur d'une classe « abstract », l'objet n'a pas encore les méthodes qu'elle demande.
    method checkAbstract(span: Span) {
        let wanted = owner!.callable().find(m => m.decl.isAbstract) ?? return;
        program.error(span, "Tu ne peux te servir ici que des champs de l'objet.\nPourquoi : « ${owner!.name()} » est « abstract » ; dans son constructeur, l'objet ne sait pas encore faire "
            + "« ${signature(wanted)} ».");
    }

    method checkComplete(span: Span) {
        if (!inConstructor()) { return; }
        let missing = whatMissing();
        if (missing != null) { program.error(span, "L'objet n'est pas encore complet.${missing}"); } else { checkAbstract(span); }
    }

    // Une fonction x => ... qui utilise « this » garde l'objet : il doit déjà être complet.
    method useThis(span: Span) {
        var f = lambda;
        if (f == null) { return; }
        while (f != null) {
            f.usesThis = true;
            f = f.outer;
        }
        if (!isConstructor) { return; }
        let missing = whatMissing();
        if (missing == null) { checkAbstract(span); }
        else { program.error(span, "L'objet n'est pas encore complet, et une fonction « => » s'en sert.${missing}"); }
    }

    // `source` : l'expression qui lit ce champ de « this ».
    method checkFieldRead(source: Expr?, field: FieldSymbol, span: Span) {
        if (!inConstructor() || isSet[field.index]) { return; }
        if (isFromParent(field)) {
            program.error(span, "« ${field.decl.name.text} » vient de « ${owner!.parent!.name()} », qui n'est pas encore construite.\nSolution : appelle d'abord son constructeur, "
                + "« super(...) ».");
            return;
        }
        if (source != null && source == initTarget) { return; }
        program.error(span, "Tu lis le champ « ${field.decl.name.text} » avant de lui avoir donné une valeur.");
    }
}

method(bool) isNullLiteral(v: Value) { return v.kind is Null; }

// La variable lue par cette expression, ou null.
method(Variable?) localOf(v: Value) { return if (v.kind is Local(variable)) variable else null; }
