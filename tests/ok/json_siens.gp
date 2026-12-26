// Un nom que déclare le programme passe avant celui du langage ; les autres restent là.
import json_siens.json;

struct Point { x: int; }

method main() {
    println(toJson(Json { a: 1 }));
    let p = fromJson<Point>("{\"x\": 3}");
    println(p);
    try { fromJson<Point>("{}"); } catch (e: JsonError) { println(e.message); }
}
