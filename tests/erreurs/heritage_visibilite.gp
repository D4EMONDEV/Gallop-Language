class A {
    protected let y: int = 1;
    private let x: int = 1;
    private method cache() { }
    protected method aide() { }
    protected static var p: int = 0;
    static var s: int = 0;
    static method st() { }
}
class B extends A {
    method g(a: A, b: B) {
        println(y + a.y + b.y + p + A.p + s);
        aide(); a.aide(); b.aide();
        cache(); //! « cache » est « private » : seules les méthodes de « A » peuvent s'en servir.
        this.cache(); //! « cache » est « private » : seules les méthodes de « A » peuvent s'en servir.
        super.cache(); //! « cache » est « private » : seules les méthodes de « A » peuvent s'en servir.
        println(x); //! « x » est « private » : seules les méthodes de « A » peuvent s'en servir.
        println(b.x); //! « x » est « private » : seules les méthodes de « A » peuvent s'en servir.
        super.st(); //! « st » est « static » : il appartient au type, pas à un objet. Solution : écris « A.st ».
    }
}
class C { method f(b: B) { b.aide(); println(b.y); println(A.p); } } //! « aide » est « protected » : seules « A » et les classes qui en héritent peuvent s'en servir. | « y » est « protected » : seules « A » et les classes qui en héritent peuvent s'en servir. | « p » est « protected » : seules « A » et les classes qui en héritent peuvent s'en servir.
method main() {
    let b = B { };
    b.aide(); //! « aide » est « protected » : seules « A » et les classes qui en héritent peuvent s'en servir.
    println(b.y); //! « y » est « protected » : seules « A » et les classes qui en héritent peuvent s'en servir.
    println(A.p); //! « p » est « protected » : seules « A » et les classes qui en héritent peuvent s'en servir.
    println(B.s); //! « s » appartient à « A ». Solution : écris « A.s ».
    B.st(); //! « st » appartient à « A ». Solution : écris « A.st ».
    b.st(); //! « st » est « static » : il appartient au type, pas à un objet. Solution : écris « A.st ».
    println(b.s); //! « s » est « static » : il appartient au type, pas à un objet. Solution : écris « A.s ».
}
