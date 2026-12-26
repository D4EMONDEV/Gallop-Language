method main() {
    readInput(); //! « readInput » attend 1 argument, 0 reçu : readInput(octets)
    readInput(1.5); //! octets de « readInput » : « int » attendu, « double » reçu
    let s: string = readInput(3); //! variable « s » : « string » attendu, mais cette valeur peut être null
    let f = readInput; //! « readInput » n'est pas une valeur ; écrivez x => readInput(x)
}
