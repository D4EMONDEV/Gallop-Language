// Ce que tracer.gp et debugger.gp doivent savoir du processeur : ici x86-64. Un fichier du même nom prend la place de celui-ci dans la commande
// pour ARM64, compiler/arm64/.

// Les registres, dans l'ordre où Linux les donne : le premier argument, la prochaine instruction et le haut de la pile.
let REGISTER_GIVEN = 14;
let REGISTER_NEXT = 16;
let REGISTER_STACK = 19;
let REGISTERS = 27;

// L'instruction qui arrête un programme, sa taille, et de combien elle fait avancer.
let TRAP = 0xCC;
let TRAP_SIZE = 1;
let AFTER_TRAP = 1;

// Un appel met lui-même l'adresse du retour sur la pile.
let REGISTER_BACK = -1;

// L'instruction qui finit ici est-elle un appel ?
method(bool) followsCall(code: int[], at: int) {
    if (at >= 5 && code[at - 5] == 0xE8) { return true; }
    for (let size in 2..7) { if (at >= size && code[at - size] == 0xFF && (code[at - size + 1] >> 3 & 7) == 2) { return true; } }
    return false;
}

// Les numéros des demandes faites à Linux.
let CALL_READ = 0;
let CALL_WRITE_AT = 18;
let CALL_READ_AT = 17;
let CALL_OPEN = 257;
let CALL_CLOSE = 3;
let CALL_PAGES = 9;
let CALL_RETURN_PAGES = 11;
let CALL_REMOVE = 263;
let CALL_RENAME = 264;
let CALL_CLONE = 56;
let CALL_RUN = 59;
let CALL_WAIT = 61;
let CALL_QUIT = 231;
let CALL_KILL = 62;
let CALL_KILL_THREAD = 234;
let CALL_TRACE = 101;
let CALL_SIGNAL = 13;
let CALL_HOLD_SIGNALS = 14;
let CALL_SIGNAL_FILE = 289;
let CALL_WATCH = 271;
let CALL_SOCKET = 41;
let CALL_BIND = 49;
let CALL_LISTEN = 50;
let CALL_ACCEPT = 288;
let CALL_SEND = 44;
