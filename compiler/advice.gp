// Ce qui ne sert à rien dans un programme pourtant correct : une variable que rien ne lit, un « var » qui ne change jamais, un import
// inutile. Ce sont souvent les traces d'un oubli.
//
// « gallop check », « gallop build » et les éditeurs le disent, et le programme se construit quand même. « gallop run » et « gallop test » se
// taisent : on y essaie un programme que l'on est en train d'écrire. S'il y a une erreur, personne n'en parle : ce qui manque aurait peut-être
// servi.
import ast;
import checker;
import declarations;
import modules;
import source;
import type;

// Ce que l'on fait d'une variable locale. Un corps générique est vérifié plusieurs fois, et il s'agit toujours de la même.
class VariableUse {
    let module: Module;
    let span: Span;
    let name: string;
    let isVar: bool;
    var type: Type;
    var reads: int = 0;
    var isChanged: bool = false;    // sans « var », le programme serait refusé
    var isSure: bool = false;       // vérifiée au moins une fois avec des types connus, et non avec T
}

// Un conseil, avant de le ranger à sa place.
private struct Advice {
    module: Module;
    span: Span;
    severity: Severity;
    text: string;
}

class VariableUses {
    let found: VariableUse[int] = [];   // par fichier et par endroit

    // Celle que déclare ce nom ; null si l'on n'en dira rien.
    method(VariableUse?) at(program: Declarations, name: Name, type: Type, isVar: bool, isSure: bool) {
        let module = program.here.module;
        if (!isOurs(program, module)) { return null; }
        let key = module.rank << 40 | name.span.start;
        let known = found[key] ?? VariableUse { module: module, span: name.span, name: name.text, isVar: isVar, type: type };
        found[key] = known;
        known.type = type;
        if (isSure) { known.isSure = true; }
        return known;
    }
}

// Ce fichier fait-il partie du projet lui-même ? Un paquet reçoit ses conseils chez lui : d'ici, on ne lit pas ses tests, et tout ce qui ne sert
// qu'à eux semblerait inutile.
private method(bool) isOurs(program: Declarations, module: Module) { return !module.isLibrary && module.home == program.modules[0].home; }

// Ajoute les conseils aux messages d'un programme sans erreur, fichier par fichier et de haut en bas.
method advise(checker: Checker) {
    let list: Advice[] = [];
    let program = checker.program;
    for (let u in checker.uses.found.values()) {
        let add = (severity: Severity, text: string) => list.push(Advice { module: u.module, span: u.span, severity: severity, text: text });
        if (!u.isSure || u.name == "_") { continue; }
        if (u.reads == 0 && !actsAtEnd(program, u.type, [])) {
            add(Severity.Unused, if (u.isChanged) "« ${u.name} » reçoit des valeurs, mais personne ne les lit." else "Tu ne te sers jamais de « ${u.name} ».");
        } else if (u.isVar && !u.isChanged) {
            add(Severity.Advice, "« ${u.name} » ne change jamais.\nSolution : « let » suffit.");
        }
    }
    for (let i, module in program.modules) {
        if (!isOurs(program, module)) { continue; }
        for (let k, rank in module.imports) {
            if (rank == null || program.scopes[i].used.contains(rank) || module.imports.slice(0, k).any(other => other == rank) || bringsTests(program, i, rank)) { continue; }
            let name = module.tree.imports[k];
            list.push(Advice { module: module, span: name.span, severity: Severity.Unused, text: "Tu importes « ${name.text} », mais ce fichier ne s'en sert pas." });
        }
    }
    list.sortBy(a => a.span.start);
    list.sortBy(a => a.module.rank);
    for (let a in list) { a.module.source.add(a.severity, a.span, a.text); }
}

// Quand une variable de ce type disparaît, un destructeur se lance-t-il peut-être ? Elle sert alors à garder l'objet jusque-là.
private method(bool) actsAtEnd(program: Declarations, type: Type, seen: Type[]) {
    if (seen.contains(type)) { return false; }
    seen.push(type);
    let isActing = (t: Type) => actsAtEnd(program, t, seen);
    let symbol = type.symbol;
    return match (type.shape) {
        Nullable(base) => isActing(base);
        List(element) => isActing(element);
        Fixed(element, _) => isActing(element);
        Map(value, key) => isActing(value) || isActing(key);
        Struct, Enum => symbol!.fields.any(f => isActing(f.type)) || symbol!.cases.any(c => c.fields.any(f => isActing(f.type)));
        Class, Interface => program.symbols.any(s => s.isKindOf(symbol!) && (s.line().any(c => c.cleanup != null) || s.fields.any(f => isActing(f.type))));
        AnyException => true;
        else => false;
    };
}

// Sans cet import, le programme perdrait-il des tests ? « gallop test » lance aussi ceux des fichiers importés.
private method(bool) bringsTests(program: Declarations, from: int, rank: int) {
    // On part du fichier principal, et de ceux du projet que personne n'importe.
    let kept = program.modules.filter(m => m.rank == 0 || m.rank != rank && !program.modules.any(o => o.imports.any(other => other == m.rank))).map(m => m.rank);
    for (var i = 0; i < kept.length; i++) {
        for (let k, next in program.modules[kept[i]].imports) {
            if (next != null && !kept.contains(next) && !(kept[i] == from && next == rank)) { kept.push(next); }
        }
    }
    return program.modules.any(m => !m.isLibrary && m.tree.tests.length > 0 && !kept.contains(m.rank));
}
