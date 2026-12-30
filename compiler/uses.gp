// Les utilisations d'un nom dans tous les fichiers qui peuvent s'en servir, et son renommage.
import analysis;
import ast;
import declarations;
import display;
import lexer;
import modules;
import names;
import source;
import system;
import token;
import type;
import workspace;

// Un endroit où un nom est écrit.
struct Written {
    path: string;
    span: Span;
    isDeclaration: bool;
}

// Un texte à écrire à la place d'un autre.
struct Edit {
    path: string;
    span: Span;
    text: string;
}

// --- Trouver ------------------------------------------------------------------------

// Tous les endroits où est écrit le nom qui se trouve là, dans l'ordre. Vide si l'on ne sait pas ce qu'il désigne.
method(Written[]) usesOf(w: Workspace, a: Analysis, offset: int) {
    let i = a.nameAt(offset);
    let things = if (i != null) a.names().thingsAt(i) else [];
    if (things.length == 0) { return []; }
    return huntFor(w, a, things, a.tokens[i!].text, []).uses();
}

// De même, mais seulement dans ce fichier : ce que l'éditeur souligne quand le curseur est sur un nom.
method(Written[]) usesHere(a: Analysis, offset: int) {
    let i = a.nameAt(offset);
    let things = if (i != null) a.names().thingsAt(i) else [];
    if (things.length == 0) { return []; }
    let hunt = Hunt { word: wordOf(things[0], a.tokens[i!].text), programs: [a] };
    hunt.follow(things, a.module());
    return hunt.usesIn(a.names());
}

// Le nom à chercher ; vide pour un fichier, que l'on désigne par plusieurs mots.
private method(string) wordOf(thing: Thing, text: string) { return if (thing is File) "" else text; }

// Cherche ces choses, que l'on a trouvées dans `a`, dans tous les programmes qui les connaissent. `others` : d'autres mots dont
// on veut voir les fichiers.
private method(Hunt) huntFor(w: Workspace, a: Analysis, things: Thing[], text: string, others: string[]) {
    let word = wordOf(things[0], text);
    let place = declarationOf(things[0], a.module());
    if (place == null || place.module.isLibrary || isLocal(things[0]) || !isWholePath(a.path)) {
        let hunt = Hunt { word: word, programs: [a] };
        hunt.follow(things, a.module());
        return hunt;
    }
    let words = [if (things[0] is File(file)) file.source.path.split('/').pop().split('.')[0] else text] + others;
    let declared = [place.module.source.path];
    let done: Analysis[string] = [];
    while (true) {
        let hunt = Hunt { word: word, programs: w.programsUsing(declared, a.path, words, done) };
        hunt.follow(things, a.module());
        // Une méthode en remplace peut-être une autre, dont d'autres programmes se servent.
        let count = declared.length;
        for (let m in hunt.methods) {
            let path = m.module.source.path;
            if (!m.module.isLibrary && !declared.contains(path)) { declared.push(path); }
        }
        if (declared.length == count) { return hunt; }
    }
}

// Ce que les autres fichiers ne voient pas.
private method(bool) isLocal(thing: Thing) {
    return match (thing) {
        Variable, Open => true;
        Field(field, _) => field.decl.isPrivate;
        Method(target) => if (target.decl.isConstructor && target.owner != null) target.owner!.decl.isPrivate
            else target.decl.isPrivate || target.owner == null && target.decl.name.text == "main";
        Type(symbol) => symbol.decl.isPrivate;
        Constant(symbol) => symbol.decl.isPrivate;
        Case, Builtin, File => false;
    };
}

// Un constructeur s'appelle par le nom de sa classe.
method(string) nameOf(thing: Thing) {
    return match (thing) {
        Variable(variable, _) => variable.name;
        Field(field, _) => field.decl.name.text;
        Method(target) => target.name();
        Type(symbol) => symbol.name();
        Case(which, _) => which.name.text;
        Constant(symbol) => symbol.name();
        Open(open) => open.name.text;
        Builtin(builtin, _) => builtin.name;
        File(file) => file.name;
    };
}

// Cherche les choses que l'on suit dans plusieurs programmes, qui ont souvent des fichiers en commun.
private class Hunt {
    let word: string;                       // vide : n'importe quel nom
    let programs: Analysis[];
    let keys: bool[string] = [];            // ce qui les distingue : voir keyOf
    let methods: MethodSymbol[] = [];       // les méthodes parmi elles
    var isInFile: bool = false;             // un seul fichier les voit

    method follow(things: Thing[], module: Module) {
        for (let t in things) {
            keys[keyOf(t, module)] = true;
            match (t) { Variable, Open => { isInFile = true; } else => {} }
            if (t is Method(target) && isShared(target)) { followFamily(); }
        }
    }

    // Une méthode porte le même nom dans l'interface qui la demande, dans les classes qui l'écrivent et dans celles qui la
    // remplacent : ce sont autant de noms à suivre.
    private method followFamily() {
        let links: Link[] = [];
        for (let a in programs) { addLinks(a.program, links); }
        var isDone = false;
        while (!isDone) {
            isDone = true;
            for (let l in links) {
                if (keys.contains(l.first) == keys.contains(l.second)) { continue; }
                keys[l.first] = true;
                keys[l.second] = true;
                isDone = false;
            }
        }
        for (let l in links) { if (keys.contains(l.first)) { methods.push(l.firstMethod); methods.push(l.secondMethod); } }
    }

    private method addLinks(program: Declarations, links: Link[]) {
        let isNamed = (m: MethodSymbol) => m.decl.name.text == word && isShared(m);
        for (let s in program.symbols) {
            if (s.template != null || !s.isClass()) { continue; }
            if (s.parent != null) {
                for (let m in program.signAll(s.methods.filter(isNamed))) {
                    let known = program.replacedBy(s, m);
                    if (known != null) { links.push(newLink(m, known)); }
                }
            }
            for (let i in s.allInterfaces()) {
                for (let m in program.signAll(i.methods.filter(isNamed))) {
                    let found = implementationOf(s, m);
                    if (found != null && found.decl != m.decl) { links.push(newLink(found, m)); }
                }
            }
        }
    }

    method(Written[]) uses() {
        return files().map(names => usesIn(names)).flatten();
    }

    // Chaque fichier de ces programmes, une seule fois.
    method(Names[]) files() {
        let seen: bool[string] = [];
        let list: Names[] = [];
        for (let a in programs) {
            for (let m in a.program.modules) {
                if (m.isLibrary || seen.contains(m.source.path) || !m.source.text.contains(word)) { continue; }
                seen[m.source.path] = true;
                list.push(a.namesIn(m));
            }
        }
        return list;
    }

    method(Written[]) usesIn(names: Names) {
        let path = names.module.source.path;
        let list: Written[] = [];
        for (let i, t in names.tokens) {
            if (t.kind != Kind.Name || word != "" && t.text != word) { continue; }
            if (!names.thingsAt(i).any(thing => isFollowed(thing, names.module))) { continue; }
            let last = if (list.length > 0) list.last().span else null;
            if (word == "" && last != null && i > 1 && last.end() == tokenEnd(names, i - 2) && names.tokens[i - 1].kind == Kind.Dot) {
                let use = list.pop();   // outils.texte : un seul endroit
                list.push(Written { path: path, span: join(use.span, t.span()), isDeclaration: false });
                continue;
            }
            let isDeclaration = names.thingsAt(i).any(thing => isPlace(declarationOf(thing, names.module), names.module, t));
            list.push(Written { path: path, span: t.span(), isDeclaration: isDeclaration });
        }
        return list;
    }

    method(bool) isFollowed(thing: Thing, module: Module) { return keys.contains(keyOf(thing, module)); }
}

private method(int) tokenEnd(names: Names, i: int) { return names.tokens[i].span().end(); }

private method(bool) isPlace(place: Place?, module: Module, t: Token) {
    return place != null && place.module == module && place.span.start == t.start;
}

// Deux méthodes qui doivent garder le même nom.
private struct Link {
    first: string;
    second: string;
    firstMethod: MethodSymbol;
    secondMethod: MethodSymbol;
}

private method(Link) newLink(a: MethodSymbol, b: MethodSymbol) {
    return Link { first: keyOf(Thing.Method(a), a.module), second: keyOf(Thing.Method(b), b.module), firstMethod: a, secondMethod: b };
}

// Une autre classe peut-elle en avoir une du même nom, qui la remplace ou qui y répond ?
private method(bool) isShared(m: MethodSymbol) {
    return m.owner != null && !m.decl.isConstructor && !m.decl.isStatic && !m.decl.isPrivate;
}

// --- Renommer -----------------------------------------------------------------------

// Ce qu'il faut changer pour que ce nom devienne `name` partout, ou ce qui l'empêche.
struct Renaming {
    edits: Edit[];
    problem: string?;
}

private method(Renaming) refused(problem: string) { return Renaming { edits: [], problem: problem }; }

// Pourquoi le nom situé là ne peut pas changer ; null s'il le peut.
method(string?) whyFixed(a: Analysis, offset: int) {
    let i = a.nameAt(offset) ?? return "Il n'y a aucun nom ici.";
    let things = a.names().thingsAt(i);
    let word = "« ${a.tokens[i].text} »";
    if (things.length == 0) {
        return if (a.tokens[i].text == "_") "« _ » n'est pas un nom : il dit que cette valeur ne sert pas."
            else "Je ne sais pas ce que désigne ${word}." + (if (a.report.errors > 0) "\nSolution : corrige d'abord les erreurs." else "");
    }
    match (things[0]) {
        File => return "${word} est le nom d'un fichier.\nSolution : renomme-le dans la liste des fichiers, les « import » suivront.";
        Builtin => return "${word} fait partie de Gallop.";
        Method(target) => { let reason = whyFixed(target); if (reason != null) { return reason; } }
        else => {}
    }
    let module = declarationOf(things[0], a.module())!.module;
    if (module.isLibrary) { return "${word} fait partie de Gallop."; }
    if (module.home.address != "") { return "${word} vient du paquet « ${module.home.name} » : tu ne peux pas le renommer d'ici."; }
    let header = headerFor(things[0]);
    if (header != null && header.isFound) { return "${word} est le nom que reçoit « ${header.file.text} » pour en trouver l'adresse."; }
    return if (header != null) "${word} est le nom que lui donne « ${header.file.text} », ${if (header.isShared()) "une bibliothèque" else "un fichier C"}." else null;
}

private method(string?) whyFixed(m: MethodSymbol) {
    if (m.owner == null && m.decl.name.text == "main") { return "« main » est la méthode qui lance le programme : elle garde ce nom."; }
    if (m.owner != null && isTextMethod(m.decl)) { return "« toString » est la méthode qui dit comment afficher un objet : elle garde ce nom."; }
    return null;
}

// Le bloc « extern » hors duquel ce nom est connu. Une bibliothèque compilée ne contient pas les noms de ses types ni de leurs champs :
// ceux-là ne viennent que du programme.
private method(Extern?) headerFor(thing: Thing) {
    let inHeader = (s: TypeSymbol) => if (s.decl.header == null || s.decl.header!.isShared()) null else s.decl.header;
    return match (thing) {
        Method(target) => target.decl.header;
        Constant(symbol) => symbol.decl.header;
        Type(symbol) => inHeader(symbol);
        Field(_, owner) => inHeader(owner);
        else => null;
    };
}

// Pourquoi `name` ne peut nommer rien ; null s'il convient.
private method(string?) whyInvalid(name: string) {
    let source = Source { path: "", text: name };
    let tokens = Lexer(source).run();
    if (source.report.errors > 0 || tokens.length != 2 || tokens[0].length != name.length) {
        return "« ${name} » n'est pas un nom.\nPourquoi : un nom est fait de lettres, de chiffres et de « _ », sans espace, et ne "
            + "commence pas par un chiffre.";
    }
    if (tokens[0].kind != Kind.Name) { return "« ${name} » est un mot de Gallop.\nSolution : choisis un autre nom."; }
    return if (name == "_") "« _ » ne nomme rien : il dit qu'une valeur ne sert pas." else null;
}

method(Renaming) rename(w: Workspace, a: Analysis, offset: int, name: string) {
    let reason = whyFixed(a, offset) ?? whyInvalid(name);
    if (reason != null) { return refused(reason); }
    let i = a.nameAt(offset)!;
    let old = a.tokens[i].text;
    if (old == name) { return Renaming { edits: [] }; }
    let things = a.names().thingsAt(i);
    let isMethod = things[0] is Method(target) && !target.decl.isConstructor;
    if (isMethod && name is "main" or "toString") {
        return refused("« ${name} » a un sens particulier : c'est la méthode qui ${if (name == "main") "lance le programme" else "dit comment afficher un objet"}.");
    }
    let hunt = huntFor(w, a, things, old, [name]);
    if (w.isCut) { return refused("Ce dossier en contient trop d'autres pour que je vérifie tout.\nSolution : ouvre celui du programme."); }
    return Change { workspace: w, hunt: hunt, old: old, name: name }.run();
}

// Un renommage, vérifié : le programme obtenu doit avoir le même sens.
private class Change {
    let workspace: Workspace;
    let hunt: Hunt;
    let old: string;
    let name: string;
    let edits: Edit[] = [];

    method(Renaming) run() {
        for (let m in hunt.methods) {
            if (m.module.isLibrary) { return refused("« ${old} » est la méthode que demande « ${typeName(m.owner!.type)} », qui fait partie de Gallop."); }
            if (m.module.home.address != "") {
                return refused("« ${old} » est aussi une méthode de « ${typeName(m.owner!.type)} », du paquet « ${m.module.home.name} » : "
                    + "tu ne peux pas la renommer d'ici.");
            }
        }
        let doubt = whyUnsure();
        if (doubt != null) { return refused(doubt); }
        for (let u in hunt.uses()) { edits.push(Edit { path: u.path, span: u.span, text: name }); }
        let problem = whyDifferent();
        return if (problem != null) refused(problem) else Renaming { edits: edits };
    }

    // Un de ces noms désigne-t-il aussi autre chose, ou on ne sait quoi ?
    private method(string?) whyUnsure() {
        for (let names in hunt.files()) {
            let path = names.module.source.path;
            let isBroken = hunt.programs.any(p => p.report.messages.any(m => m.severity == Severity.Error && m.path == path));
            for (let i, t in names.tokens) {
                if (t.kind != Kind.Name || t.text != old) { continue; }
                if (isBroken && !names.isSure(i) && !isImpossible(names, i)) {
                    return "Je ne sais pas ce que désigne « ${old} » ${lineOf(names.module, t.start)}, à cause d'une erreur.\nSolution : corrige-la d'abord.";
                }
                let things = names.thingsAt(i);
                let other = things.find(x => !hunt.isFollowed(x, names.module));
                if (other != null && things.any(x => hunt.isFollowed(x, names.module))) {
                    return "« ${old} » désigne aussi ${described(other, names.module)} ${lineOf(names.module, t.start)}, dans du code générique.";
                }
            }
        }
        return null;
    }

    // Une variable ne s'écrit jamais après un point.
    private method(bool) isImpossible(names: Names, i: int) {
        return i > 0 && hunt.isInFile && names.tokens[i - 1].kind is Dot or QuestionDot;
    }

    // Ce que change le nouveau nom, en dehors des endroits où il est écrit.
    private method(string?) whyDifferent() {
        let texts = workspace.openFiles.copy();
        for (let names in hunt.files()) {
            let path = names.module.source.path;
            texts[path] = changed(names.module.source.text, edits.filter(e => e.path == path));
        }
        for (let before in hunt.programs) {
            let after = analyseProgram(before.path, texts[before.path] ?? before.text, texts);
            for (let k, m in before.program.modules) {
                if (m.isLibrary || !m.source.text.contains(old) && !m.source.text.contains(name)) { continue; }
                let problem = whyDifferent(before.namesIn(m), after.namesIn(after.program.modules[k]));
                if (problem != null) { return problem; }
            }
            let problem = newError(before, after);
            if (problem != null) { return problem; }
        }
        return null;
    }

    // Chaque nom de ce fichier doit désigner la même chose qu'avant.
    private method(string?) whyDifferent(before: Names, after: Names) {
        if (before.tokens.length != after.tokens.length) { return "« ${name} » se lirait autrement ${fileOf(before.module)}."; }
        for (let i, t in before.tokens) {
            if (t.kind != Kind.Name || t.text != old && t.text != name) { continue; }
            let first = before.thingsAt(i);
            let second = after.thingsAt(i);
            if (first.length == 0 && t.text == name) { continue; }  // il ne désignait encore rien
            let known = first.map(x => movedKey(x, before.module));
            let found = second.map(x => keyOf(x, after.module));
            if (known == found) { continue; }
            // L'un des deux portait déjà ce nom.
            let other = if (t.text == name) first[0] else second.find(x => !known.contains(keyOf(x, after.module)));
            if (other == null) { return "« ${name} » ne désignerait plus rien ${lineOf(before.module, t.start)}."; }
            return taken(other, if (t.text == name) before.module else after.module);
        }
        return null;
    }

    // Ce que devient `keyOf` une fois le nom changé partout.
    private method(string) movedKey(thing: Thing, module: Module) {
        let place = declarationOf(thing, module);
        if (place == null || thing is File) { return keyOf(thing, module); }
        let owner = if (thing is Method(target) && target.decl.isConstructor) target.owner else null;
        let declared = if (owner != null) declarationOf(Thing.Type(owner), module)! else place;
        let path = declared.module.source.path;
        return "${path}:${movedTo(path, declared.span.start)}";
    }

    private method(int) movedTo(path: string, offset: int) {
        return offset + (name.length - old.length) * edits.filter(e => e.path == path && e.span.start < offset).length;
    }

    // Une erreur que le nouveau nom ajoute, comme deux champs qui le portent.
    private method(string?) newError(before: Analysis, after: Analysis) {
        let known: bool[string] = [];
        for (let m in before.report.messages) { if (m.severity == Severity.Error) { known["${m.path}:${movedTo(m.path, m.span.start)}"] = true; } }
        for (let i, m in after.report.messages) {
            if (m.severity != Severity.Error || known.contains("${m.path}:${m.span.start}")) { continue; }
            let places = [m];
            for (var j = i + 1; j < after.report.messages.length && after.report.messages[j].severity == Severity.Note; j++) { places.push(after.report.messages[j]); }
            for (let p in places) {
                let module = after.program.modules.find(x => x.source.path == p.path) ?? continue;
                let names = after.namesIn(module);
                let at = names.rankAt(p.span.start);
                let thing = if (at != null && names.tokens[at].text == name) names.thingAt(at) else null;
                if (thing != null && !isRenamed(thing, module)) { return taken(thing, module); }
            }
            let known = knownAs(before, m.path);
            if (known != null) { return taken(known, before.module()); }
            let module = after.program.modules.find(x => x.source.path == m.path);
            return "« ${name} » ne convient pas${if (module != null) " (${placeText(module, m.span.start)})" else ""}. ${m.text}";
        }
        return null;
    }

    // Ce que ce nom désignait déjà dans ce fichier, en dehors des types.
    private method(Thing?) knownAs(a: Analysis, path: string) {
        let module = a.program.modules.find(x => x.source.path == path) ?? return null;
        let scope = a.program.scopes[module.rank];
        let type = scope.findType(name);
        if (type != null) { return Thing.Type(type); }
        let constant = scope.findConstant(name);
        if (constant != null) { return Thing.Constant(constant); }
        let targets = scope.methodsCalled(name);
        return if (targets.length > 0) Thing.Method(targets[0]) else null;
    }

    // Est-ce ce que l'on vient de renommer, dans le programme obtenu ?
    private method(bool) isRenamed(thing: Thing, module: Module) {
        let place = declarationOf(thing, module) ?? return false;
        let path = place.module.source.path;
        return edits.any(e => e.path == path && movedTo(path, e.span.start) == place.span.start);
    }

    private method(string) taken(thing: Thing, module: Module) {
        let place = declarationOf(thing, module);
        if (place == null || place.module.isLibrary) { return "« ${name} » fait partie de Gallop."; }
        return "« ${name} » est déjà le nom ${described(thing, module).replaceFirst("un", "d'un")}.";
    }

    // un champ de « Joueur » (jeu.gp, ligne 3)
    private method(string) described(thing: Thing, module: Module) {
        let place = declarationOf(thing, module);
        let where = if (place != null && !place.module.isLibrary) " (${placeText(place.module, place.span.start)})" else "";
        return kindOf(thing) + where;
    }
}

// Ce texte, une fois ces changements faits.
method(string) changed(text: string, edits: Edit[]) {
    let parts: string[] = [];
    var at = 0;
    let sorted = edits.copy();
    sorted.sortBy(e => e.span.start);
    for (let e in sorted) {
        parts.push(text.substring(at, e.span.start));
        parts.push(e.text);
        at = e.span.end();
    }
    parts.push(text.substring(at));
    return parts.join("");
}

private method(string) kindOf(thing: Thing) {
    return match (thing) {
        Variable(variable, _) => if (variable.isParam) "un paramètre" else "une variable";
        Field(field, owner) => if (owner.isEnum()) "une donnée d'un cas de « ${owner.name()} »" else "un champ de « ${owner.name()} »";
        Method(target) => if (target.owner != null) "une méthode de « ${target.owner!.name()} »" else "une méthode";
        Type(symbol) => match (symbol.decl.kind) {
            Class, Foreign => "une classe"; Struct => "une struct"; Enum => "un enum"; Interface => "une interface";
            Exception => "une exception";
        };
        Case(_, owner) => "un cas de « ${owner.name()} »";
        Constant(symbol) => if (symbol.owner != null) "un membre « static » de « ${symbol.owner!.name()} »" else "une constante";
        Open(open) => "un type à choisir de « ${open.owner} »";
        Builtin => "une méthode du langage";
        File => "un fichier importé";
    };
}

// jeu.gp, ligne 3
private method(string) placeText(module: Module, offset: int) {
    let row = Places(module.source.text).row(Span { start: offset, length: 0 });
    return "${fileName(module)}, ligne ${row + 1}";
}

private method(string) lineOf(module: Module, offset: int) {
    let row = Places(module.source.text).row(Span { start: offset, length: 0 });
    return "à la ligne ${row + 1} de ${fileName(module)}";
}

private method(string) fileOf(module: Module) { return "dans ${fileName(module)}"; }
private method(string) fileName(module: Module) { return module.source.path.split('/').pop(); }

// --- Tests ---

private let POINTS = "// Un point.\nstruct Point { x: int; }\ninterface Forme { method(int) aire(); }\nmethod(int) double_de(x: int) { return 2 * x; }\n";
private let DESSIN = "import points;\n\nclass Rond implements Forme {\n    let r: int;\n    method(int) aire() { return r; }\n}\n"
    + "method main() {\n    let p = Point { x: 1 };\n    println(double_de(p.x) + Rond { r: 2 }.aire());\n    println(points.double_de(3));\n}\n";

private method(Workspace) example() {
    let w = Workspace { };
    w.openFiles["/a/points.gp"] = POINTS;
    w.openFiles["/a/dessin.gp"] = DESSIN;
    return w;
}

// Renomme ce qui se trouve à la fin de `mark`, dans dessin.gp. Renvoie les deux fichiers, ou la raison du refus.
private method(string[]) renamed(mark: string, name: string) {
    let w = example();
    let a = analyseFile("/a/dessin.gp", DESSIN, w.openFiles, null);
    let result = rename(w, a, DESSIN.indexOf(mark)! + mark.length, name);
    let problem = result.problem;
    if (problem != null) { return [problem]; }
    let after = (path: string, text: string) => changed(text, result.edits.filter(e => e.path == path));
    return [after("/a/dessin.gp", DESSIN), after("/a/points.gp", POINTS)];
}

test "trouve les utilisations dans tous les fichiers" {
    let w = example();
    let a = analyseFile("/a/dessin.gp", DESSIN, w.openFiles, null);
    let uses = (mark: string) => usesOf(w, a, DESSIN.indexOf(mark)! + mark.length)
        .map(u => "${u.path.split('/').pop()}:${u.span.start}${if (u.isDeclaration) " déclaré" else ""}");
    check(uses("println(dou").length == 3);
    check(uses("let p").length == 2);
    check(uses("method(int) ai").length == 3);          // celle de l'interface, celle de Rond, et l'appel
    check(uses("{ x") == ["dessin.gp:${DESSIN.indexOf("x: 1")!}", "dessin.gp:${DESSIN.indexOf("p.x")! + 2}", "points.gp:28 déclaré"]);
    check(usesHere(a, DESSIN.indexOf("println")!).length == 2);
    check(uses("// absent".substring(0, 0)).length == 0);
}

test "renomme dans tous les fichiers" {
    check(renamed("println(dou", "deux") == [DESSIN.replace("double_de", "deux"), POINTS.replace("double_de", "deux")]);
    check(renamed("method(int) ai", "surface") == [DESSIN.replace("aire", "surface"), POINTS.replace("aire", "surface")]);
    check(renamed("let p", "p") == [DESSIN, POINTS]);
}

test "renomme la méthode qui trouve des fonctions du C" {
    let text = "extern find { method a(); }\nmethod(int) find(name: string) { return 0; }\nmethod main() { a(); }\n";
    let w = Workspace { };
    w.openFiles["/a/x.gp"] = text;
    let result = rename(w, analyseFile("/a/x.gp", text, w.openFiles, null), text.indexOf("find")!, "look");
    check(changed(text, result.edits) == text.replace("find", "look"));
}

test "refuse un nom qui changerait le programme" {
    check(renamed("println(dou", "Point") == ["« Point » est déjà le nom d'une struct (points.gp, ligne 2)."]);
    check(renamed("let p", "for") == ["« for » est un mot de Gallop.\nSolution : choisis un autre nom."]);
    check(renamed("    print", "x") == ["« println » fait partie de Gallop."]);
    check(renamed("let p", "a b").length == 1);
}
