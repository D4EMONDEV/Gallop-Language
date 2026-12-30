// Traduit les appels des méthodes intégrées : affichage, fichiers et système, tableaux, dictionnaires et textes. Le plus gros du travail
// revient au moteur (runtime/engine/), écrit en Gallop. Les règles sont celles de c_builtins.gp.
import ast;
import calls;
import conversions;
import declarations;
import m_ir;
import m_json;
import m_layout;
import m_program;
import m_tests;
import m_writer;
import ownership;
import source;
import type;
import typed;

// Ce qui peut changer un fichier qu'une boucle est en train de lire : voir runtime/engine/readers.gp.
private let CHANGING = ["writeFile", "appendFile", "writeBytes", "appendBytes", "moveFile", "copyFile", "replaceFile", "deleteFile", "deleteFolder",
    "deleteWholeFolder", "copyFolder", "moveFolder", "moveToTrash", "runProgram", "open"];

class Builtins {
    let w: Writer;

    // --- Outils ---

    // Appelle une méthode du moteur, et prend ce qu'elle renvoie.
    private method(Got) call(type: Type, name: string, args: int[]) {
        return w.finishCall(type, Risk { }, args, (to, all) => w.r.call(to, w.gen.engine(name), all));
    }
    private method(int) value(v: Value, isTransient: bool) { return w.write(v, isTransient).r; }
    private method(int) flag(isTrue: bool) { return w.r.number(if (isTrue) 1 else 0); }
    private method(Got) nothing() { return Got { }; }

    method(Got) write(v: Value, receiver: Value?, name: string, args: Value[]) {
        if (receiver == null) { return writeGlobal(v, name, args); }
        if (isChar(receiver.type)) { return call(v.type, "changeCase", [value(receiver, true), flag(name == "toUpper")]); }
        if (isInt(receiver.type)) { return writeBits(v, receiver, name, args); }
        if (isText(receiver.type)) { return writeText(v, receiver, name, args); }
        return if (isMap(receiver.type)) writeMap(v, receiver, name, args) else writeList(v, receiver, name, args);
    }

    private method(Got) writeBits(v: Value, receiver: Value, name: string, args: Value[]) {
        let n = value(receiver, args.all(a => isSimple(a)));
        if (name == "countBits") { return call(v.type, "countOnes", [n]); }
        if (name == "lowestBit") { return call(v.type, "firstOne", [n]); }
        let width = if (args.length > 0) value(args[0], true) else w.r.number(0);
        return call(v.type, "writeDigits", [n, w.r.number(if (name == "toHex") 4 else 1), width]);
    }

    // --- Textes assemblés ---

    // Les morceaux s'ajoutent l'un après l'autre à un texte en construction, que garde le moteur. Pendant ce temps, un autre peut
    // commencer et finir : chacun part de l'endroit où le précédent en est.
    method(Got) writeInsert(given: Value[], type: Type) {
        let parts = joined(given, type);
        let first = parts[0];
        if (parts.length == 1) {
            if (let text = knownText(first)) { return Got { r: w.literal(text) }; }
            if (isText(first.type)) { return w.write(first, false); }
            let symbol = first.type.symbol;
            if (symbol != null && hasText(symbol)) { return writeOwnText(first); }
        }
        let start = w.r.copyOf(w.r.load(w.gen.textTop()));
        let guard = w.guard(() => w.r.store(w.gen.textTop(), start));
        for (let part in parts) { writePart(part); }
        w.disown(guard);
        return call(type, "endText", [start]);
    }

    private method writePart(v: Value) {
        if (v.kind is Text(value)) { w.run("addText", [w.literal(value)]); return; }
        let symbol = v.type.symbol;
        if (symbol != null && hasText(symbol)) { w.run("addText", [writeOwnText(v).r]); return; }
        let runs = runsText(v.type, []);
        addPart(v.type, w.write(v, !runs), if (runs) w.site(v.span, "toString") else 0);
        if (runs) { w.checkThrown(w.gen.texts); }
    }

    // Ajoute cette valeur au texte en construction. `site` : l'endroit qui l'affiche, s'il peut lancer un « toString » du programme.
    method addPart(type: Type, got: Got, site: int) {
        if (hasContent(type)) {
            if (isAnyException(type)) { w.run("addError", [got.r]); return; }
            w.r.call(NONE, w.gen.show(type), [w.given(got, type)], site);
            return;
        }
        match (type.shape) {
            String => w.run("addText", [got.r]);
            Char => w.run("addChar", [got.r]);
            Bool => w.run("addBool", [got.r]);
            Int => w.run("addInt", [got.r]);
            Double => w.run("addDouble", [got.r]);
            Float => w.run("addFloat", [got.r]);
            else => w.r.call(NONE, w.gen.show(type), [got.r], site);        // un enum
        }
    }

    // Le texte que « toString » donne à cette valeur.
    private method(Got) writeOwnText(v: Value) {
        let symbol = v.type.symbol!;
        let m = textMethod(symbol)!;
        let object = w.given(w.write(v, false), v.type);
        return w.finishCall(m.result, m.risk, [object], (to, all) => w.r.call(to, w.gen.chosen(m, symbol), all, w.site(v.span, m.name())));
    }

    // --- Affichage, saisie, fichiers et système ---

    private method(Got) writeGlobal(v: Value, name: string, args: Value[]) {
        if (name == JOIN) { return writeJoin(v, args); }
        if (name == RANGE) { return writeSteps(v, args); }
        if (mathParams(name) != null) { return writeMath(v, name, args); }
        if (isPrintName(name)) { return writePrint(name, args); }
        match (name) {
            "check" => {
                TestCode { w: w }.writeCheck(v.span, args[0]);
                return nothing();
            }
            "readLine" => {
                if (args.length > 0) { writePrint("printf", args); }
                return call(v.type, "takeLine", []);
            }
            "now", "date" => {
                let given = args.map(a => value(a, false));
                if (name == "date") {
                    while (given.length < 6) { given.push(w.r.number(0)); }     // l'heure n'est pas toujours donnée
                    given.push(w.where(v.span));
                }
                return call(v.type, if (name == "now") "currentDate" else "checkedDate", given);
            }
            NEW_RANGE => {
                let made = if (v.type.symbol!.name() == "int..") "gp_new_range" else "gp_new_letters";
                let target = w.gen.program.methods.find(m => m.module.isLibrary && m.name() == made)!;
                return w.write(newValue(v.span, v.type, ValueKind.Call(null, target, args)), false);
            }
            PLACE => return Got { r: w.where(v.span) };
            "gp_panic" => {
                let message = w.write(args[0], false).r;
                w.run("panic", [message, w.write(args[1], false).r]);
                return nothing();
            }
            "inside" => return call(v.type, "insidePath", [carried(args), w.where(v.span)]);
            "gp_give" => return w.writeOwned(args[0]);      // son nouveau propriétaire est le moteur
            "gp_take" => return w.own(v.type, w.write(args[0], false));
            "gp_send" => {      // une copie du message, que le moteur peut changer
                let c = w.write(args[0], isSimple(args[1])).r;
                let at = w.slot(w.sizeOf(args[1].type));
                w.storeTo(at, w.write(args[1], true), args[1].type);
                return call(v.type, "sendMessage", [c, w.r.address(at)]);
            }
            "fileDate" => {
                let at = w.slot(w.sizeOf(v.type));
                let path = w.write(args[0], true).r;
                w.r.store(at.plus(w.sizes().presence(v.type)), w.engine("dateOfFile", [path, w.r.address(at)]), 1);
                return Got { at: at };
            }
            "gp_receive" => {
                let size = w.sizeOf(v.type);
                let at = w.slot(size);
                let c = w.write(args[0], true).r;
                let limit = w.write(args[1], true).r;
                w.clear(at, size);
                w.run("receiveValue", [c, w.r.address(at), w.r.number(size), limit]);
                return w.own(v.type, w.loadFrom(at, v.type));
            }
            "gp_next" => {
                let c = w.write(args[0], true).r;
                return call(v.type, "receiveNext", [c, w.write(args[1], true).r]);
            }
            "gp_read_json" => return JsonCode { w: w }.readAll(v, args[0]);
            "gp_write_json" => return JsonCode { w: w }.writeAll(v, args);
            "gp_json_message" => return call(v.type, "jsonMessage", []);
            else => {}
        }
        // Un fichier emporté se lit là où il est, dans l'exécutable.
        let file = if (name is "readFile" or "readLines" or "readBytes") insideOf(args[0]) else null;
        let given: int[] = [];
        for (let i, a in args) {
            if (i == 0 && file != null) { given.push(carried(file)); continue; }
            given.push(value(a, i == args.length - 1 || isSimple(args[i + 1])));
        }
        match (name) {
            "exit", "readInput" => given.push(w.where(v.span));
            "readBytes" => {
                if (given.length < 2) { given.push(w.r.number(0)); }
                if (given.length < 3) { given.push(w.r.number(~(1 << 63))); }
                given.push(w.typeBlock(underlying(v.type)));
                given.push(w.where(v.span));
            }
            "writeBytes", "appendBytes" => {
                given.push(flag(name == "appendBytes"));
                if (!isPacked(args[1].type)) { given.push(w.where(v.span)); }
            }
            "writeFile", "appendFile" => given.push(flag(name == "appendFile"));
            "readLines", "listFolder", "listAllFiles" => given.push(w.typeBlock(underlying(v.type)));
            else => {}
        }
        if (CHANGING.contains(name)) { w.run("loadReaders", []); }
        let isPacked = isPacked(underlying(v.type)) || args.length > 1 && isPacked(args[1].type);
        let helper = match (name) {
            "exit" => "exitNow"; "seedRandom" => "startRandom"; "sleep" => "waitFor"; "clock" => "seconds"; "isTerminal" => "isShown";
            "readFile" => if (file != null) "insideText" else "fileText"; "readInput" => "takeInput"; "readLines" => if (file != null) "insideLines" else "fileLines"; "listFolder" => "folderNames";
            "fileExists" => "isFile"; "fileSize" => "sizeOfFile"; "readBytes" => if (file != null) (if (isPacked) "insidePacked" else "insideBytes") else if (isPacked) "filePacked" else "fileBytes";
            "writeBytes", "appendBytes" => if (isPacked) "savePacked" else "saveBytes";
            "folderExists" => "isFolder"; "createFolder" => "makeFolder"; "makeExecutable" => "allowRunning"; "isExecutable" => "canRun"; "isLink" => "isLinkAt"; "setFileDate" => "dateFile"; "moveFile" => "move";
            "copyFile" => "copy"; "replaceFile" => "replace"; "deleteFile" => "removeFile"; "deleteFolder" => "removeFolder";
            "deleteWholeFolder" => "removeWhole"; "copyFolder" => "copyWhole"; "moveFolder" => "moveWhole"; "listAllFiles" => "allFiles";
            "moveToTrash" => "toTrash"; "open" => "openOutside";
            "createTempFolder" => "makeTempFolder"; "fullPath" => "wholePath"; "getEnv" => "environmentText"; "runProgram" => "launch";
            else => "saveText";
        };
        return call(v.type, helper, given);
    }

    // Ce que contient inside(...) : le chemin et le nom de ce fichier ; null si cette valeur est autre chose.
    private method(Value[]?) insideOf(v: Value) {
        return match (v.kind) { Builtin(_, name, texts) => if (name == "inside") texts else null; else => null; };
    }

    // Ce que le moteur sait d'un fichier emporté ; `texts` : son chemin et son nom.
    private method(int) carried(texts: Value[]) {
        let words = texts.map(t => match (t.kind) { Text(value) => value; else => ""; });
        return w.block(w.gen.carriedFile(words[0], words[1]));
    }

    // Un texte assemblé pour être affiché n'a pas besoin d'être créé : ses morceaux passent directement du texte en construction à la
    // sortie.
    private method(Got) writePrint(name: string, args: Value[]) {
        let isLine = name is "println" or "eprintln";
        let isError = name.startsWith("e");
        if (args.length > 0 && !isError && args[0].kind is Insert(given)) {
            let parts = joined(given, args[0].type);
            if (parts.length > 1 || !isText(parts[0].type) && knownText(parts[0]) == null) {
                let start = w.r.copyOf(w.r.load(w.gen.textTop()));
                let guard = w.guard(() => w.r.store(w.gen.textTop(), start));
                for (let part in parts) { writePart(part); }
                w.disown(guard);
                w.run("printFrom", [start, flag(isLine)]);
                return nothing();
            }
        }
        let text = if (args.length > 0) value(args[0], true) else w.r.number(0);
        w.run(if (isError) "printError" else "print", [text, flag(isLine)]);
        return nothing();
    }

    private method(Got) writeMath(v: Value, name: string, args: Value[]) {
        let r = w.r;
        let type = v.type;
        let size = w.sizeOf(type);
        let isWrapped = w.isWrapped;
        if (name == WRAP) { w.isWrapped = true; }
        let a = value(args[0], args.length == 1 || isSimple(args[1]));
        w.isWrapped = isWrapped;
        if (name == WRAP) { return Got { r: a }; }
        let b = if (args.length > 1) value(args[1], true) else NONE;
        let isMax = name == "max";
        match (name) {
            "min", "max" => {
                if (isReal(type)) { return Got { r: extremeReal(a, b, size, isMax) }; }
                let to = r.copyOf(a);
                let end = r.label();
                r.branch(if (isMax) Test.GreaterEqual else Test.LessEqual, to, b, end);
                r.copy(to, b);
                r.place(end);
                return Got { r: to };
            }
            "abs" => {
                if (isReal(type)) { return Got { r: absolute(a, size) }; }
                let to = r.copyOf(a);
                let end = r.label();
                r.branchNumber(Test.GreaterEqual, to, 0, end);
                w.checkOpposite(a, NONE, v.span);
                r.copy(to, r.alone(Step.Negate, a));
                r.place(end);
                return Got { r: to };
            }
            "sqrt" => return Got { r: r.aloneReal(Step.SquareRoot, a, 8) };
            "round", "floor", "ceil" => return call(type, name + "Real", [a]);
            "pow" => return if (isInt(type)) call(type, "powerInt", [a, b, flag(w.isSure()), w.where(v.span)]) else call(type, "powerReal", [a, b]);
            else => return call(type, name + "Real", if (b == NONE) [a] else [a, b]);
        }
    }

    private method(int) absolute(a: int, size: int) {
        let r = w.r;
        return r.aloneReal(Step.RealAbsolute, a, size);
    }

    // nan s'il y en a un, et -0.0 est plus petit que 0.0.
    private method(int) extremeReal(a: int, b: int, size: int, isMax: bool) {
        let r = w.r;
        let to = r.copyOf(a);
        let end = r.label();
        let other = r.label();
        r.branchReal(Test.NotEqual, a, a, end, size, false);
        r.branchReal(if (isMax) Test.Greater else Test.Less, a, b, end, size, false);
        r.branchReal(Test.NotEqual, a, b, other, size, false);
        let sign = r.alone(Step.RealToBits, if (isMax) b else a);       // égaux : seul le signe de zéro les distingue
        r.branchNumber(Test.Less, if (size == 4) r.applyNumber(Step.ShiftLeft, sign, 32) else sign, 0, end);
        r.place(other);
        r.copy(to, b);
        r.place(end);
        return to;
    }

    private method(int) count(v: Value) {
        let mark = w.temps.length;
        let got = w.r.copyOf(value(v, true));
        w.releaseTemps(mark);
        return got;
    }

    method(Got) writeRandom(v: Value, range: TypedRange?) {
        if (range == null) { return call(v.type, "randomReal", []); }
        let step = range.step;
        let first = count(range.first);
        let last = count(range.last);
        let gap = if (step != null) count(step) else w.r.number(1);
        return call(v.type, "randomIn", [first, last, gap, flag(range.isExclusive), flag(isChar(range.type)), w.where(v.span)]);
    }

    // --- Textes ---

    private method(Got) writeText(v: Value, receiver: Value, name: string, args: Value[]) {
        let r = w.r;
        if (name == LETTERS) { return call(v.type, "lettersOf", [value(receiver, true), w.typeBlock(v.type)]); }
        let lambda = if (stringMethod(name)!.takesFunction) lambdaOf(args[0]) else null;
        if (lambda != null) { return writeEachChar(v, receiver, name, lambda); }
        let s = value(receiver, args.all(a => isSimple(a)));
        let a = args.map(a => value(a, false));
        let where = () => w.where(v.span);
        match (name) {
            "substring" => return call(v.type, "substring", [s, a[0], if (a.length > 1) a[1] else w.engine("lengthOf", [s]), where()]);
            "split" => return call(v.type, "splitText", [s, a[0], w.typeBlock(v.type), where()]);
            "replace", "replaceFirst" => return call(v.type, "replaceText", [s, a[0], a[1], flag(name == "replaceFirst"), where()]);
            "indexOf" => return call(v.type, "placeOfText", [s, a[0]]);
            "lastIndexOf" => return call(v.type, "lastPlaceOfText", [s, a[0]]);
            "contains" => return call(v.type, "containsText", [s, a[0]]);
            "startsWith" => return call(v.type, "startsWithText", [s, a[0]]);
            "endsWith" => return call(v.type, "endsWithText", [s, a[0]]);
            "trim" => return call(v.type, "trimText", [s]);
            "last" => return call(v.type, "lastCharOf", [s, where()]);
            "toUpper", "toLower" => return call(v.type, "changeTextCase", [s, flag(name == "toUpper")]);
            "alignLeft", "alignCenter", "alignRight" => return call(v.type, "alignText", [s, a[0], if (a.length > 1) a[1] else r.number(32),
                r.number(if (name == "alignLeft") 0 else if (name == "alignCenter") 1 else 2)]);
            "toInt" => return if (a.length > 0) call(v.type, "parseIntIn", [s, a[0], where()]) else call(v.type, "parseInt", [s]);
            "toBytes" => return call(v.type, if (isPacked(v.type)) "packedOf" else "bytesOf", [s, w.typeBlock(v.type)]);
            else => return call(v.type, "parseReal", [s]);
        }
    }

    // --- Dictionnaires ---

    private method(Got) writeMap(v: Value, receiver: Value, name: string, args: Value[]) {
        let r = w.r;
        let type = receiver.type;
        let key = keyOf(type);
        let element = elementOf(type);
        let map = value(receiver, args.all(a => isSimple(a)));
        let a = args.map(a => w.write(a, false));
        match (name) {
            "contains" => return Got { r: r.setIf(Test.GreaterEqual, w.findInMap(type, map, a[0]), r.number(0)) };
            "get" => {
                let i = w.findInMap(type, map, a[0]);
                let to = w.copied(a[1], v.type);
                let end = r.label();
                r.branchNumber(Test.Less, i, 0, end);
                w.set(to, w.loadFrom(w.valueAt(type, map, i), element), element);
                r.place(end);
                w.retain(v.type, to);
                return w.own(v.type, to);
            }
            "remove" => {
                let i = w.findInMap(type, map, a[0]);
                let end = r.label();
                r.branchNumber(Test.Less, i, 0, end);
                w.run("unlink", [map, i]);
                // Copiées d'abord : relâcher une valeur peut libérer d'autres objets.
                let old = if (hasRefs(key)) w.copied(w.loadFrom(w.keyAt(type, map, i), key), key) else Got { };
                let gone = if (hasRefs(element)) w.copied(w.loadFrom(w.valueAt(type, map, i), element), element) else Got { };
                w.release(key, old);
                w.release(element, gone);
                r.place(end);
                return Got { r: r.setIf(Test.GreaterEqual, i, r.number(0)) };
            }
            "clear" => {
                w.run("clearMap", [map]);
                return nothing();
            }
            "setAll" => return writeSetAll(type, map, a[0].r);
            "keys", "values" => {
                let kept = elementOf(v.type);
                let size = w.sizeOf(kept);
                let list = call(v.type, "newList", [w.typeBlock(v.type), r.load(Spot { base: map, offset: MAP_LENGTH, about: About.Head }), r.number(size)]);
                let to = r.copyOf(r.load(w.headOf(list.r, LIST_DATA)));
                eachEntry(map, 0, (i, next) => {
                    let x = w.loadFrom(if (name == "keys") w.keyAt(type, map, i) else w.valueAt(type, map, i), kept);
                    w.retain(kept, x);
                    w.storeTo(Spot { base: to }, x, kept);
                    r.applyTo(to, Step.Add, to, r.number(size));
                });
                return list;
            }
            else => {
                let copy = call(v.type, "copyMap", [map]);
                if (hasRefs(key) || hasRefs(element)) {
                    eachEntry(copy.r, 0, (i, next) => {
                        w.retain(key, w.loadFrom(w.keyAt(type, copy.r, i), key));
                        w.retain(element, w.loadFrom(w.valueAt(type, copy.r, i), element));
                    });
                }
                return copy;
            }
        }
    }

    // Une boucle sur les entrées de ce dictionnaire. L'action reçoit le numéro de l'entrée, et l'étiquette qui mène à la suivante.
    private method eachEntry(map: int, first: int, body: (int, int) => void) {
        let r = w.r;
        let i = r.copyOf(if (first != 0) first else r.number(0));
        let end = r.label();
        r.depth++;
        let top = r.label();
        let next = r.label();
        r.place(top);
        r.branch(Test.GreaterEqual, i, r.load(Spot { base: map, offset: MAP_USED, about: About.Head }), end);
        r.branchNumber(Test.Equal, r.load(Spot { base: r.load(Spot { base: map, offset: MAP_HASHES, about: About.Head }), index: i, scale: 4 }, 4), 0, next);
        body(i, next);
        r.place(next);
        r.applyTo(i, Step.Add, i, r.number(1));
        r.jump(top);
        r.depth--;
        r.place(end);
    }

    // Range une à une les entrées de l'autre dictionnaire, comme d[clé] = valeur. Relâcher une ancienne valeur peut lancer un destructeur :
    // rien n'est donc supposé d'un tour à l'autre.
    private method(Got) writeSetAll(type: Type, map: int, other: int) {
        let r = w.r;
        let key = keyOf(type);
        let element = elementOf(type);
        r.addNumber(Spot { base: other, offset: MAP_WALKERS, about: About.Head }, 1, 4);
        eachEntry(other, r.load(Spot { base: other, offset: MAP_FIRST, about: About.Head }), (i, next) => {
            let k = w.copied(w.loadFrom(w.keyAt(type, other, i), key), key);
            w.retain(key, k);
            let x = w.copied(w.loadFrom(w.valueAt(type, other, i), element), element);
            w.retain(element, x);
            w.storeInMap(type, map, k, x);
            w.release(key, k);
        });
        r.addNumber(Spot { base: other, offset: MAP_WALKERS, about: About.Head }, -1, 4);
        return nothing();
    }

    // --- Tableaux ---

    // a + b + c : un nouveau tableau, où l'on recopie leurs éléments.
    private method(Got) writeJoin(v: Value, parts: Value[]) {
        let r = w.r;
        let element = elementOf(v.type);
        let size = w.sizeOf(element);
        let lists: int[] = [];
        for (let i, p in parts) { lists.push(listOf(p, parts.slice(i + 1).all(x => isSimple(x)))); }
        var total = NONE;
        for (let list in lists) {
            let length = r.load(w.headOf(list, LIST_LENGTH));
            total = if (total == NONE) length else r.apply(Step.Add, total, length);
        }
        let all = call(v.type, "newList", [w.typeBlock(v.type), total, r.number(size)]);
        let to = r.copyOf(r.load(w.headOf(all.r, LIST_DATA)));
        for (let list in lists) { r.copy(to, w.engine("copyItems", [to, list, r.number(size)])); }
        retainItems(element, all.r, r.number(0), r.load(w.headOf(all.r, LIST_LENGTH)));
        return all;
    }

    // Ces éléments viennent d'être recopiés tels quels : retient ce qu'ils désignent.
    private method retainItems(element: Type, list: int, first: int, end: int) {
        if (!hasRefs(element)) { return; }
        let r = w.r;
        let i = r.copyOf(first);
        let stop = r.label();
        r.depth++;
        let top = r.label();
        r.place(top);
        r.branch(Test.GreaterEqual, i, end, stop);
        w.retain(element, w.loadFrom(itemAt(list, i, element), element));
        r.applyTo(i, Step.Add, i, r.number(1));
        r.jump(top);
        r.depth--;
        r.place(stop);
    }

    private method(Spot) itemAt(list: int, i: int, element: Type) {
        return w.elementAt(w.r.load(w.headOf(list, LIST_DATA)), i, w.sizeOf(element), if (w.isLent(list)) About.Any else w.aboutItem(element));
    }

    // 1..5, donnée à pushAll : un tableau de ses valeurs.
    private method(Got) writeSteps(v: Value, args: Value[]) {
        let first = count(args[0]);
        let last = count(args[1]);
        let step = count(args[2]);
        return call(v.type, if (isChar(elementOf(v.type))) "letterSteps" else "steps",
            [w.typeBlock(v.type), first, last, step, value(args[3], true), w.where(args[2].span)]);
    }

    // Le tableau dont ces méthodes lisent les éléments. Un tableau de taille fixe n'en est pas un : on lui en prête un, qui les désigne là
    // où ils sont rangés.
    private method(int) listOf(receiver: Value, isTransient: bool) {
        let got = w.write(receiver, isTransient);
        return if (isBig(receiver.type)) viewOf(receiver.type, got.at) else got.r;
    }
    private method(int) viewOf(type: Type, at: Spot) {
        let r = w.r;
        let view = w.slot(LIST_SIZE);
        r.storeNumber(view.plus(LIST_LENGTH), w.sizeOfRow(type)!, 8);
        r.storeNumber(view.plus(LIST_ROOM), w.sizeOfRow(type)!, 8);
        r.store(view.plus(LIST_DATA), r.address(at));
        let list = r.address(view);
        w.lend(list);
        return list;
    }

    private method append(list: int, type: Type, got: Got) {
        let r = w.r;
        let size = w.sizeOf(type);
        let length = r.load(w.headOf(list, LIST_LENGTH));
        let full = r.label();
        let ready = r.label();
        r.branch(Test.Equal, length, r.load(w.headOf(list, LIST_ROOM)), full);
        r.away(full, () => {
            w.run("growList", [list, r.number(size)]);
            r.jump(ready);
        });
        r.place(ready);
        w.storeTo(itemAt(list, length, type), got, type);
        r.store(w.headOf(list, LIST_LENGTH), r.applyNumber(Step.Add, length, 1));      // le prochain push n'aura pas à la relire
    }

    private method checkNotEmpty(list: int, name: string, v: Value) {
        w.panicIf(Test.Equal, w.r.load(w.headOf(list, LIST_LENGTH)), w.r.number(0),
            () => w.run("panic", [w.literal("« ${name} » n'a rien à prendre dans un tableau vide.\nSolution : vérifie d'abord qu'il contient quelque chose, avec « length > 0 »."), w.where(v.span)]));
    }

    private method(Got) writeList(v: Value, receiver: Value, name: string, args: Value[]) {
        let r = w.r;
        let element = elementOf(receiver.type);
        let size = r.number(w.sizeOf(element));
        let where = () => w.where(v.span);
        match (name) {
            "insert", "removeAt", "slice" => return writeEdit(v, receiver, name, args);
            "flatten" => {
                let inner = elementOf(v.type);
                let row = w.sizeOfRow(element);
                let list = listOf(receiver, true);
                let step = r.number(w.sizeOf(inner));
                let all = if (row != null) call(v.type, "flattenRows", [w.typeBlock(v.type), list, r.number(row), step])
                    else call(v.type, "flattenLists", [w.typeBlock(v.type), list, step]);
                retainItems(inner, all.r, r.number(0), r.load(w.headOf(all.r, LIST_LENGTH)));
                return all;
            }
            "pushAll", "insertAll" => {
                let list = value(receiver, args.all(a => isSimple(a)));
                let given = if (args.length > 1) value(args[0], isSimple(args[1])) else NONE;
                let other = listOf(args.last(), true);
                let at = if (given != NONE) given else r.load(w.headOf(list, LIST_LENGTH));
                let count = w.engine("insertItems", [list, at, other, size, where()]);
                if (hasRefs(element)) { retainItems(element, list, at, r.apply(Step.Add, at, count)); }
                return nothing();
            }
            "indexOf", "lastIndexOf", "contains" => return writeSearch(v, receiver, args[0], name);
            "sort", "sortDown" => {
                let list = listOf(receiver, true);
                let isDown = flag(name == "sortDown");
                if (isInt(element)) { w.run("sortInts", [list, isDown]); } else { w.run(sortName(element, false), [list, size, isDown]); }
                return nothing();
            }
            "reverse", "shuffle", "clear" => {
                w.run(match (name) { "reverse" => "reverseList"; "shuffle" => "shuffleList"; else => "emptyList"; }, [listOf(receiver, true), size]);
                return nothing();
            }
            "join" => {
                let list = listOf(receiver, isSimple(args[0]));
                return call(v.type, "joinTexts", [list, value(args[0], true)]);
            }
            "push" => {
                let list = value(receiver, isSimple(args[0]));
                append(list, element, w.writeOwned(args[0]));
                return nothing();
            }
            "intAt", "littleIntAt", "doubleAt", "littleDoubleAt" => {
                let list = listOf(receiver, args.all(a => isSimple(a)));
                let at = value(args[0], isSimple(args[1]));
                let isPacked = isPacked(receiver.type);
                return call(v.type, if (isReal(v.type)) (if (isPacked) "packedReal" else "readReal") else if (isPacked) "packedInt" else "readInt", [list, at, value(args[1], true), flag(name.startsWith("little")), where()]);
            }
            "pushInt", "pushLittleInt", "pushDouble", "pushLittleDouble" => {
                let list = value(receiver, args.all(a => isSimple(a)));
                let n = value(args[0], isSimple(args[1]));
                let isPacked = isPacked(receiver.type);
                w.run(if (name.endsWith("Int")) (if (isPacked) "addPacked" else "addWhole") else if (isPacked) "addPackedReal" else "addRealBytes", [list, n, value(args[1], true), flag(name.contains("Little")), where()]);
                return nothing();
            }
            "toText" => return if (isPacked(receiver.type)) call(v.type, "packedToText", [listOf(receiver, true)])
                else call(v.type, "textOfBytes", [listOf(receiver, true), where()]);
            "pop" => {      // la référence du tableau passe à l'appelant
                let list = value(receiver, true);
                checkNotEmpty(list, name, v);
                r.addNumber(w.headOf(list, LIST_LENGTH), -1, 8);
                let at = itemAt(list, r.load(w.headOf(list, LIST_LENGTH)), element);
                return w.own(v.type, take(at, element));
            }
            "last", "pick" => {
                let list = listOf(receiver, true);
                checkNotEmpty(list, name, v);
                let length = r.load(w.headOf(list, LIST_LENGTH));
                let last = r.applyNumber(Step.Subtract, length, 1);
                let i = if (name == "last") last else w.engine("randomTo", [last]);
                let got = take(itemAt(list, i, element), element);
                w.retain(v.type, got);
                return w.own(v.type, got);
            }
            "sum" => return writeSum(listOf(receiver, true), element, v.span);
            "min", "max" => return writeExtreme(v, listOf(receiver, true), element, name == "max");
            "copy" => {
                let copy = call(v.type, "copyList", [w.typeBlock(v.type), listOf(receiver, true), size]);
                retainItems(element, copy.r, r.number(0), r.load(w.headOf(copy.r, LIST_LENGTH)));
                return copy;
            }
            else => return writeEach(v, receiver, name, args[0]);
        }
    }

    // La valeur rangée ici, qui peut disparaître aussitôt après.
    private method(Got) take(at: Spot, type: Type) {
        let got = w.loadFrom(at, type);
        return if (isBig(type)) w.copied(got, type) else got;
    }

    // Une boucle sur les éléments d'un tableau, dont la longueur est relue à chaque tour. L'action reçoit l'indice et l'étiquette de la fin.
    private method eachItem(list: int, first: int, body: (int, int) => void) {
        let r = w.r;
        let i = r.copyOf(r.number(first));
        let end = r.label();
        r.depth++;
        let top = r.label();
        r.place(top);
        r.branch(Test.GreaterEqual, i, r.load(w.headOf(list, LIST_LENGTH)), end);
        r.inside(() => body(i, end));
        r.applyTo(i, Step.Add, i, r.number(1));
        r.jump(top);
        r.depth--;
        r.place(end);
    }

    // De même, du dernier au premier, pour une action qui ne change pas le tableau.
    private method eachItemBack(list: int, body: (int, int) => void) {
        let r = w.r;
        let i = r.copyOf(r.load(w.headOf(list, LIST_LENGTH)));
        let end = r.label();
        r.depth++;
        let top = r.label();
        r.place(top);
        r.branchNumber(Test.LessEqual, i, 0, end);
        r.applyTo(i, Step.Subtract, i, r.number(1));
        r.inside(() => body(i, end));
        r.jump(top);
        r.depth--;
        r.place(end);
    }

    private method(Got) writeSum(list: int, element: Type, span: Span) {
        let r = w.r;
        let size = w.sizeOf(element);
        let sum = r.copyOf(if (isReal(element)) r.real(0.0, size) else r.number(0));
        eachItem(list, 0, (i, end) => {
            let x = r.load(itemAt(list, i, element), size, isReal(element));
            if (isReal(element)) { r.copy(sum, r.applyReal(Step.RealAdd, sum, x, size)); } else { w.writeSure(sum, Op.Add, sum, x, span); }
        });
        return Got { r: sum };
    }

    private method(Got) writeExtreme(v: Value, list: int, element: Type, isMax: bool) {
        let r = w.r;
        let size = w.sizeOf(element);
        let to = w.room(v.type);
        w.set(to, w.nothing(v.type), v.type);
        let none = r.label();
        r.branchNumber(Test.Equal, r.load(w.headOf(list, LIST_LENGTH)), 0, none);
        let best = r.copyOf(r.load(Spot { base: r.load(w.headOf(list, LIST_DATA)) }, size, isReal(element)));
        eachItem(list, 1, (i, end) => {
            let x = r.load(itemAt(list, i, element), size, isReal(element));
            if (isReal(element)) { r.copy(best, extremeReal(best, x, size, isMax)); return; }
            let next = r.label();
            r.branch(if (isMax) Test.GreaterEqual else Test.LessEqual, best, x, next);
            r.copy(best, x);
            r.place(next);
        });
        w.set(to, w.optionalOf(v.type, element, Got { r: best }), v.type);
        r.place(none);
        return to;
    }

    private method(Got) writeEdit(v: Value, receiver: Value, name: string, args: Value[]) {
        let r = w.r;
        let element = elementOf(receiver.type);
        let size = w.sizeOf(element);
        let isAllSimple = args.all(a => isSimple(a));
        let list = listOf(receiver, isAllSimple);
        let i = value(args[0], isAllSimple);
        if (name == "insert") {
            let got = w.writeOwned(args[1]);
            w.run("openList", [list, i, r.number(size), w.where(v.span)]);
            w.storeTo(itemAt(list, i, element), got, element);
            return nothing();
        }
        if (name == "removeAt") {       // la référence du tableau passe à l'appelant
            let got = take(w.elementOfList(list, i, element, v.span), element);
            w.run("closeList", [list, i, r.number(size)]);
            return w.own(v.type, got);
        }
        let end = if (args.length > 1) value(args[1], false) else r.load(w.headOf(list, LIST_LENGTH));
        let part = call(v.type, "sliceList", [w.typeBlock(v.type), list, i, end, r.number(size), w.where(v.span)]);
        retainItems(element, part.r, r.number(0), r.load(w.headOf(part.r, LIST_LENGTH)));
        return part;
    }

    private method(Got) writeSearch(v: Value, receiver: Value, searched: Value, name: string) {
        let r = w.r;
        let element = elementOf(receiver.type);
        let list = listOf(receiver, isSimple(searched));
        let x = w.write(searched, false);
        let found = r.copyOf(r.number(-1));
        let look = (i: int, end: int) => {
            let next = r.label();
            let item = w.loadFrom(itemAt(list, i, element), element);
            r.branchNumber(Test.Equal, w.writeEqual(element, item, x), 0, next);
            r.copy(found, i);
            r.jump(end);
            r.place(next);
        };
        if (name == "lastIndexOf") { eachItemBack(list, look); } else { eachItem(list, 0, look); }
        if (name == "contains") { return Got { r: r.setIf(Test.GreaterEqual, found, r.number(0)) }; }
        let to = w.room(v.type);
        w.set(to, w.nothing(v.type), v.type);
        let none = r.label();
        r.branchNumber(Test.Less, found, 0, none);
        w.set(to, w.optionalOf(v.type, underlying(v.type), Got { r: found }), v.type);
        r.place(none);
        return to;
    }

    // --- Trier ---

    // La méthode du moteur qui trie selon ce type de critère. `isBy` : les critères sont calculés d'avance.
    private method(string) sortName(type: Type, isBy: bool) {
        let kind = if (isText(type)) "Texts" else if (isReal(type)) (if (w.sizeOf(type) == 4) "Floats" else "Doubles") else if (isChar(type)) "Chars" else "Whole";
        return if (isBy) "sortBy" + kind else "sort" + kind;
    }
    private method(bool) isSortBy(name: string) { return name is "sortBy" or "sortDownBy"; }

    // Méthodes dont l'argument est une fonction x => ... : elle est écrite dans la boucle, sans appel. Elle peut contenir n'importe quel
    // appel, qui peut lui-même modifier le tableau : la longueur et les éléments sont donc relus à chaque tour, et l'élément retenu.
    private method(Got) writeEach(v: Value, receiver: Value, name: string, function: Value) {
        if (!isSortBy(name) || w.sizeOfRow(receiver.type) == null) {
            return writeEach(v, receiver.type, listOf(receiver, false), name, function);
        }
        w.change(receiver.type, w.placeOf(receiver, true), at => { writeEach(v, receiver.type, viewOf(receiver.type, at), name, function); });
        return nothing();
    }

    private method(Got) writeEach(v: Value, from: Type, list: int, name: string, function: Value) {
        let lambda = lambdaOf(function) ?? return nothing();
        if (isSortBy(name)) { writeSortBy(v, from, list, lambda, name == "sortDownBy"); return nothing(); }
        let r = w.r;
        let element = elementOf(from);
        writeBound(lambda);
        let isMapped = name == "map" && w.sizeOfRow(from) != null;       // donne un tableau de même taille
        let isList = (name is "map" or "filter") && !isMapped;
        // La longueur du résultat n'est écrite qu'à la fin, si rien n'en a besoin avant : une erreur en chemin doit relâcher ce qu'il contient.
        let isCounted = isList && !hasRefs(elementOf(v.type));
        let made = if (isCounted && name == "filter") r.copyOf(r.number(0)) else NONE;
        var last = NONE;
        var result = Got { };
        if (isList) {
            result = call(v.type, "newRoomyList", [w.typeBlock(v.type), r.load(w.headOf(list, LIST_LENGTH)), r.number(w.sizeOf(elementOf(v.type)))]);
        } else {
            result = w.room(v.type);
            w.set(result, if (name == "all") Got { r: r.number(1) } else w.nothing(v.type), v.type);
            if (isMapped) { result = w.own(v.type, result); }
        }
        let body = lambda.value!;
        eachItem(list, 0, (i, end) => {
            last = i;
            let slots = w.markSlots();
            let x = take(itemAt(list, i, element), element);
            w.retain(element, x);
            w.house(lambda.variables[0], Home { got: x });
            let kept = w.hold(element, x, false);
            if (name == "map") {
                let mark = w.temps.length;
                let got = w.writeOwned(body);
                let item = if (w.temps.length > mark) w.copied(got, body.type) else got;
                w.releaseTemps(mark);
                w.disown(kept.key);
                w.release(element, x);
                if (isMapped) { w.storeTo(w.elementAt(r.address(result.at), i, w.sizeOf(body.type)), item, body.type); }
                else if (isCounted) { writeAt(result.r, i, body.type, item); }
                else { append(result.r, body.type, item); }
            } else {
                let next = r.label();
                w.branchOn(body, next, name == "all");
                if (name == "filter") {     // la référence de x passe au résultat
                    if (isCounted) {
                        writeAt(result.r, made, element, x);
                        r.applyTo(made, Step.Add, made, r.number(1));
                    } else { append(result.r, element, x); }
                    if (hasRefs(element)) {
                        let after = r.label();
                        r.jump(after);
                        r.place(next);
                        w.release(element, x);
                        r.place(after);
                    } else { r.place(next); }
                    w.disown(kept.key);
                } else {
                    if (name == "find") { w.set(result, w.optionalOf(v.type, element, x), v.type); }
                    else {
                        r.copy(result.r, flag(name == "any"));
                        w.release(element, x);
                    }
                    r.jump(end);
                    r.place(next);
                    w.disown(kept.key);
                    w.release(element, x);
                }
            }
            w.freeSlots(slots);
        });
        if (isCounted) { r.store(w.headOf(result.r, LIST_LENGTH), if (name == "map") last else made); }
        if (isList && name == "filter") { w.run("trimList", [result.r, r.number(w.sizeOf(element))]); }
        return if (result.key != 0) result else w.own(v.type, result);
    }

    // Range cette valeur à la place `length` d'un tableau dont la longueur sera écrite plus tard : il en a déjà autant.
    private method writeAt(list: int, length: int, type: Type, got: Got) {
        let r = w.r;
        let size = w.sizeOf(type);
        let full = r.label();
        let ready = r.label();
        r.branch(Test.Equal, length, r.load(w.headOf(list, LIST_ROOM)), full);
        r.away(full, () => {            // la fonction a agrandi le tableau de départ
            r.store(w.headOf(list, LIST_LENGTH), length);
            w.run("growList", [list, r.number(size)]);
            r.jump(ready);
        });
        r.place(ready);
        w.storeTo(itemAt(list, length, type), got, type);
    }

    // Chaque élément reçoit un critère, calculé une seule fois ; le moteur range ensuite les éléments d'après eux.
    private method writeSortBy(v: Value, from: Type, list: int, lambda: Lambda, isDown: bool) {
        let r = w.r;
        let element = elementOf(from);
        let body = lambda.value!;
        writeBound(lambda);
        let count = r.copyOf(r.load(w.headOf(list, LIST_LENGTH)));
        let ranks = w.engine("newRanks", [count]);
        let done = r.copyOf(r.number(0));
        let guard = w.guard(() => w.run("dropRanks", [ranks, count, done, flag(hasRefs(body.type))]));
        eachItem(list, 0, (i, end) => {
            let slots = w.markSlots();
            r.branch(Test.GreaterEqual, i, count, end);        // le tableau s'est allongé : signalé ensuite
            let x = take(itemAt(list, i, element), element);
            w.retain(element, x);
            w.house(lambda.variables[0], Home { got: x });
            let kept = w.hold(element, x, false);
            let mark = w.temps.length;
            let got = w.writeOwned(body);
            let rank = if (w.temps.length > mark) r.copyOf(got.r) else got.r;
            w.releaseTemps(mark);
            w.disown(kept.key);
            w.release(element, x);
            let at = w.elementAt(ranks, i, 16);
            r.store(at, rank, w.sizeOf(body.type));
            r.store(at.plus(8), i);
            r.applyTo(done, Step.Add, done, r.number(1));
            w.freeSlots(slots);
        });
        w.disown(guard);
        w.run(sortName(body.type, true), [ranks, count, flag(isDown)]);
        w.run("arrange", [list, ranks, count, r.number(w.sizeOf(element)), w.where(v.span)]);
        w.run("dropRanks", [ranks, count, count, flag(hasRefs(body.type))]);
    }

    // La fonction ou l'objet à utiliser pour chaque élément.
    private method writeBound(lambda: Lambda) {
        let bound = lambda.bound ?? return;
        w.house(bound, Home { got: w.own(bound.type, w.writeOwned(lambda.boundValue!)) });
    }

    // De même pour les caractères d'un texte, que rien ne peut modifier pendant ce temps.
    private method(Got) writeEachChar(v: Value, receiver: Value, name: string, lambda: Lambda) {
        let r = w.r;
        let text = value(receiver, false);
        writeBound(lambda);
        let isFilter = name == "filter";
        let start = if (isFilter) r.copyOf(r.load(w.gen.textTop())) else NONE;
        let guard = if (isFilter) w.guard(() => r.store(w.gen.textTop(), start)) else 0;
        let result = if (isFilter) Got { } else w.room(v.type);
        if (!isFilter) { w.set(result, if (name == "all") Got { r: r.number(1) } else w.nothing(v.type), v.type); }
        let i = r.copyOf(r.number(0));
        let end = r.label();
        r.depth++;
        let top = r.label();
        r.place(top);
        r.branch(Test.GreaterEqual, i, r.load(Spot { base: text, offset: TEXT_LENGTH, about: About.Head }, 4), end);
        let c = w.engine("readChar", [r.address(Spot { base: text, index: i, offset: TEXT_DATA })]);
        r.applyTo(i, Step.Add, i, w.engine("charSize", [r.load(Spot { base: text, index: i, offset: TEXT_DATA }, 1)]));
        r.inside(() => {
            w.house(lambda.variables[0], Home { got: Got { r: c } });
            w.branchOn(lambda.value!, top, name == "all");
        });
        if (isFilter) { w.run("addChar", [c]); }
        else {
            if (name == "find") { w.set(result, w.optionalOf(v.type, lambda.variables[0].type, Got { r: c }), v.type); }
            else { r.copy(result.r, flag(name == "any")); }
            r.jump(end);
        }
        r.jump(top);
        r.depth--;
        r.place(end);
        if (!isFilter) { return result; }
        w.disown(guard);
        return call(v.type, "endText", [start]);
    }

    // --- Ce que seul le moteur peut appeler ---

    // extern "machine" { ... } : chacune de ces méthodes devient une ou deux instructions du processeur.
    method(Got) writeMachine(v: Value, target: MethodSymbol, args: Value[]) {
        let r = w.r;
        let name = target.name();
        if (name == "peekFresh") { return Got { r: r.load(spotOf(args[0]) with { about: About.Fresh }, 4) }; }
        if (name == "pairAt") { return Got { r: r.load(spotOf(args[0]), 16, true) }; }
        if (name.startsWith("peek")) {
            let size = if (name == "peek") 8 else name.substring(4).toInt()!;
            return Got { r: r.load(spotOf(args[0]), size) };
        }
        if (name.startsWith("poke")) {
            let size = if (name == "poke") 8 else name.substring(4).toInt()!;
            let at = spotOf(args[0]);
            r.store(at, value(args[1], true), size);
            return nothing();
        }
        if (name == "room") { return Got { r: r.address(Spot { base: blockBase(w.gen.engineRoom()) }) }; }
        if (name == "common") { return Got { r: r.address(Spot { base: blockBase(w.gen.commonRoom()) }) }; }
        if (name == "codeOf" && args[0].kind is Text(called)) {
            let isThread = called == "workInThread" && w.gen.isArm;
            return Got { r: r.function(if (isThread) w.gen.threadEntry() else w.gen.openToC(w.gen.engine(called))) };
        }
        if (name == "calledByWindows" && args[0].kind is Text(called)) { return Got { r: r.function(w.gen.windowsEntry(called)) }; }
        // Une fonction de Windows, comme « WriteFile » ou « ws2_32.send ».
        if (name == "askAt" && args[1].kind is List(elements)) {
            let code = value(args[0], true);
            let to = r.register();
            r.callC(to, code, elements.map(x => value(x, true)), [], NONE, NONE);
            return Got { r: to };
        }
        if ((name is "ask" or "askShort") && args[0].kind is Text(asked)) {
            let given = match (args[1].kind) { List(elements) => elements; else => { throw EngineFault { what: "« ${name} » attend un tableau écrit sur place" }; } };
            let all = given.map(x => value(x, true));
            let to = r.register();
            r.callC(to, r.load(w.gen.windowsLink(asked), 8), all, [], NONE, NONE);
            // Une réponse de 32 bits laisse n'importe quoi au-dessus.
            return Got { r: if (name == "ask") to else r.apply(Step.ShiftRight, r.apply(Step.ShiftLeft, to, r.number(32)), r.number(32)) };
        }
        let a = args.map(x => value(x, true));
        let real = (step: Step) => {
            let to = r.register(true);
            r.emit(Ins { step: step, to: to, a: a[0] });
            return Got { r: to };
        };
        match (name) {
            "copyBytes" => { r.emit(Ins { step: Step.MoveBytes, a: a[0], b: a[1], c: a[2] }); return nothing(); }
            "fillBytes" => { r.emit(Ins { step: Step.FillBytes, a: a[0], b: a[1], c: a[2] }); return nothing(); }
            "system", "systemLong" => {
                if (w.gen.isWindows) { throw EngineFault { what: "« ${r.name} », du moteur, demande quelque chose à Linux" }; }
                let to = r.register();
                r.emit(Ins { step: Step.System, to: to, c: r.list(a) });
                return Got { r: to };
            }
            "textAt" => return w.own(v.type, Got { r: a[0] });
            "addressOf" => return Got { r: a[0] };
            "highPart" => return Got { r: r.apply(Step.MultiplyHigh, a[0], a[1]) };
            "divideWhole" => return Got { r: r.apply(Step.DivideWhole, a[0], a[1]) };
            "moduloWhole" => return Got { r: r.apply(Step.ModuloWhole, a[0], a[1]) };
            "isBelow" => return Got { r: r.setIf(Test.Below, a[0], a[1]) };
            "highestOne" => return Got { r: r.alone(Step.HighestBit, a[0]) };
            "lowestOne" => return Got { r: r.alone(Step.LowestBit, a[0]) };
            "pairOf" => { let to = r.register(true); r.emit(Ins { step: Step.Pair, to: to, a: a[0], b: a[0] }); return Got { r: to }; }
            "pairAnd", "pairOr", "pairSame" => {
                let to = r.register(true);
                r.emit(Ins { step: match (name) { "pairAnd" => Step.PairAnd; "pairOr" => Step.PairOr; else => Step.PairSame; }, to: to, a: a[0], b: a[1] });
                return Got { r: to };
            }
            "foundBits" => return Got { r: r.alone(Step.FoundBits, a[0]) };
            "bitsOf" => return Got { r: r.alone(Step.RealToBits, a[0]) };
            "realOf" => return real(Step.BitsToReal);
            "shortBitsOf" => return Got { r: r.applyNumber(Step.And, r.alone(Step.RealToBits, r.aloneReal(Step.Resize, a[0], 8)), 0xFFFFFFFF) };
            "shortRealOf" => return Got { r: r.aloneReal(Step.Resize, real(Step.BitsToReal).r, 4) };
            "callWith", "callWithTwo" => {
                let to = r.register();
                r.callAt(to, a[0], a.slice(1));
                return Got { r: to };
            }
            "callC" => {
                let to = r.register();
                r.callC(to, a[0], a.slice(1), [], NONE, NONE);
                return Got { r: to };
            }
            "callFar" => {
                let to = r.register();
                let most = if (w.gen.isArm) 9 else 7;          // le reste va sur la pile
                r.callC(to, a[0], a.slice(1, min(most, a.length)), if (a.length > most) a.slice(most) else [], NONE, NONE);
                return Got { r: to };
            }
            "callReal" => {
                let to = r.register();
                r.callC(to, a[0], [a[1], r.aloneReal(Step.Resize, a[2], 8)], [], NONE, NONE);
                return Got { r: to };
            }
            "textType" => return Got { r: w.block(w.gen.textType()) };
            "circles" => return Got { r: w.block(w.gen.circleBlock()) };
            "isCounting" => return Got { r: flag(w.gen.isLeakCheck) };
            "onArm" => return Got { r: flag(w.gen.isArm) };
            "isTesting" => return Got { r: flag(w.gen.isTest) };
            "hasTasks" => return Got { r: flag(w.gen.hasTasks) };
            "exchange" => {
                let to = r.register();
                r.emit(Ins { step: Step.Exchange, to: to, a: a[0], c: a[1], size: 4 });
                return Got { r: to };
            }
            "addTogether" => { r.emit(Ins { step: Step.AddTogether, a: a[0], c: a[1] }); return nothing(); }
            "inOrder" => { r.emit(Ins { step: Step.Order }); return nothing(); }
            "ownPlace" => return Got { r: w.block(0) };
            "spawn" => {
                let to = r.register();
                r.call(to, w.gen.spawner(), a);
                return Got { r: to };
            }
            "stoppedError" => return Got { r: w.block(w.gen.stoppedBlock()) };
            "copyStatics" => {
                let to = r.register();
                r.call(to, w.gen.staticsCopy(), []);
                return Got { r: to };
            }
            "placeStatics" => { r.call(NONE, w.gen.staticsPlace(), a); return nothing(); }
            "endStatics" => { r.call(NONE, w.gen.staticsEnd(), []); return nothing(); }
            "stop" => { r.stop(); return nothing(); }
            "needLibc" => { w.gen.hasLibraries = true; return nothing(); }
            else => throw EngineFault { what: "« ${name} », de runtime/engine/machine.gp, n'est pas traduite" };
        }
    }

    // Une adresse écrite base + indice * taille + nombre se lit en une seule instruction.
    private method(Spot) spotOf(v: Value) {
        let parts: Value[] = [];
        var offset = 0;
        let open = [v];
        while (open.length > 0) {
            let part = open.pop();
            let known = constantOf(part);
            if (known != null) { offset += known; continue; }
            if (part.kind is Binary(op, left, right) && op == Op.Add) { open.push(right); open.push(left); continue; }
            parts.push(part);
        }
        var spot = Spot { base: NONE, offset: offset };
        for (let part in parts) {
            if (part.kind is Call(_, target, _) && w.gen.isMachine(target) && spot.base == NONE && target.name() is "room" or "common") {
                spot.base = blockBase(if (target.name() == "room") w.gen.engineRoom() else w.gen.commonRoom());
                continue;
            }
            var scale = 1;
            var factor = part;
            if (part.kind is Binary(op, left, right) && op == Op.Multiply && let n = constantOf(right) && [1, 2, 4, 8].contains(n)) {
                scale = n;
                factor = left;
            }
            if (spot.index == NONE && (scale > 1 || spot.base != NONE)) { spot.index = value(factor, true); spot.scale = scale; continue; }
            let got = value(part, true);
            spot.base = if (spot.base == NONE) got else w.r.apply(Step.Add, w.r.address(Spot { base: spot.base }), got);
        }
        if (spot.base == NONE) {        // seulement un indice, ou un nombre
            spot.base = if (spot.index == NONE) w.r.number(0) else w.r.applyNumber(Step.Multiply, spot.index, spot.scale);
            spot.index = NONE;
            spot.scale = 1;
        }
        return spot;
    }
}
