// Les méthodes de struct qui modifient la struct sur laquelle on les appelle. Rien ne les annonce dans le programme :
// on le déduit de leur corps, et de celui des méthodes qu'elles appellent. Il faut donc avoir analysé tous les corps
// avant de vérifier que chaque appel porte sur une struct modifiable, et non sur une copie ou une valeur « let ».
import ast;
import declarations;
import flow;
import source;
import type;
import typed;

// Un appel d'une méthode de struct ; ou de sort, sortDown, sortBy, sortDownBy ou reverse sur un tableau de taille fixe, qui se copie lui aussi.
class StructCall {
    let name: Name;
    let here: Scope;                // fichier où il est écrit
    let caller: MethodSymbol?;      // méthode qui le contient, si le récepteur est rangé dans « this »
    let receiver: Value;
    let target: MethodSymbol?;      // null pour un tableau
    let lost: string?;              // ce dont une tâche n'a ici qu'une copie : ce changement serait perdu

    method(bool) isChange() { return target == null || target!.changedAt != null; }
}

// Une fonction x => ... qui utilise « this » dans une méthode de struct.
class KeptThis {
    let span: Span;
    let here: Scope;
    let user: MethodSymbol;
}

class Changes {
    let program: Declarations;
    let calls: StructCall[] = [];
    let kept: KeptThis[] = [];
    let reported: string[] = [];    // une fonction désignée par son nom peut être analysée deux fois

    method check() {
        spread();
        for (let c in calls) { if (c.isChange()) { checkCall(c); } }
        for (let k in kept) {
            if (k.user.changedAt == null) { continue; }
            let name = k.user.decl.name.text;
            if (report(k.here, k.span, "Cette fonction n'aurait qu'une copie de « this », que « ${name} » modifie.\nSolution : "
                + "copie toi-même ce dont elle a besoin, « let copie = this; ».")) { noteChange(k.user); }
        }
        for (let s in program.symbols) {
            let m = textMethod(s);
            if (m == null || m.changedAt == null) { continue; }
            m.module.source.error(m.decl.name.span, "« toString » ne peut pas modifier la struct.\nPourquoi : println ne lui en donne "
                + "qu'une copie.");
            noteChange(m);
        }
    }

    // Appeler sur « this » une méthode qui la modifie, c'est la modifier aussi.
    method spread() {
        var isMoving = true;
        while (isMoving) {
            isMoving = false;
            for (let c in calls) {
                let caller = c.caller;
                if (caller == null || caller.changedAt != null || !c.isChange()) { continue; }
                if (!isThis(homeOf(c.receiver))) { continue; }
                caller.changedAt = c.name.span;
                isMoving = true;
            }
        }
    }

    method checkCall(c: StructCall) {
        let target = c.target;
        let home = homeOf(c.receiver);
        var why = "";
        var declared: Span? = null;
        var file = c.here.module;
        let lost = c.lost;
        if (lost != null) {
            report(c.here, c.name.span, whyLost(lost, c.name.text));
            return;
        }
        match (home.kind) {
            This, Index, Static, Invalid => return; // les éléments d'un tableau se modifient sur place
            Local(variable) => {
                if (variable.isVar) {
                    variable.isChanged = true;
                    if (let use = variable.use) { use.isChanged = true; }
                    return;
                }
                why = whyFixed(variable, target);
                if (!variable.isObject && !variable.isKnown) { declared = variable.span; }
            }
            Constant(symbol) => {
                why = ", mais « ${symbol.label()} » est une constante.";
                declared = symbol.decl.name.span;
                file = symbol.module;
            }
            Field(base, field) => {
                if (field.isVar()) { return; }
                why = ", mais le champ « ${field.decl.name.text} » est déclaré avec « let ».";
                declared = field.decl.name.span;
                file = underlying(base.type).symbol!.module;
            }
            Unwrap => why = ", mais « ! » donne ici une copie.\nSolution : range-la dans une « var », change-la, puis "
                + "remets-la à sa place.";
            else => why = ", mais cette valeur est une copie, qui disparaît aussitôt.\nSolution : range-la d'abord dans une « var ».";
        }
        let isArray = sizeOf(underlying(c.receiver.type)) != null;
        if (!report(c.here, c.name.span, "« ${c.name.text} » modifie ${if (isArray) "le tableau" else "la struct"}${why}")) { return; }
        if (declared != null) { file.source.note(declared, "déclaré${if (isField(home)) "" else "e"} ici"); }
        if (target != null) { noteChange(target); }
    }

    method(string) whyFixed(variable: Variable, target: MethodSymbol?) {
        let name = variable.name;
        if (variable.isKnown) {
            return ", mais « ?. » donne ici une copie.\nSolution : range-la dans une « var », change-la, puis remets-la à sa place.";
        }
        if (variable.isObject && target != null) {
            let count = target.params.length;
            let params = ["x", "y", "z"].slice(0, if (count < 3) count else 3).join(", ");
            return " : désignée ainsi, elle n'en modifierait qu'une copie.\nSolution : écris "
                + "« ${if (count == 1) params else "(${params})"} => valeur.${target.decl.name.text}(${params}) ».";
        }
        if (let drawn = variable.drawn) {
            let call = if (target == null) null else "${target.decl.name.text}(${if (target.params.length > 0) "..." else ""})";
            return ", mais « ${name} » est ${drawn.copy ?? "une copie"}.\nSolution : ${drawn.advice(name, call)}.";
        }
        return if (variable.isBinding) ", mais « ${name} » vient d'un cas : tu ne peux pas la changer."
            else if (variable.isParam) ", mais « ${name} » est un paramètre : tu ne peux pas le changer.\nSolution : copie-le dans une « var »."
            else if (variable.isCaught) ", mais « ${name} » est l'erreur attrapée : tu ne peux pas la changer.\nSolution : copie-la dans une « var »."
            else ", mais « ${name} » est déclaré avec « let ».\nSolution : déclare-le avec « var ».";
    }

    // false si cette erreur a déjà été signalée.
    method(bool) report(here: Scope, span: Span, message: string) {
        let place = "${here.module.rank}:${span.start}";
        if (reported.contains(place)) { return false; }
        reported.push(place);
        here.module.source.error(span, message);
        return true;
    }

    method noteChange(m: MethodSymbol) {
        let at = m.changedAt;
        let isArray = m.host != null && sizeOf(m.host!) != null;
        if (at != null) { m.module.source.note(at, "« ${m.decl.name.text} » ${if (isArray) "le" else "la"} modifie ici"); }
    }
}

// Une tâche travaille sur une copie de ce qui l'entoure. `what` : ce dont elle change la sienne, par `change`.
method(string) whyLost(what: string, change: string) {
    return "Ce changement${if (change != "") " par « ${change} »" else ""} serait perdu.\nPourquoi : une tâche n'a qu'une copie de ${what}.\n"
        + "Solution : renvoie plutôt le résultat, ou envoie-le dans un Channel.";
}

// Si cette valeur est rangée hors de la tâche dont on analyse le corps, ce qu'elle y modifierait en copie ; sinon null.
method(string?) lostIn(flow: Flow, v: Value) {
    let home = homeOf(v);
    return match (home.kind) {
        Local(variable) => if (flow.isCopied(variable.owner)) "« ${variable.name} »" else null;
        Static(symbol) => if (flow.isCopied(null)) "« ${symbol.label()} »" else null;
        Field(base, field) => if (isThis(base) && flow.isCopied(null)) "l'objet qui contient « ${field.decl.name.text} »" else null;
        else => null;
    };
}

// Où est rangée cette struct ou ce tableau : x pour x.a.b[i], si a est une struct et b un tableau de taille fixe,
// contenus dans x.
method(Value) homeOf(v: Value) {
    return match (v.kind) {
        Field(base, _) => if (isClass(underlying(base.type))) v else homeOf(base);
        Index(base, _) => if (sizeOf(underlying(base.type)) != null) homeOf(base) else v;
        else => v;
    };
}

private method(bool) isField(v: Value) { return v.kind is Field; }
