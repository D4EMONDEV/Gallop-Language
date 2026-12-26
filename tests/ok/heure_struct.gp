// Un programme peut avoir son propre type DateTime : c'est lui que ce nom désigne, et now() donne toujours l'autre.
struct DateTime { jour: int; }
method main() {
    println(DateTime { jour: 3 });
    println(now().year > 2000);
    println(now().toString().length);
}
