//! hasard_vide.gp:3:25 « random » n'a rien à tirer dans une suite vide.
method(int) rien() { return 0; }
method main() { println(random(0..<rien())); }
