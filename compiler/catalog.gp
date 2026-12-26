// La liste des paquets connus : packages.toml, dans le dépôt de Gallop. « gallop add couleurs » y trouve l'adresse de ce paquet, et
// « gallop search » la montre. Une fois ajouté, un paquet n'a plus besoin d'elle : gallop.toml retient son adresse.
import git;
import project;
import source;
import toml;

private let PLACE = "https://github.com/D4EMONDEV/Gallop-Language";
private let FILE = "packages.toml";

struct Listed {
    name: string;
    address: string;
    description: string;

    // Parle-t-il de ce mot, en majuscules ou non ?
    method(bool) isAbout(word: string) {
        return name.toLower().contains(word.toLower()) || description.toLower().contains(word.toLower());
    }
}

// Tous les paquets de la liste, par ordre alphabétique, ou null après avoir noté pourquoi dans `problems`.
method(Listed[]?) readCatalog(problems: string[]) {
    let folder = createTempFolder();
    if (folder == null) { problems.push("impossible de créer un dossier temporaire ; vérifiez TMPDIR"); return null; }
    let copy = "${folder}/gallop";
    // Le dépôt sans aucun fichier, puis celui-là seulement.
    var result = git(["clone", "-q", "--bare", "--depth", "1", "--filter=blob:none", PLACE, copy]);
    if (result.isOk) { result = gitIn(copy, ["show", "HEAD:${FILE}"]); }
    runProgram("rm", ["-rf", "--", folder]);
    if (!result.isOk) { problems.push(result.problem); return null; }
    let list = listedIn(result.text);
    if (list == null) { problems.push("${FILE} est mal écrit"); }
    return list;
}

// Une ligne qui ne convient pas n'empêche pas de se servir des autres.
private method(Listed[]?) listedIn(text: string) {
    let source = Source { path: FILE, text: text };
    let tables = readToml(source);
    if (source.report.errors > 0) { return null; }
    let list: Listed[] = [];
    for (let t in tables) {
        let part = (name: string) => entryNamed(t.entries, name)?.value?.text() ?? "";
        let address = part("git");
        if (!isProjectName(t.name) || !address.startsWith("https://") || whyNotAddress(address) != null) { continue; }
        list.push(Listed { name: t.name, address: address, description: part("description") });
    }
    list.sortBy(p => p.name);
    return list;
}

test "lit la liste des paquets" {
    let list = listedIn("""
        # Un commentaire.
        [zèbre]
        git = "https://exemple.fr/zoe/zebre"
        description = "Des rayures"

        [mon-outil]
        git = "https://exemple.fr/zoe/outil"

        [secret]
        git = "https://zoe:secret@exemple.fr/a"

        [dossier]
        git = "file:///etc"

        [vide]
        """)!;
    check(list.map(p => p.name) == ["mon-outil", "zèbre"]);
    check(list[1].address == "https://exemple.fr/zoe/zebre" && list[1].description == "Des rayures" && list[0].description == "");
    check(list[1].isAbout("RAYURE") && list[1].isAbout("zè") && !list[1].isAbout("exemple"));
    check(listedIn("[zèbre") == null);
    check(listedIn("")! == []);
}
