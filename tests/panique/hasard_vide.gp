//! hasard_vide.gp:3 : « random » sur une suite vide
method(int) rien() { return 0; }
method main() { println(random(0..<rien())); }
