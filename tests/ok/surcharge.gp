class A {
    method(string) f(x: int) { return "A.int"; }
    method(string) f(x: string) { return "A.string"; }
    method(string) appel() { return f(1) + f("x") + g(); }
}

method(string) f(x: int) { return "int"; }
method(string) f(x: float) { return "float"; }
method(string) f(x: double) { return "double"; }
method(string) f(x: bool) { return "bool"; }
method(string) f(x: string) { return "string"; }
method(string) f(x: A) { return "A"; }
method(string) f(x: A?) { return "A?"; }
method(string) f(x: int, y: int) { return "int,int"; }
method(string) f() { return "rien"; }
method(string) g() { return "g"; }
method(string) h(a: float, b: float) { return "float,float"; }
method(string) h(a: int, b: int) { return "int,int"; }
method(string) k(a: double) { return "k ${a}"; }

method main() {
    let x: float = 1;
    let a = A {};
    let peut: A? = a;
    println("${f(1)} ${f(x)} ${f(1.0)} ${f(true)} ${f("s")} ${f(a)} ${f(1, 2)} ${f()}");
    println("${f(peut)} ${a.f(1)} ${a.f("x")} ${a.appel()}");
    println("${h(1, 2)} ${h(1, 2.5)} ${h(x, 1)} ${k(1)} ${k(x)}");
}
