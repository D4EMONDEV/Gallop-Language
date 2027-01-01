// --- Linux, sur un processeur ARM64 ---
// Les mêmes demandes n'ont pas partout le même numéro. Le moteur n'utilise que celles que connaissent tous les processeurs.

private let CALL_READ = 63;                 // lire et écrire un fichier ouvert
private let CALL_WRITE = 64;
private let CALL_OPEN = 56;                 // ouvrir, dans un dossier ouvert ou dans HERE
private let CALL_CLOSE = 57;
private let CALL_LOOK = 79;                 // ce que le système sait d'un nom, dans un dossier ouvert
private let CALL_LOOK_OPEN = 80;            // et d'un fichier ouvert
private let CALL_SKIP = 62;                 // changer de place dans un fichier
private let CALL_SAVE = 82;                 // attendre qu'il soit vraiment sur le disque
private let CALL_LIST = 61;                 // les noms d'un dossier ouvert
private let CALL_MAKE_FOLDER = 34;
private let CALL_REMOVE = 35;               // un fichier, ou un dossier vide avec 0x200
private let CALL_RENAME = 38;
private let CALL_RENAME_NEW = 276;          // de même, sans jamais rien remplacer
private let CALL_LINK = 37;                 // un second nom pour un même fichier
private let CALL_POINT = 36;                // un lien
private let CALL_POINTED = 78;              // et ce qu'il désigne
private let CALL_RIGHTS = 53;               // changer les droits d'un nom, puis d'un fichier ouvert
private let CALL_RIGHTS_OPEN = 52;
private let CALL_CAN = 48;                  // a-t-on ce droit ?
private let CALL_DATE = 88;                 // changer la date d'un fichier
private let CALL_SETTINGS = 29;             // les réglages d'un écran
private let CALL_COPY_FILE = 24;            // un fichier ouvert prend le numéro d'un autre
private let CALL_PIPE = 59;
private let CALL_IN_MEMORY = 279;           // un fichier qui n'est pas sur le disque
private let CALL_ALARM = 19;                // un fichier qui ne sert qu'à réveiller
private let CALL_PAGES = 222;               // prendre, rendre, agrandir et protéger de la mémoire
private let CALL_RETURN_PAGES = 215;
private let CALL_STRETCH = 216;
private let CALL_ADVISE = 233;
private let CALL_PROTECT = 226;
private let CALL_CLONE = 220;               // un double de ce programme
private let CALL_RUN = 221;                 // devenir un autre programme
private let CALL_CONTROL = 167;             // régler ce programme-ci
private let CALL_WAIT = 260;                // attendre la fin d'un programme
private let CALL_QUIT = 94;
private let CALL_ME = 172;                  // le numéro de ce programme, puis celui de l'utilisateur
private let CALL_USER = 174;
private let CALL_APART = 157;               // quitter le terminal
private let CALL_PROCESSORS = 123;
private let CALL_SLEEP = 101;
private let CALL_SLEEP_WHILE = 98;          // attendre qu'un nombre change, ou réveiller qui l'attend
private let CALL_WATCH = 73;                // attendre plusieurs fichiers à la fois
private let CALL_CLOCK = 113;
private let CALL_RANDOM = 278;
private let CALL_SIGNAL = 134;              // ce que fait un signal, ceux que l'on retient, ceux qui attendent, et en prendre un
private let CALL_SPARE_STACK = 132;         // la pile où Linux appelle ce qui reçoit un signal
private let CALL_KILL = 129;
private let CALL_HOLD_SIGNALS = 135;
private let CALL_HELD_SIGNALS = 136;
private let CALL_TAKE_SIGNAL = 137;
private let CALL_SOCKET = 198;              // le réseau
private let CALL_CONNECT = 203;
private let CALL_ACCEPT = 242;
private let CALL_SEND = 206;
private let CALL_RECEIVE = 207;
private let CALL_SHUT = 210;
private let CALL_BIND = 200;
private let CALL_LISTEN = 201;
private let CALL_OWN_NAME = 204;
private let CALL_PEER_NAME = 205;
private let CALL_SET_OPTION = 208;
private let CALL_OPTION = 209;

// Où Linux range la sorte d'un fichier et ses droits, puis son propriétaire : voir STATE.
private let STATE_KIND = 16;
private let STATE_OWNER = 24;
private let STACK_POINTER = 432;                // et sp, dans ce qu'il donne avec un signal

private let OPEN_FOLDER = 0x84000;
private let OPEN_REAL_FOLDER = 0x8C000;         // échoue sur un lien

// Ce fil retrouve ce qui lui appartient à partir de x28, déjà rempli : voir compiler/m_arm64.gp.
private method settleThread(place: int) { }
