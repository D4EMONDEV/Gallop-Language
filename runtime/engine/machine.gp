// Le moteur des programmes en code machine : la mémoire, les objets, les textes, l'affichage, les tableaux et les dictionnaires.
//
// Il est écrit en Gallop, et s'ajoute au programme comme le reste de ce que le langage fournit. Il voit la mémoire telle qu'elle est : un
// objet n'est pour lui qu'une adresse, un int, dont compiler/m_layout.gp décrit le contenu. Le générateur traduit lui-même les méthodes
// du bloc « extern » qui suit, en une ou deux instructions du processeur : voir compiler/m_builtins.gp.
//
// Rien ici ne doit créer d'objet pendant que l'on en range un autre à moitié.

extern "machine.h" {
    private method(int) peek(at: int);                              // les 8 octets rangés là, puis 4, 2 et 1, sans signe
    private method(int) peek4(at: int);
    private method(int) peek2(at: int);
    private method(int) peek1(at: int);
    private method poke(at: int, value: int);
    private method poke4(at: int, value: int);
    private method poke2(at: int, value: int);
    private method poke1(at: int, value: int);
    private method copyBytes(to: int, from: int, count: int);       // du premier au dernier
    private method fillBytes(at: int, value: int, count: int);
    private method(int) system(number: int, a: int, b: int, c: int);    // demande quelque chose à Linux
    private method(int) systemLong(number: int, a: int, b: int, c: int, d: int, e: int, f: int);
    private method(string) textAt(object: int);                     // le texte qui est à cette adresse ; sa référence est transmise
    private method(int) addressOf(text: string);
    private method(int) highPart(a: int, b: int);                   // les 64 bits du haut de a * b, sans signe
    private method(int) divideWhole(a: int, b: int);                // a / b et a % b, sans signe
    private method(int) moduloWhole(a: int, b: int);
    private method(bool) isBelow(a: int, b: int);                   // a < b, sans signe
    private method(int) highestOne(a: int);                         // le rang du premier et du dernier bit à 1
    private method(int) lowestOne(a: int);
    private method(int) bitsOf(x: double);
    private method(double) realOf(bits: int);
    private method(int) shortBitsOf(x: double);                     // de même, pour un nombre à virgule de 32 bits
    private method(double) shortRealOf(bits: int);
    private method(int) callWith(code: int, a: int);                // appelle la fonction qui est à cette adresse
    private method(int) callWithTwo(code: int, a: int, b: int);
    private method(int) callC(code: int, a: int, b: int, c: int, d: int);   // de même pour une fonction du C
    private method(int) textType();                                 // la description du type « string »
    private method(int) room();                                     // de la place qui ne sert qu'au moteur
    private method(bool) isCounting();                              // faut-il compter les objets, pour trouver les fuites ?
    private method(bool) isTesting();                               // est-ce « gallop test » ?
    private method stop();
}

private let TOO_BIG = "mémoire insuffisante";
// Dans room(), après les places libres de chaque taille : l'état du hasard, de quoi ranger peu de chose, et ce que le système dit d'un fichier.
private let RANDOM = 600;
private let SCRATCH = 1104;
private let STATE = 1200;

private class Engine {
    static var thrown: int = 0;         // l'erreur en cours : l'objet qui la transporte
    static var site: int = 0;           // la ligne du programme qui appelle ce que le langage fournit
    static var destroyed: int = 0;      // destructeurs lancés depuis le début
    static var stack: int = 0;          // ce que Linux donne au départ : les arguments, puis l'environnement
    // La mémoire.
    static var chunk: int = 0;          // le morceau en cours : ce qui n'a encore servi à personne
    static var chunkEnd: int = 0;
    static var chunkSize: int = 65536;
    // Le texte en construction.
    static var text: int = 0;
    static var textTop: int = 0;        // sa longueur
    static var textRoom: int = 0;
    // Les objets qui attendent d'être détruits.
    static var depth: int = 0;
    static var destructors: int = 0;
    static var waiting: int = 0;
    static var waitingLength: int = 0;
    static var waitingRoom: int = 0;
    static var waitingBase: int = 0;    // ceux d'avant attendent la fin du destructeur en cours
    // La sortie et l'entrée.
    static var output: int = 0;
    static var outputLength: int = 0;
    static var isTerminal: bool = false;
    static var isLineOpen: bool = false;    // le dernier texte affiché ne finit pas sa ligne ; seulement avec « gallop test »
    static var test: int = 0;               // le test en cours, dans ce processus
    static var input: int = 0;
    static var inputStart: int = 0;
    static var inputEnd: int = 0;
    // Ce qui est en cours d'affichage ou de comparaison.
    static var shown: int = 0;
    static var shownLength: int = 0;
    static var shownRoom: int = 0;
    static var pairs: int = 0;
    static var pairCount: int = 0;
    static var pairRoom: int = 0;
    static var pairDepth: int = 0;
    // Les nombres.
    static var numbers: int = 0;
    static var exponent: int = 0;
    static var isRandomReady: bool = false;
    static var rest: double = 0.0;      // ce qu'un arrondi a laissé de côté
    static var angle: double = 0.0;
    static var rule: int = 0;           // ce que l'on lit de TZ
    static var libc: int = 0;           // les adresses de quelques fonctions du C, si le programme se sert de bibliothèques : voir libraries.gp
    static var trouble: int = 0;        // pourquoi la dernière lecture de JSON a échoué : un texte, ou 0
}
