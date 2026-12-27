// Refait les images qui viennent des deux dessins de logo/ : celle du README, et l'icône de l'extension VS Code.
//
//   gallop run tools/logos.gp        depuis la racine du projet

// Cette image sans ses bords vides, réduite pour tenir dans ce carré.
method shrink(from: string, to: string, size: int) {
    let whole = loadImage(from);
    var left = whole.width;
    var top = whole.height;
    var right = 0;
    var bottom = 0;
    for (let y in 0..<whole.height) {
        for (let x in 0..<whole.width) {
            if (whole.colorAt(x, y).alpha() <= 20) { continue; }     // une lueur presque invisible
            left = min(left, x);
            top = min(top, y);
            right = max(right, x + 1);
            bottom = max(bottom, y + 1);
        }
    }
    let folder = createTempFolder()!;
    whole.part(left, top, right - left, bottom - top).save("${folder}/part.png");
    let small = loadImage("${folder}/part.png", size, size);

    // Au milieu d'un carré transparent : VS Code étirerait une icône qui n'en est pas un.
    let square = Canvas(size, size);
    square.image(small, (size - small.width) / 2, (size - small.height) / 2);
    square.save(to);
    println("${to} : ${size} sur ${size}, ${fileSize(to) ?? 0} octets");
}

method main() {
    shrink("logo/emblem.png", "logo/readme.png", 660);
    shrink("logo/horseshoe.png", "editors/vscode/icon.png", 256);
}
