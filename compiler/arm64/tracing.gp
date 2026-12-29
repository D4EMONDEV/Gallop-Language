// Ce que tracer.gp et debugger.gp doivent savoir du processeur : ici ARM64. Ce fichier prend la place de compiler/tracing.gp dans la commande pour
// ces ordinateurs.

// Les registres, dans l'ordre où Linux les donne : le premier argument, la prochaine instruction et le haut de la pile.
let REGISTER_GIVEN = 0;
let REGISTER_NEXT = 32;
let REGISTER_STACK = 31;
let REGISTERS = 34;

// L'instruction qui arrête un programme, sa taille, et de combien elle fait avancer.
let TRAP = 0xD4200000;
let TRAP_SIZE = 4;
let AFTER_TRAP = 0;

// Un appel met l'adresse du retour dans ce registre ; la fonction appelée la garde ensuite sur la pile, si elle en appelle d'autres.
let REGISTER_BACK = 30;

// L'instruction qui finit ici est-elle un appel ?
method(bool) followsCall(code: int[], at: int) {
    if (at < 4 || at % 4 != 0) { return false; }
    let word = code.littleIntAt(at - 4, 4);
    return word >> 26 == 0x25 || (word & 0xFFFFFC1F) == 0xD63F0000;
}

// Les numéros des demandes faites à Linux.
let CALL_READ = 63;
let CALL_WRITE_AT = 68;
let CALL_READ_AT = 67;
let CALL_OPEN = 56;
let CALL_CLOSE = 57;
let CALL_PAGES = 222;
let CALL_RETURN_PAGES = 215;
let CALL_REMOVE = 35;
let CALL_RENAME = 38;
let CALL_CLONE = 220;
let CALL_RUN = 221;
let CALL_WAIT = 260;
let CALL_QUIT = 94;
let CALL_KILL = 129;
let CALL_KILL_THREAD = 131;
let CALL_TRACE = 117;
let CALL_SIGNAL = 134;
let CALL_HOLD_SIGNALS = 135;
let CALL_SIGNAL_FILE = 74;
let CALL_WATCH = 73;
let CALL_SOCKET = 198;
let CALL_BIND = 200;
let CALL_LISTEN = 201;
let CALL_ACCEPT = 242;
let CALL_SEND = 206;
