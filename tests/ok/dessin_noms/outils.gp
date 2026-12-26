// Ici, ces noms sont ceux du langage. Le réseau et le dessin servent dans le même programme.
method(Canvas) carre() {
    let c = Canvas(3, 3);
    c.rect(1, 1, 1, 1, rgb(1, 2, 3));
    return c;
}

method(string) ailleurs() { return urlEncode("é") + " ${date(2026, 12, 25).day}"; }
