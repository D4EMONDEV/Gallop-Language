// Emballe l'extension VS Code dans un fichier .vsix, une archive zip que VS Code sait installer.
//
//   gallop run tools/vsix.gp dossier sortie.vsix

struct Package {
    name: string;
    version: string;
    publisher: string;
    displayName: string;
    description: string;
    categories: string[];
    engines: string[string];
}

// --- L'archive ---

struct Entry {
    name: int[];        // en octets, comme le contenu
    crc: int;
    size: int;
    start: int;         // où elle commence dans l'archive
}

class Zip {
    private let bytes: int[] = [];
    private let entries: Entry[] = [];
    private let table: int[] = crcTable();

    // Range ce texte dans l'archive, sans le compresser.
    method add(name: string, text: string) {
        let content = text.toBytes();
        let entry = Entry { name: name.toBytes(), crc: checksum(content), size: content.length, start: bytes.length };
        bytes.pushLittleInt(0x04034B50, 4);
        describe(entry);
        bytes.pushAll(entry.name);
        bytes.pushAll(content);
        entries.push(entry);
    }

    // Ajoute la liste de ce qu'elle contient, puis l'écrit dans ce fichier. false en cas d'échec.
    method(bool) save(path: string) {
        let start = bytes.length;
        for (let e in entries) {
            bytes.pushLittleInt(0x02014B50, 4);
            bytes.pushLittleInt(20, 2);             // version du format
            describe(e);
            bytes.pushAll([0; 10]);                 // ni commentaire, ni autre partie, ni attribut
            bytes.pushLittleInt(e.start, 4);
            bytes.pushAll(e.name);
        }
        let size = bytes.length - start;
        bytes.pushLittleInt(0x06054B50, 4);
        bytes.pushLittleInt(0, 4);
        bytes.pushLittleInt(entries.length, 2);
        bytes.pushLittleInt(entries.length, 2);
        bytes.pushLittleInt(size, 4);
        bytes.pushLittleInt(start, 4);
        bytes.pushLittleInt(0, 2);

        return writeBytes(path, bytes);
    }

    private method describe(e: Entry) {
        bytes.pushLittleInt(20, 2);                 // version du format
        bytes.pushLittleInt(0x800, 2);              // les noms sont en UTF-8
        bytes.pushLittleInt(0, 2);                  // sans compression
        bytes.pushLittleInt(0, 2);                  // minuit...
        bytes.pushLittleInt(0x21, 2);               // ...le 1er janvier 1980 : la même extension donne toujours la même archive
        bytes.pushLittleInt(e.crc, 4);
        bytes.pushLittleInt(e.size, 4);
        bytes.pushLittleInt(e.size, 4);
        bytes.pushLittleInt(e.name.length, 2);
        bytes.pushLittleInt(0, 2);
    }

    // CRC-32, qui permet de vérifier que rien ne s'est abîmé.
    private method(int) checksum(content: int[]) {
        var crc = 0xFFFFFFFF;
        for (let b in content) { crc = table[(crc ^ b) & 0xFF] ^ crc >> 8; }
        return crc ^ 0xFFFFFFFF;
    }

    private static method(int[]) crcTable() {
        let table: int[] = [];
        for (let i in 0..255) {
            var c = i;
            for (let bit in 0..<8) { c = if (c & 1 == 1) 0xEDB88320 ^ c >> 1 else c >> 1; }
            table.push(c);
        }
        return table;
    }
}

// --- L'extension ---

// Un texte à l'intérieur d'une balise ou d'un attribut XML.
method(string) escaped(text: string) {
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;");
}

method(string) manifestOf(p: Package) {
    return """
        <?xml version="1.0" encoding="utf-8"?>
        <PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
          <Metadata>
            <Identity Language="fr" Id="${escaped(p.name)}" Version="${escaped(p.version)}" Publisher="${escaped(p.publisher)}"/>
            <DisplayName>${escaped(p.displayName)}</DisplayName>
            <Description xml:space="preserve">${escaped(p.description)}</Description>
            <Categories>${escaped(p.categories.join(","))}</Categories>
            <Properties>
              <Property Id="Microsoft.VisualStudio.Code.Engine" Value="${escaped(p.engines["vscode"] ?? "*")}"/>
            </Properties>
          </Metadata>
          <Installation><InstallationTarget Id="Microsoft.VisualStudio.Code"/></Installation>
          <Dependencies/>
          <Assets>
            <Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true"/>
            <Asset Type="Microsoft.VisualStudio.Services.Content.Details" Path="extension/README.md" Addressable="true"/>
          </Assets>
        </PackageManifest>

        """;
}

// Le type de chaque fichier qu'une extension peut contenir ici.
method(string[string]) kinds() {
    return ["json": "application/json", "js": "application/javascript", "md": "text/markdown", "vsixmanifest": "text/xml"];
}

method(string) contentTypes() {
    let all: string[] = [];
    for (let ending, kind in kinds()) { all.push("<Default Extension=\".${ending}\" ContentType=\"${kind}\"/>"); }
    return "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
        + "${all.join("")}</Types>\n";
}

// Les fichiers de ce dossier et de ceux qu'il contient, dans l'ordre.
method(string[]) filesIn(folder: string) {
    let found: string[] = [];
    for (let name in listFolder(folder) ?? []) {
        let path = "${folder}/${name}";
        if (folderExists(path)) { found.pushAll(filesIn(path)); } else { found.push(path); }
    }
    return found;
}

method(int) fail(message: string) {
    eprintln("vsix.gp : ${message}");
    return 1;
}

method(int) main(args: string[]) {
    if (args.length != 2) { return fail("usage : gallop run tools/vsix.gp dossier sortie.vsix"); }
    let folder = args[0];
    let output = args[1];
    let package = fromJson<Package>(readFile("${folder}/package.json") ?? "");

    let zip = Zip { };
    zip.add("extension.vsixmanifest", manifestOf(package));
    zip.add("[Content_Types].xml", contentTypes());
    let files = filesIn(folder);
    let known = kinds();
    for (let path in files) {
        if (!known.contains(path.split('.').pop())) { return fail("type de fichier inconnu : ${path}"); }
        let text = readFile(path);
        if (text == null) { return fail("impossible de lire ${path}"); }
        zip.add("extension/${path.substring(folder.length + 1, path.length)}", text);
    }
    createFolder(output.substring(0, output.length - output.split('/').pop().length) + ".");
    if (!zip.save(output)) { return fail("impossible d'écrire ${output}"); }
    println("${output} : ${files.length} fichiers");
    return 0;
}
