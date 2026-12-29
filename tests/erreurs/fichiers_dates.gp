// lastIndexOf, isLink, isExecutable et setFileDate.
struct Boite { nom: string?; }
method f(t: int[], b: Boite[], r: int.., noms: int[string]) {
    println(t.lastIndexOf()); //! « lastIndexOf » attend 1 argument, et tu n'en donnes pas. Solution : écris « lastIndexOf(valeur) ».
    println(t.lastIndexOf("a") ?? 0); //! Pour l'argument de « lastIndexOf », j'attendais un « int », et tu donnes un « string ».
    println("abc".lastIndexOf(3) ?? 0); //! Pour l'argument de « lastIndexOf », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let i: int = "abc".lastIndexOf("b"); //! Pour la variable « i », j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    println(r.lastIndexOf('a') ?? 0); //! Pour l'argument de « lastIndexOf », j'attendais un « int », et tu donnes un « char ».
    setFileDate("a"); //! « setFileDate » attend 2 arguments, et tu en donnes 1. Solution : écris « setFileDate(chemin, date) ».
    setFileDate("a", "2026-12-25"); //! Pour la date de « setFileDate », j'attendais un « DateTime », et tu donnes un « string ».
    setFileDate("a", fileDate("b")); //! Pour la date de « setFileDate », j'attendais un « DateTime », mais cette valeur, de type « DateTime? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
    println(isLink(3)); //! Pour le chemin de « isLink », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    let g = isExecutable; //! « isExecutable » n'est pas une valeur. Solution : écris « x => isExecutable(x) ».
    let h = setFileDate; //! « setFileDate » n'est pas une valeur. Solution : écris « (x, y) => setFileDate(x, y) ».
}
method main() { }
