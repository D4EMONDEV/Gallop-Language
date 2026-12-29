method main() {
    readInput(); //! « readInput » attend 1 argument, et tu n'en donnes pas. Solution : écris « readInput(octets) ».
    readInput(1.5); //! Pour le nombre d'octets de « readInput », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    let s: string = readInput(3); //! Pour la variable « s », j'attendais un « string », mais cette valeur, de type « string? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    let f = readInput; //! « readInput » n'est pas une valeur. Solution : écris « x => readInput(x) ».
}
