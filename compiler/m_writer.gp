// Traduit les expressions de l'arbre typé en instructions simples (m_ir.gp).
//
// Une valeur est « possédée » (on détient une référence, à relâcher ou à transmettre) ou « empruntée » (quelqu'un d'autre la garde en
// vie), et les temporaires possédés sont relâchés à la fin de l'instruction. Tout est calculé dès qu'on l'écrit.
//
// Une petite valeur est dans un registre. Une grande (struct, tableau de taille fixe, int?) est en mémoire : ce que l'on calcule est
// l'endroit où elle est. Une fonction reçoit l'adresse de celles qu'on lui donne, et celle où ranger son résultat s'il est grand.
import ast;
import conversions;
import m_builtins;
import m_circles;
import m_debug;
import m_ir;
import m_layout;
import m_program;
import m_statements;
import m_machine;
import ownership;
import source;
import type;
import typed;


// Une valeur calculée.
struct Got {
    r: int = NONE;                          // le registre qui contient une petite valeur
    at: Spot = Spot { base: NONE };         // où est une grande valeur
    key: int = 0;                           // si elle est possédée : son numéro dans `temps`
}

// Une valeur à relâcher plus tard.
struct Kept {
    key: int;
    got: Got;
    type: Type;
    isWeak: bool = false;
    isWalked: bool = false;                 // dictionnaire en cours de parcours
    isBox: bool = false;                    // boîte d'une variable partagée
    action: (() => void)? = null;           // ce qu'il faut faire à la place, si ce n'est pas une valeur du programme
}

// Où vit une variable.
struct Home {
    got: Got;
    isBox: bool = false;                    // `got` est l'adresse de sa boîte
}

// Un bloc en cours d'écriture.
class Nest {
    let outer: Nest?;
    let first: int;                         // premier élément de `locals` appartenant à ce bloc
    let isLoop: bool = false;
    let stop: int = NONE;                   // où mènent « break » et « continue »
    let next: int = NONE;
    let region: Shelter? = null;            // le bloc d'un « try »
    let temps: int;                         // les temporaires qui existaient déjà : il y en a dans le bloc d'un cas, au milieu d'un calcul
    let slots: int[] = [];                  // les emplacements de ses variables
}

// Le cas dont on écrit le bloc : où ranger la valeur que donne « give », et où aller ensuite.
class Giver {
    let to: Got;
    let scope: Nest;
    let end: int;
    let mayGiveAgain: bool;
}

// Un bloc d'où une erreur ne sort pas directement : elle va aux « catch », ou au « finally » (isLast). Dans ce dernier cas, « return »,
// « break », « continue » et « give » y passent aussi, et sont repris ensuite.
class Shelter {
    let label: int;
    let isLast: bool;
    let temps: int;                         // temporaires qui existaient déjà
    let exit: int = NONE;                   // le registre qui dit pourquoi l'on sort : 1, return ; 2, break ; 3, continue ; 4, give
    let result: Got = Got { };              // ce que renvoie le « return »
    var isThrown: bool = false;             // une erreur peut y arriver
    var hasReturn: bool = false;
    var hasBreak: bool = false;
    var hasContinue: bool = false;
    var hasGive: bool = false;
}

struct Held {                               // une erreur attrapée, et l'objet qui la transporte
    variable: Variable;
    error: int;
}

// Une variable, un champ ou un élément. `find` écrit de quoi le trouver, avec la vérification d'indice : elle ne peut pas être faite plus
// tôt, car dans t[i] = f(), f peut raccourcir le tableau.
struct Place {
    r: int = NONE;                          // le registre d'une petite variable
    find: (() => Spot)? = null;
    isStable: bool = false;                 // rien ne peut le modifier avant la fin de l'instruction
    isChecked: bool = false;                // un élément de tableau, que l'on cherche de nouveau à chaque accès

    method(Spot) spot() { return find!(); }
}

// Le résultat d'un test, avant que l'on sache s'il décide d'un saut ou devient une valeur.
struct Proof {
    test: Test = Test.NotEqual;
    a: int;
    b: int = NONE;                          // NONE : à comparer à 0
    size: int = 0;                          // celle des nombres à virgule ; 0 pour un entier
}

class Writer {
    let gen: Generator;
    let r: Routine;
    let file: SourceFile;                   // d'où vient ce qu'on écrit
    let homes: Home[Variable] = [];
    var temps: Kept[] = [];                 // temporaires possédés de l'instruction en cours
    var locals: Kept[] = [];                // variables à relâcher en sortie de bloc
    var scope: Nest? = null;
    var giver: Giver? = null;
    var held: Held[] = [];                  // les erreurs des « catch » où l'on est
    var result: Type? = null;               // ce que renvoie la fonction ; null si rien
    var resultAt: int = NONE;               // l'adresse où le ranger, s'il est grand
    var inConstructor: bool = false;
    var isPart: bool = false;               // ce constructeur ne remplit que la part de sa classe
    var done: int = NONE;                   // la classe dont le constructeur est terminé
    var owner: TypeSymbol? = null;
    var self: Got = Got { };
    var selfType: Type? = null;
    var isChanging: bool = false;           // « self » est l'adresse de la struct que la méthode modifie
    var isWrapped: bool = false;            // dans wrap(...) : un calcul a le droit de dépasser ce que contient un int
    private var lastKey: int = 0;
    private let free: int[][int] = [];      // les emplacements qui peuvent resservir, par taille
    private var used: int[] = [];           // ceux de l'instruction en cours
    private var firstUsed: int = 0;         // les précédents sont à l'instruction dont celle-ci est une partie
    private let changing: bool[int] = [];   // les registres des variables « var »

    // --- Outils ---

    // Retient où vit cette variable.
    method house(x: Variable, home: Home) {
        homes[x] = home;
        if (x.isObject || x.isKnown) { return; }
        show(x.name, x.type, x.isParam, home);
    }

    // Pour gdb, avec --debug.
    method show(name: string, type: Type, isParam: bool, home: Home) {
        if (r.file == NONE) { return; }
        let at = home.got.at;
        if (home.got.r == NONE && (at.base == NONE || at.index != NONE || isBlock(at.base))) { return; }
        let isInside = home.isBox || home.got.r == NONE && !isSlot(at.base);
        gen.shown.push(Shown { name: name, type: type, isParam: isParam, isInside: isInside, offset: if (home.isBox) HEAD else at.offset });
        r.mark(MARK_SHOWN, gen.shown.length - 1, if (home.got.r != NONE) home.got.r else at.base);
    }
    method line(span: Span) {
        if (r.file == NONE) { return; }
        r.line = file.places.row(span) + 1;
        r.column = span.start - file.places.start(span) + 1;
        r.mark(MARK_LINE, r.line, NONE);
    }

    method(Layouts) sizes() { return gen.layouts; }
    method(int) sizeOf(type: Type) { return gen.layouts.size(type); }

    // La ligne du programme, pour une erreur d'exécution.
    method(int) where(span: Span) { return literal(gen.placeOf(file, span)); }
    // L'endroit où le programme appelle cette méthode, s'il est à lui : voir m_circles.gp.
    method(int) site(span: Span, name: string) { return if (file.isLibrary) 0 else gen.addSite(Site { file: file, span: span, name: name }); }
    method(int) literal(text: string) { return r.address(Spot { base: blockBase(gen.literal(text)) }); }
    method(int) block(number: int) { return r.address(Spot { base: blockBase(number) }); }
    method(int) typeBlock(type: Type) { return block(gen.typeBlock(type)); }

    // Appelle une méthode du moteur, qui ne renvoie rien, un entier ou une adresse.
    method(int) engine(name: string, args: int[]) {
        let to = r.register();
        r.call(to, gen.engine(name), args);
        return to;
    }

    // Une méthode du bloc extern "engine" de runtime/tasks.gp, network.gp ou graphics.gp : gp_task_start devient taskStart dans le moteur.
    private method(Got) callTwin(v: Value, target: MethodSymbol, args: Value[]) {
        let words = target.name().split("_");
        let name = words[1] + words.slice(2).map(t => t[0].toUpper() + t.substring(1)).join("");
        let given = args.map(a => write(a, false).r);
        return finishCall(v.type, target.risk, given, (to, all) => r.call(to, gen.engine(name), all));
    }

    method run(name: string, args: int[]) { r.call(NONE, gen.engine(name), args); }

    // Une erreur d'exécution, si ce test est vrai.
    method panicIf(test: Test, a: int, b: int, action: () => void) {
        let label = r.label();
        r.branch(test, a, b, label);
        r.away(label, () => {
            action();
            r.stop();
        });
    }

    // Ce registre changera : une autre variable ne peut pas s'en contenter.
    method vary(r: int) { changing[r] = true; }

    // --- Emplacements ---

    private method(int) take(size: int) {
        let known = free[size];
        return if (known != null && known.length > 0) known.pop() else r.slot(size);
    }
    private method give(slot: int) {
        let size = r.slots[slot];
        if (let known = free[size]) { known.push(slot); } else { free[size] = [slot]; }
    }

    method(Spot) slot(size: int) {
        let s = take(size);
        used.push(s);
        return Spot { base: slotBase(s) };
    }
    method(int) markSlots() { return used.length; }
    // L'instruction qui commence ne touche pas aux emplacements d'avant ; à rendre à la fin.
    method(int) keepSlots(first: int) {
        let outer = firstUsed;
        firstUsed = first;
        return outer;
    }
    method freeSlots(mark: int) { while (used.length > mark) { give(used.pop()); } }

    // La place d'une nouvelle valeur de ce type.
    method(Got) room(type: Type) {
        return if (isBig(type)) Got { at: slot(sizeOf(type)) } else Got { r: r.register(isReal(type)) };
    }

    // La même valeur, qui a maintenant sa propre place : celle d'une variable, qui vit plus longtemps qu'une instruction.
    method(Got) settle(type: Type, got: Got, isVar: bool) {
        if (!isBig(type)) {
            if (!isVar && !changing.contains(got.r)) { return Got { r: got.r }; }
            let to = r.copyOf(got.r);
            if (isVar) { changing[to] = true; }
            return Got { r: to };
        }
        let base = got.at.base;
        if (isSlot(base) && got.at.offset == 0 && got.at.index == NONE) {
            for (let i in used.length - 1..firstUsed by -1) {       // un temporaire : il change simplement de propriétaire
                if (used[i] == slotOf(base) && r.slots[used[i]] == sizeOf(type)) {
                    scope?.slots?.push(used.removeAt(i));
                    return Got { at: got.at };
                }
            }
        }
        let taken = take(sizeOf(type));
        scope?.slots?.push(taken);
        let place = Spot { base: slotBase(taken) };
        copyBytes(place, got.at, sizeOf(type));
        return Got { at: place };
    }

    // --- Mémoire ---

    method copyBytes(to: Spot, from: Spot, size: int) {
        if (to == from) { return; }
        if (size > 96) {
            r.emit(Ins { step: Step.MoveBytes, a: r.address(to), b: r.address(from), c: r.number(size) });
            return;
        }
        var at = 0;
        for (let step in [8, 4, 2, 1]) {
            while (size - at >= step) {
                r.store(to.plus(at), r.load(from.plus(at), step), step);
                at += step;
            }
        }
    }

    method clear(at: Spot, size: int) {
        if (size > 128) {
            r.emit(Ins { step: Step.FillBytes, a: r.address(at), b: r.number(0), c: r.number(size) });
            return;
        }
        var i = 0;
        for (let step in [8, 4, 2, 1]) { while (size - i >= step) { r.storeNumber(at.plus(i), 0, step); i += step; } }
    }

    method(Got) loadFrom(at: Spot, type: Type) {
        return if (isBig(type)) Got { at: at } else Got { r: r.load(at, sizeOf(type), isReal(type)) };
    }

    method storeTo(at: Spot, got: Got, type: Type) {
        if (isBig(type)) { copyBytes(at, got.at, sizeOf(type)); } else { r.store(at, got.r, sizeOf(type)); }
    }

    // Range la valeur `from` à cette place.
    method set(to: Got, from: Got, type: Type) {
        if (isBig(type)) { copyBytes(to.at, from.at, sizeOf(type)); } else { r.copy(to.r, from.r); }
    }

    // Une copie, que rien ne peut changer.
    method(Got) copied(got: Got, type: Type) {
        let to = room(type);
        set(to, got, type);
        return to;
    }

    // La valeur null, ou celle que renvoie une méthode interrompue : tout à zéro.
    method(Got) nothing(type: Type) {
        if (isReal(type)) { return Got { r: r.real(0.0, sizeOf(type)) }; }
        if (!isBig(type)) { return Got { r: r.number(0) }; }
        let at = slot(sizeOf(type));
        clear(at, sizeOf(type));
        return Got { at: at };
    }

    // Un registre qui dit si cette valeur T? existe : différent de 0.
    method(int) presence(type: Type, got: Got) {
        return if (isOptional(type)) r.load(got.at.plus(sizes().presence(type)), 1) else got.r;
    }
    // Le T d'une valeur T? qui existe.
    method(Got) content(type: Type, got: Got) {
        if (!isOptional(type)) { return got; }
        return loadFrom(got.at, underlying(type)) with { key: got.key };
    }
    // Une valeur de type `from`, vue comme un `to`, qui est from ou from?.
    method(Got) optionalOf(to: Type, from: Type, got: Got) {
        if (to == from || !isOptional(to)) { return got; }
        let at = slot(sizeOf(to));
        storeTo(at, got, underlying(to));
        r.storeNumber(at.plus(sizes().presence(to)), 1, 1);
        return Got { at: at };
    }

    // Ce qu'attend une fonction : la valeur, ou l'adresse d'une grande.
    method(int) given(got: Got, type: Type) { return if (isBig(type)) r.address(got.at) else got.r; }

    // --- Références ---

    method retain(type: Type, got: Got) {
        if (!hasRefs(type)) { return; }
        if (isBig(type)) { eachReference(type, got.at, true); return; }
        retainAddress(got.r, isNullable(type), mayBeFixed(type));
    }

    // Peut-elle désigner un objet rangé dans l'exécutable, comme un texte écrit dans le programme ? Plusieurs tâches s'en servent alors en même
    // temps, et aucune ne doit toucher à son compteur : voir UNTOUCHED dans m_program.gp.
    private method(bool) mayBeFixed(type: Type) {
        return gen.hasTasks && match (underlying(type).shape) {
            String, Function, Enum => true;
            List => gen.hasRows;
            else => isAnyException(type);
        };
    }
    private method skipFixed(p: int, label: int) { r.branchNumber(Test.Less, r.load(Spot { base: p }, -4), 0, label); }

    private method retainAddress(p: int, mayBeNull: bool, mayBeFixed: bool) {
        let end = r.label();
        if (mayBeNull) { r.branchNumber(Test.Equal, p, 0, end); }
        if (mayBeFixed) { skipFixed(p, end); }
        r.addNumber(Spot { base: p, about: About.Count }, 1, 4);
        r.place(end);
    }

    method release(type: Type, got: Got) {
        if (!hasRefs(type)) { return; }
        if (isBig(type)) { eachReference(type, got.at, false); return; }
        releaseAddress(got.r, mayBeFixed(type), isText(underlying(type)));
    }
    method releaseAddress(p: int) { releaseAddress(p, gen.hasTasks, false); }
    private method releaseAddress(p: int, mayBeFixed: bool, isText: bool) {
        let end = r.label();
        let last = r.label();
        r.branchNumber(Test.Equal, p, 0, end);
        if (mayBeFixed) { skipFixed(p, end); }
        r.countDown(Spot { base: p, about: About.Count }, 4, last);
        r.away(last, () => {
            run(if (isText) "destroyText" else "destroy", [p]);
            r.jump(end);
        });
        r.place(end);
    }

    // Retient ou relâche ce que contient une grande valeur. Une valeur T? absente est entièrement à zéro : rien à faire de plus.
    private method eachReference(type: Type, at: Spot, isKept: bool) {
        let base = underlying(type);
        if (gen.countRefs(base) > 3 || base.shape is Fixed) {
            r.call(NONE, gen.references(base, isKept), [r.address(at)]);
            return;
        }
        referencesOf(base, at, isKept);
    }
    // Les champs d'une struct ou les éléments d'un tableau de taille fixe, du dernier au premier quand on les relâche.
    method referencesOf(base: Type, at: Spot, isKept: bool) {
        let act = (type: Type, spot: Spot, isWeak: bool) => {
            if (!isWeak && !hasRefs(type)) { return; }
            if (!isWeak && isBig(type)) { eachReference(type, spot, isKept); return; }
            let p = r.load(spot);
            if (isWeak) { run(if (isKept) "weakRetain" else "weakRelease", [p]); }
            else if (isKept) { retainAddress(p, true, mayBeFixed(type)); } else { releaseAddress(p, mayBeFixed(type), isText(underlying(type))); }
        };
        if (base.shape is Fixed(element, count)) {
            let size = sizeOf(element);
            let i = r.copyOf(r.number(count));
            r.depth++;
            let next = r.label();
            r.place(next);
            r.applyTo(i, Step.Subtract, i, r.number(1));
            act(element, elementAt(r.address(at), i, size, aboutPart(at.about)), false);
            r.branchNumber(Test.NotEqual, i, 0, next);
            r.depth--;
            return;
        }
        let fields = base.symbol!.fields.copy();
        if (!isKept) { fields.reverse(); }
        for (let f in fields) { act(f.type, at.plus(sizes().offset(base.symbol!, f)), f.isWeak()); }
    }

    method release(type: Type, got: Got, isWeak: bool) {
        if (isWeak) { run("weakRelease", [got.r]); } else { release(type, got); }
    }

    // Cette valeur détient une référence.
    method(Got) own(type: Type, got: Got) {
        if (!hasRefs(type)) { return got with { key: 0 }; }
        return keep(type, got, false);
    }
    private method(Got) keep(type: Type, got: Got, isWeak: bool) {
        lastKey++;
        let owned = got with { key: lastKey };
        temps.push(Kept { key: lastKey, got: owned, type: type, isWeak: isWeak });
        return owned;
    }
    // Ce que personne ne relâchera, sauf si une erreur survient d'ici à l'appel de disown.
    method(Got) hold(type: Type, got: Got, isWeak: bool) {
        return if (hasRefs(type)) keep(type, got, isWeak) else got with { key: 0 };
    }
    // Ce qu'il faut faire si une erreur survient d'ici à l'appel de disown.
    method(int) guard(action: () => void) {
        lastKey++;
        temps.push(Kept { key: lastKey, got: Got { }, type: gen.program.types.intType, action: action });
        return lastKey;
    }
    method disown(key: int) {
        for (let i in temps.length - 1..0 by -1) {
            if (temps[i].key == key) { temps.removeAt(i); return; }
        }
    }

    method releaseTemps(mark: int) { while (temps.length > mark) { release(temps.pop()); } }

    // Relâche les temporaires, depuis celui-ci, sur un chemin qui s'en va ; l'autre s'en sert encore.
    method releaseLeaving(first: int) { for (let i in temps.length - 1..first by -1) { release(temps[i]); } }

    method release(k: Kept) {
        if (let action = k.action) { action(); return; }
        if (k.isWalked) { r.addNumber(Spot { base: k.got.r, offset: MAP_WALKERS, about: About.Head }, -1, 4); }
        if (k.isBox) { releaseAddress(k.got.r, false, false); } else { release(k.type, k.got, k.isWeak); }
    }

    // Calcule v et transmet la propriété du résultat à l'appelant.
    method(Got) writeOwned(v: Value) {
        let got = write(v, false);
        if (got.key != 0) { disown(got.key); } else { retain(v.type, got); }
        return got with { key: 0 };
    }

    // De même pour plusieurs valeurs : une erreur dans l'une d'elles relâche celles qui la précèdent.
    method(Got[]) writeAllOwned(values: Value[]) {
        let all: Got[] = [];
        for (let v in values) { all.push(hold(v.type, writeOwned(v), false)); }
        for (let got in all) { if (got.key != 0) { disown(got.key); } }
        return all;
    }

    // La même chose pour une référence faible.
    method(Got) writeWeak(v: Value) {
        let got = write(v, false);
        run("weakRetain", [got.r]);
        return got with { key: 0 };
    }

    method track(got: Got, type: Type, isWeak: bool) {
        if (hasRefs(type)) { locals.push(Kept { key: newKey(), got: got, type: type, isWeak: isWeak }); }
    }
    method(int) newKey() { lastKey++; return lastKey; }

    method releaseLocals(first: int, except: int) {
        for (let i in locals.length - 1..first by -1) { if (locals[i].key != except) { release(locals[i]); } }
    }

    // --- Blocs ---

    method(Nest) enter(isLoop: bool, stop: int, next: int) {
        let nest = Nest { outer: scope, first: locals.length, isLoop: isLoop, stop: stop, next: next, temps: temps.length };
        scope = nest;
        r.mark(MARK_OPEN, 0, NONE);
        return nest;
    }
    method enter() { enter(false, NONE, NONE); }

    // `ends` : l'exécution n'arrive jamais à la fin du bloc.
    method leave(ends: bool) {
        let nest = scope!;
        if (!ends) { releaseLocals(nest.first, 0); }
        while (locals.length > nest.first) { locals.pop(); }
        for (let s in nest.slots) { give(s); }
        scope = nest.outer;
        r.mark(MARK_CLOSE, 0, NONE);
    }

    // --- Erreurs ---

    // À écrire après un appel : s'il a lancé une erreur, on s'en va.
    method checkThrown(risk: Risk) {
        if (!risk.isReal || !gen.hasThrow) { return; }
        let label = r.label();
        r.branchNumber(Test.NotEqual, r.load(gen.thrown()), 0, label);
        r.away(label, () => escape(0));
    }

    // Une erreur est en cours : relâche ce que cette fonction garde, sauf `except`, jusqu'au « try » le plus proche, et y va.
    method escape(except: int) {
        var s = scope;
        while (s != null && s.region == null) { s = s.outer; }
        let region = s?.region;
        for (let i in temps.length - 1..region?.temps ?? 0 by -1) { release(temps[i]); }
        if (s != null && region != null) {
            releaseLocals(s.first, except);
            region.isThrown = true;
            r.jump(region.label);
            return;
        }
        releaseLocals(0, except);
        if (isPart) { r.leave(if (done != NONE) done else r.number(0)); return; }
        if (inConstructor) {
            run("abandon", [self.r]);
            r.leave(r.number(0));
            return;
        }
        let type = result ?? { r.leave(NONE); return; };
        if (isBig(type)) { clear(Spot { base: resultAt }, sizeOf(type)); r.leave(NONE); return; }
        r.leave(nothing(type).r);
    }

    // --- Emplacements : variables, champs et éléments ---

    // L'adresse de cet élément. `list` : celle du premier.
    method(Spot) elementAt(list: int, i: int, size: int) {
        if (let n = r.small(i)) { return Spot { base: list, offset: n * size }; }
        if (size is 1 or 2 or 4 or 8) { return Spot { base: list, index: i, scale: size }; }
        return Spot { base: list, index: r.applyNumber(Step.Multiply, i, size) };
    }

    // Ce que regarde un élément de ce type : tous les accès à un même tableau doivent dire la même chose.
    method(About) aboutItem(element: Type) { return if (hasRefs(element) && !isBig(element)) About.Link else About.Item; }
    method(Spot) elementAt(list: int, i: int, size: int, about: About) { return elementAt(list, i, size) with { about: about }; }

    // Le tableau dont l'adresse est dans ce registre n'en est pas un : il désigne une struct ou un champ, rangé n'importe où. Voir viewOf.
    private let lent: bool[int] = [];
    method lend(list: int) { lent[list] = true; }
    method(bool) isLent(list: int) { return lent.contains(list); }
    method(Spot) headOf(list: int, offset: int) { return Spot { base: list, offset: offset, about: if (isLent(list)) About.Any else About.Head }; }

    method(Spot) boxAt(home: Home) { return Spot { base: home.got.r, offset: HEAD, about: About.Field }; }

    // `isHeld` : l'objet qui contient le champ doit rester en vie pendant que d'autres expressions sont calculées.
    method(Place) placeOf(v: Value, isHeld: bool) {
        match (v.kind) {
            Local(variable) => {
                let home = homes[variable]!;
                if (home.isBox) { return Place { find: () => boxAt(home) }; }
                // Une variable T? dont on sait qu'elle n'est pas null : on accède au T, rangé au début.
                if (isBig(variable.type)) { return Place { find: () => home.got.at, isStable: !variable.isChanged }; }
                return Place { r: home.got.r, isStable: !variable.isChanged };
            }
            This => return if (isChanging || isBig(v.type)) Place { find: () => self.at, isStable: !isChanging }
                else Place { r: self.r, isStable: true };
            Static(symbol) => return Place { find: () => Spot { base: blockBase(gen.staticBlock(symbol)) } };
            Index(base, index) => {
                let count = sizeOfRow(base.type);
                if (count != null) { return placeInFixed(v, base, index, count, isHeld); }
                let list = write(base, !isHeld && isSimple(index)).r;
                let i = write(index, !isHeld).r;
                return Place { isChecked: true, find: () => elementOfList(list, i, v.type, v.span) };
            }
            Field(base, field) => {
                if (isClass(base.type) || isException(base.type) && !isBig(base.type)) {
                    let object = if (isThis(base)) self.r else write(base, !isHeld).r;      // l'objet n'est peut-être pas complet
                    let offset = sizes().offset(base.type.symbol!, field);
                    return Place { find: () => Spot { base: object, offset: offset, about: About.Field } };
                }
                let offset = sizes().offset(base.type.symbol!, field);
                if (isPlace(base)) {
                    let inner = placeOf(base, isHeld);
                    return Place { find: () => inner.spot().plus(offset), isStable: inner.isStable, isChecked: inner.isChecked };
                }
                let at = write(base, false).at;
                return Place { find: () => at.plus(offset), isStable: true };
            }
            else => {
                let got = write(v, false);
                return if (isBig(v.type)) Place { find: () => got.at, isStable: true } else Place { r: got.r, isStable: true };
            }
        }
    }

    method(int?) sizeOfRow(type: Type) { return if (type.shape is Fixed(_, count)) count else null; }

    // Où est l'élément i de ce tableau, une fois l'indice vérifié.
    method(Spot) elementOfList(list: int, i: int, element: Type, span: Span) {
        let length = r.load(Spot { base: list, offset: LIST_LENGTH, about: About.Head });
        panicIf(Test.AboveEqual, i, length, () => run("panicIndex", [i, length, where(span)]));
        return elementAt(r.load(Spot { base: list, offset: LIST_DATA, about: About.Head }), i, sizeOf(element), aboutItem(element));
    }

    // L'élément d'un tableau de taille fixe, rangé là où l'est le tableau.
    method(Place) placeInFixed(v: Value, base: Value, index: Value, count: int, isHeld: bool) {
        let isKnown = constantOf(index) != null;    // et déjà vérifié
        var inner = Place { };
        if (isPlace(base)) { inner = placeOf(base, isHeld || !isSimple(index)); }
        else {
            let at = write(base, false).at;
            inner = Place { find: () => at, isStable: true };
        }
        let i = write(index, !isHeld).r;
        let outer = inner;
        return Place {
            isStable: isKnown && outer.isStable,
            isChecked: !isKnown || outer.isChecked,
            find: () => {
                let row = outer.spot();
                if (isKnown) { return row.plus(constantOf(index)! * sizeOf(v.type)); }
                panicIf(Test.AboveEqual, i, r.number(count), () => run("panicIndex", [i, r.number(count), where(v.span)]));
                let size = sizeOf(v.type);
                if (row.index == NONE && size is 1 or 2 or 4 or 8) { return row with { index: i, scale: size }; }
                return elementAt(r.address(row), i, size, aboutPart(row.about));
            }
        };
    }

    method(Got) load(v: Value, isTransient: bool) {
        let place = placeOf(v, false);
        if (place.r != NONE) {
            if (isWeakPlace(v)) { return own(v.type, Got { r: engine("weakLoad", [place.r]) }); }
            if (place.isStable || isTransient) { return Got { r: place.r }; }
            let kept = Got { r: r.copyOf(place.r) };        // le bloc d'un cas peut la changer dans la suite de l'instruction
            retain(v.type, kept);
            return own(v.type, kept);
        }
        let at = place.spot();
        if (isWeakPlace(v)) { return own(v.type, Got { r: engine("weakLoad", [r.load(at)]) }); }
        let got = loadFrom(at, v.type);
        if (place.isStable || isTransient) { return got; }
        let kept = if (isBig(v.type)) copied(got, v.type) else got;
        if (isLasting(v)) { return kept; }
        retain(v.type, kept);
        return own(v.type, kept);
    }

    // Une valeur que quelqu'un d'autre garde, et que rien ne remplace tant que la variable « let » qui y mène existe : voir c_writer.gp.
    method(bool) isLasting(v: Value) {
        return match (v.kind) {
            Local(variable) => !variable.isVar && !variable.isTaken;
            This => !inConstructor && !isChanging;
            Field(base, field) => (!isClass(base.type) || !field.isVar()) && isLasting(base);
            Unwrap(value) => isLasting(value);
            OrLeave(_, value, _, _) => isLasting(value);
            Convert(value) => isLasting(value);
            Adapt(value) => isLasting(value);
            else => false;
        };
    }

    // --- Expressions ---

    // `isTransient` : l'appelant se sert de la valeur avant d'exécuter quoi que ce soit d'autre ; un champ peut alors être lu sans
    // retenir de référence.
    method(Got) write(v: Value, isTransient: bool) {
        match (v.kind) {
            Integer(value) => return Got { r: r.number(value) };
            Decimal(value) => return Got { r: r.real(value, sizeOf(v.type)) };
            Boolean(value) => return Got { r: r.number(if (value) 1 else 0) };
            Character(code) => return Got { r: r.number(code) };
            Text(value) => return Got { r: literal(value) };
            Null => return nothing(v.type);
            This => return if (isChanging) load(v, isTransient) else writeThis();
            Super => return writeThis();
            Insert(parts) => return Builtins { w: this }.writeInsert(parts, v.type);
            Constant(symbol) => return writeConstant(symbol, v.span);
            Local(variable) => {
                if (!variable.isTaken) { return load(v, isTransient); }
                let home = homes[variable]!;
                return home.got;
            }
            Field, Static => return load(v, isTransient);
            Length(base) => return writeLength(base);
            Access(known, value, result) => return writeAccess(v.type, known, value, result);
            Call(receiver, target, args) => return writeCall(v, receiver, target, args);
            Builtin(receiver, name, args) => return Builtins { w: this }.write(v, receiver, name, args);
            Random(range) => return Builtins { w: this }.writeRandom(v, range);
            Apply(callee, args) => return writeApply(callee, args);
            List(elements) => return writeList(v.type, elements);
            Repeat(value, count) => return writeRepeat(v, value, count);
            Map(keys, values) => return writeMap(v.type, keys, values);
            Index(base, index) => return writeIndex(v, base, index, isTransient);
            Object(symbol, fields) => return writeObject(symbol, fields);
            With(base, fields, last) => return writeWith(base, fields, last);
            Let => return Got { };      // seulement dans une condition : voir writeTests
            Case(which, args) => return writeCase(v.type, which, args);
            Match(choice) => return writeMatch(v.type, choice);
            If(condition, values) => return writeIf(v.type, condition, values);
            Otherwise(known, value, values) => return writeOtherwise(v.type, known, value, values);
            OrLeave(known, value, values, exit) => return writeOrLeave(known, value, values[0], exit, isTransient);
            Lambda(lambda) => return writeLambda(v, lambda);
            Unary(op, operand) => {
                if (op == Op.Not) { return writeTestValue(v, isTransient); }
                let a = write(operand, isTransient).r;
                if (isReal(v.type)) { return Got { r: r.aloneReal(Step.RealNegate, a, sizeOf(v.type)) }; }
                if (op != Op.BitNot) { checkOpposite(a, NONE, v.span); }
                return Got { r: r.alone(if (op == Op.BitNot) Step.Invert else Step.Negate, a) };
            }
            Binary(op, left, right) => {
                if (isTest(op)) { return writeTestValue(v, isTransient); }
                if (isInt(v.type) && let n = constantOf(v)) { return Got { r: r.number(n) }; }
                if (sizeOf(v.type) == 8 && isReal(v.type) && let x = knownReal(v)) { return Got { r: r.real(x, 8) }; }
                let a = write(left, isTransient && isSimple(right)).r;
                let b = write(right, isTransient).r;
                return Got { r: writeArithmetic(op, left.type, a, b, v.span) };
            }
            Is => return writeTestValue(v, isTransient);
            Unwrap(operand) => return writeUnwrap(v, operand, isTransient);
            Convert(value) => return writeConversion(v, value, isTransient);
            Adapt(value) => return writeConversion(v, value, isTransient);
            Invalid => return Got { };
        }
    }

    method(Got) writeThis() {
        become();
        return self;
    }

    // L'objet en construction est complet.
    method become() {
        if (inConstructor && isPart) { run("become", [self.r, typeBlock(owner!.type)]); }
    }

    // --- Tests ---

    method(bool) isTest(op: Op) {
        return match (op) { Equal, NotEqual, Less, LessEqual, Greater, GreaterEqual, And, Or => true; else => false; };
    }

    // Ce que vaut cette condition, si elle ne dépend que de l'option donnée à la commande « gallop » : le moteur s'en sert. Ce qu'il fait
    // alors pour rien n'est pas dans l'exécutable.
    method(bool?) knownCondition(v: Value) {
        if (v.kind is Call(_, target, _) && gen.isMachine(target)) {
            if (target.name() == "isCounting") { return gen.isLeakCheck; }
            if (target.name() == "isTesting") { return gen.isTest; }
            if (target.name() == "hasTasks") { return gen.hasTasks; }
        }
        if (v.kind is Binary(op, left, _) && op == Op.And && knownCondition(left) == false) { return false; }
        return null;
    }

    // Va à cette étiquette si la condition vaut `when`. Les temporaires de la condition sont relâchés avant.
    method branchOn(v: Value, label: int, when: bool) {
        if (let known = knownCondition(v)) {
            if (known == when) { r.jump(label); }
            return;
        }
        match (v.kind) {
            Boolean(value) => {
                if (value == when) { r.jump(label); }
                return;
            }
            Unary(op, operand) => { if (op == Op.Not) { branchOn(operand, label, !when); return; } }
            Is(value, pattern) => {
                let mark = temps.length;
                let got = write(value, true);
                if (temps.length > mark) {      // à relâcher, quelle que soit la réponse
                    let known = r.copyOf(valueOf(proofOf(pattern, value.type, got)));
                    releaseTemps(mark);
                    branchProof(Proof { a: known }, label, when);
                    return;
                }
                let yes = if (when) label else r.label();
                branchPattern(pattern, value.type, got, writeMatchKey(value.type, got), yes);
                if (!when) { r.jump(label); r.place(yes); }
                return;
            }
            Binary(op, left, right) => {
                if (op is And or Or) {
                    if ((op == Op.And) != when) {       // le premier des deux peut suffire
                        branchOn(left, label, when);
                        branchOn(right, label, when);
                        return;
                    }
                    let end = r.label();
                    branchOn(left, end, !when);
                    branchOn(right, label, when);
                    r.place(end);
                    return;
                }
            }
            else => {}
        }
        let mark = temps.length;
        let proof = writeProof(v, true);
        if (temps.length == mark) { branchProof(proof, label, when); return; }
        let known = r.copyOf(valueOf(proof));
        releaseTemps(mark);
        branchProof(Proof { a: known }, label, when);
    }

    method branchProof(p: Proof, label: int, when: bool) {
        if (p.size > 0) { r.branchReal(p.test, p.a, p.b, label, p.size, !when); return; }
        let test = if (when) p.test else opposite(p.test);
        if (p.b == NONE) { r.branchNumber(test, p.a, 0, label); } else { r.branch(test, p.a, p.b, label); }
    }

    // 0 ou 1.
    method(int) valueOf(p: Proof) {
        if (p.size > 0) { return r.setIfReal(p.test, p.a, p.b, p.size); }
        if (p.b != NONE) { return r.setIf(p.test, p.a, p.b); }
        let to = r.register();
        r.emit(Ins { step: Step.SetIf, test: p.test, to: to, a: p.a, n: 0 });
        return to;
    }

    method(Got) writeTestValue(v: Value, isTransient: bool) {
        match (v.kind) {
            Binary(op, left, right) => {
                if (op is And or Or) { return writeLogical(op, left, right, isTransient); }
            }
            else => {}
        }
        return Got { r: valueOf(writeProof(v, isTransient)) };
    }

    method(Got) writeLogical(op: Op, left: Value, right: Value, isTransient: bool) {
        let to = r.copyOf(write(left, isTransient).r);
        let end = r.label();
        r.branchNumber(if (op == Op.And) Test.Equal else Test.NotEqual, to, 0, end);
        let mark = temps.length;
        r.copy(to, write(right, isTransient).r);
        releaseTemps(mark);
        r.place(end);
        return Got { r: to };
    }

    // Une condition, sous la forme d'une comparaison.
    method(Proof) writeProof(v: Value, isTransient: bool) {
        match (v.kind) {
            Unary(op, operand) => {
                if (op == Op.Not) {
                    let p = writeProof(operand, isTransient);
                    if (p.size == 0) { return p with { test: opposite(p.test) }; }
                    return Proof { test: Test.Equal, a: valueOf(p) };       // avec nan, « ! » n'est pas la comparaison contraire
                }
            }
            Binary(op, left, right) => { if (isTest(op) && op != Op.And && op != Op.Or) { return writeComparison(op, left, right, isTransient); } }
            Is(value, pattern) => return proofOf(pattern, value.type, write(value, true));
            else => {}
        }
        return Proof { a: write(v, isTransient).r };
    }

    // Un calcul sur des nombres à virgule écrits dans le programme, comme 1.0 / 3, se fait d'avance.
    private method(double?) knownReal(v: Value) {
        let written = literalOf(v);
        if (isInt(written.type)) {
            let n = constantOf(written);
            return if (n == null) null else double(n);
        }
        if (written.kind is Adapt(value)) { return knownReal(value); }
        if (!isReal(written.type) || sizeOf(written.type) != 8) { return null; }
        if (written.kind is Decimal(value)) { return value; }
        if (written.kind is Unary(op, operand) && let x = knownReal(operand)) { return -x; }
        if (written.kind is Binary(op, left, right) && let a = knownReal(left) && let b = knownReal(right)) {
            return match (op) { Add => a + b; Subtract => a - b; Multiply => a * b; Divide => a / b; else => null; };
        }
        return null;
    }

    private method(Test) testOf(op: Op) {
        return match (op) {
            Equal => Test.Equal; NotEqual => Test.NotEqual; Less => Test.Less; LessEqual => Test.LessEqual; Greater => Test.Greater;
            else => Test.GreaterEqual;
        };
    }

    method(Proof) writeComparison(op: Op, left: Value, right: Value, isTransient: bool) {
        let test = testOf(op);
        if (isNull(left) || isNull(right)) {
            let tested = if (isNull(left)) right else left;
            let got = write(tested, isTransient);
            if (!isNullable(tested.type)) { return Proof { test: test, a: r.number(1) }; }      // déjà testée
            return Proof { test: test, a: presence(tested.type, got) };
        }
        let type = left.type;
        if ((op is Equal or NotEqual) && isNullable(type) && !isObject(underlying(type))) {
            return writeNullableTest(test, left, right, isTransient);
        }
        // Le contenu d'un tableau peut changer dès l'instruction suivante : il est comparé tout de suite.
        let isNow = hasContent(type);
        let a = write(left, (isTransient || isNow) && isSimple(right));
        let b = write(right, isTransient || isNow);
        if (isNow || isText(type)) { return Proof { test: opposite(test), a: writeEqual(type, a, b) }; }
        return Proof { test: test, a: a.r, b: b.r, size: if (isReal(type)) sizeOf(type) else 0 };
    }

    // 1 si ces deux valeurs du même type sont égales, sinon 0.
    method(int) writeEqual(type: Type, a: Got, b: Got) {
        match (type.shape) {
            String => return engine("sameText", [a.r, b.r]);
            Nullable(base) => {
                if (isObject(base)) { return r.setIf(Test.Equal, a.r, b.r); }
                let to = r.register();
                r.call(to, gen.equality(type), [given(a, type), given(b, type)]);
                return to;
            }
            else => {
                if (isReal(type)) { return r.setIfReal(Test.Equal, a.r, b.r, sizeOf(type)); }
                if (!hasContent(type)) { return r.setIf(Test.Equal, a.r, b.r); }
                let to = r.register();
                r.call(to, gen.equality(type), [given(a, type), given(b, type)]);
                return to;
            }
        }
    }

    // Compare deux valeurs du même type T?. Celle qui n'était qu'un T se compare directement au contenu de l'autre.
    method(Proof) writeNullableTest(test: Test, left: Value, right: Value, isTransient: bool) {
        let type = left.type;
        let base = underlying(type);
        let isNow = hasContent(base);
        let first = contentOrSelf(left);
        let second = contentOrSelf(right);
        let a = write(first, (isTransient || isNow) && isSimple(second));
        let b = write(second, isTransient || isNow);
        if (isNullable(first.type) && isNullable(second.type)) { return Proof { test: opposite(test), a: writeEqual(type, a, b) }; }
        let maybe = if (isNullable(first.type)) a else b;
        let sure = if (isNullable(first.type)) b else a;
        if (!isNullable(first.type) && !isNullable(second.type)) { return Proof { test: opposite(test), a: writeEqual(base, a, b) }; }
        let to = r.copyOf(r.number(0));
        let end = r.label();
        r.branchNumber(Test.Equal, presence(type, maybe), 0, end);
        r.copy(to, writeEqual(base, content(type, maybe), sure));
        r.place(end);
        return Proof { test: opposite(test), a: to };
    }

    // --- Calculs ---

    method(int) writeArithmetic(op: Op, type: Type, a: int, b: int, span: Span) {
        if (isReal(type)) {
            if (op is Modulo) { return writeRemainder(sizeOf(type), a, b); }
            let step = match (op) { Add => Step.RealAdd; Subtract => Step.RealSubtract; Multiply => Step.RealMultiply; else => Step.RealDivide; };
            return r.applyReal(step, a, b, sizeOf(type));
        }
        return match (op) {
            Add, Subtract, Multiply => { let to = r.register(); writeSure(to, op, a, b, span); give to; }
            BitAnd => r.apply(Step.And, a, b);
            BitOr => r.apply(Step.Or, a, b);
            BitXor => r.apply(Step.Xor, a, b);
            Divide, Modulo => writeDivision(op == Op.Divide, a, b, span);
            else => writeShift(op, a, b, span);
        };
    }

    // a % b, entre deux nombres à virgule : le moteur le calcule entre des double, et le reste de deux float tient toujours dans un float.
    private method(int) writeRemainder(size: int, a: int, b: int) {
        let wide = (x: int) => if (size == 4) r.aloneReal(Step.Resize, x, 4) else x;
        let to = r.register(true);
        r.call(to, gen.engine("remainderReal"), [wide(a), wide(b)]);
        return if (size == 4) r.aloneReal(Step.Resize, to, 8) else to;
    }

    // Un calcul du programme s'arrête s'il va trop loin ; ceux de la bibliothèque savent ce qu'ils font.
    method(bool) isSure() { return !file.isLibrary && !isWrapped; }

    // to = a + b, a - b ou a * b.
    method writeSure(to: int, op: Op, a: int, b: int, span: Span) {
        var step = match (op) { Add => Step.Add; Subtract => Step.Subtract; else => Step.Multiply; };
        var second = b;
        if (step is Subtract && let n = r.small(b)) { step = Step.Add; second = r.number(-n); }
        if (isSure()) {
            let label = r.label();
            r.branch(overTest(step), a, second, label);
            r.away(label, () => writeTooFar(a, b, match (op) { Add => '+'; Subtract => '-'; else => '*'; }, span));
        }
        r.applyTo(to, step, a, second);
    }
    // Arrête le programme : « a signe b » ne tient pas dans un int.
    method writeTooFar(a: int, b: int, sign: char, span: Span) {
        run("panicFar", [a, b, r.number(int(sign)), where(span)]);
        r.stop();
    }
    // Le plus petit int n'a pas d'opposé : enlever 1 le dépasse aussi, et lui seul. `by` : la division par -1 qui le demande ; ou NONE.
    method checkOpposite(a: int, by: int, span: Span) {
        if (!isSure()) { return; }
        let label = r.label();
        r.branchNumber(Test.SubOver, a, 1, label);
        r.away(label, () => writeTooFar(a, if (by == NONE) a else by, if (by == NONE) '(' else '/', span));
    }

    method(int) writeDivision(isQuotient: bool, a: int, b: int, span: Span) {
        let step = if (isQuotient) Step.Divide else Step.Modulo;
        let known = r.numbers[b];
        if (known != null && known != 0 && known != -1) { return r.apply(step, a, b); }
        // Sans signe, seul 0 n'est pas plus grand que 0, et seul -1 est le plus grand : m_loops.gp voit ainsi que l'on ne cherche pas null.
        panicIf(Test.BelowEqual, b, r.number(0), () => run("panic", [literal("On ne peut pas diviser par zéro.\nPourquoi : "
            + (if (isQuotient) "une division par 0 n'a pas de résultat." else "le reste d'une division par 0 n'existe pas.")), where(span)]));
        // -1 : le plus petit entier divisé par -1 arrêterait le processeur.
        let to = r.register();
        let other = r.label();
        let end = r.label();
        r.branchNumber(Test.AboveEqual, b, -1, other);
        r.applyTo(to, step, a, b);
        r.away(other, () => {
            if (isQuotient) { checkOpposite(a, b, span); }
            r.copy(to, if (isQuotient) r.alone(Step.Negate, a) else r.number(0));
            r.jump(end);
        });
        r.place(end);
        return to;
    }

    // Décaler de 64 bits ou plus fait sortir tous les bits ; d'un nombre négatif, le programme s'arrête.
    method(int) writeShift(op: Op, a: int, b: int, span: Span) {
        let step = if (op == Op.ShiftLeft) Step.ShiftLeft else if (op == Op.ShiftRight) Step.ShiftRight else Step.ShiftZero;
        let known = r.numbers[b];
        if (known != null && known >= 0 && known < 64) { return r.applyNumber(step, a, known); }
        let to = r.register();
        let far = r.label();
        let end = r.label();
        r.branchNumber(Test.Above, b, 63, far);
        r.applyTo(to, step, a, b);
        r.away(far, () => {
            let fine = r.label();
            r.branchNumber(Test.GreaterEqual, b, 0, fine);
            run("panicShift", [b, where(span)]);
            r.stop();
            r.place(fine);
            r.copy(to, if (op == Op.ShiftRight) r.applyNumber(Step.ShiftRight, a, 63) else r.number(0));
            r.jump(end);
        });
        r.place(end);
        return to;
    }

    // --- Constantes ---

    method(Got) writeConstant(c: ConstantSymbol, span: Span) {
        if (let reader = c.reader) { return callForeign(reader, [], span); }
        if (sizeOfRow(c.type) != null) { return Got { at: Spot { base: blockBase(gen.constant(c)) } }; }
        return write(c.value!, true);
    }

    method(Got) writeLength(base: Value) {
        let count = sizeOfRow(base.type);
        if (count != null) {        // connue d'avance ; mais la base peut être un appel, ou un élément à vérifier
            write(base, true);
            return Got { r: r.number(count) };
        }
        let list = write(base, true).r;
        if (!isText(base.type)) { return Got { r: r.load(Spot { base: list, offset: if (isMap(base.type)) MAP_LENGTH else LIST_LENGTH, about: About.Head }) }; }
        // Un texte ne compte ses caractères qu'une fois.
        let to = r.copyOf(r.load(Spot { base: list, offset: TEXT_CHARS, about: About.Head }, 4));
        let unknown = r.label();
        let end = r.label();
        r.branchNumber(Test.Equal, to, 0, unknown);
        r.away(unknown, () => {
            r.copy(to, engine("countChars", [list]));
            r.jump(end);
        });
        r.place(end);
        return Got { r: to };
    }

    // --- Tableaux et dictionnaires ---

    method(Got) writeList(type: Type, elements: Value[]) {
        let values = writeAllOwned(elements);
        let element = elementOf(type);
        let size = sizeOf(element);
        if (sizeOfRow(type) != null) {
            let at = slot(sizeOf(type));
            for (let i, value in values) { storeTo(at.plus(i * size), value, element); }
            return own(type, Got { at: at });
        }
        let list = engine("newList", [typeBlock(type), r.number(values.length), r.number(size)]);
        if (values.length > 0) {
            let data = r.load(Spot { base: list, offset: LIST_DATA, about: About.Head });
            for (let i, value in values) { storeTo(Spot { base: data, offset: i * size }, value, element); }
        }
        return own(type, Got { r: list });
    }

    method(Got) writeRepeat(v: Value, value: Value, count: Value) {
        let element = elementOf(v.type);
        let size = sizeOf(element);
        let row = sizeOfRow(v.type);
        var list = Got { };
        var end = NONE;
        if (row != null) {
            end = r.number(row);
            list = Got { at: slot(sizeOf(v.type)) };
            if (hasRefs(v.type)) { clear(list.at, sizeOf(v.type)); }
        } else {
            end = write(count, true).r;
            panicIf(Test.Less, end, r.number(0), () => run("panicSize", [end, where(count.span)]));
            list = Got { r: engine("newList", [typeBlock(v.type), end, r.number(size)]) };
            if (hasRefs(element)) { run("clearList", [list.r, r.number(size)]); }       // une erreur peut interrompre le remplissage
        }
        let kept = own(v.type, list);
        let isZero = constantOf(value) != null && constantOf(value)! == 0 && !isReal(element);
        if (isZero && !hasRefs(element)) {      // le cas le plus courant : [0; 1000]
            if (row != null) { clear(list.at, sizeOf(v.type)); } else { run("clearList", [list.r, r.number(size)]); }
            return kept;
        }
        eachUpTo(end, i => {
            let mark = temps.length;
            let got = writeOwned(value);
            let start = if (row != null) r.address(list.at) else r.load(Spot { base: list.r, offset: LIST_DATA, about: About.Head });
            storeTo(elementAt(start, i, size, if (row != null) About.Any else aboutItem(element)), got, element);
            releaseTemps(mark);
        });
        return kept;
    }

    // Une boucle de 0 jusqu'à `end`, non compris.
    method eachUpTo(end: int, body: (int) => void) {
        let i = r.copyOf(r.number(0));
        let stop = r.label();
        r.branch(Test.GreaterEqual, i, end, stop);
        r.depth++;
        let next = r.label();
        r.place(next);
        body(i);
        r.applyTo(i, Step.Add, i, r.number(1));
        r.branch(Test.Less, i, end, next);
        r.depth--;
        r.place(stop);
    }

    method(Got) writeMap(type: Type, keys: Value[], values: Value[]) {
        let map = own(type, Got { r: newMap(type) });
        for (let i, item in keys) {
            let key = write(item, false);
            storeInMap(type, map.r, key, writeOwned(values[i]));
        }
        return map;
    }

    method(int) newMap(type: Type) { return engine("newMap", [typeBlock(type), r.number(keySize(type)), r.number(sizeOf(elementOf(type)))]); }

    method(int) findInMap(type: Type, map: int, key: Got) {
        let to = r.register();
        r.call(to, gen.mapSearch(keyOf(type)), [map, given(key, keyOf(type))]);
        return to;
    }

    // Range la valeur, dont la référence est transmise au dictionnaire.
    method storeInMap(type: Type, map: int, key: Got, value: Got) {
        let element = elementOf(type);
        let i = r.register();
        r.call(i, gen.mapPlace(keyOf(type)), [map, given(key, keyOf(type))]);
        let at = valueAt(type, map, i);
        if (!hasRefs(element)) { storeTo(at, value, element); return; }
        let old = copied(loadFrom(at, element), element);       // à zéro pour une nouvelle clé
        storeTo(at, value, element);
        release(element, old);
    }

    method(Spot) valueAt(type: Type, map: int, i: int) {
        return elementAt(r.load(Spot { base: map, offset: MAP_VALUES, about: About.Head }), i, entrySize(type), aboutItem(elementOf(type)));
    }
    method(Spot) keyAt(type: Type, map: int, i: int) {
        return elementAt(r.load(Spot { base: map, offset: MAP_KEYS, about: About.Head }), i, entrySize(type), aboutItem(keyOf(type)));
    }
    // Une clé plus petite qu'un int en prend toute la place : le moteur les compare toutes de la même façon.
    private method(int) keySize(type: Type) { return if (isStruct(keyOf(type))) sizeOf(keyOf(type)) else 8; }
    private method(int) entrySize(type: Type) { return keySize(type) + sizeOf(elementOf(type)); }

    method(Got) writeIndex(v: Value, base: Value, index: Value, isTransient: bool) {
        if (isMap(base.type)) { return writeMapIndex(v.type, base, index, isTransient); }
        if (!isText(base.type)) { return load(v, isTransient); }
        let text = write(base, isSimple(index)).r;
        let i = write(index, true).r;
        // Un texte sans accent : chaque caractère est un octet.
        let to = r.register();
        let slow = r.label();
        let end = r.label();
        let length = r.load(Spot { base: text, offset: TEXT_LENGTH, about: About.Head }, 4);
        r.branch(Test.NotEqual, length, r.load(Spot { base: text, offset: TEXT_CHARS, about: About.Head }, 4), slow);
        r.branch(Test.AboveEqual, i, length, slow);
        r.loadTo(to, Spot { base: text, index: i, offset: TEXT_DATA, about: About.Head }, 1);
        r.away(slow, () => {
            r.copy(to, engine("charAt", [text, i, where(v.span)]));
            r.jump(end);
        });
        r.place(end);
        return Got { r: to };
    }

    method(Got) writeMapIndex(type: Type, base: Value, index: Value, isTransient: bool) {
        let map = write(base, isSimple(index)).r;
        let key = write(index, true);
        let i = findInMap(base.type, map, key);
        let element = elementOf(base.type);
        let to = room(type);
        set(to, nothing(type), type);
        let end = r.label();
        r.branchNumber(Test.Less, i, 0, end);
        set(to, optionalOf(type, element, loadFrom(valueAt(base.type, map, i), element)), type);
        r.place(end);
        if (isTransient) { return to; }
        retain(type, to);
        return own(type, to);
    }

    // --- Appels ---

    method(Got) writeCall(v: Value, receiver: Value?, target: MethodSymbol, args: Value[]) {
        if (gen.isMachine(target)) { return Builtins { w: this }.writeMachine(v, target, args); }
        if (let header = target.decl.header) {
            if (header.isShared() || !target.module.isLibrary) {
                if (gen.hasTasks && target.params.any(p => holdsAddress(p))) { r.store(gen.site(), where(v.span)); }
                return callForeign(target, args, v.span);
            }
            return callTwin(v, target, args);
        }
        if (receiver != null && target.changedAt != null) { return writeChange(v, receiver, target, args); }
        let given: int[] = [];
        var function = NONE;
        if (receiver != null && target.host != null) {
            given.push(this.given(write(receiver, false), receiver.type));
        } else if (receiver != null) {
            let from = underlying(receiver.type).symbol!;
            given.push(this.given(write(receiver, false), underlying(receiver.type)));
            function = if (isSuper(receiver)) gen.callee(target) else gen.chosen(target, from);
        }
        for (let a in args) { given.push(this.given(write(a, false), a.type)); }
        if (function == NONE) { function = gen.callee(target); }
        // Une erreur lancée par ce que le langage fournit montre la ligne du programme qui s'en sert.
        if (target.module.isLibrary && (target.risk.isReal || gen.hasTasks) && !file.isLibrary) { r.store(gen.site(), where(v.span)); }
        return finishCall(v.type, target.risk, given, (to, all) => r.call(to, function, all, site(v.span, target.name())));
    }

    // Une fonction ou une variable du C : voir m_foreign.gp.
    private method(Got) callForeign(target: MethodSymbol, args: Value[], span: Span) {
        let given: int[] = [];
        for (let i, a in args) {
            if (!isFunction(target.params[i])) { given.push(this.given(write(a, false), a.type)); continue; }
            let bare = bareOf(a);
            let l = lambdaOf(bare) ?? { given.push(r.number(0)); continue; };
            gen.lambda(l, bare, this);
            let code = gen.callback(gen.lambdaCode(l), target, i, gen.placeOf(file, bare.span));
            if (target.decl.header!.isShared()) { given.push(r.function(code)); continue; }
            let real = r.register();
            r.callC(real, r.load(gen.bridgeOf(this, gen.bridge.placeOf(code, underlying(target.params[i])))), [r.function(code)], [], NONE, NONE);
            given.push(real);
        }
        return finishCall(target.result, target.risk, given, (to, all) => {
            r.store(gen.called(), block(gen.callNote(gen.placeOf(file, span), target.name())));
            // Celle dont une méthode de Gallop donne l'adresse peut mener à d'autres appels : voir findAddress, dans m_foreign.gp.
            if (target.decl.header!.isFound) { r.call(to, gen.foreign(target), all, site(span, target.name())); } else { r.call(to, gen.foreign(target), all); }
        });
    }

    // Écrit l'appel, et range son résultat s'il en a un. Une grande valeur est rangée là où l'appelant le demande.
    method(Got) finishCall(type: Type, risk: Risk, args: int[], call: (int, int[]) => void) {
        if (isVoid(type)) {
            call(NONE, args);
            checkThrown(risk);
            return Got { };
        }
        if (isBig(type)) {
            let at = slot(sizeOf(type));
            call(NONE, [r.address(at)] + args);
            checkThrown(risk);
            return own(type, Got { at: at });
        }
        let to = r.register(isReal(type));
        call(to, args);
        checkThrown(risk);
        return own(type, Got { r: to });
    }

    // Appelle une méthode qui modifie une struct, là où celle-ci est rangée.
    method(Got) writeChange(v: Value, receiver: Value, target: MethodSymbol, args: Value[]) {
        let place = placeOf(receiver, true);
        let others = args.map(a => given(write(a, false), a.type));
        var result = Got { };
        change(receiver.type, place, at => {
            result = finishCall(v.type, Risk { }, [r.address(at)] + others, (to, all) => r.call(to, gen.callee(target), all, site(v.span, target.name())));
        });
        checkThrown(target.risk);       // après avoir rangé la struct : ce qui est modifié le reste
        return result;
    }

    // Une action qui modifie la valeur rangée à cet endroit. Un élément de tableau fait exception : l'action pourrait agrandir le tableau,
    // et donc le déplacer. Elle reçoit une copie, qui remplace ensuite l'élément.
    method change(type: Type, place: Place, action: (Spot) => void) {
        if (!place.isChecked) { action(place.spot()); return; }
        let copy = copied(loadFrom(place.spot(), type), type);
        retain(type, copy);
        let kept = hold(type, copy, false);
        action(copy.at);
        disown(kept.key);
        let at = place.spot();
        let old = copied(loadFrom(at, type), type);
        storeTo(at, copy, type);
        release(type, old);
    }

    method(Got) writeApply(callee: Value, args: Value[]) {
        let function = write(callee, false).r;
        let given = [function];
        for (let a in args) { given.push(this.given(write(a, false), a.type)); }
        return apply(function, given, elementOf(callee.type));
    }
    method(Got) apply(function: int, args: int[], result: Type) {
        let code = r.load(Spot { base: function, offset: CODE });
        return finishCall(result, gen.applied, args, (to, all) => r.callAt(to, code, all));
    }

    // --- Objets et enums ---

    // Calcule la valeur par défaut d'un champ, prête à y être rangée.
    method(Got) writeDefault(field: FieldSymbol) {
        let got = finishCall(field.type, field.risk, [], (to, all) => r.call(to, gen.defaultOf(field), all));
        if (got.key != 0) { disown(got.key); }
        if (field.isWeak()) {       // l'objet par défaut n'a pas d'autre propriétaire
            run("weakRetain", [got.r]);
            releaseAddress(got.r);
        }
        return got with { key: 0 };
    }

    method(int) allocate(size: int, type: int) { return engine("newOfKind", [r.number(kindOf(size)), type]); }

    // `Noeud { gauche: arbre(n - 1), droite: arbre(n - 1) }` : la place de l'objet est prise avant celle des objets qu'il contiendra. Ils se suivent
    // alors en mémoire dans l'ordre où on les parcourra, du premier au dernier. Donne NONE quand ses valeurs n'en créent pas de semblables.
    private var early: int = 0;             // ce qu'il faut faire de cette place si une erreur survient avant qu'elle ne soit remplie
    private method(int) reserve(symbol: TypeSymbol?, values: Value[], size: int, type: int) {
        early = 0;
        if (!values.any(v => makes(v, symbol))) { return NONE; }
        let made = r.copyOf(allocate(size, type));
        early = guard(() => run("dropRoom", [made]));
        return made;
    }
    private method(bool) makes(v: Value, symbol: TypeSymbol?) {
        return match (v.kind) {
            Adapt(inner) => makes(inner, symbol);
            Call(receiver, target, args) => symbol != null && underlying(v.type).symbol == symbol;
            else => false;
        };
    }

    method(Got) writeObject(symbol: TypeSymbol, given: GivenField[]) {
        let isObject = symbol.isClass();
        let size = if (isObject) sizes().objectSize(symbol) else sizeOf(symbol.type);
        let ready = if (isObject) reserve(symbol, given.map(g => g.value), size, typeBlock(symbol.type)) else NONE;
        let isReady = early;
        let values: Got[int] = [];      // calculées dans l'ordre où elles sont écrites
        let keep = (f: FieldSymbol, got: Got) => { values[f.index] = hold(f.type, got, f.isWeak()); };
        for (let g in given) {
            let f = g.field!;
            keep(f, if (f.isWeak()) writeWeak(g.value) else writeOwned(g.value));
        }
        for (let f in symbol.fields) { if (!values.contains(f.index) && f.decl.value != null) { keep(f, writeDefault(f)); } }
        for (let f in symbol.fields) { if (let got = values[f.index]) { if (got.key != 0) { disown(got.key); } } }
        if (ready != NONE) { disown(isReady); }
        let made = if (!isObject) Got { at: slot(size) } else Got { r: if (ready != NONE) ready else allocate(size, typeBlock(symbol.type)) };
        let start = if (isObject) Spot { base: made.r } else made.at;
        for (let f in symbol.fields) {
            let at = start.plus(sizes().offset(symbol, f));
            if (let got = values[f.index]) { storeTo(at, got, f.type); } else { clear(at, sizeOf(f.type)); }
        }
        return own(symbol.type, made);
    }

    // objet with { champ: valeur } : la copie est faite d'abord, puis chaque valeur y prend sa place.
    method(Got) writeWith(base: Value, given: GivenField[], last: MethodSymbol?) {
        let type = base.type;
        let symbol = type.symbol!;
        var copy = Got { };
        if (symbol.isClass()) {
            let source = write(base, true).r;
            copy = Got { r: r.register() };
            // La classe de l'objet n'est peut-être pas celle que l'on connaît ici.
            let description = r.load(Spot { base: source, offset: 8 });
            r.callAt(copy.r, r.load(Spot { base: description, offset: TYPE_TWIN }), [source]);
            gen.typeBlock(type);
        } else { copy = copied(writeOwned(base), type); }
        let kept = hold(type, copy, false);
        let start = if (symbol.isClass()) Spot { base: copy.r } else copy.at;
        for (let g in given) {
            let f = g.field!;
            let at = start.plus(sizes().offset(symbol, f));
            let value = if (f.isWeak()) writeWeak(g.value) else writeOwned(g.value);
            if (f.isWeak() || hasRefs(f.type)) { release(f.type, loadFrom(at, f.type), f.isWeak()); }
            storeTo(at, value, f.type);
        }
        if (kept.key != 0) { disown(kept.key); }
        if (last == null) { return own(type, copy); }
        let to = slot(sizeOf(type));
        r.call(NONE, gen.callee(last), [r.address(to), r.address(copy.at)]);
        return own(type, Got { at: to });
    }

    method(Got) writeCase(type: Type, which: CaseSymbol, args: Value[]) {
        if (!hasRefs(type)) { return Got { r: r.number(which.index) }; }
        if (args.length == 0) { return Got { r: block(gen.caseBlock(type, which)) }; }
        let layout = sizes().ofCase(which);
        let size = roundUp(layout.size, 8);
        let ready = reserve(underlying(type).symbol, args, size, typeBlock(type));
        let isReady = early;
        let values = writeAllOwned(args);
        if (ready != NONE) { disown(isReady); }
        let made = if (ready != NONE) ready else allocate(size, typeBlock(type));
        r.storeNumber(Spot { base: made, offset: CASE_TAG }, which.index, 8);
        for (let i, value in values) { storeTo(Spot { base: made, offset: layout.offsets[i] }, value, which.fields[i].type); }
        return own(type, Got { r: made });
    }

    // --- Choix ---

    // Ce que regardent les tests d'un match : le numéro du cas d'un enum, ou celui de la classe d'un objet, lu une seule fois ; -1 si la
    // valeur est null. Pour une autre valeur, elle-même.
    method(int) writeMatchKey(type: Type, got: Got) {
        let base = underlying(type);
        if (!isEnum(base) && !isObject(base)) { return NONE; }
        let read = () => {
            if (isObject(base)) { return r.load(Spot { base: r.load(Spot { base: got.r, offset: 8, about: About.Field }), offset: TYPE_NUMBER, about: About.Head }); }
            if (hasRefs(base)) { return r.load(Spot { base: got.r, offset: CASE_TAG, about: About.Field }); }
            return content(type, got).r;
        };
        if (!isNullable(type)) { return read(); }
        let key = r.copyOf(r.number(-1));
        let end = r.label();
        r.branchNumber(Test.Equal, presence(type, got), 0, end);
        r.copy(key, read());
        r.place(end);
        return key;
    }

    // Va à cette étiquette si la valeur correspond à ce motif.
    method branchPattern(p: TypedPattern, type: Type, got: Got, key: int, label: int) {
        let base = underlying(type);
        // Une valeur null ne correspond qu'au motif null.
        let present = (test: () => void) => {
            if (!isNullable(type)) { test(); return; }
            let end = r.label();
            r.branchNumber(Test.Equal, presence(type, got), 0, end);
            test();
            r.place(end);
        };
        match (p.kind) {
            Null => {
                if (key != NONE) { r.branchNumber(Test.Equal, key, -1, label); }
                else { r.branchNumber(Test.Equal, presence(type, got), 0, label); }
            }
            Type(symbol, _) => { for (let c in gen.classesOf(symbol)) { r.branchNumber(Test.Equal, key, gen.numberOf(c), label); } }
            Case(which, _) => r.branchNumber(Test.Equal, key, which.index, label);
            Range(first, last) => present(() => {
                let x = content(type, got).r;
                let end = r.label();
                r.branch(Test.Less, x, r.number(first), end);
                r.branch(Test.LessEqual, x, r.number(last), label);
                r.place(end);
            });
            Value(value) => present(() => {
                let x = content(type, got);
                branchProof(Proof { a: writeEqual(base, x, write(value, true)) }, label, true);
            });
            OneOf(patterns) => { for (let one in patterns) { branchPattern(one, type, got, key, label); } }
            Invalid => {}
        }
    }

    // valeur is motif, sans rien nommer.
    private method(Proof) proofOf(pattern: TypedPattern, type: Type, got: Got) {
        let key = writeMatchKey(type, got);
        match (pattern.kind) {      // une seule comparaison suffit
            Case(which, _) => return Proof { test: Test.Equal, a: key, b: r.number(which.index) };
            else => {}
        }
        let to = r.copyOf(r.number(1));
        let end = r.label();
        branchPattern(pattern, type, got, key, end);
        r.copy(to, r.number(0));
        r.place(end);
        return Proof { a: to };
    }

    // Déclare ce que nomme ce motif, qui a reconnu cette valeur : des données qui lui sont empruntées.
    method nameParts(p: TypedPattern, type: Type, got: Got) {
        match (p.kind) {
            Type(_, name) => { if (let variable = name?.variable) { house(variable, Home { got: Got { r: got.r } }); } }
            Case(which, bindings) => {
                let layout = sizes().ofCase(which);
                for (let i, binding in bindings) {
                    if (let variable = binding.variable) {
                        house(variable, Home { got: loadFrom(Spot { base: got.r, offset: layout.offsets[i], about: About.Field }, variable.type) });
                    }
                }
            }
            else => {}
        }
    }

    // Les cas d'un match : tous les tests d'abord, puis le corps de chacun. Le dernier cas n'a pas besoin de test : la vérification a
    // montré que tout est traité.
    method writeArms(choice: TypedChoice, got: Got, body: (int) => void) {
        let type = choice.value.type;
        let key = writeMatchKey(type, got);
        let labels = choice.arms.map(a => r.label());
        let last = choice.arms.length - 1;
        for (let i, arm in choice.arms) {
            if (i == last) { break; }
            for (let p in arm.patterns) { branchPattern(p, type, got, key, labels[i]); }
        }
        let end = r.label();
        r.jump(labels[last]);
        for (let i, arm in choice.arms) {
            r.place(labels[i]);
            r.inside(() => {
                for (let p in arm.patterns) { nameParts(p, type, got); }
                body(i);
            });
            r.jump(end);
        }
        r.place(end);
    }

    method(Got) writeMatch(type: Type, choice: TypedChoice) {
        let got = write(choice.value, false);
        if (!choice.arms.any(a => a.value == null)) {
            let to = room(type);
            writeArms(choice, got, i => writeResult(to, choice.arms[i].value!));
            return own(type, to);
        }
        // Un « finally » peut lancer une erreur après « give » : la valeur a donc un propriétaire dès le départ.
        let to = copied(nothing(type), type);
        if (!isBig(type)) { vary(to.r); }
        let owned = own(type, to);
        let line = r.line; let column = r.column;
        writeArms(choice, got, i => {
            let arm = choice.arms[i];
            if (let value = arm.value) { writeResult(to, value); return; }
            let outer = giver;
            let end = r.label();
            enter();
            giver = Giver { to: to, scope: scope!, end: end, mayGiveAgain: arm.mayGiveAgain };
            StatementWriter { w: this }.write(arm.body!);
            leave(true);
            giver = outer;
            r.place(end);
        });
        r.line = line; r.column = column;
        r.mark(MARK_ASIDE, line, NONE);
        return owned;
    }

    // Un « if » dont la condition nomme des valeurs : à la fin du premier bloc, donc avant le « else », les noms disparaissent. `first` et
    // `second` écrivent les deux branches ; le premier dit si l'on n'arrive jamais à sa fin.
    method writeNamed(tests: Value[], first: () => bool, second: (() => void)?) {
        let no = r.label();
        let end = r.label();
        enter();
        writeTests(tests, no);
        leave(first());
        r.jump(end);
        r.place(no);
        if (second != null) { second(); }
        r.place(end);
    }

    // Va à l'étiquette `no` dès que l'un de ces tests est faux, après avoir relâché ce que les précédents gardaient.
    method writeTests(tests: Value[], no: int) {
        let first = scope!.first;
        for (let test in tests) {
            let fail = r.label();
            match (test.kind) {
                Let(variable, value) => {
                    let got = writeTested(value);
                    r.branchNumber(Test.Equal, presence(value.type, got), 0, fail);
                    writeFailure(fail, first, no);
                    let content = content(value.type, got);
                    house(variable, Home { got: content with { key: 0 } });
                    if (!isLasting(value)) { track(content, variable.type, false); }
                    continue;
                }
                Is(value, pattern) => {
                    if (givesNames(pattern)) {
                        let got = writeTested(value);
                        if (!isLasting(value)) { track(got, value.type, false); }       // elle vit aussi longtemps que ses parties
                        let yes = r.label();
                        branchPattern(pattern, value.type, got, writeMatchKey(value.type, got), yes);
                        r.jump(fail);
                        writeFailure(fail, first, no);
                        r.place(yes);
                        nameParts(pattern, value.type, got);
                        continue;
                    }
                }
                else => {}
            }
            branchOn(test, fail, false);
            writeFailure(fail, first, no);
        }
    }
    private method writeFailure(fail: int, first: int, no: int) {
        r.away(fail, () => {
            releaseLocals(first, 0);
            r.jump(no);
        });
    }

    // La valeur que nomme un test, ou dont il nomme les parties.
    private method(Got) writeTested(value: Value) {
        let mark = temps.length;
        let got = if (isLasting(value)) write(value, true) else writeOwned(value);
        let kept = settle(value.type, got, false);
        releaseTemps(mark);
        return kept;
    }

    method(Got) writeIf(type: Type, condition: Value, values: Value[]) {
        let to = room(type);
        let tests = testsOf(condition);
        if (tests.length > 0) {
            let choose = (v: Value) => {
                writeResult(to, v);
                return false;
            };
            writeNamed(tests, () => choose(values[0]), () => { choose(values[1]); });
            return own(type, to);
        }
        let no = r.label();
        let end = r.label();
        branchOn(condition, no, false);
        writeResult(to, values[0]);
        r.jump(end);
        r.place(no);
        writeResult(to, values[1]);
        r.place(end);
        return own(type, to);
    }

    // objet?.nom : l'objet est calculé une seule fois, et le reste seulement s'il n'est pas null.
    method(Got) writeAccess(type: Type, known: Variable, value: Value, result: Value) {
        let object = settle(value.type, write(value, false), false);
        let to = if (isVoid(type)) Got { } else room(type);
        if (!isVoid(type)) { set(to, nothing(type), type); }
        let end = r.label();
        r.branchNumber(Test.Equal, presence(value.type, object), 0, end);
        house(known, Home { got: content(value.type, object) with { key: 0 } });
        if (isVoid(type)) {
            let mark = temps.length;
            write(result, true);
            releaseTemps(mark);
        } else { writeResult(to, result); }
        r.place(end);
        return if (isVoid(type)) Got { } else own(type, to);
    }

    // valeur ?? autre : la référence que détient la valeur passe au résultat.
    method(Got) writeOtherwise(type: Type, known: Variable, value: Value, values: Value[]) {
        let object = settle(value.type, writeOwned(value), false);
        let to = room(type);
        let no = r.label();
        let end = r.label();
        r.branchNumber(Test.Equal, presence(value.type, object), 0, no);
        house(known, Home { got: own(known.type, content(value.type, object)) });
        writeResult(to, values[0]);
        r.jump(end);
        r.place(no);
        writeResult(to, values[1]);
        r.place(end);
        return own(type, to);
    }

    // valeur ?? return null : la valeur elle-même si elle n'est pas null ; sinon, on s'en va, à l'écart du chemin habituel.
    method(Got) writeOrLeave(known: Variable, value: Value, stays: Value, exit: TypedStmt, isTransient: bool) {
        let type = value.type;
        let got = write(value, isTransient);
        let no = r.label();
        r.branchNumber(Test.Equal, presence(type, got), 0, no);
        r.away(no, () => StatementWriter { w: this }.writeExit(exit));
        house(known, Home { got: if (isOptional(type)) moveTo(known.type, got, content(type, got)) else got });
        return write(stays, isTransient);
    }

    method writeResult(to: Got, v: Value) {
        let mark = temps.length;
        let got = writeOwned(v);
        set(to, got, v.type);
        releaseTemps(mark);
    }

    // --- Conversions ---

    method(Got) writeConversion(v: Value, value: Value, isTransient: bool) {
        let to = v.type;
        let from = value.type;
        let got = write(value, isTransient);
        if (isOptional(to)) { return if (isOptional(from)) got else moveTo(to, got, optionalOf(to, from, got)); }
        if (isObject(underlying(to)) || isNullable(to) || to == from) { return got; }      // même représentation
        if (isChar(to)) {
            let code = if (isReal(from)) toWhole(got.r, from) else got.r;
            return Got { r: engine("toChar", [code, where(v.span)]) };
        }
        if (isReal(to)) {
            if (!isReal(from)) { return Got { r: r.aloneReal(Step.ToReal, got.r, sizeOf(to)) }; }
            return Got { r: r.aloneReal(Step.Resize, got.r, sizeOf(from)) };
        }
        return if (isReal(from)) Got { r: toWhole(got.r, from) } else got;
    }

    // Sans la virgule. Hors limites, l'entier le plus proche ; nan donne 0.
    method(int) toWhole(a: int, type: Type) {
        let to = r.copyOf(r.wholeOf(a, sizeOf(type)));
        let odd = r.label();
        let end = r.label();
        r.branch(Test.Equal, to, r.number(1 << 63), odd);
        r.away(odd, () => {
            let real = if (sizeOf(type) == 4) r.aloneReal(Step.Resize, a, 4) else a;
            r.copy(to, engine("clampReal", [real]));
            r.jump(end);
        });
        r.place(end);
        return to;
    }

    // `now` : la même valeur que `got`, sous une autre forme. Elle garde ce que `got` possède, sans le retenir deux fois.
    method(Got) moveTo(type: Type, got: Got, now: Got) {
        if (got.key == 0) { return now with { key: 0 }; }
        disown(got.key);
        return own(type, now);
    }

    method(Got) writeUnwrap(v: Value, operand: Value, isTransient: bool) {
        let got = write(operand, isTransient);
        let type = operand.type;
        if (!isNullable(type)) { return got; }       // la vérification l'avait déjà prouvé
        panicIf(Test.Equal, presence(type, got), r.number(0),
            () => run("panic", [literal(NULL_USED), where(v.span)]));
        if (!isOptional(type)) { return got; }
        return moveTo(underlying(type), got, content(type, got));
    }

    // --- Fonctions x => ... ---

    method(Got) writeLambda(v: Value, l: Lambda) {
        let kept = gen.lambda(l, v, this);
        if (kept.size == CAPTURES) { return Got { r: block(gen.functionBlock(l)) }; }       // rien à garder : un seul objet suffit
        let bound = if (let value = l.boundValue) writeOwned(value) else Got { };
        let f = allocate(kept.size, block(gen.lambdaType(l)));
        r.store(Spot { base: f, offset: CODE }, r.function(gen.lambdaCode(l)));
        var i = 0;
        let next = () => { i++; return Spot { base: f, offset: kept.offsets[i - 1] }; };
        if (l.usesThis) {
            become();
            retain(selfType!, self);
            storeTo(next(), self, selfType!);
        }
        for (let c in l.captures) {
            let at = next();
            if (c == l.bound) { storeTo(at, bound, c.type); continue; }
            let home = homes[c]!;
            if (home.isBox) {
                r.addNumber(Spot { base: home.got.r, about: About.Count }, 1, 4);
                r.store(at, home.got.r);
                continue;
            }
            retain(c.type, home.got);
            storeTo(at, home.got, c.type);
        }
        return own(v.type, Got { r: f });
    }
}

// La sorte de place que prend un objet de cette taille : comme kindOf, dans runtime/engine/memory.gp.
private method(int) kindOf(size: int) {
    if (size <= 256) { return (size + 15) >> 4; }
    var bit = 8;
    while (size - 1 >> bit + 1 != 0) { bit++; }
    return 4 * bit + ((size - 1) >> (bit - 2)) - 19;
}
