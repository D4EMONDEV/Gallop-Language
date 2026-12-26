// --- Ce que Windows n'a pas ---------------------------------------------------------------------------------
// La bibliothèque du C et « gallop test » restent à Linux : le reste du moteur demande toujours d'abord si le programme s'en sert.

private let C_EXIT = 0;
private method(int) callLibc(which: int, a: int, b: int, c: int, d: int) { return 0; }
private method printWithC(from: int, count: int) { }
private method flushC() { }
private method failTest(message: string, where: string?) { }
