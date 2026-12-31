// « gallop debug » : suit un programme pas à pas pour un éditeur, selon le protocole DAP
// (https://microsoft.github.io/debug-adapter-protocol).
//
// Le programme garde le terminal où il est lancé : son clavier et son affichage ne passent pas par ici. L'éditeur, lui, attend sur un port de cet
// ordinateur, qu'il a choisi.
import debug_values;
import debugger;
import json;
import m_debug;
import tracer;
import tracing;
import system;
import type;

private let PAGE = 100;             // les éléments d'un tableau se montrent par groupes
private let ROOM = 120;             // la longueur d'une valeur, sur sa ligne

// Un point d'arrêt demandé par l'éditeur.
private struct Stop {
    id: int;
    path: string;
    line: int;
    addresses: int[];
    condition: string?;
    log: string?;                   // au lieu de s'arrêter, montre ce message
}

// Ce que l'éditeur peut déplier : une valeur, ou les variables d'une méthode.
private enum Opened { Value(place: Place), Names(parts: Part[]) }

private enum Step { None, Over, In, Out }

private exception Refused { reason: string; }

class DebugSession {
    let map: DebugMap;
    let exe: string;
    let args: string[];
    private let tracer: Tracer = Tracer();
    private let debugger: Debugger;
    private var editor: int = -1;
    private var sent: int = 0;
    private let received: int[] = [];
    private var isOver: bool = false;
    private var isEnded: bool = false;          // le programme est terminé : l'éditeur n'a plus qu'à prendre congé
    private var exitCode: int = 0;
    private var isRunning: bool = false;
    private var isReady: bool = false;          // l'éditeur a donné ses points d'arrêt
    private var stops: Stop[] = [];
    private var lastId: int = 0;
    private var stopsOnThrow: bool = false;     // à toute erreur lancée
    private var stopsOnLost: bool = true;       // à celles que rien n'attrape

    // Le pas en cours : le fil qui le fait, la méthode d'où il part, et l'endroit où elle rendra la main à une autre du programme. S'il n'y en a pas,
    // c'est au moteur : le pas n'a alors plus où s'arrêter, et le programme continue.
    private var step: Step = Step.None;
    private var walker: int = 0;
    private var fromStack: int = 0;
    private var fromSteps: int[] = [];
    private var back: int = 0;
    private var isLast: bool = false;
    private var backStack: int = 0;

    // Tant que le programme est arrêté.
    private var current: Thread? = null;
    private var error: string = "";             // celle qui l'arrête
    private let framed: Frame[] = [];           // celles que l'éditeur connaît, par numéro
    private let opened: Opened[] = [];

    constructor(map: DebugMap, exe: string, args: string[]) {
        this.map = map;
        this.exe = exe;
        this.args = args;
        debugger = Debugger(map, tracer);
    }

    // Rejoint l'éditeur sur ce port, puis lui obéit. Renvoie le code de fin du programme ; null s'il n'a pas pu se lancer.
    method(int?) run(port: int) {
        editor = tracer.open(port);
        if (editor < 0) { return null; }
        while (!isOver) {
            if (tracer.wait(editor)) {
                let bytes = tracer.receive(editor);
                if (bytes.length == 0) { break; }           // l'éditeur s'est arrêté
                received.pushAll(bytes);
                while (let message = nextMessage()) { receive(message); }
            }
            else if (isEnded) { break; }
            if (isRunning) { follow(); }
        }
        tracer.kill();
        return exitCode;
    }

    // --- Messages ---

    // Un message suit une ligne qui dit sa taille, puis une ligne vide.
    private method(Json?) nextMessage() {
        var end = 0;
        while (end + 4 <= received.length && !(received[end] == 13 && received[end + 1] == 10 && received[end + 2] == 13)) { end++; }
        if (end + 4 > received.length) { return null; }
        let head = received.slice(0, end).toText() ?? "";
        let size = head.split(':').last().trim().toInt() ?? 0;
        if (received.length < end + 4 + size) { return null; }
        let text = received.slice(end + 4, end + 4 + size).toText() ?? "";
        let rest = received.slice(end + 4 + size);
        received.clear();
        received.pushAll(rest);
        return parseJson(text) ?? Json.Null;
    }

    private method send(message: Json[string]) {
        sent++;
        message["seq"] = jsonOf(sent);
        let text = writeJson(Json.Object(message));
        tracer.send(editor, "Content-Length: ${text.length}\r\n\r\n${text}");
    }
    private method tell(event: string, body: Json[string]) {
        send(["type": Json.Text("event"), "event": Json.Text(event), "body": Json.Object(body)]);
    }

    private method receive(message: Json) {
        let command = message.get("command").text() ?? return;
        let answer: Json[string] = ["type": Json.Text("response"), "command": Json.Text(command), "request_seq": message.get("seq")];
        try {
            answer["body"] = Json.Object(obey(command, message.get("arguments")));
            answer["success"] = Json.Bool(true);
        } catch (e: Refused) {
            answer["success"] = Json.Bool(false);
            answer["message"] = Json.Text(e.reason);
        } catch (e: Unknown) {
            answer["success"] = Json.Bool(false);
            answer["message"] = Json.Text(e.reason);
        }
        send(answer);
        // Ce qui suit la réponse, pour que l'éditeur la reçoive d'abord.
        match (command) {
            "launch" => tell("initialized", []);
            "configurationDone" => { isReady = true; goOn(); }
            "continue", "next", "stepIn", "stepOut" => goOn();
            "pause" => { if (isRunning) { pause(); } }
            "terminate" => { tracer.kill(); finish(); }
            "disconnect" => isOver = true;
            else => {}
        }
    }

    private method(Json[string]) obey(command: string, a: Json) {
        match (command) {
            "initialize" => return abilities();
            "launch" => { if (!tracer.launch(exe, args)) { throw Refused { reason: "impossible de lancer le programme" }; } }
            "setBreakpoints" => return placeStops(a);
            "setExceptionBreakpoints" => {
                let chosen = a.get("filters").items().map(f => f.text() ?? "");
                stopsOnThrow = chosen.contains("toutes");
                stopsOnLost = chosen.contains("perdues");
                change(() => {});
            }
            "threads" => {
                let all = tracer.threads.map(t => Json.Object(["id": jsonOf(t.rank + 1), "name": Json.Text(nameOf(t))]));
                return ["threads": Json.List(all)];
            }
            "stackTrace" => return showStack(a);
            "scopes" => return showScopes(a);
            "variables" => return showParts(a);
            "evaluate" => return evaluate(a);
            "exceptionInfo" => return [
                "exceptionId": Json.Text(errorTitle), "description": Json.Text(error), "breakMode": Json.Text(if (stopsOnThrow) "always" else "unhandled"),
            ];
            "continue" => { whenStopped(); return ["allThreadsContinued": Json.Bool(true)]; }
            "next" => startStep(a, Step.Over);
            "stepIn" => startStep(a, Step.In);
            "stepOut" => startStep(a, Step.Out);
            "configurationDone", "pause", "disconnect", "terminate" => {}
            else => throw Refused { reason: "« ${command} » n'existe pas dans « gallop debug »" };
        }
        return [];
    }

    private method(Json[string]) abilities() {
        let filter = (name: string, label: string, isOn: bool) => Json.Object([
            "filter": Json.Text(name), "label": Json.Text(label), "default": Json.Bool(isOn),
        ]);
        let yes = Json.Bool(true);
        return [
            "supportsConfigurationDoneRequest": yes, "supportsConditionalBreakpoints": yes, "supportsLogPoints": yes, "supportsEvaluateForHovers": yes,
            "supportsExceptionInfoRequest": yes, "supportsTerminateRequest": yes, "supportsDelayedStackTraceLoading": yes,
            "exceptionBreakpointFilters": Json.List([
                filter("perdues", "Erreurs que rien n'attrape", true), filter("toutes", "Toutes les erreurs lancées", false),
            ]),
        ];
    }

    private method(string) nameOf(t: Thread) { return if (t.rank == 0) "programme" else "tâche ${t.rank}"; }

    // --- Points d'arrêt ---

    // Fait ceci pendant que le programme est arrêté, sans que cela se voie.
    private method change(action: () => void) {
        let wasRunning = isRunning;
        if (wasRunning) { tracer.halt(); }
        action();
        if (wasRunning) { place(); move(); }
    }

    private method(Json[string]) placeStops(a: Json) {
        let given = a.get("source").get("path").text() ?? "";
        let path = plainPath(fullPath(given) ?? given);
        let answers: Json[] = [];
        change(() => {
            stops = stops.filter(s => s.path != path);
            for (let b in a.get("breakpoints").items()) {
                lastId++;
                let wanted = b.get("line").number() ?? 0;
                let line = debugger.lineNear(path, wanted);
                if (line == null) {
                    answers.push(Json.Object([
                        "id": jsonOf(lastId), "verified": Json.Bool(false), "line": jsonOf(wanted),
                        "message": Json.Text("rien ne s'exécute ici : la ligne ne fait rien, ou le programme n'appelle pas cette méthode"),
                    ]));
                    continue;
                }
                stops.push(Stop {
                    id: lastId, path: path, line: line, addresses: debugger.startsOf(path, line),
                    condition: written(b.get("condition")), log: written(b.get("logMessage")),
                });
                answers.push(Json.Object(["id": jsonOf(lastId), "verified": Json.Bool(true), "line": jsonOf(line)]));
            }
        });
        return ["breakpoints": Json.List(answers)];
    }
    private method(string?) written(value: Json) {
        let text = (value.text() ?? "").trim();
        return if (text == "") null else text;
    }

    // --- Avancer ---

    private method whenStopped() { if (isRunning || current == null) { throw Refused { reason: "le programme n'est pas arrêté" }; } }

    private method startStep(a: Json, kind: Step) {
        whenStopped();
        let t = threadOf(a);
        let frames = debugger.frames(t);
        let first = frames.indexOf(frames.find(f => debugger.isOurs(f.note)) ?? return)!;
        step = kind;
        walker = t.id;
        fromStack = frames[first].stack;
        fromSteps = debugger.steps(frames[first].note);
        let next = (if (let above = frames.slice(first + 1).find(f => debugger.isOurs(f.note))) frames.indexOf(above) else null) ?? first + 1;
        isLast = next >= frames.length || !debugger.isOurs(frames[next].note);
        back = if (next < frames.length) frames[next].next else 0;
        backStack = frames[next - 1].stack;
    }

    private method goOn() {
        if (!isReady || isEnded || isRunning) { return; }
        framed.clear();
        opened.clear();
        current = null;
        error = "";
        place();
        move();
    }

    private method move() {
        isRunning = true;
        tracer.resume();
    }

    // Place tous les points d'arrêt.
    private method place() {
        let wanted: int[] = [];
        for (let s in stops) { wanted.pushAll(s.addresses); }
        if (stopsOnThrow || stopsOnLost) { wanted.pushAll(debugger.throws()); }
        wanted.push(debugger.panicAt() ?? 0);
        if (step is Over or In) { wanted.pushAll(fromSteps); }
        if (step == Step.In) { wanted.pushAll(debugger.entries()); }
        if (step != Step.None && back != 0) { wanted.push(back); }
        tracer.stopAt(wanted.filter(at => at != 0));
    }

    // Le programme s'est peut-être arrêté.
    private method follow() {
        while (isRunning) {
            match (tracer.next()) {
                Nothing => return;
                Ended(code) => {
                    exitCode = code;
                    tell("exited", ["exitCode": jsonOf(code)]);
                    finish();
                }
                Crashed(t, signal) => {
                    tracer.halt();
                    errorTitle = "Le programme s'arrête";
                    error = crashText(t, signal);
                    hasCrashed = true;
                    stopped(t, "exception", []);
                }
                Broke(t) => { tracer.halt(); if (!arrive(t)) { tracer.resume(); } }
            }
        }
    }

    private method finish() {
        if (isEnded) { return; }
        isRunning = false;
        isEnded = true;
        current = null;
        tell("terminated", []);
    }

    private method(string) crashText(t: Thread, signal: int) {
        return match (signal) {
            11 => if (let name = endless(debugger.frames(t))) "« ${name} » s'appelle elle-même trop de fois : il n'y a plus de place pour un appel de plus" else "accès interdit à la mémoire";
            7 => "accès impossible à la mémoire";
            8 => "calcul impossible";
            4 => "instruction inconnue du processeur";
            else => "arrêt d'urgence";
        };
    }

    // La méthode qui remplit la pile à force de s'appeler ; null si ce n'est pas la cause.
    private method(string?) endless(frames: Frame[]) {
        if (frames.length < DEEPEST) { return null; }
        let counts: int[string] = [];
        var most: string? = null;
        for (let f in frames) {
            if (f.note.file < 0) { continue; }
            (counts[f.note.name] ?? 0) += 1;
            if (most == null || counts[f.note.name]! > counts[most]!) { most = f.note.name; }
        }
        return most;
    }

    // Ce fil est sur un point d'arrêt : faut-il s'y arrêter vraiment ?
    private method(bool) arrive(t: Thread) {
        let at = t.at();
        if (at == debugger.panicAt()) {
            if (hasCrashed) { return false; }       // on s'est déjà arrêté sur la faute elle-même
            errorTitle = "Le programme s'arrête";
            error = debugger.panicText(t);
            stopped(t, "exception", []);
            return true;
        }
        if (let place = debugger.thrownBy(t)) {
            let isLost = !debugger.isCaught(place, debugger.frames(t));
            if (stopsOnThrow || stopsOnLost && isLost) {
                errorTitle = if (isLost) "Erreur que rien n'attrape" else "Erreur lancée";
                error = debugger.reader.show(place, 1000);
                stopped(t, "exception", []);
                return true;
            }
        }
        let hit: int[] = [];
        for (let s in stops) { if (s.addresses.contains(at) && isWanted(s, t)) { hit.push(s.id); } }
        if (hit.length > 0) { stopped(t, "breakpoint", hit); return true; }
        if (step == Step.None || t.id != walker) { return false; }
        if (at == back && t.stack() == backStack) {
            if (!isLast) { stopped(t, "step", []); return true; }
            step = Step.None;
            place();
            return false;
        }
        let isNext = match (step) {
            Over => fromSteps.contains(at) && debugger.top(t)!.stack == fromStack;
            In => at != back;
            else => false;
        };
        if (isNext) { stopped(t, "step", []); }
        return isNext;
    }

    // La condition de ce point d'arrêt est-elle vraie ? S'il ne fait qu'écrire un message, l'écrit.
    private method(bool) isWanted(s: Stop, t: Thread) {
        let known = debugger.variables(debugger.top(t)!);
        if (let condition = s.condition) {
            try { if (!debugger.reader.isTrue(debugger.reader.evaluate(condition, known))) { return false; } }
            catch (e: Unknown) {
                write("Point d'arrêt de la ligne ${s.line} : « ${condition} » : ${e.reason}\n", s);
                return true;
            }
        }
        let log = s.log ?? return true;
        write(filled(log, known) + "\n", s);
        return false;
    }

    // Un message où chaque {expression} est remplacée par sa valeur.
    private method(string) filled(text: string, known: Part[]) {
        let parts = text.split('{');
        var made = parts[0];
        for (let part in parts.slice(1)) {
            let end = part.indexOf('}') ?? { made += "{" + part; continue; };
            try {
                let reader = debugger.reader;
                let found = reader.simple(reader.evaluate(part.substring(0, end), known));
                made += if (found is Words(words)) words else reader.showFound(found, 1000);
            } catch (e: Unknown) { made += "{${e.reason}}"; }
            made += part.substring(end + 1);
        }
        return made;
    }
    private method write(text: string, s: Stop) {
        tell("output", [
            "category": Json.Text("console"), "output": Json.Text(text), "line": jsonOf(s.line), "source": sourceOf(s.path),
        ]);
    }

    private method pause() {
        tracer.halt();
        if (tracer.threads.length > 0) { stopped(tracer.threads[0], "pause", []); }      // sinon, il vient de se terminer
    }

    private var errorTitle: string = "";
    private var hasCrashed: bool = false;       // le système a arrêté le programme : on l'a déjà montré
    private method stopped(t: Thread, reason: string, ids: int[]) {
        isRunning = false;
        step = Step.None;
        current = t;
        t.hasSeen = true;
        let body: Json[string] = ["reason": Json.Text(reason), "threadId": jsonOf(t.rank + 1), "allThreadsStopped": Json.Bool(true)];
        if (reason == "exception") { body["description"] = Json.Text(errorTitle); body["text"] = Json.Text(error); }
        if (ids.length > 0) { body["hitBreakpointIds"] = Json.List(ids.map(i => jsonOf(i))); }
        tell("stopped", body);
    }

    // --- Regarder ---

    private method(Thread) threadOf(a: Json) {
        let wanted = a.get("threadId").number() ?? 1;
        return tracer.threads.find(t => t.rank + 1 == wanted) ?? throw Refused { reason: "cette tâche est terminée" };
    }

    private method(Json) sourceOf(path: string) { return Json.Object(["name": Json.Text(path.split('/').last()), "path": Json.Text(path)]); }

    // Seulement les méthodes dont on a le code.
    private method(Json[string]) showStack(a: Json) {
        whenStopped();
        let all = debugger.frames(threadOf(a)).filter(f => debugger.isOurs(f.note));
        let start = a.get("startFrame").number() ?? 0;
        let count = a.get("levels").number() ?? 0;
        let shown: Json[] = [];
        for (let i in start..<(if (count > 0) min(start + count, all.length) else all.length)) {
            let f = all[i];
            let at = debugger.locationOf(f);
            framed.push(f);
            shown.push(Json.Object([
                "id": jsonOf(framed.length), "name": Json.Text(debugger.nameOf(f.note)), "source": sourceOf(debugger.pathOf(at.file)),
                "line": jsonOf(at.line), "column": jsonOf(at.column),
            ]));
        }
        return ["stackFrames": Json.List(shown), "totalFrames": jsonOf(all.length)];
    }

    private method(Frame) frameOf(a: Json) {
        let id = a.get("frameId").number() ?? 0;
        if (isRunning || id < 1 || id > framed.length) { throw Refused { reason: "le programme n'est pas arrêté là" }; }
        return framed[id - 1];
    }

    private method(int) open(what: Opened) { opened.push(what); return opened.length; }

    private method(Json[string]) showScopes(a: Json) {
        let scope = (name: string, parts: Part[], isSlow: bool) => Json.Object([
            "name": Json.Text(name), "variablesReference": jsonOf(open(Opened.Names(parts))), "expensive": Json.Bool(isSlow),
        ]);
        let all = [scope("Variables", debugger.variables(frameOf(a)), false)];
        let statics = debugger.statics();
        if (statics.length > 0) { all.push(scope("Champs static", statics, true)); }
        return ["scopes": Json.List(all)];
    }

    private method(Json[string]) showParts(a: Json) {
        let id = a.get("variablesReference").number() ?? 0;
        if (isRunning || id < 1 || id > opened.length) { throw Refused { reason: "le programme n'est pas arrêté là" }; }
        let first = a.get("start").number() ?? 0;
        let count = a.get("count").number() ?? 0;
        let parts = match (opened[id - 1]) {
            Names(all) => all;
            Value(place) => debugger.reader.parts(place, first, if (count > 0) count else LONGEST);
        };
        return ["variables": Json.List(parts.map(p => {
            let shown = describe(p.place, ROOM);
            shown["name"] = Json.Text(p.name);
            shown["value"] = shown["result"]!;
            shown.remove("result");
            return Json.Object(shown);
        }))];
    }

    // Une valeur, son type, et de quoi la déplier.
    private method(Json[string]) describe(place: Place, room: int) {
        let reader = debugger.reader;
        let found: Json[string] = ["result": Json.Text(reader.show(place, room)), "type": Json.Text(typeName(place.type)), "variablesReference": jsonOf(0)];
        let count = reader.countOf(place);
        if (count > 0) {
            found["variablesReference"] = jsonOf(open(Opened.Value(place)));
            if (reader.isRowOf(place) && count > PAGE) { found["indexedVariables"] = jsonOf(count); }
        }
        return found;
    }

    private method(Json[string]) evaluate(a: Json) {
        whenStopped();
        let known = if (a.get("frameId").isNull()) [] else debugger.variables(frameOf(a));
        let found = debugger.reader.evaluate(a.get("expression").text() ?? "", known);
        // « Copier la valeur » la veut entière.
        let room = if (a.get("context").text() == "clipboard") LONGEST else if (a.get("context").text() == "repl") 2000 else ROOM;
        if (found is Stored(place)) { return describe(place, room); }
        return ["result": Json.Text(debugger.reader.showFound(found, room)), "variablesReference": jsonOf(0)];
    }
}
