// Le serveur web que tests/reseau.py interroge : serveur.gp port dossier
exception Oups { path: string; }

class Visites { static var total: int = 0; }

method(string) liste(values: string[string]) {
    let parts: string[] = [];
    for (let name, value in values) { parts.push("${name}=${value}"); }
    parts.sort();
    return parts.join("|");
}

method(Response) reponds(r: Request, dossier: string) {
    Visites.total++;
    if (r.path.startsWith("/fichiers/")) { return Response { file: dossier + r.path }; }
    return match (r.path) {
        "/" => Response { body: "<h1>Bienvenue é</h1>" };
        "/demande" => Response { body: "${r.verb} ${r.path} ${liste(r.query)} ${r.host}\n${r.headers["x-essai"] ?? "-"}\n${r.body}" };
        "/empreinte" => Response { body: "${r.verb} ${r.headers["content-type"] ?? "-"} ${r.bytes().length} ${sha256(r.bytes())}" };
        "/formulaire" => Response { body: liste(r.form()) };
        "/json" => Response { body: "{\"total\": 3}" };
        "/vide" => Response { status: 204, body: "jamais envoyé" };
        "/ailleurs" => Response { status: 302, headers: ["Location": "/", "Content-Length": "999", "X-Piege": "a\r\nX-Faux: b"] };
        "/nul" => Response { file: dossier + "/fichiers/image.png\0.txt" };
        "/panne" => casse(r);
        "/gros" => Response { body: "é".alignLeft(2000000, 'x') };
        "/total" => Response { body: "${Visites.total > 0}" };
        "/compte" => Response { body: "${Visites.total}" };
        else => Response { status: 404, body: "Pas de page ${r.path}" };
    };
}

method(Response) casse(r: Request) { throw Oups { path: r.path }; }

method main(args: string[]) {
    println("ouvert sur ${args[0]}");
    serve("localhost", args[0].toInt()!, r => reponds(r, args[1]));
}
