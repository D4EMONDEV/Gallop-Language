// Relie les adresses d'un programme arrêté à son code : la méthode et la ligne où il en est, celles qui l'ont appelée, leurs variables, et où
// placer les points d'arrêt.
import debug_values;
import m_debug;
import m_machine;
import system;
import tracer;
import tracing;
import type;

// Une méthode en cours. Une fonction du moteur ou d'une bibliothèque en est une aussi, que l'on ne montre pas.
struct Frame {
    note: FunctionNote;
    at: int;                    // où elle en est, depuis le début du code ; pour celle qui attend la fin d'un appel, dans cet appel
    next: int;                  // l'adresse où elle reprendra
    stack: int;                 // ce que valait le haut de la pile avant qu'on l'appelle
}

struct Location { file: int; line: int; column: int; }

let DEEPEST = 2000;             // au-delà, seules les méthodes les plus proches se montrent
private let FAR = 262144;       // jusqu'où chercher, sur la pile, qui a appelé une fonction du C

class Debugger {
    let map: DebugMap;
    let tracer: Tracer;
    let reader: ValueReader;
    private let paths: string[];        // le chemin complet de chaque fichier

    constructor(map: DebugMap, tracer: Tracer) {
        this.map = map;
        this.tracer = tracer;
        reader = ValueReader { map: map, tracer: tracer };
        paths = map.files.map(f => plainPath(fullPath(f.path) ?? f.path));
    }

    method(string) pathOf(file: int) { return paths[file]; }

    // Une méthode écrite dans le projet, ou dans un paquet : tout ce dont on a le code sous les yeux.
    method(bool) isOurs(note: FunctionNote) { return note.file >= 0 && !map.files[note.file].isLibrary; }

    // --- Où en est le programme ---

    // La fonction qui contient cette adresse ; null si elle est dans une bibliothèque du C.
    private method(FunctionNote?) noteAt(address: int) {
        let at = wrap(address - map.base);          // afterC essaie tout ce qu'il y a sur la pile, et pas seulement des adresses
        var low = 0; var high = map.notes.length;
        while (low < high) {
            let middle = (low + high) / 2;
            if (map.notes[middle].end <= at) { low = middle + 1; } else { high = middle; }
        }
        return if (low < map.notes.length && map.notes[low].start <= at) map.notes[low] else null;
    }

    // De combien la pile a grandi depuis l'appel, juste avant cette instruction.
    private method(int) heightAt(note: FunctionNote, at: int) {
        var size = note.empty;
        for (let h in note.heights) { if (h.at > at) { break; } size = h.size; }
        return size;
    }

    // Les méthodes en cours de ce fil, de la plus récente à la première.
    method(Frame[]) frames(t: Thread) {
        tries = 0;
        return walk(t.at(), t.stack(), if (registerBack() >= 0) t.registers[registerBack()] else 0, false) ?? [];
    }

    // La plus récente seulement ; null si ce fil est dans une bibliothèque du C.
    method(Frame?) top(t: Thread) {
        let note = noteAt(t.at()) ?? return null;
        let at = t.at() - map.base;
        return Frame { note: note, at: at, next: t.at(), stack: t.stack() + heightAt(note, at) };
    }

    // `back` : ce que contient registerBack(). `isGuess` : cette adresse n'est peut-être pas celle d'où vient un appel ; null alors si ce chemin ne mène pas au début du programme.
    private method(Frame[]?) walk(address: int, stack: int, back: int, isGuess: bool) {
        let all: Frame[] = [];
        var next = address; var top = stack;
        while (all.length < DEEPEST) {
            let note = noteAt(next);
            if (note == null) {
                let rest = if (tracer.isReadable(next)) afterC(top) else null;
                return if (rest != null) all + rest else if (isGuess) null else all;
            }
            let at = next - map.base;
            top += heightAt(note, at);
            all.push(Frame { note: note, at: if (all.length == 0 && !isGuess) at else at - 1, next: next, stack: top });
            if (note.isFirst) { break; }
            next = if (registerBack() >= 0 && all.length == 1 && !isGuess && !keepsBack(note, at)) back else tracer.number(top - 8);
        }
        return all;
    }

    // L'adresse du retour est-elle déjà sur la pile, juste avant cette instruction ? Une instruction en fait la place, et la suivante l'y range.
    private method(bool) keepsBack(note: FunctionNote, at: int) {
        return note.saved.contains(registerBack()) && heightAt(note, at) > 0 && at > note.heights[0].at;
    }

    // Le C ne dit pas quelle place prennent ses fonctions : l'adresse où il reviendra dans le programme est quelque part sur la pile, juste après
    // une instruction d'appel. D'autres nombres peuvent lui ressembler ; seul le bon mène jusqu'au début du programme.
    private var tries: int = 0;
    private method(Frame[]?) afterC(stack: int) {
        let words = tracer.read(stack, FAR);
        for (let i in 0..words.length - 8 by 8) {
            let word = words.littleIntAt(i, 8);
            let note = noteAt(word) ?? continue;
            if (!followsCall(map.code, word - map.base)) { continue; }
            var top = stack + i + 8;
            if (registerBack() >= 0) {       // juste avant est rangé le registre qui dit où celle qui appelle a gardé les siens, en haut de sa place
                if (i < 8 || words.littleIntAt(i - 8, 8) < top) { continue; }
                top = wrap(words.littleIntAt(i - 8, 8) + 16 - heightAt(note, word - map.base));
            }
            tries++;
            if (tries > 100) { return null; }
            if (let found = walk(word, top, 0, true)) { return found; }
        }
        return null;
    }

    // La ligne où en est cette méthode.
    method(Location) locationOf(f: Frame) {
        var found = Location { file: f.note.file, line: f.note.row, column: 1 };
        for (let m in f.note.marks) {
            if (m.at > f.at) { break; }
            if (m.kind is MARK_LINE or MARK_ASIDE) { found.line = m.value; found.column = max(m.column, 1); }
        }
        return found;
    }

    // --- Variables ---

    // Celles que l'on peut nommer là où en est cette méthode, dans l'ordre où elles sont déclarées. Un nom caché par un autre ne se voit pas.
    method(Part[]) variables(f: Frame) {
        let open: Part[][] = [[]];
        for (let m in f.note.marks) {
            if (m.at > f.at) { break; }
            match (m.kind) {
                MARK_OPEN => open.push([]);
                MARK_CLOSE => { if (open.length > 1) { open.pop(); } }
                MARK_SHOWN => {
                    let x = map.shown[m.value];
                    let place = f.stack - f.note.height() + m.place;
                    let at = if (x.isInside) tracer.number(place) + x.offset else place;
                    open.last().push(Part { name: x.name, place: Place { type: x.type, at: at } });
                }
                else => {}
            }
        }
        let all: Part[] = [];
        for (let block in open) {
            for (let part in block) {
                if (let hidden = all.indexOf(all.find(p => p.name == part.name) ?? part)) { all.removeAt(hidden); }
                all.push(part);
            }
        }
        return all;
    }

    // Les champs « static » du programme.
    method(Part[]) statics() {
        let all: Part[] = [];
        for (let i, c in map.statics) {
            if (!c.module.isLibrary) { all.push(Part { name: c.label(), place: Place { type: c.type, at: map.places[i] } }); }
        }
        return all;
    }

    // --- Points d'arrêt ---

    // Là où commence chaque instruction de cette méthode.
    method(int[]) steps(note: FunctionNote) { return note.marks.filter(m => m.kind == MARK_LINE).map(m => map.base + m.at); }

    // La première instruction de chaque méthode du programme.
    method(int[]) entries() {
        let all: int[] = [];
        for (let n in map.notes) {
            if (!isOurs(n)) { continue; }
            if (let first = n.marks.find(m => m.kind == MARK_LINE)) { all.push(map.base + first.at); }
        }
        return all;
    }

    method(string) nameOf(note: FunctionNote) {
        return if (note.name.startsWith("fonction (")) "fonction de la ligne ${note.row}" else note.name;
    }

    // La ligne où l'on peut s'arrêter : celle-ci, ou la suivante de la même méthode qui fait quelque chose ; null s'il n'y en a pas.
    method(int?) lineNear(path: string, line: int) {
        var best: int? = null;
        for (let n in map.notes) {
            if (n.file < 0 || paths[n.file] != path || n.row > line) { continue; }
            for (let m in n.marks) {
                if (m.kind == MARK_LINE && m.value >= line && m.value < (best ?? m.value + 1)) { best = m.value; }
            }
        }
        return best;
    }

    // Les adresses où cette ligne commence : une par méthode, car une méthode générique en a plusieurs versions.
    method(int[]) startsOf(path: string, line: int) {
        let all: int[] = [];
        for (let n in map.notes) {
            if (n.file < 0 || paths[n.file] != path) { continue; }
            if (let m = n.marks.find(m => m.kind == MARK_LINE && m.value == line)) { all.push(map.base + m.at); }
        }
        return all;
    }

    // --- Erreurs ---

    // Là où une erreur vient d'être lancée.
    method(int[]) throws() {
        return map.notes.map(n => n.marks.filter(m => m.kind == MARK_THROW).map(m => map.base + m.at)).flatten();
    }
    // La fonction du moteur qui arrête le programme sur une faute.
    method(int?) panicAt() { return if (let n = map.notes.find(n => n.file < 0 && n.name == "panic")) map.base + n.start else null; }

    // Pourquoi, quand un fil vient d'y entrer.
    method(string) panicText(t: Thread) { return reader.words(t.registers[registerGiven()]); }

    // L'erreur que ce fil vient de lancer, s'il en est là.
    method(Place?) thrownBy(t: Thread) {
        let note = noteAt(t.at()) ?? return null;
        let mark = note.marks.find(m => m.kind == MARK_THROW && map.base + m.at == t.at());
        return if (mark != null) reader.thrown(tracer.number(t.stack() + mark!.place)) else null;
    }

    // Un « try » en cours attrape-t-il cette erreur ?
    method(bool) isCaught(error: Place, frames: Frame[]) {
        for (let f in frames) {
            let open = [-1];            // ce qu'attrape chaque bloc ouvert
            for (let m in f.note.marks) {
                if (m.at > f.at) { break; }
                match (m.kind) {
                    MARK_OPEN => open.push(-1);
                    MARK_CLOSE => { if (open.length > 1) { open.pop(); } }
                    MARK_GUARD => open[open.length - 1] = m.value;
                    else => {}
                }
            }
            if (open.any(g => g >= 0 && map.guards[g].any(t => t == error.type || isAnyException(t)))) { return true; }
        }
        return false;
    }
}
