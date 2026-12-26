//! hasard_pas.gp:3 : le pas d'une suite ne peut pas être 0
method(int) rien() { return 0; }
method main() { println(random(0..5 by rien())); }
