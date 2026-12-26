interface Animal {
    method(string) nom();
    method(string) cri();
    method avance(pas: int);
    method(string) répète() { return deuxFois(cri()); }
}

private method(string) deuxFois(t: string) { return t + t; }     // cachée, mais utile au corps ci-dessus

public class Chat implements Animal {
    var pas: int = 0;
    method(string) nom() { return "Félix"; }
    method(string) cri() { return "Miaou"; }
    method avance(pas: int) { this.pas += pas; }
}

private class Hibou implements Animal {     // caché, mais ses objets circulent
    method(string) nom() { return "Hibou"; }
    method(string) cri() { return "Hou"; }
    method avance(pas: int) {}
}

method(Animal) hibou() { return Hibou { }; }
method(string) lieu(a: Animal) { return match (a) { Hibou => "la nuit"; else => "le jour"; }; }
