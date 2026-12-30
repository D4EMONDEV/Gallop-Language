// Se servir de la carte graphique soi-même : des listes de nombres qui restent chez elle, et de gros calculs, des milliers de petits à la fois.
//
//     import scene.card;
//
//     let square = loadCalculation("square.comp");
//     println(square.run([1, 2, 3], 3));                  // [1.0, 4.0, 9.0]
//
//     let places = CardList(200000 * 4);                  // reste sur la carte
//     gravity.on([places, speeds], 200000);               // la carte les change, 200 000 fois
//     s.points(places, 0.02, Color.Orange);               // et les dessine
//
// Le calcul lui-même est un shader, écrit en GLSL : voir le README.
import scene;
import vulkan;
import prepare;

private let LOCAL_SIZE = 17;                // dans un fichier .spv : combien de calculs se font par paquet
private let MOST_BATCHES = 65535;

// Des nombres rangés dans la mémoire de la carte, avec 7 chiffres environ. Ils valent 0 au départ.
class CardList {
    let length: int;
    let store: Store;                       // sert au paquet
    private let card: Card;

    constructor(length: int) {
        if (length < 1) { throw SceneError { message: "une liste a au moins un nombre" }; }
        this.length = length;
        let c = Card.get();
        card = c;
        let s = Store(c, length * 4, FOR_NUMBERS | FOR_COPY | FOR_FILL, Home.Card);
        store = s;
        c.later(o => o.empty(s));
    }

    // Une liste avec ces nombres.
    constructor(values: double[]) {
        if (values.length < 1) { throw SceneError { message: "une liste a au moins un nombre" }; }
        length = values.length;
        let c = Card.get();
        card = c;
        store = Store(c, values.length * 4, FOR_NUMBERS | FOR_COPY | FOR_FILL, Home.Card);
        put(values);
    }

    // Remplace ses premiers nombres par ceux-ci, ou ceux qui suivent la place `from`.
    method put(values: double[]) { put(values, 0); }
    method put(values: double[], from: int) {
        inside(from, values.length);
        if (values.length == 0) { return; }
        let s = Store(card, values.length * 4, FOR_COPY, Home.Written);
        s.put(values.map(x => float(x)), 0);
        card.later(o => o.copy(s, 0, store, from * 4, values.length * 4));
    }

    // Ses nombres, ou `count` d'entre eux à partir de la place `from`. La carte finit d'abord tous les calculs demandés.
    method(double[]) take() { return take(0, length); }
    method(double[]) take(from: int, count: int) {
        inside(from, count);
        if (count == 0) { return []; }
        let s = Store(card, count * 4, FOR_FILL, Home.Read);
        card.run(o => { o.copy(store, from * 4, s, 0, count * 4); o.settle(); });
        let all: float[] = [];
        for (let i in 0..<count) { all.push(0); }
        s.take(all);
        return all.map(x => double(x));
    }

    private method inside(from: int, count: int) {
        if (from < 0 || count < 0 || from + count > length) { throw SceneError { message: "cette liste a ${length} nombres : elle n'en a pas ${count} à partir de la place ${from}" }; }
    }
}

class Calculation {
    var values: double[] = [];              // jusqu'à 16 nombres, qu'il lit dans « values »
    private let card: Card;
    private let form: Kept;
    private let forms: Kept;
    private let pipeline: Kept;
    private let count: int;                 // combien de listes il lui faut
    private let batch: int;
    private let known: Known[] = [];

    // `code` est ce que contient un fichier .spv.
    constructor(code: int[]) {
        let c = Card.get();
        card = c;
        let lists = listsOf(code);
        if (lists.length < 1 || lists != (0..<lists.length).toArray()) {
            throw SceneError { message: "un calcul reçoit des listes, « binding = 0 », « binding = 1 »..., et range son résultat dans la dernière" };
        }
        count = lists.length;
        batch = batchOf(code);
        let f = c.form(lists.map(n => NUMBERS), 0x20);
        form = f;
        let all = c.forms([f], [0x20, 0, 64]);
        forms = all;
        pipeline = c.computing(c.shader(code), all);
    }

    // Lance le calcul `times` fois sur ces listes, qu'il lit et change comme il veut. Rien ne revient au programme : la carte le fera en même temps que
    // la suite, au plus tard quand on dessine ou qu'on relit une liste.
    method on(lists: CardList[], times: int) {
        if (lists.length != count) { throw SceneError { message: "ce calcul demande ${count} liste(s), et en reçoit ${lists.length}" }; }
        if (times < 1) { return; }
        launch(tableOf(lists), times);
    }

    private method launch(table: Table, times: int) {
        let turns = turnsFor(times);
        let given = sixteen(values);
        card.later(o => {
            o.use(COUNT, pipeline);
            o.give(COUNT, forms, 0, table);
            o.tell(forms, 0x20, 0, given);
            o.compute(turns, 1);
        });
    }

    // Donne ces nombres au calcul, qui en renvoie `length`. La carte les garde avec 7 chiffres environ.
    method(double[]) run(numbers: double[], length: int) { return run([numbers], length); }

    // De même avec plusieurs listes, si le calcul en lit plusieurs.
    method(double[]) run(lists: double[][], length: int) {
        if (lists.length != count - 1) { throw SceneError { message: "ce calcul lit ${count - 1} liste(s), et en reçoit ${lists.length}" }; }
        if (length < 1) { return []; }
        turnsFor(length);
        let result = CardList(length);
        launch(newTable(lists.map(l => if (l.length > 0) CardList(l) else CardList(1)) + [result]), length);
        return result.take();
    }

    private method(int) turnsFor(times: int) {
        let turns = (times + batch - 1) / batch;
        if (turns > MOST_BATCHES) {
            throw SceneError { message: "${times} résultats, c'est trop d'un coup : ${MOST_BATCHES * batch} au plus, ou davantage avec un plus grand « local_size_x »" };
        }
        return turns;
    }

    // Les mêmes listes reviennent d'ordinaire à chaque image : leur table est gardée.
    private method(Table) tableOf(lists: CardList[]) {
        for (let k in known) { if ((0..<count).all(i => k.lists[i] == lists[i])) { return k.table; } }
        let t = newTable(lists);
        if (known.length >= 8) { known.removeAt(0); }
        known.push(Known { lists: lists.copy(), table: t });
        return t;
    }
    private method(Table) newTable(lists: CardList[]) { return Table(card, form, lists.map(l => Given.Bytes(NUMBERS, l.store))); }
}

private class Known {
    let lists: CardList[];
    let table: Table;
}

// Le calcul de ce fichier. Un fichier .spv est prêt ; un autre est d'abord préparé par la commande « glslc », qu'il faut avoir installée.
method(Calculation) loadCalculation(path: string) { return Calculation(prepared(path, "compute")); }

// Un fichier .spv est une suite de phrases : leur longueur et leur numéro, puis leurs mots.
private method read(code: int[], what: int, each: (int) => void) {
    var at = 20;
    while (at < code.length) {
        let head = code.littleIntAt(at, 4);
        if (head & 0xFFFF == what) { each(at); }
        at += max(head >> 16, 1) * 4;
    }
}

// Les numéros des listes que lit ou écrit ce calcul, dans l'ordre.
private method(int[]) listsOf(code: int[]) {
    let found: int[] = [];
    read(code, 71, at => {                      // OpDecorate ... Binding n
        if (code.littleIntAt(at + 8, 4) == 33) { found.push(code.littleIntAt(at + 12, 4)); }
    });
    found.sort();
    return found;
}

private method(int) batchOf(code: int[]) {
    var batch = 1;
    read(code, 16, at => {                      // OpExecutionMode ... LocalSize x y z
        if (code.littleIntAt(at + 8, 4) == LOCAL_SIZE) { batch = max(code.littleIntAt(at + 12, 4), 1); }
    });
    return batch;
}
