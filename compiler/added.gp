// Les méthodes ajoutées à un type existant : method(string) DateTime.nomDuMois() { ... }.
//
// Elles s'appellent comme celles du type, et leur corps s'écrit comme dans ce type ; mais elles n'en font pas partie. Elles
// ne voient donc pas ce qu'il a de « private », aucune classe ne les remplace, et seuls les fichiers qui importent le leur
// les connaissent.
import ast;
import calls;
import declarations;
import generics;
import modules;
import project;
import source;
import type;

class Added {
    let program: Declarations;

    // Le type devant le nom d'une méthode. Error après un message.
    method(Type) resolve(ref: TypeRef, m: Method) {
        let open = match (ref.shape) {
            Named(name, args) => if (args.length > 0 || program.boundType(name) != null) null else program.here.findType(name);
            else => null;
        };
        if (open != null && open.isTemplate()) {
            let names = open.decl.params.map(p => p.text).join(", ");
            program.error(ref.span, "Il manque les types de « ${open.name()} ».\nSolution : pour toutes ses versions, écris "
                + "« ${open.name()}<${names}>.${m.name.text}<${names}>(...) ».");
            return program.types.error;
        }
        let host = program.resolve(ref, false);
        let why = match (host.shape) {
            Param(name) => "« ${name} » serait n'importe quel type.\nSolution : dis auquel s'ajoute cette méthode, comme « ${name}[] ».";
            Nullable(base) => "Une méthode s'ajoute à « ${typeName(base)} », sans « ? ».\nSolution : sur une valeur qui peut être null, appelle-la "
                + "avec « ?. ».";
            Function => "Aucune méthode ne s'ajoute à une fonction.\nSolution : donne-la plutôt en paramètre.";
            else => if (isAnyException(host)) "Aucune méthode ne s'ajoute à toutes les exceptions.\nSolution : choisis-en une." else "";
        };
        if (why == "") { return host; }
        program.error(ref.span, why);
        return program.types.error;
    }

    // Ce type a-t-il déjà un membre de ce nom ? Le sien passerait toujours devant.
    method check(m: MethodSymbol) {
        let host = m.host!;
        let name = m.decl.name;
        if (host == program.types.error) { return; }
        program.here = program.scopes[m.module.rank];
        if (name.text == "toString") {
            program.error(name.span, "« toString » ne s'ajoute pas.\nPourquoi : println ne la trouverait pas.\nSolution : "
                + (if (host.symbol != null && !host.symbol!.module.isLibrary) "écris-la dans « ${host.symbol!.name()} »."
                else "donne-lui un autre nom."));
            return;
        }
        let symbol = host.symbol;
        let what = if (symbol == null) (if (name.text == "length") "un champ" else if (hasBuiltin(host, name.text)) "une méthode" else "")
            else if (symbol.findCase(name.text) != null) "un cas"
            else if (seenField(symbol, name.text) != null || symbol.findStatic(name.text) != null) "un champ"
            else if (seenMethods(symbol, name.text).length > 0) "une méthode" else "";
        if (what != "") { program.error(name.span, "« ${typeName(host)} » a déjà ${what} « ${name.text} ».\nSolution : donne un autre nom à ta méthode."); }
    }

    // Le champ de ce nom que l'on voit d'ici.
    method(FieldSymbol?) seenField(symbol: TypeSymbol, name: string) {
        let field = symbol.findField(name);
        return if (field != null && program.checker!.sees(symbol, field)) field else null;
    }

    method(MethodSymbol[]) seenMethods(symbol: TypeSymbol, name: string) {
        return symbol.callable().filter(m => m.decl.name.text == name
            && program.checker!.sees(m.owner ?? symbol, m.decl.isPrivate, m.decl.isProtected));
    }

    // Les méthodes de ce nom ajoutées à ce type, que l'on voit d'ici. Celles du type passent devant : voir hasOwn.
    method(MethodSymbol[]) find(type: Type, name: string) {
        let found = program.here.added.filter(m => m.decl.name.text == name && fits(m.host!, type) && program.here.use(m.module));
        // Une méthode dont le type est faux, déjà signalé, ne sert que s'il n'y en a pas d'autre.
        let sure = found.filter(m => m.host != program.types.error);
        return if (sure.length > 0) sure else found;
    }

    // De même quand la méthode est désignée par son nom : son objet suffit souvent à connaître T, dans T[].dernier<T>().
    method(MethodSymbol[]) findFor(type: Type, name: string, at: Span) {
        return find(type, name).map(m => settled(m, type, at));
    }

    private method(MethodSymbol) settled(m: MethodSymbol, type: Type, at: Span) {
        if (!m.isTemplate()) { return m; }
        let matcher = Matcher(program, m.args);
        matcher.fitType(m.host!, type);
        let args = matcher.all();
        return if (args != null) Generics { program: program }.version(m, args, at) ?? m else m;
    }

    // Ce type a-t-il lui-même un membre de ce nom, que l'on voit d'ici ?
    method(bool) hasOwn(type: Type, name: string) {
        let symbol = type.symbol ?? return hasBuiltin(type, name);
        return seenField(symbol, name) != null || seenMethods(symbol, name).length > 0;
    }

    // Une méthode ajoutée à `host` s'appelle-t-elle sur une valeur de ce type ?
    method(bool) fits(host: Type, type: Type) {
        if (type == host || isA(type, host) || mayMatch(type, host)) { return true; }
        let symbol = host.symbol;
        return host.isAbstract && symbol != null && sameTemplate(type, symbol) != null;
    }

    // Parmi ces méthodes, celles des types les plus précis : pour un Chien, Chien.saluer() passe devant Animal.saluer().
    method(MethodSymbol[]) nearest(list: MethodSymbol[]) {
        return list.filter(m => m.host == null || !list.any(o => isNearer(o.host!, m.host!)));
    }

    private method(bool) isNearer(a: Type, b: Type) {
        let first = a.symbol;
        let second = b.symbol;
        return first != null && second != null && first.decl != second.decl && fits(b, a);
    }

    // Deux fichiers ajoutent la même méthode au même type : rien, dans l'appel, ne dit laquelle on veut.
    method reportTwice(a: MethodSymbol, b: MethodSymbol, at: Span) {
        let here = program.here.module;
        program.error(at, "${a.module.file} et ${b.module.file} ajoutent tous les deux « ${signature(a)} ».\nSolution : "
            + (if (a.module == here || b.module == here) "renomme la tienne." else "renomme l'une des deux, ou rends-la « private »."));
        a.module.source.note(a.decl.name.span, "Dans ${a.module.file}");
        b.module.source.note(b.decl.name.span, "Dans ${b.module.file}");
    }

    // Fin de message pour une méthode que ce fichier n'importe pas ; vide si aucun n'en ajoute de ce nom à ce type.
    method(string) hint(type: Type, name: string) {
        let here = program.here;
        let found = program.added.filter(m => m.decl.name.text == name && !m.module.isLibrary && fits(m.host!, type));
        if (found.length == 0) { return ""; }
        let m = found.find(m => !m.decl.isPrivate) ?? found[0];
        let from = "\nPourquoi : « ${m.module.file} » l'ajoute à « ${typeName(m.host!)} »";
        if (m.decl.isPrivate) { return "${from}, mais elle y est « private »."; }
        let path = importName(here.module, m.module);
        return if (path != null) "${from}.\nSolution : écris « import ${path}; »." else "${from}, dans un paquet que ${PROJECT_FILE} ne demande pas.";
    }

    // Fin de message pour nomDuMois(), écrit sans son objet.
    method(string) callHint(name: string) {
        let m = program.here.added.find(m => m.decl.name.text == name);
        return if (m == null) "" else "\nPourquoi : elle s'ajoute à « ${typeName(m.host!)} ».\nSolution : écris « valeur.${name}(...) ».";
    }
}

// Le langage donne-t-il un membre de ce nom à ce type, qui n'est déclaré nulle part ?
method(bool) hasBuiltin(type: Type, name: string) {
    return match (type.shape) {
        String => name == "length" || stringMethod(name) != null;
        List(element) => name == "length" || listMethod(name) != null && (!isByteMethod(name) || mayBeInt(element));
        Fixed(element, _) => name == "length" || listMethod(name) != null && (!isByteMethod(name) || mayBeInt(element));
        Map => name == "length" || mapMethodArgs(name) >= 0;
        Char => isAligning(name) || isCasing(name);
        Int => isAligning(name) || isBitMethod(name);
        else => isAligning(name) && isPlain(type);
    };
}

// Les méthodes des octets n'existent que pour int[] ; T[] peut en être un.
private method(bool) mayBeInt(element: Type) { return match (element.shape) { Int, Param => true; else => false; }; }
