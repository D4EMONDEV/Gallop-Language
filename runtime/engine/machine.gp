// Le moteur des programmes en code machine : la mémoire, les objets, les textes, l'affichage, les tableaux et les dictionnaires.
//
// Il est écrit en Gallop, et s'ajoute au programme comme le reste de ce que le langage fournit. Il voit la mémoire telle qu'elle est : un
// objet n'est pour lui qu'une adresse, un int, dont compiler/m_layout.gp décrit le contenu. Le générateur traduit lui-même les méthodes
// du bloc « extern » qui suit, en une ou deux instructions du processeur : voir compiler/m_builtins.gp.
//
// Rien ici ne doit créer d'objet pendant que l'on en range un autre à moitié.

extern "machine" {
    private method(int) peek(at: int);                              // les 8 octets rangés là, puis 4, 2 et 1, sans signe
    private method(int) peek4(at: int);
    private method(int) peek2(at: int);
    private method(int) peek1(at: int);
    private method(int) peekFresh(at: int);                         // 4 octets qu'une autre tâche peut changer à tout moment
    private method poke(at: int, value: int);
    private method poke4(at: int, value: int);
    private method poke2(at: int, value: int);
    private method poke1(at: int, value: int);
    private method copyBytes(to: int, from: int, count: int);       // du premier au dernier
    private method fillBytes(at: int, value: int, count: int);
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
    // Seize octets à la fois, dans un registre fait pour deux nombres à virgule. Ce n'est un « double » que de nom : il ne passe pas d'une méthode à
    // une autre, et ne se range nulle part.
    private method(double) pairAt(at: int);                         // les 16 octets rangés là
    private method(double) pairOf(n: int);                          // ceux de n, deux fois
    private method(double) pairAnd(a: double, b: double);
    private method(double) pairOr(a: double, b: double);
    private method(double) pairSame(a: double, b: double);          // 255 là où les deux octets sont les mêmes, 0 ailleurs
    private method(int) foundBits(a: double);                       // un bit pour chaque octet qui vaut 255 : voir foundAt, dans texts.gp
    private method(int) callWith(code: int, a: int);                // appelle la fonction qui est à cette adresse
    private method(int) callWithTwo(code: int, a: int, b: int);
    private method(int) callC(code: int, a: int, b: int, c: int, d: int);   // de même pour une fonction du C
    private method(int) callFar(code: int, a: int, b: int, c: int, d: int, e: int, f: int, g: int);
    private method(int) callReal(code: int, a: int, x: double);     // x : un nombre à virgule de 32 bits
    private method(int) codeOf(name: string);                       // l'adresse de cette méthode du moteur, que le C peut appeler
    private method(int) textType();                                 // la description du type « string »
    private method(int) circles();                                  // les appels d'une méthode par elle-même : voir compiler/m_circles.gp
    private method(int) room();                                     // de la place qui ne sert qu'au moteur ; chaque tâche a la sienne
    private method(int) common();                                   // de même, mais la même pour toutes
    private method(bool) isCounting();                              // faut-il compter les objets, pour trouver les fuites ?
    private method(bool) onArm();                                   // ce programme est-il pour un processeur ARM64 ?
    private method(bool) isTesting();                               // est-ce « gallop test » ?
    private method(bool) hasTasks();                                // le programme peut-il lancer des tâches ?
    private method stop();
    private method needLibc();                                      // ce programme aura la bibliothèque du C : voir linux/libraries.gp

    // Seulement avec des tâches : voir tasks.gp.
    private method(int) exchange(at: int, value: int);              // range ces 4 octets, et renvoie ceux qu'ils remplacent, d'un seul geste
    private method addTogether(at: int, n: int);                    // ajoute n aux 8 octets rangés là, d'un seul geste
    private method inOrder();                                       // les autres processeurs voient ce qui précède avant ce qui suit
    private method(int) ownPlace();                                 // où commence ce qui appartient au fil en cours
    private method(int) spawn(top: int, life: int, code: int, argument: int, size: int);
    private method(int) stoppedError();                             // l'erreur qui arrête une tâche
    private method(int) copyStatics();                              // une copie des champs « static » du programme, ou 0 s'il n'en a pas
    private method placeStatics(copy: int);                         // les remplace par cette copie, qui disparaît
    private method endStatics();
}

private let TOO_BIG = "Il n'y a plus assez de mémoire.";
// Dans room(), après les places libres de chaque taille : l'état du hasard, de quoi ranger peu de chose, et ce que le système dit d'un fichier.
private let RANDOM = 600;
private let SCRATCH = 1104;
private let STATE = 1200;

// Dans common() : les verrous, chacun assez loin des autres pour que deux processeurs ne se gênent pas.
private let TASKS = 0;                      // les tâches et les canaux
private let MEMORY = 64;                    // les places libres que les fils se passent
private let OUTPUT = 128;                   // ce que l'on affiche
private let INPUT = 192;                    // ce que l'on lit au clavier
private let SIGNALS = 256;                  // les réglages du système que change runProgram ; puis ce qu'ils étaient
private let STOPPING = 384;                 // un fil arrête le programme
private let TIED = 392;                     // 1 : ce que lance runProgram s'arrête avec ce programme. La commande gallop l'écrit : voir compiler/system.gp. Sous Windows, voir tiedJob
private let ENDING = 400;                   // le programme principal, qui attend ses tâches
private let ENDED = 408;                    // sous Windows, le code entier du dernier programme lancé : la commande gallop le lit, voir compiler/windows/system.gp
private let SECRETS = 416;                  // ce que l'on charge pour https
private let CARRIED = 424;                  // les fichiers que le programme emporte, et qu'il sort dans un dossier provisoire
private let READING = 432;                  // les fichiers que des boucles sont en train de lire
private let THREADS = 448;                  // comment la bibliothèque du C doit lancer un fil
private let POOLS = 512;                    // les places libres de chaque taille

// Ce que chaque tâche a pour elle seule.
private class Engine {
    static var thrown: int = 0;         // l'erreur en cours : l'objet qui la transporte
    static var site: int = 0;           // la ligne du programme qui appelle ce que le langage fournit
    static var destroyed: int = 0;      // destructeurs lancés depuis le début
    // La mémoire.
    static var chunk: int = 0;          // le morceau en cours : ce qui n'a encore servi à personne
    static var chunkEnd: int = 0;
    static var chunkSize: int = 0;      // du dernier ; 0 s'il n'y en a pas encore eu
    static var largeKept: int = 0;      // ce que tiennent les grandes places que l'on garde
    // Le texte en construction.
    static var text: int = 0;
    static var textTop: int = 0;        // sa longueur
    static var textRoom: int = 0;
    static var mark: int = 0;           // la dernière marque qui a servi, et combien de fois on en a changé : voir placeMark, dans texts.gp
    static var marks: int = 0;
    // Les objets qui attendent d'être détruits.
    static var depth: int = 0;
    static var destructors: int = 0;
    static var waiting: int = 0;
    static var waitingLength: int = 0;
    static var waitingRoom: int = 0;
    static var waitingBase: int = 0;    // ceux d'avant attendent la fin du destructeur en cours
    static var hasInk: bool = false;    // un message se fait en couleur
    static var isFraming: bool = false; // et le programme va s'arrêter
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
    static var powers: int = 0;         // les puissances de dix déjà calculées : voir reals.gp
    static var exponent: int = 0;
    static var isRandomReady: bool = false;
    static var rest: double = 0.0;      // ce qu'un arrondi a laissé de côté
    static var error: double = 0.0;     // la plus grande erreur que contienne « rest »
    static var angle: double = 0.0;
    static var rule: int = 0;           // ce que l'on lit de TZ
    static var trouble: int = 0;        // pourquoi la dernière lecture de JSON a échoué : un texte, ou 0
    // Les tâches : voir tasks.gp et copies.gp.
    static var task: int = 0;           // celle que fait ce fil ; 0 dans le programme principal
    static var firstItem: int = 0;      // le rang du premier élément reçu en dernier, pour parallelMap
    static var printing: int = 0;       // ce fil affiche : combien de fois il a demandé le verrou
    static var isStopping: bool = false;    // c'est lui qui arrête le programme
    static var isAtFault: bool = false;     // il a débordé de sa pile, ou touché à une mémoire interdite : voir watchFault
    static var copies: int = 0;
    static var copyCount: int = 0;
    static var copyRoom: int = 0;
    static var unfinished: int = 0;
    static var unfinishedCount: int = 0;
    static var unfinishedRoom: int = 0;
    static var lastly: int = 0;             // l'adresse d'une méthode à appeler avant que ce fil disparaisse ; 0 : aucune
    static var weaks: int = 0;
    static var weakCount: int = 0;
    static var weakRoom: int = 0;
    static var called: int = 0;         // la fonction d'une bibliothèque appelée en dernier : l'endroit de cet appel, puis son nom ; 0 : aucune
    static var isLost: int = 0;         // une adresse du C n'a pas pu être recopiée
}

// Ce que toutes les tâches ont en commun.
private class Shared {
    static var stack: int = 0;          // ce que le système donne au départ : les arguments, puis l'environnement
    static var environment: int = 0;    // celui de Windows, traduit : voir windows/start.gp
    static var libc: int = 0;           // les adresses de quelques fonctions du C, si le programme se sert de bibliothèques : voir linux/libraries.gp
    // La sortie et l'entrée.
    static var output: int = 0;
    static var outputLength: int = 0;
    static var isTerminal: bool = false;
    static var isLineOpen: bool = false;    // le dernier texte affiché ne finit pas sa ligne ; seulement avec « gallop test »
    static var test: int = 0;               // le test en cours, dans ce processus
    static var input: int = 0;
    static var inputStart: int = 0;
    static var inputEnd: int = 0;
    static var trouble: int = 0;            // sous Windows, les messages d'erreur d'un programme sans terminal : voir windows/start.gp
    static var isEnding: bool = false;      // et ses fenêtres ne répondent plus : il montre ces messages, puis s'arrête
    static var isFull: bool = false;        // sa pile est pleine : il s'arrête sans prévenir ses bibliothèques
    static var temps: int = 0;              // les dossiers provisoires à effacer à la fin, et ce qui le fait : voir folders.gp
    static var tidy: int = 0;
    static var carried: int = 0;            // le chemin de celui où le programme sort les fichiers qu'il emporte : voir files.gp
    static var readers: int = 0;            // les fichiers que des boucles lisent au fur et à mesure : voir readers.gp
    static var running: int = 0;            // les programmes que runProgram a lancés et attend
    static var objects: int = 0;            // avec --leak-check, le dernier objet créé : voir leaks.gp
    static var chunks: int = 0;             // ce qui reste des morceaux de mémoire des fils disparus
    static var tls: int = 0;                // si une adresse https a servi, les fonctions d'OpenSSL ou les réglages de Windows : voir secure.gp
    static var isNetworkReady: bool = false;        // Windows sait que l'on se sert du réseau
    static var png: int = 0;                // de même pour les images, les fenêtres et les sons : voir le dossier graphics
    static var photos: int = 0;
    static var sdl: int = 0;
    static var audio: int = 0;              // la sortie du son ; 0 : pas encore ouverte
    static var isSilent: bool = false;      // ou impossible
    static var plays: int = 0;              // les sons en cours
    // Les tâches : voir tasks.gp.
    static var nextTask: int = 0;           // celles qui attendent leur tour
    static var lastTask: int = 0;
    static var awake: int = 1;              // les fils qui travaillent, dont celui du programme principal
    static var alive: int = 1;              // de même, avec ceux qui n'attendent que pour un temps
    static var mostAwake: int = 0;          // on n'en lance pas d'autre au-delà
    static var watch: int = 0;              // combien de fois regarder si ce que l'on attend est là, avant de s'endormir
    static var unfinished: int = 0;         // les tâches lancées et pas encore finies
    static var newest: int = 0;             // le dernier de tous ceux qui attendent
    static var places: int = 0;             // la mémoire des fils disparus, qui sert aux suivants
    static var placeCount: int = 0;
}
