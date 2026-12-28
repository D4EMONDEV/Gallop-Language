// Ce que garde le registre, dans un dossier :
//
//     registre.db                    qui publie, quels paquets, quelles versions ; une base SQLite
//     archives/maths-1.0.0.zip       les paquets eux-mêmes, tels que leurs auteurs les ont envoyés
//     pages/maths-1.0.0/             leurs fichiers, sortis de l'archive pour être montrés ; ce dossier se refait tout seul
//
// Rien ici ne parle au réseau : voir reponses.gp.
import gallop.archive;
import gallop.git;
import gallop.zip;
import sqlite;

// Masquee : elle n'est plus proposée, mais ceux qui s'en servent déjà la trouvent toujours. Retiree : ses fichiers n'existent plus ; son numéro ne resservira pas.
enum Etat { Visible, Masquee, Retiree }

struct Personne { id: int; nom: string; }

// Une version d'un paquet, avec le nom de celui à qui il appartient.
struct Publiee {
    paquet: string;
    version: string;
    description: string;
    licence: string;
    besoins: string;            // en JSON : {"maths": "1.0.0"}
    empreinte: string;
    taille: int;
    date: DateTime;
    etat: Etat;
    auteur: string;

    method(Version) numero() { return parseVersion(version)!; }
    method(string[string]) paquets() { return fromJson<string[string]>(besoins); }
}

struct Membre { nom: string; cles: int; paquets: int; }        // cles : 0 s'il ne peut plus publier

// Une demande que le registre n'accepte pas. `statut` : la réponse du web.
exception Refus { statut: int; message: string; }

private method(Refus) refus(statut: int, message: string) { return Refus { statut: statut, message: message }; }

private let TABLES = """
    create table if not exists personnes (id integer primary key, nom text not null unique, cle text unique);
    create table if not exists paquets (nom text primary key, personne integer not null references personnes);
    create table if not exists versions (
        paquet text not null references paquets, version text not null, majeur integer not null, mineur integer not null, correctif integer not null,
        description text not null, licence text not null, besoins text not null, empreinte text not null, taille integer not null,
        date text not null, etat text not null default 'Visible', primary key (paquet, version)
    );
    """;

private let VERSIONS = "select v.*, p.nom as auteur from versions v join paquets q on q.nom = v.paquet join personnes p on p.id = q.personne";
private let RECENTES = "order by v.majeur desc, v.mineur desc, v.correctif desc";

// Un nom de paquet peut aussi être donné comme on l'importe : mon_outil pour mon-outil.
method(string) nomSimple(nom: string) { return nom.replace("_", "-"); }

class Magasin {
    let dossier: string;
    private let base: Database;

    constructor(dossier: string) {
        this.dossier = dossier;
        createFolder("${dossier}/archives");
        createFolder("${dossier}/pages");
        base = Database("${dossier}/registre.db");
        base.run("pragma journal_mode = wal");
        base.run("pragma foreign_keys = on");
        for (let table in TABLES.split(';')) { if (table.trim() != "") { base.run(table); } }
    }

    // --- Les personnes ---

    // Une nouvelle clé pour cette personne, qui remplace l'ancienne. Seule son empreinte est gardée : personne ne pourra la relire, même ici.
    method(string) nouvelleCle(nom: string) {
        let propre = nom.trim();
        if (propre == "" || propre.length > 40 || propre.any(c => c < ' ')) { throw refus(400, "un nom a 1 à 40 caractères"); }
        let cle = "gallop_${randomKey()}";
        base.run("insert into personnes (nom, cle) values (?, ?) on conflict (nom) do update set cle = excluded.cle", [propre, sha256(cle)]);
        return cle;
    }

    // Cette personne ne pourra plus rien publier ; ses paquets restent.
    method(bool) fermeCle(nom: string) { return base.run("update personnes set cle = null where nom = ? and cle is not null", nom) > 0; }

    method(Personne?) aQui(cle: string) { return base.first<Personne>("select id, nom from personnes where cle = ?", sha256(cle)); }

    method(Membre[]) membres() {
        return base.query<Membre>("select nom, cle is not null as cles, (select count(*) from paquets where personne = id) as paquets from personnes order by nom");
    }

    // --- Lire ---

    // La plus récente version de chaque paquet, par ordre alphabétique.
    method(Publiee[]) catalogue() {
        let dernieres: Publiee[] = [];
        for (let v in base.query<Publiee>("${VERSIONS} where v.etat = 'Visible' ${RECENTES.replace("order by", "order by v.paquet,")}")) {
            if (dernieres.length == 0 || dernieres.last().paquet != v.paquet) { dernieres.push(v); }
        }
        return dernieres;
    }

    // Toutes les versions de ce paquet, la plus récente d'abord, sauf celles qui ont été retirées.
    method(Publiee[]) versionsDe(paquet: string) {
        return base.query<Publiee>("${VERSIONS} where v.paquet = ? and v.etat <> 'Retiree' ${RECENTES}", nomSimple(paquet));
    }

    method(string) archive(paquet: string, version: string) { return "${dossier}/archives/${paquet}-${version}.zip"; }

    // Le dossier où sont les fichiers de cette version, sortis de son archive au besoin.
    method(string) fichiersDe(v: Publiee) {
        let place = "${dossier}/pages/${v.paquet}-${v.version}";
        if (folderExists(place)) { return place; }
        let brouillon = "${place}.nouveau";
        deleteWholeFolder(brouillon);
        openZip(archive(v.paquet, v.version)).extract(brouillon);
        if (!moveFolder(brouillon, place)) { throw refus(500, "impossible de sortir les fichiers de ${v.paquet} ${v.version}"); }
        return place;
    }

    // --- Publier ---

    // Ajoute la version que contient cette archive. Une version publiée ne change jamais, et un paquet n'a qu'un propriétaire : le premier à l'avoir publié.
    method(Contents) publie(auteur: Personne, octets: int[]) {
        if (octets.length > LARGEST_ARCHIVE) { throw refus(413, "un paquet pèse ${LARGEST_ARCHIVE / 1_000_000} Mo au plus"); }
        let c = lis(octets);
        let proprietaire = base.value<int>("select personne from paquets where nom = ?", c.name);
        if (proprietaire != null && proprietaire != auteur.id) { throw refus(403, "« ${c.name} » appartient à quelqu'un d'autre ; choisissez un autre nom"); }
        if (base.value<int>("select count(*) from versions where paquet = ? and version = ?", [c.name, c.version])! > 0) {
            throw refus(409, "la version ${c.version} de « ${c.name} » existe déjà, et une version publiée ne change jamais");
        }
        let besoins: string[string] = [];
        for (let mot, voulue in c.packages) {
            let nom = nomSimple(mot);
            let numero = parseVersion(voulue)!;
            if (nom == c.name) { throw refus(422, "un paquet ne peut pas avoir besoin de lui-même"); }
            if (!versionsDe(nom).any(v => v.numero().suits(numero))) { throw refus(422, "« ${nom} » ${voulue}, dont ce paquet a besoin, n'est pas dans le registre"); }
            besoins[nom] = voulue;
        }
        // L'archive d'abord : si tout s'arrête entre les deux, elle ne gêne personne, alors qu'une version sans archive ne se téléchargerait pas.
        let place = archive(c.name, c.version);
        if (!writeBytes("${place}.nouveau", octets) || !replaceFile("${place}.nouveau", place)) { throw refus(500, "le registre ne peut pas écrire sur son disque"); }
        deleteWholeFolder("${dossier}/pages/${c.name}-${c.version}");
        let numero = parseVersion(c.version)!;
        base.transaction(() => {
            base.run("insert into paquets (nom, personne) select :nom, :id where not exists (select 1 from paquets where nom = :nom)", Personne { id: auteur.id, nom: c.name });
            base.run("insert into versions values (:paquet, :version, :majeur, :mineur, :correctif, :description, :licence, :besoins, :empreinte, :taille, :date, 'Visible')", Ligne {
                paquet: c.name, version: c.version, majeur: numero.major, mineur: numero.minor, correctif: numero.patch, description: c.description, licence: c.license,
                besoins: toJson(besoins), empreinte: sha256(octets), taille: octets.length, date: now()
            });
        });
        return c;
    }

    private method(Contents) lis(octets: int[]) {
        try { return contentsOf(zipOf(octets)); }
        catch (e: BadPackage) { throw refus(422, e.message); }
        catch (e: ZipError) { throw refus(422, e.message); }
    }

    // --- Administrer ---

    method(bool) change(paquet: string, version: string, etat: Etat) {
        let nom = nomSimple(paquet);
        if (base.run("update versions set etat = ? where paquet = ? and version = ? and etat <> 'Retiree'", ["${etat}", nom, version]) == 0) { return false; }
        if (etat == Etat.Retiree) {
            deleteFile(archive(nom, version));
            deleteWholeFolder("${dossier}/pages/${nom}-${version}");
        }
        return true;
    }

    // Ce paquet appartient maintenant à cette personne.
    method donne(paquet: string, personne: string) {
        let id = base.value<int>("select id from personnes where nom = ?", personne) ?? { throw refus(404, "personne ne s'appelle « ${personne} » ici"); };
        if (base.run("update paquets set personne = :id where nom = :nom", Personne { id: id, nom: nomSimple(paquet) }) == 0) { throw refus(404, "aucun paquet ne s'appelle « ${paquet} »"); }
    }

    // Une copie entière dans ce dossier, même pendant que le registre sert : la base d'abord, puis les archives, dont aucune ne change jamais.
    method(int) copie(destination: string) {
        createFolder("${destination}/archives");
        let nouvelle = "${destination}/registre.db.nouveau";
        deleteFile(nouvelle);
        base.run("vacuum into ?", nouvelle);
        if (!replaceFile(nouvelle, "${destination}/registre.db")) { throw refus(500, "impossible d'écrire dans « ${destination} »"); }
        var nombre = 0;
        for (let v in enPlace()) {
            let ici = archive(v.paquet, v.version);
            let la = "${destination}/archives/${v.paquet}-${v.version}.zip";
            if (fileSize(la) == v.taille) { continue; }
            if (!copyFile(ici, "${la}.nouveau") || !replaceFile("${la}.nouveau", la)) { throw refus(500, "impossible de copier « ${ici} »"); }
            nombre++;
        }
        return nombre;
    }

    // Les archives qui manquent, ou qui ne sont plus celles qui ont été publiées.
    method(string[]) abimees() {
        return enPlace().filter(v => sha256(readBytes(archive(v.paquet, v.version)) ?? []) != v.empreinte).map(v => "${v.paquet} ${v.version}");
    }

    private method(Publiee[]) enPlace() { return base.query<Publiee>("${VERSIONS} where v.etat <> 'Retiree' order by v.paquet"); }
}

private struct Ligne {
    paquet: string; version: string; majeur: int; mineur: int; correctif: int; description: string; licence: string; besoins: string; empreinte: string; taille: int; date: DateTime;
}

// --- Tests --------------------------------------------------------------------------

private method(int[]) paquet(nom: string, version: string, suite: string) {
    let a = Zip { };
    a.addText("gallop.toml", "name = \"${nom}\"\nversion = \"${version}\"\ndescription = \"Pour essayer\"\n${suite}");
    a.addText("${nom.replace("-", "_")}.gp", "// ${version}\n");
    return a.toBytes();
}

private method(string) essaie(action: () => void) {
    try { action(); return ""; } catch (e: Refus) { return "${e.statut} ${e.message}"; }
}

test "une clé dit qui publie, et ne se relit pas" {
    let m = Magasin(createTempFolder()!);
    let cle = m.nouvelleCle("Zoé");
    check(cle.length == 50 && m.aQui(cle)?.nom == "Zoé" && m.aQui("autre") == null && m.aQui("") == null);
    let base = readBytes("${m.dossier}/registre.db")! + (readBytes("${m.dossier}/registre.db-wal") ?? []);
    let debut = cle.toBytes();
    check(!(0..base.length - debut.length).any(i => base[i] == debut[0] && base.slice(i, i + debut.length) == debut));
    let suivante = m.nouvelleCle("Zoé");
    check(m.aQui(cle) == null && m.aQui(suivante)!.id == 1);
    check(m.fermeCle("Zoé") && !m.fermeCle("Zoé") && !m.fermeCle("Max") && m.aQui(suivante) == null);
    check(m.membres() == [Membre { nom: "Zoé", cles: 0, paquets: 0 }]);
    check(essaie(() => { m.nouvelleCle("  "); }) == "400 un nom a 1 à 40 caractères");
}

test "garde des versions qui ne changent plus" {
    let m = Magasin(createTempFolder()!);
    let zoe = m.aQui(m.nouvelleCle("Zoé"))!;
    let max = m.aQui(m.nouvelleCle("Max"))!;
    let un = paquet("mon-outil", "1.9.0", "");
    for (let v in ["1.10.0", "2.0.0", "1.2.0"]) { m.publie(zoe, paquet("mon-outil", v, "license = \"MIT\"")); }
    m.publie(zoe, un);
    check(m.versionsDe("mon_outil").map(v => v.version) == ["2.0.0", "1.10.0", "1.9.0", "1.2.0"]);
    let v = m.versionsDe("mon-outil")[2];
    check(v.empreinte == sha256(un) && v.taille == un.length && v.auteur == "Zoé" && readBytes(m.archive("mon-outil", "1.9.0"))! == un);
    check(readFile("${m.fichiersDe(v)}/mon_outil.gp")! == "// 1.9.0\n");
    check(essaie(() => { m.publie(zoe, un); }).startsWith("409 la version 1.9.0"));
    check(essaie(() => { m.publie(max, paquet("mon-outil", "3.0.0", "")); }).startsWith("403 « mon-outil » appartient à quelqu'un d'autre"));
    check(essaie(() => { m.publie(max, "pas une archive".toBytes()); }).startsWith("422 "));
    check(essaie(() => { m.publie(max, paquet("a-1", "1.0.0", "[packages]\nmon_outil = \"1.11.0\"")); }).startsWith("422 « mon-outil » 1.11.0"));
    check(essaie(() => { m.publie(max, paquet("a-1", "1.0.0", "[packages]\na_1 = \"1.0.0\"")); }) == "422 un paquet ne peut pas avoir besoin de lui-même");
    check(m.versionsDe("a-1") == [] && listFolder("${m.dossier}/archives")!.length == 4);
    m.publie(max, paquet("a-1", "1.0.0", "[packages]\nmon_outil = \"1.9.5\""));
    check(m.versionsDe("a-1")[0].paquets() == ["mon-outil": "1.9.5"]);
    check(m.catalogue().map(p => "${p.paquet} ${p.version}") == ["a-1 1.0.0", "mon-outil 2.0.0"]);

    check(m.change("mon_outil", "2.0.0", Etat.Masquee) && m.catalogue()[1].version == "1.10.0" && m.versionsDe("mon-outil").length == 4);
    check(m.change("mon-outil", "2.0.0", Etat.Visible) && m.catalogue()[1].version == "2.0.0");
    check(m.change("mon-outil", "1.9.0", Etat.Retiree) && !m.change("mon-outil", "1.9.0", Etat.Visible) && !m.change("mon-outil", "7.0.0", Etat.Masquee));
    check(m.versionsDe("mon-outil").length == 3 && !fileExists(m.archive("mon-outil", "1.9.0")) && !folderExists("${m.dossier}/pages/mon-outil-1.9.0"));
    check(essaie(() => { m.publie(zoe, un); }).startsWith("409 "));

    m.donne("mon-outil", "Max");
    m.publie(max, paquet("mon-outil", "3.0.0", ""));
    check(m.membres().map(p => p.paquets) == [2, 0]);
    check(essaie(() => m.donne("mon-outil", "Léa")).startsWith("404 personne") && essaie(() => m.donne("rien", "Max")).startsWith("404 aucun paquet"));
}

test "copie et vérifie ce qu'il garde" {
    let m = Magasin(createTempFolder()!);
    let zoe = m.aQui(m.nouvelleCle("Zoé"))!;
    m.publie(zoe, paquet("un", "1.0.0", ""));
    m.publie(zoe, paquet("deux", "1.0.0", ""));
    let ailleurs = createTempFolder()!;
    check(m.copie(ailleurs) == 2 && m.copie(ailleurs) == 0);
    let copie = Magasin(ailleurs);
    check(copie.catalogue() == m.catalogue() && copie.abimees() == []);
    writeFile(copie.archive("un", "1.0.0"), "autre chose");
    deleteFile(copie.archive("deux", "1.0.0"));
    check(copie.abimees() == ["deux 1.0.0", "un 1.0.0"]);
    check(m.copie(ailleurs) == 2);
}
