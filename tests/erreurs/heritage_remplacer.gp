class A {
    method f() { }
    static var s: int = 0;
}
class I extends A { static method f() { } } //! « A » donne déjà une méthode « f() » à « I » ; celle-ci, qui est « static », doit porter un autre nom
class J extends A { method s() { } method g() { } method r() { } } //! « A », dont « J » hérite, a déjà un membre « static » « s » ; donnez un autre nom
class K extends A { method f() { } } //! « A » a déjà une méthode « f() » ; pour la remplacer, écrivez « override method »
class L extends A { override method(int) f() { return 1; } } //! « f() » renvoie « void » dans « A », pas « int »
class M extends A { override method f(x: int) { } override method rien() { } } //! « f(int) » ne remplace rien : dans « A », c'est « f() » | « rien » ne remplace rien : « A » n'a pas cette méthode
class N extends A { protected override method f() { } } //! « f() » se voit partout dans « A » : elle ne peut pas devenir « protected »
class O extends A { protected method(string) toString() { return ""; } } //! « toString » donne le texte qu'affiche println ; elle s'écrit donc « method(string) toString() », sans « static » ni « protected »
class P extends J { override method g() { } override method f() { } private override method r() { } } //! « r() » se voit partout dans « J » : elle ne peut pas devenir « private »
class Q { protected method f() { } method h<T>(x: T) { } private method p() { } }
class R extends Q { override method f() { } override method h<T>(x: T) { } method h<T>(y: T) { } method p() { } } //! « h(T) » est déjà définie avec ces paramètres | « f() » est « protected » dans « Q » ; écrivez « protected override method » | « h » est générique dans « Q » et ne se remplace pas ; donnez un autre nom à celle-ci | « h » est générique dans « Q » et ne se remplace pas ; donnez un autre nom à celle-ci
class R2 extends Q { override method p() { } method h(x: int) { } } //! « p() » est « private » dans « Q » et ne se remplace pas
class R3 extends Q { protected override method f() { } method f(x: int) { } }
class R4 extends R3 { protected override method f() { super.f(); } override method f(x: int) { this.f(); } override method f(x: string) { } } //! « f(string) » ne remplace rien : dans « R3 », c'est « f() »
interface F { method f(); }
class R5 extends A implements F { }
class R6 extends Q implements F { } //! « F » demande « f() », qui est « protected » dans « Q »
interface F2 { method(int) f(); }
class R7 extends A implements F2 { } //! « f() » renvoie « int » dans « F2 » et « void » dans « A » : « R7 » ne peut pas suivre les deux
