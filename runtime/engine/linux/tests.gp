// --- Un test à part, sous Linux -----------------------------------------------------------------------------
// Le programme se dédouble : son double part du même point, lance ce test et s'arrête.

private method(int) wantedTest() { return -1; }

// Son code de fin, ou 128 + le numéro du signal qui l'a arrêté ; un nombre négatif s'il n'a pas pu être lancé.
private method(int) testApart(test: int, rank: int, run: int) {
    let child = if (Shared.libc != 0) callLibc(C_FORK, 0, 0, 0, 0) << 32 >> 32 else systemLong(CALL_CLONE, 17, 0, 0, 0, 0, 0);
    if (child == 0) {
        stopWithParent();
        runTest(test, run);
    }
    if (child < 0) { return child; }
    while (systemLong(CALL_WAIT, child, room() + SCRATCH, 0, 0, 0, 0) == -4) {}
    let status = peek4(room() + SCRATCH);
    return if (status & 127 != 0) 128 + (status & 127) else status >> 8 & 255;
}
