// Les fichiers d'un programme : celui donné à gallop, et tous ceux qu'il importe.
import ast;
import lexer;
import parser;
import source;

class Module {
    let rank: int;              // sa place dans la liste des fichiers
    let name: string;           // outils.texte
    let file: string;           // outils/texte.gp, à partir du dossier du fichier principal
    let source: Source;
    var tree: Program = Program { };
    let imports: int?[] = [];   // pour chaque import, le rang du fichier ; null s'il est introuvable
}

class Loader {
    let root: string;           // dossier du fichier principal, avec son « / » final ; vide si courant
    let rootName: string;       // nom du fichier principal
    let report: Report;         // commun à tous les fichiers
    let modules: Module[] = [];

    constructor(main: Source) {
        rootName = main.path.split('/').pop();
        root = main.path.substring(0, main.path.length - rootName.length);
        report = main.report;
        add(rootName, main);
    }

    method add(file: string, source: Source) {
        let name = file.substring(0, file.length - 3).split('/').join("."); // sans .gp
        modules.push(Module { rank: modules.length, name: name, file: file, source: source });
    }

    method(Module[]) run() {
        for (var i = 0; i < modules.length; i++) { // la liste s'allonge au fil des imports
            let m = modules[i];
            let errorsBefore = report.errors;
            let tokens = Lexer(m.source).run();
            if (report.errors > errorsBefore) { continue; }
            m.tree = Parser { source: m.source, tokens: tokens, program: m.tree }.run();
            for (let name in m.tree.imports) { m.imports.push(find(m, name)); }
        }
        return modules;
    }

    // Le rang du fichier importé, chargé si c'est la première fois.
    method(int?) find(from: Module, name: Name) {
        let file = fileOf(name.text);
        if (file == from.file) {
            from.source.error(name.span, "un fichier ne s'importe pas lui-même");
            return null;
        }
        for (var i = 0; i < from.imports.length; i++) {
            if (from.tree.imports[i].text == name.text) {
                from.source.warning(name.span, "« ${name.text} » est déjà importé");
                return from.imports[i];
            }
        }
        for (var i = 0; i < modules.length; i++) {
            if (modules[i].file == file) { return i; }
        }

        let path = root + file;
        let text = readFile(path);
        if (text != null) {
            add(file, Source { path: path, text: text, report: report });
            return modules.length - 1;
        }
        from.source.error(name.span, readProblem(path) + (if (exists(file)) "" else suggest(from, name.text)));
        return null;
    }

    method(bool) exists(file: string) { return fileExists(root + file); }

    // Fin de message pour un fichier introuvable, quand on devine ce qui était voulu.
    method(string) suggest(from: Module, name: string) {
        if (name.length > 3 && name.endsWith(".gp")) {
            return " ; écrivez « import ${name.substring(0, name.length - 3)}; », sans « .gp »";
        }
        if (exists("../" + fileOf(name))) {
            return " ; les imports partent du dossier de ${rootName} : donnez plutôt à gallop le fichier principal "
                + "du programme";
        }
        let parts = from.name.split('.');
        parts.pop();
        parts.push(name);
        let near = parts.join(".");
        if (!exists(fileOf(near))) { return ""; }
        return " ; les imports partent du dossier de ${rootName} : écrivez « import ${near}; »";
    }
}

// outils.texte -> outils/texte.gp
private method(string) fileOf(name: string) { return name.split('.').join("/") + ".gp"; }
