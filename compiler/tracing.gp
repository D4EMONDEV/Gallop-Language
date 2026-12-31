// Ce que tracer.gp et debugger.gp doivent savoir du processeur, pour lequel ce « gallop » est fait : x86-64 ou ARM64. Le tracer de Windows, dans
// compiler/windows/, range les registres dans le même ordre que celui de Linux.

import system;

// Un des fils du programme.
class Thread {
    let id: int;
    let rank: int;                  // dans l'ordre où ils sont apparus : 0 est le programme principal
    var registers: int[] = [];      // connus seulement s'il est arrêté
    var isStopped: bool = false;
    var isHalting: bool = false;    // on lui a demandé de s'arrêter, et il ne l'a pas encore fait
    var signal: int = 0;            // à lui transmettre en le relançant
    var hasSeen: bool = false;      // on sait déjà qu'il est sur ce point d'arrêt : en le relançant, il ne doit pas y être arrêté de nouveau

    method(int) at() { return registers[registerNext()]; }
    method(int) stack() { return registers[registerStack()]; }
}

enum Event {
    Nothing,                        // rien de neuf
    Broke(thread: Thread),          // un fil est arrivé sur un point d'arrêt
    Crashed(thread: Thread, signal: int),
    Ended(code: int),
}

private method(int) either(x64: int, arm: int) { return if (host() is LinuxArm) arm else x64; }

// Les registres, dans l'ordre où Linux les donne : le premier argument, la prochaine instruction et le haut de la pile.
method(int) registerGiven() { return either(14, 0); }
method(int) registerNext() { return either(16, 32); }
method(int) registerStack() { return either(19, 31); }
method(int) registers() { return either(27, 34); }

// Avec un x86-64, un appel met lui-même l'adresse du retour sur la pile : -1. Avec un ARM64, il la met dans ce registre, et la fonction appelée la garde
// ensuite sur la pile, si elle en appelle d'autres.
method(int) registerBack() { return either(-1, 30); }

// L'instruction qui arrête un programme, sa taille, et de combien elle fait avancer.
method(int) trap() { return either(0xCC, 0xD4200000); }
method(int) trapSize() { return either(1, 4); }
method(int) afterTrap() { return either(1, 0); }

// L'instruction qui finit ici est-elle un appel ?
method(bool) followsCall(code: int[], at: int) {
    if (host() is LinuxArm) {
        if (at < 4 || at % 4 != 0) { return false; }
        let word = code.littleIntAt(at - 4, 4);
        return word >> 26 == 0x25 || (word & 0xFFFFFC1F) == 0xD63F0000;
    }
    if (at >= 5 && code[at - 5] == 0xE8) { return true; }
    for (let size in 2..7) { if (at >= size && code[at - size] == 0xFF && (code[at - size + 1] >> 3 & 7) == 2) { return true; } }
    return false;
}

// Les numéros des demandes faites à Linux.
method(int) callRead() { return either(0, 63); }
method(int) callWriteAt() { return either(18, 68); }
method(int) callReadAt() { return either(17, 67); }
method(int) callOpen() { return either(257, 56); }
method(int) callPages() { return either(9, 222); }
method(int) callReturnPages() { return either(11, 215); }
method(int) callClone() { return either(56, 220); }
method(int) callRun() { return either(59, 221); }
method(int) callWait() { return either(61, 260); }
method(int) callQuit() { return either(231, 94); }
method(int) callKill() { return either(62, 129); }
method(int) callKillThread() { return either(234, 131); }
method(int) callTrace() { return either(101, 117); }
method(int) callSignal() { return either(13, 134); }
method(int) callHoldSignals() { return either(14, 135); }
method(int) callSignalFile() { return either(289, 74); }
method(int) callWatch() { return either(271, 73); }
method(int) callSocket() { return either(41, 198); }
method(int) callSend() { return either(44, 206); }
method(int) callConnect() { return either(42, 203); }
method(int) callSetSocket() { return either(54, 208); }
