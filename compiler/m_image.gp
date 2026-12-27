// Range à la suite, dans un fichier, ce qui ne change jamais, le code, puis ce qui peut changer, et écrit partout les adresses que l'on ne
// connaît qu'une fois tout rangé. Ce que Linux et Windows veulent autour est dans m_elf.gp et m_pe.gp.
import carried;
import m_ir;
import m_x64;

method align(o: int[], n: int) { while (o.length % n != 0) { o.push(0); } }

class Image {
    let machine: Machine;
    let starts: int[];                  // où commence chaque fonction dans le code, -1 si elle n'y est pas
    let blocks: DataBlock[];
    let base: int;                      // l'adresse du début du fichier
    let unit: int;                      // chaque partie du fichier commence à un multiple de ce nombre
    let page: int;                      // et, en mémoire, à une nouvelle page
    let isSpread: bool;                 // au début de la page, ou au même endroit que dans le fichier ?
    let file: int[] = [];
    var fixedAt: int = 0;
    var fixedAddress: int = 0;
    var fixedEnd: int = 0;              // dans le fichier
    var codeAt: int = 0;
    var codeAddress: int = 0;
    var dataAt: int = 0;
    var dataAddress: int = 0;
    var end: int = 0;                   // la première adresse libre
    var carriedAddress: int = 0;        // les fichiers emportés, qui seront à la fin de l'exécutable : voir carried.gp
    var carriedSize: int = 0;

    // Où sera, en mémoire, la partie qui commence ici dans le fichier ; `after` : la fin de la précédente, et `rank`, son rang.
    private method(int) start(after: int, rank: int) {
        return if (isSpread) (after + page - 1) / page * page else base + file.length + page * rank;
    }

    // `extra` : d'autres blocs qui ne changent jamais, mais dont le code ne parle pas.
    method run(extra: DataBlock[]) {
        let locals = blocks.filter(b => b.isLocal);
        if (isSpread) { align(file, unit); }
        fixedAt = file.length;
        fixedAddress = start(base + file.length, 0);
        for (let b in blocks + extra) {
            if (!b.isFixed) { continue; }
            align(file, b.align);
            b.place = fixedAddress + file.length - fixedAt;
            file.pushAll(b.bytes);
        }
        fixedEnd = file.length;
        align(file, unit);
        codeAt = file.length;
        codeAddress = start(fixedAddress + codeAt - fixedAt, 1);
        file.pushAll(machine.code);
        align(file, unit);
        dataAt = file.length;
        dataAddress = start(codeAddress + dataAt - codeAt, 2);
        for (let b in blocks.filter(b => !b.isLocal) + locals) {
            if (b.isFixed || b.empty > 0 || b.carried != null) { continue; }
            align(file, b.align);
            b.place = dataAddress + file.length - dataAt;
            file.pushAll(b.bytes);
        }
        end = dataAddress + file.length - dataAt;
        for (let b in locals + blocks.filter(b => !b.isLocal)) {        // ce qui commence à zéro n'est pas dans le fichier
            if (b.empty == 0) { continue; }
            end = (end + 15) / 16 * 16;
            b.place = end;
            end += b.empty;
        }
        carriedAddress = (end + page - 1) / page * page;
        for (let b in blocks) {
            if (let f = b.carried) { b.place = carriedAddress + carriedSize; carriedSize += carriedRoom(f.size); }
        }
        let own = if (locals.length > 0) locals[0].place else 0;
        for (let h in machine.holes) {
            let at = codeAt + h.at;
            if (h.block >= 0) { write(at, blocks[h.block].place + h.offset - (if (h.isLocal) own else 0), 4); }
            else if (h.offset == 1) { write(at, starts[h.function] - h.at - 4, 4); }     // un appel : la distance à parcourir
            else { write(at, codeAddress + starts[h.function], 4); }
        }
        for (let b in blocks) {
            let from = placeInFile(b);
            for (let l in b.links) { write(from + l.at, if (l.function >= 0) codeAddress + starts[l.function] else blocks[l.base].place + l.offset, 8); }
        }
        if (locals.length > 0) {
            write(placeInFile(locals[0]), own, 8);
            write(placeInFile(locals[0]) + 8, locals.map(b => b.place + b.bytes.length + b.empty).max()! - own, 8);
        }
    }

    method(int) placeInFile(b: DataBlock) { return if (b.isFixed) b.place - fixedAddress + fixedAt else b.place - dataAddress + dataAt; }

    method write(at: int, value: int, size: int) { for (let i in 0..<size) { file[at + i] = value >> 8 * i & 0xFF; } }
}
