// Le type s'utilise aussi sans demander l'heure.
struct Rendez { quoi: string; quand: DateTime?; }
method main() {
    println(Rendez { quoi: "dentiste" });
    let t = DateTime { year: 2027, month: 1, day: 4, hour: 9, minute: 30, second: 0, weekday: 1 };
    println(Rendez { quoi: "réunion", quand: t });
}
