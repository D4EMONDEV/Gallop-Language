// Une bibliothèque de Windows appelle une méthode de Gallop depuis un fil qu'elle a lancé elle-même, et sait ranger ses propres fautes.
extern "kernel32.dll" {
    method(int64) CreateThread(rights: int64, stack: int64, f: (int64) => uint32, given: int64, flags: uint32, id: int64);
    method(uint32) WaitForSingleObject(what: int64, time: uint32);
    method(int32) GetExitCodeThread(thread: int64, code: uint32[]);
    method(int32) CloseHandle(what: int64);
    method(uint32) GetCurrentThreadId();
    method(int32) IsBadReadPtr(at: int64, size: int64);
    method(int32) MulDiv(a: int32, b: int32, c: int32);
}

class Seen { static var texts: string[] = []; }

method(int) work(n: int) {
    let words = (1..n).map(i => "mot ${i}");            // de la mémoire prise et rendue dans ce fil
    Seen.texts.push(words.join(", "));
    return words.length * 10;
}

method main() {
    println(MulDiv(6, 7, 2));
    for (let n in [1, 3]) {
        let thread = CreateThread(0, 0, given => work(given), n, 0, 0);
        WaitForSingleObject(thread, 0xFFFFFFFF);
        let code = [0];
        GetExitCodeThread(thread, code);
        println(code[0]);
        CloseHandle(thread);
    }
    println(Seen.texts);
    println("${IsBadReadPtr(8, 4)} ${GetCurrentThreadId() > 0}");       // elle provoque une faute, et la rattrape
}
