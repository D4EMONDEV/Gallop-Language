// --- Linux, sur un processeur x86-64 ---
// Les mêmes demandes n'ont pas partout le même numéro. Le moteur n'utilise que celles que connaissent tous les processeurs.

private let CALL_READ = 0;                  // lire et écrire un fichier ouvert
private let CALL_WRITE = 1;
private let CALL_OPEN = 257;                // ouvrir, dans un dossier ouvert ou dans HERE
private let CALL_CLOSE = 3;
private let CALL_LOOK = 262;                // ce que le système sait d'un nom, dans un dossier ouvert
private let CALL_LOOK_OPEN = 5;             // et d'un fichier ouvert
private let CALL_SKIP = 8;                  // changer de place dans un fichier
private let CALL_SAVE = 74;                 // attendre qu'il soit vraiment sur le disque
private let CALL_LIST = 217;                // les noms d'un dossier ouvert
private let CALL_MAKE_FOLDER = 258;
private let CALL_REMOVE = 263;              // un fichier, ou un dossier vide avec 0x200
private let CALL_RENAME = 264;
private let CALL_RENAME_NEW = 316;          // de même, sans jamais rien remplacer
private let CALL_LINK = 265;                // un second nom pour un même fichier
private let CALL_POINT = 266;               // un lien
private let CALL_POINTED = 267;             // et ce qu'il désigne
private let CALL_RIGHTS = 268;              // changer les droits d'un nom, puis d'un fichier ouvert
private let CALL_RIGHTS_OPEN = 91;
private let CALL_CAN = 269;                 // a-t-on ce droit ?
private let CALL_DATE = 280;                // changer la date d'un fichier
private let CALL_SETTINGS = 16;             // les réglages d'un écran
private let CALL_COPY_FILE = 292;           // un fichier ouvert prend le numéro d'un autre
private let CALL_PIPE = 293;
private let CALL_IN_MEMORY = 319;           // un fichier qui n'est pas sur le disque
private let CALL_ALARM = 290;               // un fichier qui ne sert qu'à réveiller
private let CALL_PAGES = 9;                 // prendre, rendre, agrandir et protéger de la mémoire
private let CALL_RETURN_PAGES = 11;
private let CALL_STRETCH = 25;
private let CALL_ADVISE = 28;
private let CALL_PROTECT = 10;
private let CALL_CLONE = 56;                // un double de ce programme
private let CALL_RUN = 59;                  // devenir un autre programme
private let CALL_CONTROL = 157;             // régler ce programme-ci
private let CALL_WAIT = 61;                 // attendre la fin d'un programme
private let CALL_QUIT = 231;
private let CALL_ME = 39;                   // le numéro de ce programme, puis celui de l'utilisateur
private let CALL_USER = 102;
private let CALL_APART = 112;               // quitter le terminal
private let CALL_PROCESSORS = 204;
private let CALL_SLEEP = 35;
private let CALL_SLEEP_WHILE = 202;         // attendre qu'un nombre change, ou réveiller qui l'attend
private let CALL_WATCH = 271;               // attendre plusieurs fichiers à la fois
private let CALL_CLOCK = 228;
private let CALL_RANDOM = 318;
private let CALL_SIGNAL = 13;               // ce que fait un signal, ceux que l'on retient, ceux qui attendent, et en prendre un
private let CALL_SPARE_STACK = 131;         // la pile où Linux appelle ce qui reçoit un signal
private let CALL_KILL = 62;
private let CALL_HOLD_SIGNALS = 14;
private let CALL_HELD_SIGNALS = 127;
private let CALL_TAKE_SIGNAL = 128;
private let CALL_SOCKET = 41;               // le réseau
private let CALL_CONNECT = 42;
private let CALL_ACCEPT = 288;
private let CALL_SEND = 44;
private let CALL_RECEIVE = 45;
private let CALL_SHUT = 48;
private let CALL_BIND = 49;
private let CALL_LISTEN = 50;
private let CALL_OWN_NAME = 51;
private let CALL_PEER_NAME = 52;
private let CALL_SET_OPTION = 54;
private let CALL_OPTION = 55;

// Où Linux range la sorte d'un fichier et ses droits, puis son propriétaire : voir STATE.
private let STATE_KIND = 24;
private let STATE_OWNER = 28;
private let STACK_POINTER = 160;                // et rsp, dans ce qu'il donne avec un signal

private let OPEN_FOLDER = 0x90000;
private let OPEN_REAL_FOLDER = 0xB0000;         // échoue sur un lien

// Ce fil retrouve ce qui lui appartient à partir de gs : voir compiler/m_elf.gp.
private method settleThread(place: int) { system(158, 0x1001, place, 0); }
