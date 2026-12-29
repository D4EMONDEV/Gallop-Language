// Les méthodes qui s'appellent elles-mêmes, directement ou en passant par d'autres.
//
// Si elles ne s'arrêtent pas, la pile se remplit. Le moteur y cherche alors l'appel qui revient le plus souvent, pour dire où il est : voir
// panicDeep, dans runtime/engine/start.gp. Il le reconnaît à l'adresse où cet appel doit revenir, qu'une table de l'exécutable donne pour
// chacun d'eux, avec la distance qui le sépare du précédent. Un programme sans une telle méthode a une table vide.
import m_ir;
import source;

// Un appel écrit dans le programme, qui pourrait être l'un d'eux.
struct Site {
    file: SourceFile;
    span: Span;
    name: string;           // la méthode appelée
}

// L'appel vient de la bibliothèque : on ne le montrera pas, mais il faut le reconnaître pour remonter jusqu'au suivant.
let UNNAMED = -1;

// Oublie l'endroit de chaque appel qui ne peut pas ramener à la méthode où il est. Un appel de la bibliothèque n'est utile que s'il en ramène un
// du programme, et sans passer par une adresse rangée quelque part : ces appels-là, la table ne les connaît pas, et ils sont trop nombreux.
method keepCircles(order: Routine[], count: int, blocks: DataBlock[]) {
    let calls: int[][] = [];                // les places de ceux de chaque fonction : les chercher une fois suffit
    let groups = circles(order, count, blocks, calls);
    let isNamed = [false; count + 2].copy();
    for (let k, r in order) { for (let i in calls[k]) { if (r.code[i].size > 0 && groups[r.id] == groups[r.code[i].n]) { isNamed[groups[r.id]] = true; } } }
    isNamed[groups[count]] = false;
    for (let k, r in order) {
        for (let i in calls[k]) {
            if (groups[r.id] != groups[r.code[i].n]) { r.code[i].size = 0; }
            else if (r.code[i].size <= 0) { r.code[i].size = if (isNamed[groups[r.id]]) UNNAMED else 0; }
        }
    }
}

// Le groupe de chaque fonction : deux fonctions ont le même si chacune finit par appeler l'autre. C'est l'algorithme de Tarjan, avec sa propre
// liste à la place d'appels : un grand programme n'épuise pas la pile.
private method(int[]) circles(order: Routine[], count: int, blocks: DataBlock[], calls: int[][]) {
    // Une adresse rangée quelque part peut être appelée de partout. `count` tient lieu de tous ces appels.
    let next: int[][] = [];
    for (let _ in 0..count) { next.push([]); }
    let addresses = next[count];
    for (let b in blocks) { for (let l in b.links) { if (l.function >= 0) { addresses.push(l.function); } } }
    for (let r in order) {
        let to = next[r.id];
        let own: int[] = [];
        for (let i in 0..<r.code.length) {
            match (r.code[i].step) {
                Call => { to.push(r.code[i].n); own.push(i); }
                CallAt, CallC => to.push(count);
                Function => addresses.push(r.code[i].n);
                else => {}
            }
        }
        calls.push(own);
    }

    let groups = [0; count + 1].copy();     // 0 : pas encore trouvé
    let ranks = [0; count + 1].copy();      // l'ordre où on les découvre
    let lows = [0; count + 1].copy();       // le premier que l'on peut rejoindre
    let at = [0; count + 1].copy();         // où l'on en est de ses appels
    let open: int[] = [];
    let path: int[] = [];
    var rank = 0;
    var group = 0;
    for (let r in order) {
        if (ranks[r.id] > 0) { continue; }
        path.push(r.id);
        while (path.length > 0) {
            let f = path.last();
            if (ranks[f] == 0) {
                rank++;
                ranks[f] = rank;
                lows[f] = rank;
                open.push(f);
            }
            var isDone = true;
            while (at[f] < next[f].length) {
                let g = next[f][at[f]];
                if (ranks[g] == 0) { path.push(g); isDone = false; break; }     // on y revient ensuite, pour lire ce qu'il a trouvé
                if (groups[g] == 0) { lows[f] = min(lows[f], lows[g]); }
                at[f]++;
            }
            if (!isDone) { continue; }
            path.pop();
            if (lows[f] != ranks[f]) { continue; }
            group++;
            while (true) {
                let g = open.pop();
                groups[g] = group;
                if (g == f) { break; }
            }
        }
    }
    return groups;
}

private method(string) grouped(calls: int[][]) {
    let order: Routine[] = [];
    for (let i, to in calls) {
        let r = Routine { name: "f", id: i };
        for (let g in to) { r.call(NONE, g, []); }
        r.finish();
        order.push(r);
    }
    let groups = circles(order, calls.length, [], []);
    return (0..<calls.length).map(i => string(groups.indexOf(groups[i])!)).join(" ");      // chacun reçoit le premier de son groupe
}

test "réunit les fonctions qui s'appellent l'une l'autre" {
    check(grouped([[1], [2], []]) == "0 1 2");
    check(grouped([[0], [1], [0, 1]]) == "0 1 2");
    check(grouped([[1], [0], [1]]) == "0 0 2");
    check(grouped([[1], [2], [3, 0], []]) == "0 0 0 3");
    check(grouped([[1, 2], [0], [3], [4], [2]]) == "0 0 2 2 2");
    check(grouped([[1], [2], [1, 3], [4], [3, 0]]) == "0 0 0 0 0");
}
