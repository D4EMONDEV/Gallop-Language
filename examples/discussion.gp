// Discuter à deux, d'un ordinateur à l'autre, chacun son tour. Une ligne vide termine la discussion.
// gallop run examples/discussion.gp Zoé                 attend quelqu'un
// gallop run examples/discussion.gp Max 192.168.1.12    rejoint Zoé, ou « localhost » dans un autre terminal

let PORT = 7000;

method(Connection) rencontre(adresse: string?) {
    if (adresse != null) { return connect(adresse, PORT); }
    println("J'attends quelqu'un sur le port ${PORT}...");
    return listen(PORT).accept();
}

// Écrit une phrase à l'autre ; faux si c'est la fin.
method(bool) parle(ami: Connection, moi: string) {
    printf("${moi} : ");
    let phrase = readLine() ?? "";
    ami.write("${phrase}\n");
    return phrase != "";
}

// Attend une phrase de l'autre ; faux si c'est la fin.
method(bool) ecoute(ami: Connection, nom: string) {
    let phrase = ami.readLine() ?? "";
    println(if (phrase != "") "${nom} : ${phrase}" else "${nom} est parti.");
    return phrase != "";
}

method discute(moi: string, adresse: string?) {
    let ami = rencontre(adresse);
    ami.write("${moi}\n");
    let nom = ami.readLine() ?? "?";
    println("${nom} est là, depuis ${ami.host}.");
    if (adresse == null && !ecoute(ami, nom)) { return; }     // celui qui rejoint parle le premier
    while (parle(ami, moi) && ecoute(ami, nom)) { }
}

method main(args: string[]) {
    if (args.length == 0) { println("usage : gallop run discussion.gp nom [adresse]"); return; }
    try {
        discute(args[0], if (args.length > 1) args[1] else null);
    } catch (e: NetworkError) {
        println("La discussion s'arrête : ${e.message}");
    }
}
