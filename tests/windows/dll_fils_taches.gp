// De même quand le programme lance aussi ses propres tâches : chaque fil retrouve ce qui est à lui.
extern "kernel32.dll" {
    method(int64) CreateThread(rights: int64, stack: int64, f: (int64) => uint32, given: int64, flags: uint32, id: int64);
    method(uint32) WaitForSingleObject(what: int64, time: uint32);
    method(int32) EnumSystemLocalesW(f: (int64) => int32, flags: uint32);
}

class Mine { static var count: int = 0; }

method(int) countAll() {
    Mine.count = 0;
    EnumSystemLocalesW(_ => { Mine.count++; return 1; }, 1);
    return Mine.count;
}

method main() {
    let all = countAll();
    println(all > 0);
    println((1..6).map(n => start(() => countAll())).map(t => t.wait()).all(n => n == all));
    let thread = CreateThread(0, 0, n => { Mine.count += n; return 0; }, 5, 0, 0);
    WaitForSingleObject(thread, 0xFFFFFFFF);
    println(Mine.count == all + 5);         // un fil venu d'ailleurs se sert de ce qui est au programme
}
