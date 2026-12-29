// Ce que tous les processeurs ont en commun aux yeux du générateur : une suite d'octets qui grandit, des adresses à y écrire plus tard, et des
// registres à partager. m_x64.gp et m_arm64.gp disent chacun comment s'écrivent les instructions du leur.

// Un endroit de la mémoire : base + index × scale + offset, ou un bloc de données à la place de la base.
struct Memory {
    base: int = -1;
    index: int = -1;
    scale: int = 1;
    offset: int = 0;
    block: int = -1;
    isLocal: bool = false;      // ce bloc est celui de la tâche en cours
}

// Une adresse à écrire plus tard, quand tout aura sa place.
struct Hole {
    at: int;
    label: int = -1;            // une étiquette de la fonction en cours
    function: int = -1;
    block: int = -1;
    offset: int = 0;
    isLocal: bool = false;      // la distance entre ce bloc et le début de ce qui appartient à la tâche
    kind: int = 0;              // comment l'écrire : chaque processeur a les siennes
    site: int = 0;              // l'endroit du programme où est cet appel, s'il faut le retenir, ou UNNAMED : voir m_circles.gp
    depth: int = 0;             // dans ce cas, de combien d'octets l'appel de la fonction où il est se trouve plus haut dans la pile
}

// Ce que m_debug.gp veut savoir de chaque fonction, avec --debug.
class FunctionNote {
    let name: string;
    let file: int;                      // -1 si ce n'est pas une méthode du programme
    let row: int;
    let result: int;                    // ce qu'elle renvoie, parmi ce que gdb peut montrer ; -1 : rien, ou une grande valeur
    let isFirst: bool;                  // personne ne l'appelle
    let empty: int;                     // la place que l'appel lui-même prend sur la pile
    let start: int;
    var end: int = 0;
    let marks: Mark[] = [];
    let heights: Height[] = [];         // de combien la pile a grandi depuis l'appel, chaque fois que cela change
    let saved: int[] = [];              // les registres gardés sur la pile, dans l'ordre

    method(int) height() { return heights.map(h => h.size).max() ?? empty; }
    method forget() { marks.clear(); heights.clear(); saved.clear(); }
}
struct Height { at: int; size: int; }
struct Mark { at: int; kind: int; value: int; place: int = 0; column: int = 0; }     // place : celle d'une variable, à partir du haut de la pile

let MARK_LINE = 0;                      // ici commence la ligne `value`
let MARK_ASIDE = 1;                     // de même, mais inutile de s'y arrêter : une erreur, écrite à l'écart
let MARK_OPEN = 2;                      // un bloc
let MARK_CLOSE = 3;
let MARK_SHOWN = 4;                     // la variable `value`
let MARK_THROW = 5;                     // une erreur vient d'être lancée ; `place` contient son adresse
let MARK_GUARD = 6;                     // le bloc que l'on vient d'ouvrir est celui d'un « try » : `value` dit ce qu'attrapent ses « catch »

let LOOP = 32;                          // là où commence une petite boucle : à un multiple de ce nombre, comme tout le code dans m_elf.gp

let ANSWER = 0;                         // le registre où une fonction rend son résultat : le premier de sa sorte, partout

// Les registres d'un processeur, et ce qu'il faut en savoir pour les partager. Voir m_registers.gp.
class Cpu {
    let split: int;                     // un numéro à partir de celui-ci désigne un registre pour nombres à virgule
    let wholes: int[];                  // l'ordre dans lequel les autres sont proposés : d'abord ceux qu'un appel peut changer, qui ne coûtent rien
                                        // à prendre. Le dernier peut servir à dire où est ce qui appartient à la tâche en cours : voir Routine.hasOwner
    let reals: int[];
    let kept: int[];                    // ceux qu'une fonction rend comme elle les a trouvés
    let given: int[];                   // les arguments, dans l'ordre ; ceux à virgule prennent les huit premiers de leur sorte
    let asked: int;                     // où ranger une grande struct que le C attend ; -1 : c'est le premier argument
    let system: int[];                  // le numéro d'un appel du système, puis ses arguments
    let spare: int;                     // jamais donnés : ils servent à qui traduit
    let other: int;
    let realSpare: int;
    let stack: int;                     // celui qui dit où est le haut de la pile
    let frame: int;                     // avec --debug, celui qui dit où commence la place d'une fonction ; -1 : il n'est donné à personne
    let returnRoom: int;                // ce que l'appel lui-même met sur la pile
    // Les registres que changent certaines instructions.
    let byDivision: int[];
    let byShift: int[];                 // d'un nombre de bits que l'on ne connaît pas d'avance
    let byCopy: int[];
    let bySystem: int[];
}

abstract class Machine {
    let notes: FunctionNote[] = [];
    let code: int[] = [];               // un octet par case
    let holes: Hole[] = [];             // les fonctions et les blocs, dont l'adresse n'est connue qu'à la fin
    var hasOwner: bool = false;         // un registre donne ce qui appartient à la tâche en cours
    var depth: int = 0;                 // voir Hole.depth

    method byte(b: int) { code.push(b); }
    method four(n: int) { code.pushLittleInt(n & 0xFFFFFFFF, 4); }
    method eight(n: int) { code.pushLittleInt(n, 8); }

    // Les quatre octets à écrire à la place de `old`, à l'adresse `here`, une fois connue l'adresse que ce trou attendait.
    abstract method(int) filled(h: Hole, old: int, address: int, here: int);
    // Avance jusqu'à un multiple de 16. Rien ne passe par là.
    abstract method pad();

    // --- Ce dont a besoin m_select.gp pour les arguments et les valeurs gardées en mémoire ---

    abstract method move(to: int, from: int);
    abstract method set(to: int, n: int);
    abstract method load(to: int, m: Memory, size: int);
    abstract method store(m: Memory, from: int, size: int);
    abstract method moveReal(to: int, from: int);
    abstract method loadReal(to: int, m: Memory, size: int);
    abstract method storeReal(m: Memory, from: int, size: int);

    // --- Le début d'un programme ---

    // Ce que Linux a mis sur la pile devient l'argument de cette fonction, d'où l'on ne revient pas.
    abstract method begin(function: int);
    // De même pour un programme que lance ld.so : la bibliothèque du C se prépare d'abord. `starter` : là où est l'adresse de __libc_start_main.
    abstract method beginWithC(starter: Memory, function: int);
    // À exécuter avant tout le reste : dit où commence ce qui appartient au programme principal, dans le bloc `first`.
    abstract method openLocals(first: int);
    // Lance un fil : voir Generator.spawner.
    abstract method spawn();
}
